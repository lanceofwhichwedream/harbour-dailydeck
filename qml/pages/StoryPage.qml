import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    property var feedPage: null
    property string categoryFile: "world.json"
    property string categoryName: "World"
    property var stories: []
    property int storyIndex: 0

    property var story: (stories && storyIndex >= 0 && storyIndex < stories.length) ? stories[storyIndex] : null
    property var sections: (story && story.sections) ? story.sections : []
    property var sources: (story && story.sources) ? story.sources : []

    property int focusedSectionIndex: -1
    property var expandedMap: ({})
    property int expandedRev: 0
    property int focusedSourceIndex: -1
    property bool showAllSources: false
    property int sourcesRev: 0
    property int readRev: 0
    property bool pageDestroyed: false

    Component.onDestruction: pageDestroyed = true

    function isSectionExpanded(idx) {
        var _r = expandedRev
        return !!expandedMap[idx]
    }

    function setSectionExpanded(idx, val) {
        var next = {}
        for (var k in expandedMap) {
            if (expandedMap.hasOwnProperty(k)) next[k] = expandedMap[k]
        }
        next[idx] = !!val
        expandedMap = next
        expandedRev = expandedRev + 1
    }

    function inExpandedSourcesMode() {
        if (focusedSectionIndex < 0 || focusedSectionIndex >= sections.length) return false
        var sec = sections[focusedSectionIndex]
        return sec && sec.kind === "sources" && isSectionExpanded(focusedSectionIndex)
    }

    function visibleSourceCount() {
        if (!sources) return 0
        if (showAllSources || sources.length <= 30) return sources.length
        return 30
    }

    function hasShowAllRow() {
        return !showAllSources && sources && sources.length > 30
    }

    function resetForStory() {
        focusedSectionIndex = -1
        expandedMap = {}
        expandedRev = expandedRev + 1
        focusedSourceIndex = -1
        showAllSources = false
        sourcesRev = sourcesRev + 1
        readRev = readRev + 1
        flick.contentY = 0
    }

    function scrollBy(delta) {
        var maxY = Math.max(0, flick.contentHeight - flick.height)
        var target = flick.contentY + delta
        if (target < 0) target = 0
        if (target > maxY) target = maxY
        flick.contentY = target
    }

    function scrollToSection(idx) {
        if (idx < 0 || idx >= sectionRepeater.count) return
        var item = sectionRepeater.itemAt(idx)
        if (!item) return
        var pos = item.mapToItem(bodyCol, 0, 0)
        var target = pos.y - Theme.paddingMedium
        var maxY = Math.max(0, flick.contentHeight - flick.height)
        if (target < 0) target = 0
        if (target > maxY) target = maxY
        flick.contentY = target
    }

    function scrollToFocusedSource() {
        if (focusedSectionIndex < 0 || focusedSectionIndex >= sectionRepeater.count) return
        if (focusedSourceIndex < 0) {
            scrollToSection(focusedSectionIndex)
            return
        }
        var card = sectionRepeater.itemAt(focusedSectionIndex)
        if (!card || !card.sourceItemAt) return
        var item = card.sourceItemAt(focusedSourceIndex)
        if (!item) return
        var pos = item.mapToItem(bodyCol, 0, 0)
        var topY = pos.y - Theme.paddingSmall
        var bottomY = pos.y + item.height + Theme.paddingSmall
        var maxY = Math.max(0, flick.contentHeight - flick.height)
        if (topY < flick.contentY) {
            flick.contentY = Math.max(0, topY)
        } else if (bottomY > flick.contentY + flick.height) {
            flick.contentY = Math.min(maxY, bottomY - flick.height)
        }
    }

    function stepSection(delta) {
        if (!sections || sections.length === 0) return
        focusedSourceIndex = -1
        if (focusedSectionIndex === -1) {
            focusedSectionIndex = delta > 0 ? 0 : (sections.length - 1)
        } else {
            focusedSectionIndex = (focusedSectionIndex + delta + sections.length) % sections.length
        }
        scrollToSection(focusedSectionIndex)
    }

    function stepStory(delta) {
        if (!stories || stories.length <= 1) return
        var next = storyIndex + delta
        if (next < 0) next = 0
        if (next >= stories.length) next = stories.length - 1
        if (next !== storyIndex) {
            storyIndex = next
            resetForStory()
        }
    }

    function toggleCurrentRead() {
        if (!story) return
        var nextRead = !story.read
        story.read = nextRead
        readRev = readRev + 1
        if (feedPage) feedPage.syncStoryReadState(story.story_key, nextRead)
        app.apiRequest("POST", "/api/read", {
            story_key: story.story_key,
            category_file: categoryFile,
            read: nextRead
        }, null, null)
    }

    function markReadAndNextUnread() {
        if (!story) return
        story.read = true
        if (feedPage) feedPage.syncStoryReadState(story.story_key, true)
        app.apiRequest("POST", "/api/read", {
            story_key: story.story_key,
            category_file: categoryFile,
            read: true
        }, null, null)

        // Search forward for next unread, then wrap once
        var found = -1
        for (var i = storyIndex + 1; i < stories.length; i++) {
            if (!stories[i].read) { found = i; break }
        }
        if (found === -1) {
            for (var j = 0; j < storyIndex; j++) {
                if (!stories[j].read) { found = j; break }
            }
        }
        if (found !== -1) {
            storyIndex = found
            resetForStory()
        } else {
            pageStack.pop()
        }
    }

    function jumpToSources() {
        for (var i = 0; i < sections.length; i++) {
            if (sections[i].kind === "sources") {
                focusedSectionIndex = i
                setSectionExpanded(i, true)
                focusedSourceIndex = -1
                scrollToSection(i)
                return
            }
        }
    }

    function toggleSaveSource(srcIdx) {
        if (!sources || srcIdx < 0 || srcIdx >= sources.length) return
        var src = sources[srcIdx]
        var nextSaved = !src.saved
        var fp = feedPage
        var srcUrl = src.url
        src.saved = nextSaved
        sourcesRev = sourcesRev + 1

        if (nextSaved) {
            app.apiRequest("POST", "/api/saved", {
                url: srcUrl,
                title: src.title,
                domain: src.domain,
                story_title: story ? story.title : ""
            }, function(resp) {
                if (fp) fp.syncSourceSavedState(srcUrl, true, resp.saved_count)
            }, function() {
                src.saved = false
                if (!pageDestroyed) sourcesRev = sourcesRev + 1
            })
        } else {
            app.apiRequest("DELETE", "/api/saved?url=" + encodeURIComponent(srcUrl), null, function(resp) {
                if (fp) fp.syncSourceSavedState(srcUrl, false, resp.saved_count)
            }, function() {
                src.saved = true
                if (!pageDestroyed) sourcesRev = sourcesRev + 1
            })
        }
    }

    function hasAnyExpandedSection() {
        for (var i = 0; i < sections.length; i++) {
            if (isSectionExpanded(i)) return true
        }
        return false
    }

    function handleCollapseOrBack() {
        if (focusedSectionIndex >= 0 && isSectionExpanded(focusedSectionIndex)) {
            setSectionExpanded(focusedSectionIndex, false)
            focusedSourceIndex = -1
            scrollToSection(focusedSectionIndex)
            return
        }
        if (hasAnyExpandedSection()) {
            expandedMap = {}
            focusedSourceIndex = -1
            return
        }
        pageStack.pop()
    }

    function handleSelectKey() {
        if (focusedSectionIndex < 0 || focusedSectionIndex >= sections.length) return
        if (inExpandedSourcesMode()) {
            if (focusedSourceIndex === -1) {
                setSectionExpanded(focusedSectionIndex, false)
            } else if (hasShowAllRow() && focusedSourceIndex === visibleSourceCount()) {
                showAllSources = true
                sourcesRev = sourcesRev + 1
            } else {
                toggleSaveSource(focusedSourceIndex)
            }
            return
        }
        var opening = !isSectionExpanded(focusedSectionIndex)
        setSectionExpanded(focusedSectionIndex, opening)
        if (opening && sections[focusedSectionIndex].kind === "sources") {
            focusedSourceIndex = -1
        }
    }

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
            if (pulleyMenu.active) return

            if (event.key === Qt.Key_Up) {
                if (inExpandedSourcesMode()) {
                    if (focusedSourceIndex > -1) {
                        focusedSourceIndex = focusedSourceIndex - 1
                        scrollToFocusedSource()
                    } else {
                        scrollBy(-72)
                    }
                } else {
                    scrollBy(-72)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Down) {
                if (inExpandedSourcesMode()) {
                    var maxIdx = visibleSourceCount() - (hasShowAllRow() ? 0 : 1)
                    if (focusedSourceIndex < maxIdx) {
                        focusedSourceIndex = focusedSourceIndex + 1
                        scrollToFocusedSource()
                    } else {
                        scrollBy(72)
                    }
                } else {
                    scrollBy(72)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_5) {
                scrollBy(-Math.round(flick.height * 0.75))
                event.accepted = true
            } else if (event.key === Qt.Key_0) {
                scrollBy(Math.round(flick.height * 0.75))
                event.accepted = true
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_7) {
                stepStory(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_9) {
                stepStory(1)
                event.accepted = true
            } else if (event.key === Qt.Key_4) {
                stepSection(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_6) {
                stepSection(1)
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Select || event.key === Qt.Key_8) {
                handleSelectKey()
                event.accepted = true
            } else if (event.key === Qt.Key_2) {
                toggleCurrentRead()
                event.accepted = true
            } else if (event.key === Qt.Key_NumberSign) {
                markReadAndNextUnread()
                event.accepted = true
            } else if (event.key === Qt.Key_Asterisk) {
                pageStack.pop()
                event.accepted = true
            } else if (event.key === Qt.Key_1) {
                focusedSectionIndex = -1
                focusedSourceIndex = -1
                flick.contentY = 0
                event.accepted = true
            } else if (event.key === Qt.Key_3) {
                jumpToSources()
                event.accepted = true
            }
        }

        // Top Meta Bar
        Rectangle {
            id: metaBar
            width: parent.width
            height: 38
            color: Theme.rgba(Theme.highlightDimmerColor, 0.45)

            Label {
                anchors.left: parent.left
                anchors.leftMargin: Theme.paddingMedium
                anchors.right: rightMetaLbl.left
                anchors.rightMargin: Theme.paddingSmall
                anchors.verticalCenter: parent.verticalCenter
                text: (story && story.tag ? story.tag.toUpperCase() : categoryName)
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                font.bold: true
                color: Theme.highlightColor
                truncationMode: TruncationMode.Fade
            }

            Label {
                id: rightMetaLbl
                anchors.right: parent.right
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                text: (storyIndex + 1) + "/" + stories.length + " · " + ((readRev >= 0 && story && story.read) ? "Read" : "Unread")
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
            }
        }

        SilicaFlickable {
            id: flick
            anchors.top: metaBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: hintBar.top
            contentHeight: bodyCol.height + Theme.paddingLarge * 2
            clip: true
            focus: false

            PullDownMenu {
                id: pulleyMenu
                onActiveChanged: {
                    if (!active && page.status === PageStatus.Active) {
                        keyRoot.forceActiveFocus()
                    }
                }
                MenuItem {
                    visible: inExpandedSourcesMode() && focusedSourceIndex >= 0 && focusedSourceIndex < visibleSourceCount()
                    text: "Open Source in Browser"
                    onClicked: {
                        if (focusedSourceIndex >= 0 && focusedSourceIndex < visibleSourceCount()) {
                            Qt.openUrlExternally(sources[focusedSourceIndex].url)
                        }
                    }
                }
                MenuItem {
                    text: (readRev >= 0 && story && story.read) ? "Mark Unread (2)" : "Mark Read (2)"
                    onClicked: toggleCurrentRead()
                }
                MenuItem {
                    text: "Mark Read & Next (#)"
                    onClicked: markReadAndNextUnread()
                }
                MenuItem {
                    text: "Jump to Sources (3)"
                    onClicked: jumpToSources()
                }
            }

            Column {
                id: bodyCol
                width: flick.width - Theme.paddingMedium * 2
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Theme.paddingMedium
                spacing: Theme.paddingMedium

                Label {
                    width: parent.width
                    text: story ? story.title : ""
                    textFormat: Text.PlainText
                    font.pixelSize: app.fontPx("title")
                    font.bold: true
                    color: Theme.primaryColor
                    wrapMode: Text.WordWrap
                }

                // Optional primary_image (object { url, caption, credit })
                Column {
                    width: parent.width
                    spacing: 4
                    visible: app.showImages && story && story.primary_image && story.primary_image.url !== ""

                    Image {
                        width: parent.width
                        height: visible ? Math.min(220, width * 0.6) : 0
                        source: (app.showImages && story && story.primary_image) ? story.primary_image.url : ""
                        asynchronous: true
                        sourceSize.width: width
                        fillMode: Image.PreserveAspectFit
                        clip: true
                    }

                    Label {
                        width: parent.width
                        visible: text !== ""
                        text: {
                            if (!story || !story.primary_image) return ""
                            var cap = story.primary_image.caption || ""
                            var cred = story.primary_image.credit || ""
                            if (cap && cred) return cap + " — " + cred
                            return cap || cred
                        }
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                        wrapMode: Text.WordWrap
                    }
                }

                Label {
                    width: parent.width
                    text: story ? story.summary : ""
                    textFormat: Text.PlainText
                    font.pixelSize: app.fontPx("body")
                    color: Theme.primaryColor
                    wrapMode: Text.WordWrap
                }

                // Collapsed-by-default Sections
                Repeater {
                    id: sectionRepeater
                    model: sections

                    delegate: Rectangle {
                        id: secCard
                        property int secIdx: index
                        property string secKind: modelData.kind || ""
                        property bool isFocused: page.focusedSectionIndex === secIdx
                        property bool isOpen: page.isSectionExpanded(secIdx)

                        function sourceItemAt(sIdx) {
                            if (secKind !== "sources") return null
                            if (sIdx >= 0 && sIdx < sourceRepeater.count) {
                                return sourceRepeater.itemAt(sIdx)
                            }
                            if (page.hasShowAllRow() && sIdx === page.visibleSourceCount()) {
                                return showAllRow
                            }
                            return null
                        }

                        width: bodyCol.width
                        height: secCol.implicitHeight + Theme.paddingMedium * 2
                        radius: 6
                        color: isFocused ? Theme.rgba(Theme.highlightColor, 0.14) : Theme.rgba(Theme.primaryColor, 0.05)
                        border.width: isFocused ? 2 : 1
                        border.color: isFocused ? Theme.highlightColor : Theme.rgba(Theme.primaryColor, 0.12)

                        Column {
                            id: secCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Theme.paddingMedium
                            spacing: Theme.paddingSmall

                            // Section Header
                            Item {
                                width: parent.width
                                height: headLbl.implicitHeight + 4

                                Label {
                                    id: headLbl
                                    anchors.left: parent.left
                                    anchors.right: chevLbl.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.title + " (" + modelData.count + ")"
                                    textFormat: Text.PlainText
                                    font.pixelSize: app.fontPx("body")
                                    font.bold: true
                                    color: secCard.isFocused ? Theme.highlightColor : Theme.primaryColor
                                    truncationMode: TruncationMode.Fade
                                }

                                Label {
                                    id: chevLbl
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (secCard.isOpen ? "▾" : "▸") + (secCard.isFocused ? " 8" : "")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Theme.fontSizeExtraSmall
                                    color: Theme.highlightColor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        page.focusedSectionIndex = secCard.secIdx
                                        page.focusedSourceIndex = -1
                                        page.setSectionExpanded(secCard.secIdx, !secCard.isOpen)
                                    }
                                }
                            }

                            // Non-sources body
                            Column {
                                width: parent.width
                                spacing: Theme.paddingSmall
                                visible: secCard.isOpen && modelData.kind !== "sources"

                                Repeater {
                                    model: (secCard.isOpen && modelData.kind !== "sources") ? (modelData.items || []) : []
                                    delegate: Label {
                                        width: parent.width
                                        text: (secCard.secKind === "quote")
                                              ? ("“" + modelData + "”")
                                              : ((secCard.secKind === "bullets") ? ("• " + modelData) : modelData)
                                        textFormat: Text.PlainText
                                        font.pixelSize: app.fontPx("small")
                                        font.italic: (secCard.secKind === "quote")
                                        color: Theme.primaryColor
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                Label {
                                    width: parent.width
                                    visible: modelData.meta && modelData.meta !== ""
                                    text: "— " + (modelData.meta || "")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Theme.fontSizeTiny
                                    color: Theme.secondaryColor
                                    wrapMode: Text.WordWrap
                                }
                            }

                            // Sources body with explicit row focus & Save / Open actions
                            Column {
                                width: parent.width
                                spacing: 4
                                visible: secCard.isOpen && modelData.kind === "sources"

                                Repeater {
                                    id: sourceRepeater
                                    model: (secCard.isOpen && modelData.kind === "sources") ? page.visibleSourceCount() : 0
                                    delegate: Rectangle {
                                        property int sIdx: index
                                        property var srcObj: page.sources[sIdx]
                                        property int _rev: page.sourcesRev
                                        property bool isSrcFocused: secCard.isFocused && page.focusedSourceIndex === sIdx
                                        property bool isSaved: (_rev >= 0 && srcObj) ? !!srcObj.saved : false

                                        width: parent.width
                                        height: srcRowCol.implicitHeight + 10
                                        radius: 4
                                        color: isSrcFocused ? Theme.rgba(Theme.highlightColor, 0.22) : "transparent"

                                        Column {
                                            id: srcRowCol
                                            anchors.left: parent.left
                                            anchors.right: saveTag.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.margins: 4
                                            spacing: 1

                                            Label {
                                                width: parent.width
                                                text: srcObj ? srcObj.domain : ""
                                                textFormat: Text.PlainText
                                                font.pixelSize: Theme.fontSizeTiny
                                                font.bold: true
                                                color: Theme.highlightColor
                                            }
                                            Label {
                                                width: parent.width
                                                text: srcObj ? srcObj.title : ""
                                                textFormat: Text.PlainText
                                                font.pixelSize: Theme.fontSizeExtraSmall
                                                color: Theme.primaryColor
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Label {
                                            id: saveTag
                                            anchors.right: parent.right
                                            anchors.rightMargin: 6
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: isSaved ? "[Saved]" : "[Save]"
                                            textFormat: Text.PlainText
                                            font.pixelSize: Theme.fontSizeTiny
                                            font.bold: isSaved
                                            color: isSaved ? Theme.highlightColor : Theme.secondaryColor
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: {
                                                page.focusedSectionIndex = secCard.secIdx
                                                page.focusedSourceIndex = sIdx
                                                page.toggleSaveSource(sIdx)
                                            }
                                        }
                                    }
                                }

                                // "Show all N sources" row
                                Rectangle {
                                    id: showAllRow
                                    width: parent.width
                                    height: showAllLbl.implicitHeight + 12
                                    radius: 4
                                    visible: page.hasShowAllRow()
                                    color: (secCard.isFocused && page.focusedSourceIndex === page.visibleSourceCount())
                                           ? Theme.rgba(Theme.highlightColor, 0.22) : "transparent"

                                    Label {
                                        id: showAllLbl
                                        anchors.centerIn: parent
                                        text: "Show all " + page.sources.length + " sources (8/OK)"
                                        textFormat: Text.PlainText
                                        font.pixelSize: Theme.fontSizeExtraSmall
                                        color: Theme.highlightColor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            page.showAllSources = true
                                            page.sourcesRev = page.sourcesRev + 1
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            VerticalScrollDecorator {}
        }

        // Bottom Context-Aware Key Hint Bar
        Rectangle {
            id: hintBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 28
            color: Theme.rgba("#000000", 0.55)

            Label {
                anchors.centerIn: parent
                text: inExpandedSourcesMode()
                      ? "↑↓ Src  8 Save  * Back  # Next"
                      : "5/0 Page  4/6 Sect  8 Open  * Back  # Next"
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryHighlightColor
            }
        }
    }
}
