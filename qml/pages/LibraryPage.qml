import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page
    objectName: "library"
    // Native Sailfish look: transparent so lipstick paints the ambience.
    // Solid only for headless screenshot captures (solidBackground context prop).
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)

    property string parentId: ""
    property string title: ""
    property string collectionType: ""
    property int totalCount: 0
    property bool loading: false
    property string errorText: ""
    readonly property int pageSize: 60

    function loadedCount() {
        return itemsModel.count
    }

    function openFirstItem() {
        if (pageStack.currentPage !== page)
            return
        if (itemsModel.count > 0)
            pageStack.push(Qt.resolvedUrl("ItemPage.qml"), { itemId: itemsModel.get(0).item.Id })
    }

    function itemTypes() {
        switch (collectionType) {
        case "movies": return "Movie"
        case "tvshows": return "Series"
        case "music": return "MusicArtist"
        case "playlists": return "Playlist"
        case "homevideos": return "Video"
        case "books": return "Book"
        case "boxsets": return "BoxSet"
        default: return ""
        }
    }

    function loadMore() {
        if (loading)
            return
        loading = true
        errorText = ""
        var query = {
            ParentId: parentId,
            Recursive: true,
            SortBy: "SortName",
            SortOrder: "Ascending",
            Limit: pageSize,
            StartIndex: itemsModel.count,
            Fields: "PrimaryImageAspectRatio,ProductionYear"
        }
        var types = itemTypes()
        if (types.length > 0)
            query.IncludeItemTypes = types
        jf.get("/Users/" + jf.userId + "/Items", query, function(error, data) {
            loading = false
            if (error) {
                errorText = error
                return
            }
            totalCount = data.TotalRecordCount || 0
            var items = data.Items || []
            for (var i = 0; i < items.length; ++i)
                itemsModel.append({ item: items[i] })
        })
    }

    SilicaGridView {
        id: grid
        anchors.fill: parent

        property int columns: Math.max(2, Math.floor(width / (Theme.itemSizeLarge * 2)))
        cellWidth: Math.floor(width / columns)
        cellHeight: Math.round(cellWidth * 1.5) + Theme.itemSizeSmall

        model: ListModel { id: itemsModel }

        header: PageHeader { title: page.title }

        delegate: BackgroundItem {
            width: grid.cellWidth
            height: grid.cellHeight
            onClicked: pageStack.push(Qt.resolvedUrl("ItemPage.qml"), { itemId: model.item.Id })

            Column {
                anchors.fill: parent
                anchors.margins: Theme.paddingSmall
                spacing: Theme.paddingSmall

                PosterImage {
                    width: parent.width
                    height: grid.cellHeight - Theme.itemSizeSmall - 2 * Theme.paddingSmall
                    sourceUrl: jf.imageUrl(model.item.Id, "Primary", 320,
                                           (model.item.ImageTags && model.item.ImageTags.Primary) || "")
                    fallbackText: model.item.Name ? model.item.Name.charAt(0) : "?"
                }

                Label {
                    width: parent.width
                    text: model.item.Name
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: highlighted ? Theme.highlightColor : Theme.primaryColor
                }

                Label {
                    width: parent.width
                    visible: (model.item.ProductionYear || 0) > 0
                    text: model.item.ProductionYear || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    truncationMode: TruncationMode.Fade
                }
            }

            Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Theme.paddingSmall
                width: Theme.itemSizeExtraSmall
                height: width
                radius: width / 2
                color: Theme.rgba(Theme.highlightColor, 0.9)
                visible: !!(model.item.UserData && model.item.UserData.Played)

                Label {
                    anchors.centerIn: parent
                    text: "✓"
                    color: "black"
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        footer: Item {
            width: grid.width
            height: Theme.itemSizeMedium

            Button {
                anchors.centerIn: parent
                visible: itemsModel.count < page.totalCount && !page.loading
                text: qsTr("Load more")
                onClicked: page.loadMore()
            }

            BusyIndicator {
                anchors.centerIn: parent
                running: page.loading
                visible: running
                size: BusyIndicatorSize.Small
            }

            Label {
                anchors.centerIn: parent
                visible: page.errorText.length > 0
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: page.errorText
                color: Theme.errorColor
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh")
                onClicked: {
                    itemsModel.clear()
                    page.totalCount = 0
                    page.loadMore()
                }
            }
        }

        VerticalScrollDecorator {}
    }

    Component.onCompleted: loadMore()
}