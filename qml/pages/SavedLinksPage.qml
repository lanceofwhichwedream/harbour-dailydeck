import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    property var feedPage: null
    property var links: []
    property int selectedIndex: 0
    property string statusMsg: ""
    property var activeLoadReq: null
    property bool deleting: false
    property bool pageDestroyed: false

    function loadSaved() {
        if (activeLoadReq) {
            activeLoadReq.abort()
            activeLoadReq = null
        }
        var req = app.apiRequest("GET", "/api/saved", null, function(data, reqId) {
            if (pageDestroyed || (activeLoadReq && activeLoadReq.id !== reqId)) return
            activeLoadReq = null
            statusMsg = ""
            links = data.links || []
            app.savedCount = links.length
            if (selectedIndex >= links.length) {
                selectedIndex = Math.max(0, links.length - 1)
            }
        }, function(err, reqId) {
            if (pageDestroyed || (activeLoadReq && activeLoadReq.id !== reqId)) return
            activeLoadReq = null
            statusMsg = "Error: " + err
        })
        activeLoadReq = req
    }

    function removeSelected() {
        if (deleting || links.length === 0 || selectedIndex < 0 || selectedIndex >= links.length) return
        var item = links[selectedIndex]
        var fp = feedPage
        var itemUrl = item.url
        deleting = true
        app.apiRequest("DELETE", "/api/saved?url=" + encodeURIComponent(itemUrl), null, function(resp) {
            if (fp) fp.syncSourceSavedState(itemUrl, false, resp.saved_count)
            if (pageDestroyed) return
            deleting = false
            loadSaved()
        }, function(err) {
            if (pageDestroyed) return
            deleting = false
            statusMsg = "Remove failed: " + err
        })
    }

    function openSelected() {
        if (links.length === 0 || selectedIndex < 0 || selectedIndex >= links.length) return
        Qt.openUrlExternally(links[selectedIndex].url)
    }

    Component.onCompleted: loadSaved()

    Component.onDestruction: {
        pageDestroyed = true
        if (activeLoadReq) {
            activeLoadReq.abort()
            activeLoadReq = null
        }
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
                if (selectedIndex > 0) {
                    selectedIndex = selectedIndex - 1
                    savedList.positionViewAtIndex(selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_0) {
                if (selectedIndex < links.length - 1) {
                    selectedIndex = selectedIndex + 1
                    savedList.positionViewAtIndex(selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Select || event.key === Qt.Key_8) {
                openSelected()
                event.accepted = true
            } else if (event.key === Qt.Key_NumberSign) {
                removeSelected()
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
                text: "Saved Links (" + links.length + ")"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.highlightColor
            }
        }

        SilicaListView {
            id: savedList
            anchors.top: hdr.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: hintBar.top
            clip: true
            focus: false
            model: links

            header: Column {
                width: savedList.width

                Rectangle {
                    width: parent.width
                    height: (statusMsg !== "" && links.length > 0) ? errBannerLbl.implicitHeight + Theme.paddingMedium : 0
                    visible: statusMsg !== "" && links.length > 0
                    color: Theme.rgba(Theme.highlightColor, 0.14)

                    Label {
                        id: errBannerLbl
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Theme.paddingMedium
                        text: statusMsg
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.highlightColor
                        wrapMode: Text.WordWrap
                    }
                }

                Item {
                    width: parent.width
                    height: (links.length === 0) ? emptyLbl.implicitHeight + Theme.paddingLarge * 2 : 0
                    visible: links.length === 0

                    Label {
                        id: emptyLbl
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Theme.paddingLarge
                        horizontalAlignment: Text.AlignHCenter
                        text: statusMsg !== "" ? statusMsg : "No saved links yet.\nExpand Sources in any story and press 8/OK to save."
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryColor
                        wrapMode: Text.WordWrap
                    }
                }
            }

            delegate: BackgroundItem {
                width: savedList.width
                height: col.implicitHeight + Theme.paddingMedium * 2
                property bool isSel: index === page.selectedIndex

                Rectangle {
                    anchors.fill: parent
                    color: isSel ? Theme.rgba(Theme.highlightColor, 0.16) : "transparent"
                }

                Column {
                    id: col
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Theme.paddingMedium
                    spacing: 2

                    Label {
                        width: parent.width
                        text: modelData.domain || ""
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeTiny
                        font.bold: true
                        color: Theme.highlightColor
                    }
                    Label {
                        width: parent.width
                        text: modelData.title || modelData.url
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Label {
                        width: parent.width
                        visible: modelData.story_title && modelData.story_title !== ""
                        text: "From: " + modelData.story_title
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                        truncationMode: TruncationMode.Fade
                    }
                }

                onClicked: {
                    page.selectedIndex = index
                    openSelected()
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
                text: "5/0 Move  8 Open in Browser  # Remove"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryHighlightColor
            }
        }
    }
}
