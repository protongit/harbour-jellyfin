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

    Timer { id: startTimer; interval: 0; onTriggered: jf.restoreSession() }
    Timer { id: navTimer; interval: 0; onTriggered: app.navigate() }

    Component.onCompleted: startTimer.start()

    Connections {
        target: jf
        onSessionChanged: navTimer.restart()
    }
}