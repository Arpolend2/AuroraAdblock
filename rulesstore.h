#pragma once

#include <QByteArray>
#include <QNetworkAccessManager>
#include <QObject>
#include <QSet>
#include <QStringList>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

class QNetworkReply;

class RulesStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
public:
    explicit RulesStore(QObject *parent = nullptr);

    QString error() const { return m_error; }
    QString status() const { return m_status; }
    bool busy() const { return m_busy; }
    Q_INVOKABLE QVariantList loadCustom();
    Q_INVOKABLE bool saveCustom(const QVariantList &rules);
    Q_INVOKABLE bool sourceEnabled(const QString &id) const;
    Q_INVOKABLE bool setSourceEnabled(const QString &id, bool enabled);
    Q_INVOKABLE bool firstPrivilegeWarning();
    Q_INVOKABLE void prepare(const QStringList &customDomains, const QStringList &sources);
    Q_INVOKABLE void copy(const QString &text);

signals:
    void changed();
    void prepared(const QString &path, const QString &hash, int count);

private:
    void fetchNext();
    void startRequest(const QUrl &url);
    void finishReply();
    void finishPreparation();
    void fail(const QString &error);

    QNetworkAccessManager m_network;
    QNetworkReply *m_reply = nullptr;
    QTimer m_timeout;
    QByteArray m_download;
    QSet<QByteArray> m_domains;
    QStringList m_sources;
    QString m_error;
    QString m_status;
    QString m_sourceHost;
    int m_redirects = 0;
    bool m_busy = false;
    bool m_tooLarge = false;
    bool m_timedOut = false;
};
