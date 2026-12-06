import QtQuick 2.6
import Sailfish.Silica 1.0
import Aurora.Controls 1.0
import Nemo.Notifications 1.0
import "rules.js" as Rules

ApplicationWindow {
    id: window
    allowedOrientations: Orientation.All
    _defaultPageOrientations: Orientation.All
    property var mainPage: null

    Notification {
        id: privilegeWarning
        objectName: "privilegeWarning"
        appName: "Adblock"
        appIcon: "ru.arpolend.adblock"
        previewSummary: "Внимание: devel-su"
        previewBody: "Все команды под devel-su вы запускаете на свой страх и риск."
    }

    cover: Component {
        AdblockCover { page: window.mainPage }
    }

    initialPage: Component {
        Page {
            id: page
            objectName: "adblockPage"
            allowedOrientations: Orientation.All
            property string message: ""
            property string domainDraft: ""
            property var enabledSourceNames: []
            property bool wide: width >= 32 * Theme.fontSizeMedium
            signal domainAdded()

            ListModel {
                id: sources
                ListElement {
                    sourceId: "stevenblack"
                    title: "StevenBlack Unified"
                    details: "Реклама и вредоносные домены; объединяет несколько списков."
                    active: true
                }
                ListElement {
                    sourceId: "adaway"
                    title: "AdAway"
                    details: "Рекламные и аналитические домены мобильных приложений."
                    active: true
                }
                ListElement {
                    sourceId: "hagezi"
                    title: "HaGeZi Multi LIGHT"
                    details: "Дополнительная защита от рекламы, трекеров и вредоносных сайтов."
                    active: true
                }
            }
            ListModel { id: customRules }

            function reloadCustom() {
                var saved = rulesStore.loadCustom()
                customRules.clear()
                for (var i = 0; i < saved.length; ++i)
                    customRules.append({ domain: saved[i].domain, active: saved[i].enabled })
            }
            function updateEnabledSourceNames() {
                var names = []
                for (var i = 0; i < sources.count; ++i)
                    if (sources.get(i).active) names.push(sources.get(i).title)
                enabledSourceNames = names
            }
            function saveCustom() {
                var rows = []
                for (var i = 0; i < customRules.count; ++i)
                    rows.push({ domain: customRules.get(i).domain, enabled: customRules.get(i).active })
                if (!rulesStore.saveCustom(rows)) {
                    reloadCustom()
                    message = "Не удалось сохранить собственные фильтры."
                    return false
                }
                message = "Изменения сохранены; подготовьте новую команду."
                return true
            }
            function addCustom() {
                var result = Rules.parseDomains(domainDraft)
                if (result.error || result.domains.length !== 1) {
                    message = result.error || "Введите один домен."
                    return
                }
                var domain = result.domains[0]
                for (var i = 0; i < customRules.count; ++i) {
                    if (customRules.get(i).domain === domain) {
                        message = "Этот домен уже добавлен."
                        return
                    }
                }
                customRules.append({ domain: domain, active: true })
                if (saveCustom()) {
                    domainDraft = ""
                    domainAdded()
                }
            }
            function prepareRules() {
                var selected = []
                var custom = []
                for (var i = 0; i < sources.count; ++i)
                    if (sources.get(i).active) selected.push(sources.get(i).sourceId)
                for (i = 0; i < customRules.count; ++i)
                    if (customRules.get(i).active) custom.push(customRules.get(i).domain)
                message = ""
                rulesStore.prepare(custom, selected)
            }
            function prepareRestore() {
                rulesStore.copy(Rules.restoreCommand())
                message = "Команда восстановления скопирована. Выполните её после devel-su."
                showPrivilegeWarning()
            }
            function showPrivilegeWarning() {
                if (rulesStore.firstPrivilegeWarning())
                    privilegeWarning.publish()
            }
            Component.onCompleted: {
                reloadCustom()
                for (var i = 0; i < sources.count; ++i)
                    sources.setProperty(i, "active", rulesStore.sourceEnabled(sources.get(i).sourceId))
                updateEnabledSourceNames()
                window.mainPage = page
                if (rulesStore.error.length)
                    message = rulesStore.error
            }
            Component.onDestruction: if (window.mainPage === page) window.mainPage = null
            Connections {
                target: rulesStore
                onPrepared: {
                    rulesStore.copy(Rules.command(path, hash))
                    page.message = "Команда скопирована. Выполните её после devel-su."
                    page.showPrivilegeWarning()
                }
            }

            Component {
                id: sourceContent
                Column {
                    objectName: "sourcesPanel"
                    width: parent.width
                    SectionHeader { text: "Списки фильтров" }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        color: Theme.secondaryColor
                        text: "Выберите источники. Списки загружаются при подготовке команды."
                    }
                    Repeater {
                        model: sources
                        TextSwitch {
                            objectName: "sourceSwitch:" + sourceId
                            width: parent.width
                            text: title
                            description: details
                            checked: active
                            enabled: !rulesStore.busy && !rulesStore.error.length
                            onClicked: {
                                if (rulesStore.setSourceEnabled(sourceId, checked)) {
                                    sources.setProperty(index, "active", checked)
                                    page.updateEnabledSourceNames()
                                    page.message = "Изменения сохранены; подготовьте новую команду."
                                } else {
                                    checked = !checked
                                    page.message = "Не удалось сохранить настройки источника."
                                }
                            }
                        }
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        color: Theme.secondaryColor
                        text: "Блокировка может нарушить работу сайтов."
                    }
                }
            }

            Component {
                id: customContent
                Column {
                    objectName: "customPanel"
                    width: parent.width
                    SectionHeader { text: "Свои домены" }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        color: Theme.secondaryColor
                        text: "Добавляйте домены по одному. Поддомены указываются отдельно."
                    }
                    TextField {
                        id: domainInput
                        width: parent.width
                        label: "Домен"
                        placeholderText: "ads.example.com"
                        text: page.domainDraft
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        enabled: !rulesStore.busy && !rulesStore.error.length
                        onTextChanged: page.domainDraft = text
                        EnterKey.onClicked: page.addCustom()
                    }
                    Connections {
                        target: page
                        onDomainAdded: domainInput.text = ""
                    }
                    Repeater {
                        model: customRules
                        Item {
                            width: parent.width
                            height: Math.max(customSwitch.height, removeButton.height)
                            TextSwitch {
                                id: customSwitch
                                width: parent.width - removeButton.width
                                text: domain
                                checked: active
                                enabled: !rulesStore.busy && !rulesStore.error.length
                                onClicked: {
                                    customRules.setProperty(index, "active", checked)
                                    page.saveCustom()
                                }
                            }
                            IconButton {
                                id: removeButton
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                icon.source: "image://theme/icon-m-delete"
                                enabled: !rulesStore.busy && !rulesStore.error.length
                                onClicked: {
                                    customRules.remove(index)
                                    page.saveCustom()
                                }
                            }
                        }
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        visible: text.length > 0
                        wrapMode: Text.Wrap
                        color: Theme.highlightColor
                        text: rulesStore.busy ? rulesStore.status : (page.message || rulesStore.status)
                    }
                    SectionHeader { text: "Как применить" }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        text: "1. Потяните экран вниз и выберите «Подготовить команду»; списки будут загружены и объединены.\n2. В терминале выполните devel-su и введите пароль разработчика.\n3. Вставьте скопированную команду и выполните её.\n4. Перезагрузите устройство.\n\nПриложение не изменяет hosts самостоятельно. Команда сохраняет исходную копию только один раз. Восстановление исходного hosts заменит файл целиком, включая все изменения после создания копии."
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        textFormat: Text.RichText
                        text: 'Приложение основано на инструкции от <a href="https://boosty.to/mastercond/posts/ff843d87-f4dc-4d5a-84de-724189c21e2c">S.P.</a>'
                        linkColor: Theme.highlightColor
                        onLinkActivated: if (!Qt.openUrlExternally(link)) page.message = "Не удалось открыть статью."
                    }
                }
            }

            Component {
                id: narrowLayout
                Item {
                    objectName: "singlePanelScroll"
                    SilicaFlickable {
                        anchors.fill: parent
                        contentHeight: narrowContent.height + Theme.paddingLarge
                        VerticalScrollDecorator {}
                        FilterMenu {
                            actionsEnabled: !rulesStore.busy && !rulesStore.error.length
                            loading: rulesStore.busy
                            onAddRequested: page.addCustom()
                            onPrepareRequested: page.prepareRules()
                            onRestoreRequested: page.prepareRestore()
                        }
                        Column {
                            id: narrowContent
                            width: parent.width
                            PageHeader { title: "Adblock" }
                            Loader { width: parent.width; sourceComponent: sourceContent }
                            Loader { width: parent.width; sourceComponent: customContent }
                        }
                    }
                }
            }

            Component {
                id: sourcesPane
                Item {
                    objectName: "sourcesPane"
                    SilicaFlickable {
                        anchors.fill: parent
                        contentHeight: sourcePaneContent.height + Theme.paddingLarge
                        VerticalScrollDecorator {}
                        Column {
                            id: sourcePaneContent
                            width: parent.width
                            PageHeader { title: "Adblock" }
                            Loader { width: parent.width; sourceComponent: sourceContent }
                        }
                    }
                }
            }

            Component {
                id: customPane
                Item {
                    objectName: "customPane"
                    SilicaFlickable {
                        anchors.fill: parent
                        contentHeight: customPaneContent.height + Theme.paddingLarge
                        VerticalScrollDecorator {}
                        FilterMenu {
                            actionsEnabled: !rulesStore.busy && !rulesStore.error.length
                            loading: rulesStore.busy
                            onAddRequested: page.addCustom()
                            onPrepareRequested: page.prepareRules()
                            onRestoreRequested: page.prepareRestore()
                        }
                        Column {
                            id: customPaneContent
                            width: parent.width
                            PageHeader { title: "Фильтры" }
                            Loader { width: parent.width; sourceComponent: customContent }
                        }
                    }
                }
            }

            Component {
                id: wideLayout
                SplitView {
                    id: splitView
                    objectName: "filterSplitView"
                    Component.onCompleted: {
                        setMinActiveItems(1, SplitView.Immediate)
                        setMaxActiveItems(2, SplitView.Immediate)
                        push(sourcesPane, {}, 4, SplitView.Immediate)
                        push(customPane, {}, 4, SplitView.Immediate)
                        setMinActiveItems(2, SplitView.Immediate)
                    }
                }
            }

            Loader {
                anchors.fill: parent
                sourceComponent: page.wide ? wideLayout : narrowLayout
            }
        }
    }
}
