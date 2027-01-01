import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    property var currentEdition: null
    property var allStories: []
    property var visibleStories: []
    property int selectedIndex: 0
    property bool loading: false
    property bool bootstrapped: false
    property string statusBanner: ""
    property var activeFeedReq: null

    function findActiveCatIndex(file) {
        for (var i = 0; i < app.activeCategories.length; i++) {
            if (app.activeCategories[i].file === file) return i
        }
        return 0
    }

    function rebuildVisible() {
        var out = []
        for (var i = 0; i < allStories.length; i++) {
            if (!app.hideRead || !allStories[i].read) {
                out.push(allStories[i])
            }
        }
        visibleStories = out
        if (visibleStories.length === 0) {
            selectedIndex = 0
        } else if (selectedIndex >= visibleStories.length) {
            selectedIndex = visibleStories.length - 1
        }
        if (currentEdition) {
            currentEdition.stories = allStories
            app.updateCoverFromEdition(currentEdition)
        }
    }

    function applyEdition(ed) {
        currentEdition = ed
        allStories = (ed && ed.stories) ? ed.stories : []
        statusBanner = (ed && ed.error) ? ed.error : ""
        rebuildVisible()
        if (visibleStories.length > 0) {
            storyList.positionViewAtIndex(selectedIndex, ListView.Contain)
        }
    }

    function ensureActiveCategoryVisible() {
        if (app.activeCategories && app.activeCategories.length > 0) {
            catStrip.positionViewAtIndex(findActiveCatIndex(app.currentFile), ListView.Contain)
        }
    }

    function bootstrap() {
        if (activeFeedReq) {
            activeFeedReq.abort()
            activeFeedReq = null
        }
        loading = true
        statusBanner = ""
        var req = app.apiRequest("GET", "/api/bootstrap", null, function(data, reqId) {
            if (activeFeedReq && activeFeedReq.id !== reqId) return
            activeFeedReq = null
            loading = false
            bootstrapped = true
            app.activeCategories = data.active_categories || []
            if (data.settings) {
                app.fontSize = data.settings.font_size || "medium"
                app.showImages = !!data.settings.show_images
                app.hideRead = !!data.settings.hide_read
                app.currentFile = data.settings.last_category_file || "world.json"
            }
            app.savedCount = data.saved_count || 0
            selectedIndex = 0
            applyEdition(data.edition)
            ensureActiveCategoryVisible()
        }, function(err, reqId) {
            if (activeFeedReq && activeFeedReq.id !== reqId) return
            activeFeedReq = null
            loading = false
            statusBanner = "Backend error: " + err + " (press 3 to retry)"
        })
        activeFeedReq = req
    }

    function refreshCurrent() {
        if (!bootstrapped || !app.activeCategories || app.activeCategories.length === 0) {
            bootstrap()
            return
        }
        loadCategory(app.currentFile, true)
    }

    function loadCategory(file, force) {
        if (!file) return
        if (activeFeedReq) {
            activeFeedReq.abort()
            activeFeedReq = null
        }
        app.currentFile = file
        ensureActiveCategoryVisible()
        loading = true
        statusBanner = ""
        var path = "/api/feed?file=" + encodeURIComponent(file) + (force ? "&force=1" : "")
        var req = app.apiRequest("GET", path, null, function(ed, reqId) {
            if (activeFeedReq && activeFeedReq.id !== reqId) return
            activeFeedReq = null
            loading = false
            selectedIndex = 0
            applyEdition(ed)
        }, function(err, reqId) {
            if (activeFeedReq && activeFeedReq.id !== reqId) return
            activeFeedReq = null
            loading = false
            statusBanner = "Unable to load feed: " + err
        })
        activeFeedReq = req
    }

    function stepCategory(delta) {
        var cats = app.activeCategories
        if (!cats || cats.length <= 1) return
        var idx = findActiveCatIndex(app.currentFile)
        var next = (idx + delta + cats.length) % cats.length
        loadCategory(cats[next].file, false)
    }

    function moveSelection(delta) {
        if (visibleStories.length === 0) return
        var next = selectedIndex + delta
        if (next < 0) next = 0
        if (next >= visibleStories.length) next = visibleStories.length - 1
        selectedIndex = next
        storyList.positionViewAtIndex(selectedIndex, ListView.Contain)
    }

    function openSelectedStory() {
        if (visibleStories.length === 0 || selectedIndex < 0 || selectedIndex >= visibleStories.length) return
        var st = visibleStories[selectedIndex]
        var idxInAll = 0
        for (var i = 0; i < allStories.length; i++) {
            if (allStories[i].story_key === st.story_key) {
                idxInAll = i
                break
            }
        }
        pageStack.push(Qt.resolvedUrl("StoryPage.qml"), {
            feedPage: page,
            categoryFile: app.currentFile,
            categoryName: currentEdition ? currentEdition.category : app.currentFile,
            stories: allStories,
            storyIndex: idxInAll
        })
    }

    function markReadAndNext() {
        if (visibleStories.length === 0) return
        var st = visibleStories[selectedIndex]
        if (!st) return

        // Update local state immediately
        st.read = true
        app.apiRequest("POST", "/api/read", {
            story_key: st.story_key,
            category_file: app.currentFile,
            read: true
        }, null, null)

        if (app.hideRead) {
            rebuildVisible()
            if (visibleStories.length > 0) {
                storyList.positionViewAtIndex(selectedIndex, ListView.Contain)
            }
            return
        }

        // hideRead is off: find next unread story forward, then wrap once
        rebuildVisible()
        var found = -1
        for (var i = selectedIndex + 1; i < visibleStories.length; i++) {
            if (!visibleStories[i].read) { found = i; break }
        }
        if (found === -1) {
            for (var j = 0; j <= selectedIndex && j < visibleStories.length; j++) {
                if (!visibleStories[j].read) { found = j; break }
            }
        }
        if (found !== -1) {
            selectedIndex = found
            storyList.positionViewAtIndex(selectedIndex, ListView.Contain)
            statusBanner = ""
        } else {
            statusBanner = "All stories read"
        }
    }

    function toggleHideRead() {
        app.hideRead = !app.hideRead
        app.apiRequest("PUT", "/api/settings", { hide_read: app.hideRead }, null, null)
        rebuildVisible()
    }

    function syncStoryReadState(storyKey, isRead) {
        for (var i = 0; i < allStories.length; i++) {
            if (allStories[i].story_key === storyKey) {
                allStories[i].read = isRead
                break
            }
        }
        rebuildVisible()
    }

    function syncSourceSavedState(url, isSaved, newCount) {
        for (var i = 0; i < allStories.length; i++) {
            var srcs = allStories[i].sources || []
            for (var j = 0; j < srcs.length; j++) {
                if (srcs[j].url === url) {
                    srcs[j].saved = isSaved
                }
            }
        }
        if (newCount !== undefined && newCount !== null) {
            app.savedCount = newCount
        }
    }

    function onCategoriesUpdated(newCats, newLastFile) {
        app.activeCategories = newCats || []
        if (newLastFile && newLastFile !== app.currentFile) {
            loadCategory(newLastFile, false)
        } else {
            ensureActiveCategoryVisible()
        }
    }

    Component.onCompleted: bootstrap()

    onStatusChanged: {
        if (status === PageStatus.Active) {
            keyRoot.forceActiveFocus()
            rebuildVisible()
        }
    }

    FocusScope {
        id: keyRoot
        anchors.fill: parent
        focus: true

        Keys.onPressed: {
            if (pulleyMenu.active) return
            if (event.key === Qt.Key_Up || event.key === Qt.Key_5) {
                moveSelection(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_0) {
                moveSelection(1)
                event.accepted = true
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_7) {
                stepCategory(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_9) {
                stepCategory(1)
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Select || event.key === Qt.Key_8) {
                openSelectedStory()
                event.accepted = true
            } else if (event.key === Qt.Key_NumberSign) {
                markReadAndNext()
                event.accepted = true
            } else if (event.key === Qt.Key_Asterisk) {
                toggleHideRead()
                event.accepted = true
            } else if (event.key === Qt.Key_1) {
                pageStack.push(Qt.resolvedUrl("CategoryPickerPage.qml"), { feedPage: page })
                event.accepted = true
            } else if (event.key === Qt.Key_3) {
                refreshCurrent()
                event.accepted = true
            }
        }

        // Compact 1-line Category Strip (no oversized PageHeader)
        Rectangle {
            id: topBar
            width: parent.width
            height: Theme.itemSizeExtraSmall
            color: Theme.rgba(Theme.highlightDimmerColor, 0.45)

            ListView {
                id: catStrip
                anchors.left: parent.left
                anchors.right: ageText.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: Theme.paddingMedium
                anchors.rightMargin: Theme.paddingSmall
                orientation: ListView.Horizontal
                spacing: Theme.paddingSmall
                clip: true
                interactive: true
                focus: false
                model: app.activeCategories

                delegate: Item {
                    width: catPill.width
                    height: catStrip.height

                    Rectangle {
                        id: catPill
                        property bool isActive: modelData.file === app.currentFile
                        height: catLbl.implicitHeight + 8
                        width: catLbl.implicitWidth + 16
                        radius: height / 2
                        color: isActive ? Theme.rgba(Theme.highlightColor, 0.22) : "transparent"
                        border.width: isActive ? 1 : 0
                        border.color: Theme.highlightColor
                        anchors.verticalCenter: parent.verticalCenter

                        Label {
                            id: catLbl
                            anchors.centerIn: parent
                            text: modelData.name
                            textFormat: Text.PlainText
                            font.pixelSize: Theme.fontSizeExtraSmall
                            font.bold: catPill.isActive
                            color: catPill.isActive ? Theme.highlightColor : Theme.secondaryColor
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: loadCategory(modelData.file, false)
                        }
                    }
                }
            }

            Label {
                id: ageText
                anchors.right: parent.right
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                text: loading ? "..." : app.relativeAge(
                    currentEdition ? currentEdition.edition_timestamp : 0,
                    currentEdition ? currentEdition.offline : false
                )
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
            }
        }

        SilicaListView {
            id: storyList
            anchors.top: topBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: hintBar.top
            clip: true
            interactive: true
            focus: false
            model: visibleStories

            PullDownMenu {
                id: pulleyMenu
                onActiveChanged: {
                    if (!active && page.status === PageStatus.Active) {
                        keyRoot.forceActiveFocus()
                    }
                }
                MenuItem {
                    text: "Categories"
                    onClicked: pageStack.push(Qt.resolvedUrl("CategoryPickerPage.qml"), { feedPage: page })
                }
                MenuItem {
                    text: "Saved Links (" + app.savedCount + ")"
                    onClicked: pageStack.push(Qt.resolvedUrl("SavedLinksPage.qml"), { feedPage: page })
                }
                MenuItem {
                    text: app.hideRead ? "Show read stories (*)" : "Hide read stories (*)"
                    onClicked: toggleHideRead()
                }
                MenuItem {
                    text: "Refresh (3)"
                    onClicked: refreshCurrent()
                }
                MenuItem {
                    text: "Settings"
                    onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"), { feedPage: page })
                }
                MenuItem {
                    text: "Key Map"
                    onClicked: pageStack.push(Qt.resolvedUrl("KeyMapPage.qml"))
                }
                MenuItem {
                    text: "Credits"
                    onClicked: pageStack.push(Qt.resolvedUrl("CreditsPage.qml"))
                }
            }

            header: Column {
                width: storyList.width

                Rectangle {
                    width: parent.width
                    height: statusBanner !== "" ? bannerLbl.implicitHeight + Theme.paddingMedium : 0
                    visible: statusBanner !== ""
                    color: Theme.rgba(Theme.highlightColor, 0.14)

                    Label {
                        id: bannerLbl
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Theme.paddingMedium
                        text: statusBanner
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.highlightColor
                        wrapMode: Text.WordWrap
                    }
                }

                Item {
                    width: parent.width
                    height: (!loading && visibleStories.length === 0) ? emptyLbl.implicitHeight + Theme.paddingLarge * 2 : 0
                    visible: !loading && visibleStories.length === 0

                    Label {
                        id: emptyLbl
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Theme.paddingLarge
                        horizontalAlignment: Text.AlignHCenter
                        text: allStories.length > 0
                              ? "All caught up · press * to show read"
                              : "No stories cached · press 3 to refresh"
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryColor
                        wrapMode: Text.WordWrap
                    }
                }
            }

            delegate: BackgroundItem {
                id: rowItem
                width: storyList.width
                height: rowCol.implicitHeight + Theme.paddingMedium * 2
                property bool isSelected: index === page.selectedIndex
                property bool isRead: !!modelData.read

                Rectangle {
                    anchors.fill: parent
                    color: rowItem.isSelected ? Theme.rgba(Theme.highlightColor, 0.14) : "transparent"
                }

                Rectangle {
                    width: 4
                    height: parent.height
                    color: rowItem.isSelected ? Theme.highlightColor : "transparent"
                }

                Column {
                    id: rowCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.paddingMedium + 4
                    anchors.rightMargin: Theme.paddingMedium
                    spacing: 2

                    Row {
                        width: parent.width
                        Label {
                            width: parent.width - srcLbl.implicitWidth - Theme.paddingSmall
                            text: (modelData.tag || "News") + (rowItem.isRead ? " · Read" : "")
                            textFormat: Text.PlainText
                            font.pixelSize: Theme.fontSizeTiny
                            font.bold: !rowItem.isRead
                            color: rowItem.isRead ? Theme.secondaryColor : Theme.highlightColor
                            truncationMode: TruncationMode.Fade
                        }
                        Label {
                            id: srcLbl
                            text: (modelData.source_count || 0) + " src"
                            textFormat: Text.PlainText
                            font.pixelSize: Theme.fontSizeTiny
                            color: Theme.secondaryColor
                        }
                    }

                    Label {
                        width: parent.width
                        text: modelData.title || ""
                        textFormat: Text.PlainText
                        font.pixelSize: app.fontPx("body")
                        font.bold: !rowItem.isRead
                        color: rowItem.isRead ? Theme.secondaryColor : Theme.primaryColor
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: Theme.rgba(Theme.primaryColor, 0.08)
                }

                onClicked: {
                    page.selectedIndex = index
                    openSelectedStory()
                }
            }

            VerticalScrollDecorator {}
        }

        // 1-line Bottom Key Hint Bar
        Rectangle {
            id: hintBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 28
            color: Theme.rgba("#000000", 0.55)

            Label {
                anchors.centerIn: parent
                text: "5/0 Move  7/9 Cat  8 Open  # Read+Next  1 Cats"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryHighlightColor
            }
        }
    }
}
