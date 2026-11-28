import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page
    objectName: "search"
    // Native Sailfish look: transparent so lipstick paints the ambience.
    // Solid only for headless screenshot captures (solidBackground context prop).
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)

    property var results: []
    property bool searching: false

    function doSearch() {
        var term = searchField.text.trim()
        if (term.length === 0) {
            results = []
            return
        }
        searching = true
        jf.get("/Users/" + jf.userId + "/Items",
               { SearchTerm: term, Recursive: true, Limit: 40,
                 IncludeItemTypes: "Movie,Series,Episode,MusicArtist,MusicAlbum,Audio,Video",
                 Fields: "PrimaryImageAspectRatio,ProductionYear,SeriesName" },
               function(error, data) {
            searching = false
            if (!error)
                results = data.Items || []
        })
    }

    function resultSubtitle(item) {
        var parts = []
        if (item.SeriesName)
            parts.push(item.SeriesName)
        if (item.ProductionYear)
            parts.push(item.ProductionYear)
        parts.push(item.Type || "")
        return parts.join(" · ")
    }

    Column {
        id: topHeader
        width: parent.width

        PageHeader { title: qsTr("Search") }

        SearchField {
            id: searchField
            width: parent.width
            placeholderText: qsTr("Movies, shows, music…")
            Keys.onReturnPressed: page.doSearch()
            onTextChanged: {
                if (text.length === 0)
                    page.results = []
            }
        }
    }

    SilicaListView {
        anchors.top: topHeader.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        model: page.results
        clip: true

        delegate: ItemRow {
            title: modelData.Name || ""
            subtitle: page.resultSubtitle(modelData)
            wideThumb: modelData.Type === "Episode"
            thumbUrl: jf.imageUrl(modelData.Id, "Primary", 240,
                                  (modelData.ImageTags && modelData.ImageTags.Primary) || "")
            onRowClicked: pageStack.push(Qt.resolvedUrl("ItemPage.qml"), { itemId: modelData.Id })
        }

        ViewPlaceholder {
            enabled: !page.searching && page.results.length === 0 && searchField.text.length > 0
            text: qsTr("No results")
        }

        BusyIndicator {
            anchors.centerIn: parent
            running: page.searching
            visible: running
            size: BusyIndicatorSize.Medium
        }

        VerticalScrollDecorator {}
    }
}