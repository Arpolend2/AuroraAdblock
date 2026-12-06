#include "rulesstore.h"

#include <QClipboard>
#include <QCryptographicHash>
#include <QDir>
#include <QGuiApplication>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>

namespace {
const qint64 maxDownloadBytes = 32 * 1024 * 1024;

QUrl sourceUrl(const QString &id)
{
    if (id == QLatin1String("stevenblack"))
        return QUrl(QStringLiteral("https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"));
    if (id == QLatin1String("adaway"))
        return QUrl(QStringLiteral("https://raw.githubusercontent.com/AdAway/adaway.github.io/master/hosts.txt"));
    if (id == QLatin1String("hagezi"))
        return QUrl(QStringLiteral("https://raw.githubusercontent.com/hagezi/dns-blocklists-legacy/main/hosts/light.txt"));
    return {};
}

bool validDomain(const QByteArray &domain)
{
    static const QRegularExpression pattern(
        QStringLiteral("^(?=.{1,253}$)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
                       "(?:\\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$"));
    return !domain.isEmpty() && pattern.match(QString::fromLatin1(domain)).hasMatch();
}
}

RulesStore::RulesStore(QObject *parent) : QObject(parent)
{
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        m_timedOut = true;
        if (m_reply)
            m_reply->abort();
    });
}

QVariantList RulesStore::loadCustom()
{
    QSettings settings;
    settings.sync();
    if (settings.status() != QSettings::NoError) {
        m_error = QStringLiteral("Не удалось прочитать сохранённые настройки.");
        emit changed();
        return {};
    }
    m_error.clear();
    emit changed();
    if (settings.contains(QStringLiteral("customRules")))
        return settings.value(QStringLiteral("customRules")).toList();
    QVariantList migrated;
    for (const QString &line : settings.value(QStringLiteral("domains")).toString().split('\n')) {
        const QString domain = line.trimmed().toLower();
        if (!domain.isEmpty())
            migrated.append(QVariantMap{{QStringLiteral("domain"), domain},
                                        {QStringLiteral("enabled"), true}});
    }
    return migrated;
}

bool RulesStore::saveCustom(const QVariantList &rules)
{
    QSettings settings;
    settings.setValue(QStringLiteral("customRules"), rules);
    settings.sync();
    return settings.status() == QSettings::NoError;
}

bool RulesStore::sourceEnabled(const QString &id) const
{
    return QSettings().value(QStringLiteral("sources/") + id, true).toBool();
}

bool RulesStore::setSourceEnabled(const QString &id, bool enabled)
{
    if (sourceUrl(id).isEmpty())
        return false;
    QSettings settings;
    settings.setValue(QStringLiteral("sources/") + id, enabled);
    settings.sync();
    return settings.status() == QSettings::NoError;
}

bool RulesStore::firstPrivilegeWarning()
{
    QSettings settings;
    settings.sync();
    if (settings.status() != QSettings::NoError) {
        qWarning("Cannot read privilege warning state; displaying warning again.");
        return true;
    }
    if (settings.value(QStringLiteral("privilegeWarningShown"), false).toBool())
        return false;
    settings.setValue(QStringLiteral("privilegeWarningShown"), true);
    settings.sync();
    if (settings.status() != QSettings::NoError)
        qWarning("Cannot save privilege warning state; warning may be displayed again.");
    return true;
}

void RulesStore::prepare(const QStringList &customDomains, const QStringList &sources)
{
    if (m_busy)
        return;
    m_domains.clear();
    for (const QString &domain : customDomains) {
        const QByteArray ascii = domain.toLatin1();
        if (QString::fromLatin1(ascii) != domain || !validDomain(ascii)) {
            fail(QStringLiteral("Неверный пользовательский домен: %1").arg(domain));
            return;
        }
        m_domains.insert(ascii);
    }
    for (const QString &source : sources) {
        if (sourceUrl(source).isEmpty()) {
            fail(QStringLiteral("Неизвестный источник: %1").arg(source));
            return;
        }
    }
    m_sources = sources;
    m_busy = true;
    m_error.clear();
    fetchNext();
}

void RulesStore::fetchNext()
{
    if (m_sources.isEmpty()) {
        finishPreparation();
        return;
    }
    const QString source = m_sources.takeFirst();
    m_status = QStringLiteral("Загрузка: %1…").arg(source);
    const QUrl url = sourceUrl(source);
    m_sourceHost = url.host();
    m_redirects = 0;
    emit changed();
    startRequest(url);
}

