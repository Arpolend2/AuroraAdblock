import QtQuick 2.6
import Sailfish.Silica 1.0

PullDownMenu {
    id: menu
    objectName: "filterMenu"
    property bool actionsEnabled: true
    property bool loading: false
    signal addRequested()
    signal prepareRequested()
    signal restoreRequested()

    MenuItem {
        text: "Добавить домен"
        enabled: menu.actionsEnabled
        onClicked: menu.addRequested()
    }
    MenuItem {
        text: menu.loading ? "Загрузка…" : "Подготовить команду"
        enabled: menu.actionsEnabled
        onClicked: menu.prepareRequested()
    }
    MenuItem {
        text: "Восстановить исходный hosts"
        enabled: !menu.loading
        onClicked: menu.restoreRequested()
    }
}
