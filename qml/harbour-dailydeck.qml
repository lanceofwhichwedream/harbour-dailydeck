import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"
import "cover"

ApplicationWindow {
    id: app

    property string apiBase: "http://127.0.0.1:18021"
    property var activeCategories: []
    property string currentFile: "world.json"
    property string fontSize: "medium"
    property bool showImages: false
    property bool hideRead: false
    property int savedCount: 0

    // Shared Glance Card (F1 3x3 App Switcher Cover) properties
    property string coverCategory: "World"
    property int coverUnreadCount: 0
    property string coverHeadline: "Loading Daily Deck..."
    property double coverEditionTimestamp: 0
    property bool coverOffline: false

    property int _reqSeq: 0

    function fontPx(role) {
        if (fontSize === "small") {
            if (role === "title") return Theme.fontSizeSmall
            if (role === "body") return Theme.fontSizeExtraSmall
            return Theme.fontSizeTiny
        }
        if (fontSize === "large") {
            if (role === "title") return Theme.fontSizeLarge
            if (role === "body") return Theme.fontSizeMedium
            return Theme.fontSizeSmall
        }
        // medium (default)
        if (role === "title") return Theme.fontSizeMedium
        if (role === "body") return Theme.fontSizeSmall
        return Theme.fontSizeExtraSmall
    }

    function relativeAge(unixSecs, isOffline) {
        if (!unixSecs || unixSecs <= 0) {
            return isOffline ? "Offline" : ""
        }
        var now = Math.floor(Date.now() / 1000)
        var diff = now - unixSecs
        var txt = "just now"
        if (diff >= 86400) {
            txt = Math.floor(diff / 86400) + "d ago"
        } else if (diff >= 3600) {
            txt = Math.floor(diff / 3600) + "h ago"
        } else if (diff >= 60) {
            txt = Math.floor(diff / 60) + "m ago"
        }
        return isOffline ? ("Offline · " + txt) : txt
    }

    function updateCoverFromEdition(ed) {
        if (!ed) return
        coverCategory = ed.category || ed.file || "Daily Deck"
        coverEditionTimestamp = ed.edition_timestamp || 0
        coverOffline = !!ed.offline
        var stories = ed.stories || []
        var unread = 0
        var topHeadline = ""
        for (var i = 0; i < stories.length; i++) {
            if (!stories[i].read) {
                unread++
                if (topHeadline === "") {
                    topHeadline = stories[i].title || ""
                }
            }
        }
        coverUnreadCount = unread
        if (stories.length === 0) {
            coverHeadline = ed.error ? ed.error : "No stories cached"
        } else if (unread === 0) {
            coverHeadline = "All caught up"
        } else {
            coverHeadline = topHeadline
        }
    }

    function apiRequest(method, path, bodyObj, onOk, onErr) {
        _reqSeq = _reqSeq + 1
        var reqId = _reqSeq
        var xhr = new XMLHttpRequest()
        var settled = false

        var timer = Qt.createQmlObject(
            "import QtQuick 2.0; Timer { interval: 20000; repeat: false; running: true }",
            app
        )

        function cleanup() {
            if (timer) {
                timer.stop()
                timer.destroy()
                timer = null
            }
        }

        timer.triggered.connect(function() {
            if (settled) return
            settled = true
            try { xhr.abort() } catch (e) {}
            cleanup()
            if (onErr) onErr("Request timed out", reqId)
        })

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (settled) return
            settled = true
            cleanup()
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    var parsed = JSON.parse(xhr.responseText)
                    if (onOk) onOk(parsed, reqId)
                } catch (e) {
                    if (onErr) onErr("Invalid JSON response", reqId)
                }
            } else {
                var msg = xhr.status === 0 ? "Backend unreachable" : ("HTTP " + xhr.status)
                try {
                    var errObj = JSON.parse(xhr.responseText)
                    if (errObj && errObj.error) msg = errObj.error
                } catch (e) {}
                if (onErr) onErr(msg, reqId)
            }
        }

        xhr.open(method, apiBase + path)
        if (bodyObj !== null && bodyObj !== undefined) {
            xhr.setRequestHeader("Content-Type", "application/json")
            xhr.send(JSON.stringify(bodyObj))
        } else {
            xhr.send()
        }
        return { id: reqId, xhr: xhr, abort: function() {
            if (settled) return
            settled = true
            cleanup()
            try { xhr.abort() } catch (e) {}
        }}
    }

    initialPage: Component { FeedPage {} }
    cover: Component { CoverPage {} }
    allowedOrientations: Orientation.Portrait
}
