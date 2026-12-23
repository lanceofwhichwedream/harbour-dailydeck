import QtQuick 2.0
import Sailfish.Silica 1.0

// Glance Card for the Callback 8020's 3x3 F1 App Switcher (~145x175 px).
// No CoverActionList buttons; displays category + unread pill, top unread headline, and edition age.
CoverBackground {
    id: cover

    property string ageLabel: ""

    function refreshAge() {
        ageLabel = app.relativeAge(app.coverEditionTimestamp, app.coverOffline)
    }

    onStatusChanged: {
        if (status === Cover.Active) {
            refreshAge()
        }
    }

    Component.onCompleted: refreshAge()

    Connections {
        target: app
        onCoverEditionTimestampChanged: cover.refreshAge()
        onCoverOfflineChanged: cover.refreshAge()
    }

    Column {
        anchors.fill: parent
        anchors.margins: Theme.paddingSmall
        spacing: Theme.paddingSmall

        Row {
            width: parent.width
            spacing: Theme.paddingSmall

            Label {
                width: parent.width - unreadBadge.width - Theme.paddingSmall
                text: app.coverCategory
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeExtraSmall
                font.bold: true
                color: Theme.highlightColor
                truncationMode: TruncationMode.Fade
                anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
                id: unreadBadge
                width: Math.max(Theme.fontSizeExtraSmall + 10, badgeText.implicitWidth + 10)
                height: Theme.fontSizeExtraSmall + 4
                radius: height / 2
                color: app.coverUnreadCount > 0 ? Theme.highlightColor : Theme.rgba(Theme.primaryColor, 0.2)
                anchors.verticalCenter: parent.verticalCenter

                Label {
                    id: badgeText
                    anchors.centerIn: parent
                    text: "" + app.coverUnreadCount
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold: true
                    color: app.coverUnreadCount > 0 ? "#06131f" : Theme.primaryColor
                }
            }
        }

        Label {
            width: parent.width
            height: parent.height - Theme.fontSizeExtraSmall - Theme.fontSizeTiny - Theme.paddingSmall * 3
            text: app.coverHeadline
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.primaryColor
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
        }

        Label {
            width: parent.width
            text: cover.ageLabel
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeTiny
            color: Theme.secondaryColor
            truncationMode: TruncationMode.Fade
        }
    }
}