void RulesStore::startRequest(const QUrl &url)
{
    m_download.clear();
    m_tooLarge = false;
    m_timedOut = false;
    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::FollowRedirectsAttribute, false);
    m_reply = m_network.get(request);
    m_reply->setReadBufferSize(64 * 1024);
    connect(m_reply, &QNetworkReply::readyRead, this, [this]() {
        m_download += m_reply->readAll();
        if (m_download.size() > maxDownloadBytes) {
            m_tooLarge = true;
            m_reply->abort();
        }
    });
    connect(m_reply, &QNetworkReply::finished, this, &RulesStore::finishReply);
    m_timeout.start(120000);
}

void RulesStore::finishReply()
{
    m_timeout.stop();
    QNetworkReply *reply = m_reply;
    m_reply = nullptr;
    m_download += reply->readAll();
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QUrl redirect = reply->attribute(QNetworkRequest::RedirectionTargetAttribute).toUrl();
    const QUrl redirectUrl = reply->url().resolved(redirect);
    const QString networkError = reply->errorString();
    const bool noNetworkError = reply->error() == QNetworkReply::NoError;
    const bool success = noNetworkError
            && httpStatus == 200 && !m_tooLarge && !m_timedOut
            && m_download.size() <= maxDownloadBytes;
    reply->deleteLater();
    if (noNetworkError && httpStatus >= 300 && httpStatus < 400
            && !m_tooLarge && !m_timedOut && !redirect.isEmpty()) {
        if (++m_redirects > 5 || redirectUrl.scheme() != QLatin1String("https")
                || redirectUrl.host() != m_sourceHost) {
            fail(QStringLiteral("Недопустимое перенаправление источника."));
            return;
        }
        startRequest(redirectUrl);
        return;
    }
    if (!success) {
        fail(m_tooLarge ? QStringLiteral("Список превышает допустимый размер.")
             : m_timedOut ? QStringLiteral("Истекло время загрузки списка.")
             : QStringLiteral("Не удалось загрузить список: %1 (HTTP %2).").arg(networkError).arg(httpStatus));
        return;
    }

    int entries = 0;
    const QList<QByteArray> lines = m_download.split('\n');
    for (QByteArray line : lines) {
        const int comment = line.indexOf('#');
        if (comment >= 0)
            line.truncate(comment);
        line = line.trimmed();
        line.replace('\t', ' ');
        QList<QByteArray> fields = line.split(' ');
        fields.removeAll(QByteArray());
        if (fields.size() < 2
                || (fields.first() != "0.0.0.0" && fields.first() != "127.0.0.1"))
            continue;
        for (int i = 1; i < fields.size(); ++i) {
            const QByteArray domain = fields.at(i).toLower();
            if (domain == "localhost" || domain == "localhost.localdomain" || domain == "0.0.0.0")
                continue;
            if (validDomain(domain)) {
                ++entries;
                m_domains.insert(domain);
            }
        }
    }
    m_download.clear();
    if (entries < 1000) {
        fail(QStringLiteral("Полученный список пуст или имеет неожиданный формат."));
        return;
    }
    fetchNext();
}

void RulesStore::finishPreparation()
{
    QList<QByteArray> domains = m_domains.values();
    std::sort(domains.begin(), domains.end());
    QByteArray payload;
    for (const QByteArray &domain : domains) {
        payload += "0.0.0.0 ";
        payload += domain;
        payload += '\n';
    }
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (dir.isEmpty() || !QDir().mkpath(dir)) {
        fail(QStringLiteral("Не удалось создать каталог приложения."));
        return;
    }
    const QString path = QDir(dir).filePath(QStringLiteral("prepared-hosts.txt"));
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(payload) != payload.size() || !file.commit()) {
        fail(QStringLiteral("Не удалось сохранить подготовленные правила: %1").arg(file.errorString()));
        return;
    }
    const QString hash = QString::fromLatin1(QCryptographicHash::hash(payload, QCryptographicHash::Sha256).toHex());
    const int count = domains.size();
    m_domains.clear();
    m_busy = false;
    m_status = QStringLiteral("Подготовлено доменов: %1. Команда скопирована.").arg(count);
    emit changed();
    emit prepared(path, hash, count);
}

void RulesStore::fail(const QString &error)
{
    m_busy = false;
    m_download.clear();
    m_domains.clear();
    m_sources.clear();
    m_status = error + QStringLiteral(" Команда не обновлена.");
    emit changed();
}

void RulesStore::copy(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}
