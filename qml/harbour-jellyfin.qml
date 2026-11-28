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
            mediaSourceId: "",
            name: "Caminandes: Llama Drama",
            autoStart: false,
            loadMedia: false
        })
    }

    // Headless audio check: known demo track through the global session.
    function openAudioDemo() {
        jf.playAudio("a794b7c125d436df8dc2d870ad7b7e1e", "", "Bend",
                     "Binaerpilot", "f21ea9ece4e6e26ec26ebfb81b82ad78", 0)
    }

    // Audio page capture: real playback (audio has no wayland subsurface).
    function openAudioDemoShot() {
        var current = pageStack.currentPage
        if (current && current.objectName === "audioPlayer")
            return
        openAudioDemo()
        pageStack.push(Qt.resolvedUrl("pages/AudioPlayerPage.qml"))
    }

    Timer { id: startTimer; interval: 0; onTriggered: jf.restoreSession() }
    Timer { id: navTimer; interval: 0; onTriggered: app.navigate() }

    Component.onCompleted: startTimer.start()

    Connections {
        target: jf
        onSessionChanged: navTimer.restart()
    }
}