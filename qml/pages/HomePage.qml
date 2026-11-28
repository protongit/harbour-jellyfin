import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page
    objectName: "home"
    // Native Sailfish look: transparent so lipstick paints the ambience.
    // Solid only for headless screenshot captures (solidBackground context prop).
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)

    property var views: []
    property var resumeItems: []
    property var latestItems: []
    property bool loading: false
    property string errorText: ""

    function readyCount() {
        return views.length
    }

    function load() {
        loading = true
        jf.get("/Users/" + jf.userId + "/Views", {}, function(error, data) {
            loading = false
            if (!error) {
                views = data.Items || []
                errorText = ""
            } else {
                errorText = error
            }
        })
        jf.get("/Users/" + jf.userId + "/Items/Resume",
               { Limit: 12, MediaTypes: "Video", Fields: "PrimaryImageAspectRatio,SeriesName,UserData" },
               function(error, data) {
            if (!error)
                resumeItems = data.Items || []
        })
        // /Items/Latest returns a bare JSON array, not an {Items: [...]} object.
        jf.get("/Users/" + jf.userId + "/Items/Latest",
               { Limit: 16, Fields: "PrimaryImageAspectRatio,SeriesName,ProductionYear,UserData" },
               function(error, data) {
            if (!error)
                latestItems = data || []
        })
    }

    function openLibrary(viewItem) {
        pageStack.push(Qt.resolvedUrl("LibraryPage.qml"), {
            parentId: viewItem.Id,
            title: viewItem.Name,
            collectionType: viewItem.CollectionType || ""
        })
    }

    function openFirstLibrary() {
        if (views.length > 0)
            openLibrary(views[0])
    }

    function openMoviesLibrary() {
        for (var i = 0; i < views.length; ++i) {
            if (views[i].CollectionType === "movies") {
                openLibrary(views[i])
                return
            }
        }
        openFirstLibrary()
    }

    function libraryGlyph(collectionType) {
        switch (collectionType) {
        case "movies": return "▶"
        case "tvshows": return "TV"
        case "music": return "♪"
        case "playlists": return "≡"
        case "books": return "B"
        case "homevideos": return "H"
        case "boxsets": return "□"
        default: return "•"
        }
    }

    function resumeTitle(item) {
        if (item.SeriesName)
            return item.SeriesName + " · " + item.Name
        return item.Name
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            // Declared bottom-up: Refresh ends on top.
            MenuItem { text: qsTr("Settings"); onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml")) }
            MenuItem { text: qsTr("Search"); onClicked: pageStack.push(Qt.resolvedUrl("SearchPage.qml")) }
            MenuItem { text: qsTr("Refresh"); onClicked: page.load() }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: jf.serverName.length > 0 ? jf.serverName : qsTr("Jellyfin") }

            SectionHeader {
                text: qsTr("Continue watching")
                visible: resumeRow.count > 0
            }

            ListView {
                id: resumeRow
                width: parent.width
                height: count > 0 ? Math.round(Theme.itemSizeExtraLarge * 2.1) : 0
                visible: count > 0
                orientation: ListView.Horizontal
                spacing: Theme.paddingMedium
                clip: true
                model: resumeItems

                delegate: BackgroundItem {
                    width: Math.round(Theme.itemSizeExtraLarge * 1.5)
                    height: resumeRow.height

                    Column {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.paddingMedium
                        anchors.rightMargin: Theme.paddingMedium
                        spacing: Theme.paddingSmall

                        PosterImage {
                            width: parent.width
                            height: Math.round(Theme.itemSizeExtraLarge * 1.2)
                            fillMode: Image.PreserveAspectFit
                            sourceUrl: jf.imageUrl(modelData.Id, "Primary", 320,
                                                   (modelData.ImageTags && modelData.ImageTags.Primary) || "")
                            fallbackText: modelData.Name ? modelData.Name.charAt(0) : "?"
                        }

                        Rectangle {
                            width: parent.width
                            height: Theme.paddingSmall / 2
                            color: Theme.rgba(Theme.secondaryColor, 0.3)

                            Rectangle {
                                width: {
                                    var ticks = modelData.RunTimeTicks || 0
                                    var pos = modelData.UserData ? (modelData.UserData.PlaybackPositionTicks || 0) : 0
                                    return ticks > 0 ? parent.width * Math.min(pos / ticks, 1) : 0
                                }
                                height: parent.height
                                color: Theme.highlightColor
                            }
                        }

                        Label {
                            width: parent.width
                            text: page.resumeTitle(modelData)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            truncationMode: TruncationMode.Fade
                            color: highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                    }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Theme.paddingMedium
                        width: Theme.itemSizeExtraSmall
                        height: width
                        radius: width / 2
                        color: Theme.rgba(Theme.highlightColor, 0.9)
                        visible: !!(modelData.UserData && modelData.UserData.Played)

                        Label {
                            anchors.centerIn: parent
                            text: "✓"
                            color: "black"
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    onClicked: pageStack.push(Qt.resolvedUrl("ItemPage.qml"), { itemId: modelData.Id })
                }
            }

            SectionHeader {
                text: qsTr("Recently added")
                visible: latestRow.count > 0
            }

            ListView {
                id: latestRow
                width: parent.width
                height: count > 0 ? Math.round(Theme.itemSizeExtraLarge * 2.1) : 0
                visible: count > 0
                orientation: ListView.Horizontal
                spacing: Theme.paddingMedium
                clip: true
                model: latestItems

                delegate: BackgroundItem {
                    width: Math.round(Theme.itemSizeExtraLarge * 1.5)
                    height: latestRow.height

                    Column {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.paddingMedium
                        anchors.rightMargin: Theme.paddingMedium
                        spacing: Theme.paddingSmall

                        PosterImage {
                            width: parent.width
                            height: Math.round(Theme.itemSizeExtraLarge * 1.2)
                            fillMode: Image.PreserveAspectFit
                            sourceUrl: jf.imageUrl(modelData.Id, "Primary", 320,
                                                   (modelData.ImageTags && modelData.ImageTags.Primary) || "")
                            fallbackText: modelData.Name ? modelData.Name.charAt(0) : "?"
                        }

                        Label {
                            width: parent.width
                            text: page.resumeTitle(modelData)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            truncationMode: TruncationMode.Fade
                            color: highlighted ? Theme.highlightColor : Theme.primaryColor
                        }

                        Label {
                            width: parent.width
                            visible: (modelData.ProductionYear || 0) > 0
                            text: modelData.ProductionYear || ""
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            truncationMode: TruncationMode.Fade
                        }
                    }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Theme.paddingMedium
                        width: Theme.itemSizeExtraSmall
                        height: width
                        radius: width / 2
                        color: Theme.rgba(Theme.highlightColor, 0.9)
                        visible: !!(modelData.UserData && modelData.UserData.Played)

                        Label {
                            anchors.centerIn: parent
                            text: "✓"
                            color: "black"
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    onClicked: pageStack.push(Qt.resolvedUrl("ItemPage.qml"), { itemId: modelData.Id })
                }
            }

            SectionHeader { text: qsTr("Libraries") }

            Repeater {
                model: views

                ListItem {
                    width: parent.width
                    contentHeight: Theme.itemSizeMedium
                    onClicked: page.openLibrary(modelData)

                    Row {
                        x: Theme.horizontalPageMargin
                        spacing: Theme.paddingLarge
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            width: Theme.itemSizeSmall
                            height: width
                            radius: Theme.paddingSmall
                            color: Theme.rgba(Theme.highlightColor, 0.2)
                            anchors.verticalCenter: parent.verticalCenter

                            Label {
                                anchors.centerIn: parent
                                text: page.libraryGlyph(modelData.CollectionType)
                                color: Theme.highlightColor
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.Name
                            color: highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                    }
                }
            }

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: loading
                visible: running
                size: BusyIndicatorSize.Medium
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: errorText.length > 0
                text: errorText
                color: Theme.errorColor
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        VerticalScrollDecorator {}
    }

    Component.onCompleted: load()
}