import QtQuick 2.6
import Sailfish.Silica 1.0

CoverBackground {
    id: cover
    objectName: "adblockCover"
    property var page: null

    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: cover.coverActionArea.top
        anchors.margins: Theme.paddingMedium

        Label {
            id: title
            width: parent.width
            text: "Выбранные списки"
            color: Theme.highlightColor
            font.pixelSize: Theme.fontSizeExtraSmall
            elide: Text.ElideRight
        }
        ListView {
            id: selectedSources
            objectName: "coverSources"
            anchors.top: status.bottom
            anchors.topMargin: Theme.paddingSmall
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            clip: true
            model: cover.page ? cover.page.enabledSourceNames : []
            delegate: Label {
                width: selectedSources.width
                text: modelData
                textFormat: Text.PlainText
                font.pixelSize: Math.round(Theme.fontSizeExtraSmall * 0.85)
                elide: Text.ElideRight
            }
        }
        Label {
            anchors.fill: selectedSources
            visible: selectedSources.count === 0 && !rulesStore.error.length
            text: "Нет выбранных списков"
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
            wrapMode: Text.Wrap
        }
        Label {
            id: status
            objectName: "coverStatus"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: title.bottom
            height: visible ? implicitHeight : 0
            visible: text.length > 0
            text: rulesStore.busy ? rulesStore.status
                                  : (rulesStore.error || (cover.page ? cover.page.message : ""))
            color: Theme.secondaryColor
            font.pixelSize: Math.round(Theme.fontSizeExtraSmall * 0.85)
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    CoverActionList {
        CoverAction {
            objectName: "coverPrepare"
            iconSource: "image://theme/icon-cover-copy"
            onTriggered: if (cover.page && !rulesStore.busy && !rulesStore.error.length)
                             cover.page.prepareRules()
        }
        CoverAction {
            objectName: "coverRestore"
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: if (cover.page && !rulesStore.busy)
                             cover.page.prepareRestore()
        }
    }
}
