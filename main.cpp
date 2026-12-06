#include "rulesstore.h"
#include <auroraapp.h>

#include <QGuiApplication>
#include <QQmlContext>
#include <QQuickView>
#include <QScopedPointer>
#include <QUrl>

int main(int argc, char **argv)
{
    QScopedPointer<QGuiApplication> app(Aurora::Application::application(argc, argv));
    app->setOrganizationName(QStringLiteral("ru.arpolend"));
    app->setApplicationName(QStringLiteral("adblock"));

    RulesStore store;
    QScopedPointer<QQuickView> view(Aurora::Application::createView());
    view->rootContext()->setContextProperty(QStringLiteral("rulesStore"), &store);
    view->setResizeMode(QQuickView::SizeRootObjectToView);
    view->setSource(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    if (view->status() == QQuickView::Error) {
        qCritical("Cannot load Adblock interface.");
        return 1;
    }
    view->showFullScreen();
    return app->exec();
}
