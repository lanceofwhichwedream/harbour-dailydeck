import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.Portrait

    onStatusChanged: {
        if (status === PageStatus.Active) {
            keyRoot.forceActiveFocus()
        }
    }

    FocusScope {
        id: keyRoot
        anchors.fill: parent
        focus: true

        Keys.onPressed: {
            if (event.key === Qt.Key_Up || event.key === Qt.Key_5) {
                flick.contentY = Math.max(0, flick.contentY - 96)
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_0) {
                var maxY = Math.max(0, flick.contentHeight - flick.height)
                flick.contentY = Math.min(maxY, flick.contentY + 96)
                event.accepted = true
            } else if (event.key === Qt.Key_Asterisk || event.key === Qt.Key_Escape || event.key === Qt.Key_Back) {
                pageStack.pop()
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
                text: "Credits & Attribution"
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
            anchors.bottom: hintBar.top
            contentHeight: col.height + Theme.paddingLarge * 2
            clip: true

            Column {
                id: col
                width: flick.width - Theme.paddingMedium * 2
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Theme.paddingMedium
                spacing: Theme.paddingMedium

                Label {
                    width: parent.width
                    text: "Daily Deck"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeMedium
                    font.bold: true
                    color: Theme.primaryColor
                }

                Label {
                    width: parent.width
                    text: "An unofficial, open-source keypad-first news reader for the Commodore Callback 8020 (Sailfish OS). Not affiliated with, sponsored by, or endorsed by Kagi Inc."
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: parent.width
                    topPadding: Theme.paddingSmall
                    text: "THANK YOU TO KAGI"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold: true
                    color: Theme.highlightColor
                }

                Label {
                    width: parent.width
                    text: "A heartfelt thank you to Kagi's owners and team for their work on Kagi and Kagi News, and for their ongoing mission to humanize the web and make thoughtful, ad-free daily journalism accessible to everyone."
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.primaryColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: parent.width
                    topPadding: Theme.paddingSmall
                    text: "NEWS DATA ATTRIBUTION"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold: true
                    color: Theme.highlightColor
                }

                Label {
                    width: parent.width
                    text: "News data is powered by Kagi News (news.kagi.com / kagisearch/kite-public), licensed under Creative Commons Attribution-NonCommercial 4.0 International (CC BY-NC 4.0). Daily Deck is strictly non-commercial."
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.primaryColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: parent.width
                    topPadding: Theme.paddingSmall
                    text: "APP LICENSE"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold: true
                    color: Theme.highlightColor
                }

                Label {
                    width: parent.width
                    text: "Daily Deck source code is released under the MIT License.\nCopyright (c) 2026 Lance Zeligman."
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }
            }

            VerticalScrollDecorator {}
        }

        Rectangle {
            id: hintBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 28
            color: Theme.rgba("#000000", 0.55)

            Label {
                anchors.centerIn: parent
                text: "↑↓ / 5, 0 Scroll  * Back"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryHighlightColor
            }
        }
    }
}
