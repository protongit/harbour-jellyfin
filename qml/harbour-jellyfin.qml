import QtQuick 2.2
import Sailfish.Silica 1.0
import "pages"

ApplicationWindow {
    id: app
    objectName: "appWindow"
    initialPage: Component { LoginPage { } }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations

    function navigate() {
        var current = pageStack.currentPage ? pageStack.currentPage.objectName : "null"
        if (jf.ready && current !== "home")
            pageStack.replace(Qt.resolvedUrl("pages/HomePage.qml"))
        else if (!jf.ready && current !== "login")
            pageStack.replace(Qt.resolvedUrl("pages/LoginPage.qml"))
    }

    // Used by the offscreen screenshot mode.
    function openFirstLibrary() {
        var page = pageStack.currentPage
        if (page && page.objectName === "home")
            page.openFirstLibrary()
    }

    function openMoviesLibrary() {
        var page = pageStack.currentPage
        if (page && page.objectName === "home")
            page.openMoviesLibrary()
    }

    // Deterministic player capture: known demo movie, no media pipeline
    // (an active GStreamer sink blocks grabWindow on wayland subsurfaces).
    function openPlayerDemo() {
        var current = pageStack.currentPage
        if (current && current.objectName === "player")
            return
        pageStack.push(Qt.resolvedUrl("pages/PlayerPage.qml"), {
            itemId: "c541e7545e58b28cd4d0da7aac89d7e8",
            name: "Caminandes: Llama Drama",
            loadMedia: false,
            autoStart: false
        })
    }

    // Headless audio check: two-track queue through the global session.
    function openAudioDemo() {
        jf.playAudioQueue([
            { Id: "a794b7c125d436df8dc2d870ad7b7e1e", Name: "Bend",
              Artists: ["Binaerpilot"], AlbumId: "f21ea9ece4e6e26ec26ebfb81b82ad78", MediaSources: [] },
            { Id: "933e3a903b3ea327b4acfbeb46445b92", Name: "Thunderdays",
              Artists: ["Binaerpilot"], AlbumId: "920673748d7c8a4aa03144614f1f947f", MediaSources: [] }
        ], 0)
    }

    function openTracksDemo() {
        pageStack.push(Qt.resolvedUrl("pages/PlayerPage.qml"), {
            itemId: "00000000000000000000000000000000",
            name: "Tracks test",
            loadMedia: false,
            autoStart: false,
            mediaStreams: [
                { Type: "Audio", Index: 1, DisplayTitle: "English AAC stereo" },
                { Type: "Audio", Index: 2, DisplayTitle: "Spanish AAC stereo" },
                { Type: "Subtitle", Index: 3, DisplayTitle: "English SRT" }
            ]
        })
    }

    // Real playback check: start the demo movie and expose its state.
    function openPlayTest(useStatic, itemId, forceTranscode, startTicks) {
        pageStack.push(Qt.resolvedUrl("pages/PlayerPage.qml"), {
            itemId: itemId && itemId.length > 0 ? itemId : "c541e7545e58b28cd4d0da7aac89d7e8",
            name: "Play test",
            loadMedia: true,
            forceStatic: useStatic === true,
            forceTranscodeOnce: forceTranscode === true,
            startPositionTicks: startTicks || 0
        })
    }

    function playTestStatus() {
        var p = pageStack.currentPage
        return "active=" + jf.videoActive
             + " state=" + jf.videoState
             + " pos=" + jf.videoPosition
             + " dur=" + jf.videoDuration
             + " vstatus=" + (p && p.mediaStatus !== undefined ? p.mediaStatus : -1)
             + " static=" + (p ? p.forceStatic : "?")
             + " err=" + (p ? p.errorText : "")
             + " dbg=[" + (p ? p.debugInfo : "") + "]"
    }

    // Audio page capture: real playback (audio has no wayland subsurface).
    function openAudioDemoShot() {
        var current = pageStack.currentPage
        if (current && current.objectName === "audioPlayer")
            return
        openAudioDemo()
        pageStack.push(Qt.resolvedUrl("pages/AudioPlayerPage.qml"))
    }

    // Test helper: publish a fake playing state and make Silica load the
    // real cover window so the test can inspect it.
    function openCoverDemo() {
        jf.updateVideoSession("Caminandes: Llama Drama",
                              jf.imageUrl("c541e7545e58b28cd4d0da7aac89d7e8", "Primary", 400, ""),
                              true, 1, 30000, 90000, false, false)
        _loadCover()
    }

    Timer { id: startTimer; interval: 0; onTriggered: jf.restoreSession() }
    Timer { id: navTimer; interval: 0; onTriggered: app.navigate() }

    Component.onCompleted: startTimer.start()

    Connections {
        target: jf
        onSessionChanged: navTimer.restart()
    }
}