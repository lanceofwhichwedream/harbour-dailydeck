import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    onStatusChanged: {
        if (status === PageStatus.Active) keyRoot.forceActiveFocus()
    }

    FocusScope {
        id: keyRoot
        anchors.fill: parent
        focus: true

        Keys.onPressed: {
            var maxY = Math.max(0, flick.contentHeight - flick.height)
            if (event.key === Qt.Key_Up || event.key === Qt.Key_5) {
                flick.contentY = Math.max(0, flick.contentY - 100)
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_0) {
                flick.contentY = Math.min(maxY, flick.contentY + 100)
                event.accepted = true
            }
        }

        Rectangle {
            id: hdr
            width: parent.width
            height: 40
            color: Theme.rgba(Theme.highlightDimmerColor, 0.45)

            Label {
                anchors.left: parent.left
                anchors.leftMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                text: "Callback 8020 Key Map"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.highlightColor
            }
        }

        SilicaFlickable {
            id: flick
            anchors.top: hdr.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            contentHeight: col.height + Theme.paddingLarge * 2
            clip: true
            focus: false

            Column {
                id: col
                width: flick.width - Theme.paddingMedium * 2
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Theme.paddingMedium
                spacing: Theme.paddingSmall

                Label {
                    width: parent.width
                    text: "FEED VIEW"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold: true
                    color: Theme.highlightColor
                }
                Label {
                    width: parent.width
                    text: "D-pad ↑↓ / 5, 0  —  Prev / Next headline\nD-pad ←→ / 7, 9  —  Prev / Next category\nOK / 8  —  Open story\n#  —  Mark read & next unread\n*  —  Toggle Unread-only filter\n1  —  Category picker\n3  —  Force refresh category"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.primaryColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: parent.width
                    topPadding: Theme.paddingSmall
                    text: "STORY READER"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold: true
                    color: Theme.highlightColor
                }
                Label {
                    width: parent.width
                    text: "D-pad ↑↓  —  Smooth scroll (or step Sources)\n5 / 0  —  Page up / Page down\nD-pad ←→ / 7, 9  —  Prev / Next story\n4 / 6  —  Prev / Next section\nOK / 8  —  Expand section (or Save source)\n*  —  Collapse section → Back to Feed\n#  —  Mark read & next unread\n2  —  Toggle read / unread (stay)\n1  —  Jump to top\n3  —  Jump to & expand Sources"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.primaryColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: parent.width
                    topPadding: Theme.paddingSmall
                    text: "OS keys untouched: F1 (App Switcher), C= (Home), Left Softkey (Back)."
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }
            }

            VerticalScrollDecorator {}
        }
    }
}
