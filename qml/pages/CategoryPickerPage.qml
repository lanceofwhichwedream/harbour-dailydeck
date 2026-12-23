import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    property var feedPage: null
    property var catalogItems: []
    property var filteredItems: []
    property var activeList: []
    property int selectedIndex: 0
    property bool listHasFocus: true
    property string queryText: ""
    property string statusMsg: ""

    function loadCatalog(force) {
        statusMsg = "Loading categories..."
        app.apiRequest("GET", "/api/catalog" + (force ? "?force=1" : ""), null, function(data) {
            catalogItems = data.categories || []
            statusMsg = data.offline ? "Offline · showing cached categories" : ""
            rebuildActiveFromCatalog()
            applyFilter()
        }, function(err) {
            statusMsg = "Error: " + err
        })
    }

    function rebuildActiveFromCatalog() {
        var act = []
        for (var i = 0; i < app.activeCategories.length; i++) {
            act.push({ file: app.activeCategories[i].file, name: app.activeCategories[i].name })
        }
        activeList = act
    }

    function isFileActive(file) {
        for (var i = 0; i < activeList.length; i++) {
            if (activeList[i].file === file) return true
        }
        return false
    }

    function applyFilter() {
        var q = queryText.toLowerCase().trim()
        var out = []
        // Active categories first (in tab order) when query is empty
        if (q === "") {
            for (var i = 0; i < activeList.length; i++) {
                out.push({ file: activeList[i].file, name: activeList[i].name, active: true, activePos: i })
            }
        }
        for (var j = 0; j < catalogItems.length; j++) {
            var item = catalogItems[j]
            var act = isFileActive(item.file)
            if (q === "" && act) continue
            if (q === "" || item.name.toLowerCase().indexOf(q) !== -1 || item.file.toLowerCase().indexOf(q) !== -1) {
                out.push({ file: item.file, name: item.name, active: act, activePos: -1 })
            }
        }
        filteredItems = out
        if (selectedIndex >= filteredItems.length) {
            selectedIndex = Math.max(0, filteredItems.length - 1)
        }
    }

    function persistActive() {
        app.apiRequest("PUT", "/api/categories", { categories: activeList }, function(resp) {
            if (feedPage) {
                feedPage.onCategoriesUpdated(resp.active_categories, resp.last_category_file)
            }
        }, function(err) {
            statusMsg = "Save failed: " + err
        })
    }

    function toggleItem(item) {
        if (!item) return
        var next = []
        var found = false
        for (var i = 0; i < activeList.length; i++) {
            if (activeList[i].file === item.file) {
                found = true
            } else {
                next.push(activeList[i])
            }
        }
        if (found) {
            if (next.length === 0) {
                statusMsg = "At least 1 category must stay active"
                return
            }
            activeList = next
        } else {
            next.push({ file: item.file, name: item.name })
            activeList = next
        }
        statusMsg = ""
        applyFilter()
        persistActive()
    }

    function reorderSelected(delta) {
        if (filteredItems.length === 0 || selectedIndex < 0 || selectedIndex >= filteredItems.length) return
        var item = filteredItems[selectedIndex]
        if (!item || !item.active) return
        var pos = -1
        for (var i = 0; i < activeList.length; i++) {
            if (activeList[i].file === item.file) { pos = i; break }
        }
        if (pos === -1) return
        var target = pos + delta
        if (target < 0 || target >= activeList.length) return
        var next = activeList.slice(0)
        var tmp = next[pos]
        next[pos] = next[target]
        next[target] = tmp
        activeList = next
        selectedIndex = target
        applyFilter()
        catList.positionViewAtIndex(selectedIndex, ListView.Contain)
        persistActive()
    }

    Component.onCompleted: loadCatalog(false)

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
            if (searchField.activeFocus) return
            if (event.key === Qt.Key_Up || event.key === Qt.Key_5) {
                if (selectedIndex === 0) {
                    searchField.forceActiveFocus()
                } else {
                    selectedIndex = selectedIndex - 1
                    catList.positionViewAtIndex(selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_0) {
                if (selectedIndex < filteredItems.length - 1) {
                    selectedIndex = selectedIndex + 1
                    catList.positionViewAtIndex(selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Select || event.key === Qt.Key_8) {
                if (filteredItems.length > 0) toggleItem(filteredItems[selectedIndex])
                event.accepted = true
            } else if (event.key === Qt.Key_4) {
                reorderSelected(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_6) {
                reorderSelected(1)
                event.accepted = true
            } else if (event.key === Qt.Key_3) {
                loadCatalog(true)
                event.accepted = true
            }
        }

        Column {
            id: topCol
            width: parent.width

            TextField {
                id: searchField
                width: parent.width
                placeholderText: "Filter 197 categories"
                label: "Categories (" + activeList.length + " active)"
                onTextChanged: {
                    page.queryText = text
                    page.selectedIndex = 0
                    page.applyFilter()
                }
                Keys.onDownPressed: {
                    Qt.inputMethod.commit()
                    page.queryText = searchField.text
                    page.applyFilter()
                    keyRoot.forceActiveFocus()
                }
                Keys.onReturnPressed: {
                    Qt.inputMethod.commit()
                    page.queryText = searchField.text
                    page.applyFilter()
                    keyRoot.forceActiveFocus()
                }
            }

            Label {
                width: parent.width - Theme.paddingMedium * 2
                anchors.horizontalCenter: parent.horizontalCenter
                visible: statusMsg !== ""
                text: statusMsg
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.highlightColor
                wrapMode: Text.WordWrap
            }
        }

        SilicaListView {
            id: catList
            anchors.top: topCol.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: hintBar.top
            clip: true
            focus: false
            model: filteredItems

            delegate: BackgroundItem {
                width: catList.width
                height: Theme.itemSizeExtraSmall
                property bool isSel: !searchField.activeFocus && index === page.selectedIndex

                Rectangle {
                    anchors.fill: parent
                    color: isSel ? Theme.rgba(Theme.highlightColor, 0.16) : "transparent"
                }

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.paddingMedium
                    anchors.right: stateLbl.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.name
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: modelData.active
                    color: modelData.active ? Theme.highlightColor : Theme.primaryColor
                    truncationMode: TruncationMode.Fade
                }

                Label {
                    id: stateLbl
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.paddingMedium
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.active ? "[Active]" : "[Add]"
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeTiny
                    color: modelData.active ? Theme.highlightColor : Theme.secondaryColor
                }

                onClicked: {
                    page.selectedIndex = index
                    toggleItem(modelData)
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
                text: "8 Toggle  4/6 Reorder  ↑ Search  3 Sync"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryHighlightColor
            }
        }
    }
}
