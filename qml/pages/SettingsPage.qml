import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    property var feedPage: null
    property int selectedRow: 0
    property string statusMsg: ""
    property bool pageDestroyed: false

    Component.onDestruction: pageDestroyed = true

    function cycleFontSize() {
        var next = "medium"
        if (app.fontSize === "small") next = "medium"
        else if (app.fontSize === "medium") next = "large"
        else next = "small"
        app.fontSize = next
        app.apiRequest("PUT", "/api/settings", { font_size: next }, null, null)
    }

    function toggleImages() {
        app.showImages = !app.showImages
        app.apiRequest("PUT", "/api/settings", { show_images: app.showImages }, null, null)
    }

    function clearCache() {
        statusMsg = "Clearing cache..."
        app.apiRequest("POST", "/api/cache/clear", null, function() {
            if (!pageDestroyed) statusMsg = "Cached editions cleared (read state & saved links kept)."
        }, function(err) {
            if (!pageDestroyed) statusMsg = "Error: " + err
        })
    }

    function activateRow() {
        if (selectedRow === 0) cycleFontSize()
        else if (selectedRow === 1) toggleImages()
        else if (selectedRow === 2) clearCache()
    }

    onStatusChanged: {
        if (status === PageStatus.Active) keyRoot.forceActiveFocus()
    }

    FocusScope {
        id: keyRoot
        anchors.fill: parent
        focus: true

        Keys.onPressed: {
            if (event.key === Qt.Key_Up || event.key === Qt.Key_5) {
                if (selectedRow > 0) selectedRow = selectedRow - 1
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_0) {
                if (selectedRow < 2) selectedRow = selectedRow + 1
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Select || event.key === Qt.Key_8) {
                activateRow()
                event.accepted = true
            }
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            Rectangle {
                width: parent.width
                height: 40
                color: Theme.rgba(Theme.highlightDimmerColor, 0.45)

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.paddingMedium
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Settings"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.highlightColor
                }
            }

            BackgroundItem {
                width: parent.width
                height: Theme.itemSizeMedium
                Rectangle {
                    anchors.fill: parent
                    color: page.selectedRow === 0 ? Theme.rgba(Theme.highlightColor, 0.16) : "transparent"
                }
                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Theme.paddingMedium
                    Label {
                        text: "Font Size: " + app.fontSize
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                    }
                    Label {
                        text: "Press 8/OK to cycle Small / Medium / Large"
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }
                onClicked: { page.selectedRow = 0; cycleFontSize() }
            }

            BackgroundItem {
                width: parent.width
                height: Theme.itemSizeMedium
                Rectangle {
                    anchors.fill: parent
                    color: page.selectedRow === 1 ? Theme.rgba(Theme.highlightColor, 0.16) : "transparent"
                }
                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Theme.paddingMedium
                    Label {
                        text: "Show Story Images: " + (app.showImages ? "On" : "Off")
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                    }
                    Label {
                        text: "Off by default for fast text-first reading"
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }
                onClicked: { page.selectedRow = 1; toggleImages() }
            }

            BackgroundItem {
                width: parent.width
                height: Theme.itemSizeMedium
                Rectangle {
                    anchors.fill: parent
                    color: page.selectedRow === 2 ? Theme.rgba(Theme.highlightColor, 0.16) : "transparent"
                }
                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Theme.paddingMedium
                    Label {
                        text: "Clear Cached Editions"
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                    }
                    Label {
                        text: "Keeps active categories, read state & saved links"
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }
                onClicked: { page.selectedRow = 2; clearCache() }
            }

            Label {
                width: parent.width - Theme.paddingMedium * 2
                anchors.horizontalCenter: parent.horizontalCenter
                visible: statusMsg !== ""
                text: statusMsg
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor
                wrapMode: Text.WordWrap
                topPadding: Theme.paddingMedium
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 28
            color: Theme.rgba("#000000", 0.55)

            Label {
                anchors.centerIn: parent
                text: "5/0 Move  8/OK Change"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryHighlightColor
            }
        }
    }
}
