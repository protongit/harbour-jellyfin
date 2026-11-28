import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../playback"

Page {
    id: page
    objectName: "item"
    // Native Sailfish look: transparent so lipstick paints the ambience.
    // Solid only for headless screenshot captures (solidBackground context prop).
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)

    property string itemId: ""
    property var item: ({})
    property var children: []
    property string childType: ""
    property bool loading: true
    property bool played: false
    property var playQueue: []
    property int playQueueIndex: -1
    property string errorText: ""

    function load() {
        loading = true
        errorText = ""
        jf.get("/Users/" + jf.userId + "/Items/" + itemId,
               { Fields: "Overview,ProductionYear,RunTimeTicks,Genres,MediaSources,UserData,SeriesName,SeasonName,IndexNumber,ParentIndexNumber,Artists,AlbumArtist,AlbumId,AlbumPrimaryImageTag,SeriesId,SeriesPrimaryImageTag,People,Studios,CommunityRating,OfficialRating,Taglines,PremiereDate,Status,ChildCount,RecursiveItemCount" },
               function(error, data) {
            loading = false
            if (error) {
                errorText = error
                return
            }
            item = data
            played = !!(data.UserData && data.UserData.Played)
            loadChildren()
        })
    }

    function loadChildren() {
        var type = item.Type || ""
        var query = {
            ParentId: itemId,
            SortBy: "SortName",
            SortOrder: "Ascending",
            Fields: "PrimaryImageAspectRatio,ProductionYear,RunTimeTicks,IndexNumber,UserData,MediaSources"
        }
        if (type === "Series") {
            childType = "Season"
            query.IncludeItemTypes = "Season"
            query.SortBy = "IndexNumber"
        } else if (type === "Season") {
            childType = "Episode"
            query.IncludeItemTypes = "Episode"
            query.SortBy = "IndexNumber"
        } else if (type === "MusicArtist") {
            childType = "MusicAlbum"
            query.IncludeItemTypes = "MusicAlbum"
        } else if (type === "MusicAlbum") {
            childType = "Audio"
            query.IncludeItemTypes = "Audio"
            query.SortBy = "ParentIndexNumber,IndexNumber,SortName"
        } else if (type === "Playlist" || type === "BoxSet") {
            childType = "mixed"
        } else {
            childType = ""
            children = []
            return
        }
        jf.get("/Users/" + jf.userId + "/Items", query, function(error, data) {
            if (!error)
                children = data.Items || []
        })
    }

    function isVideo() {
        var type = item.Type || ""
        return type === "Movie" || type === "Episode" || type === "Video"
    }

    function isPlayable() {
        return isVideo() || (item.Type || "") === "Audio"
    }

    function playbackPosition() {
        return item.UserData ? (item.UserData.PlaybackPositionTicks || 0) : 0
    }

    function mediaSourceId(source) {
        var it = source || item
        return (it.MediaSources && it.MediaSources.length > 0) ? it.MediaSources[0].Id : ""
    }

    function play(resume) {
        if (pageStack.currentPage !== page)
            return
        var position = resume ? playbackPosition() : 0
        var streams = (item.MediaSources && item.MediaSources.length > 0
                       && item.MediaSources[0].MediaStreams) || []
        if ((item.Type || "") === "Audio") {
            jf.playAudioQueue([item], 0)
            if (position > 0)
                jf.seekAudio(position / 10000)
            pageStack.push(Qt.resolvedUrl("AudioPlayerPage.qml"))
        } else if ((item.Type || "") === "Episode" && playQueue.length > 1) {
            Playback.playVideoQueue(playQueue, playQueueIndex, position)
            pageStack.push(Qt.resolvedUrl("PlayerPage.qml"))
        } else {
            Playback.playSingle(item.Id, mediaSourceId(), item.Name || "", streams, position, true)
            pageStack.push(Qt.resolvedUrl("PlayerPage.qml"))
        }
    }

    function playAlbum() {
        for (var i = 0; i < children.length; ++i) {
            if (children[i].Type === "Audio") {
                jf.playAudioQueue(children, i)
                pageStack.push(Qt.resolvedUrl("AudioPlayerPage.qml"))
                return
            }
        }
    }

    function togglePlayed() {
        jf.setPlayed(itemId, !played, function(error) {
            if (!error) {
                played = !played
                var updated = item
                if (!updated.UserData)
                    updated.UserData = {}
                updated.UserData.Played = played
                item = updated
            }
        })
    }

    function runtimeText(ticks) {
        if (!ticks || ticks <= 0)
            return ""
        var minutes = Math.round(ticks / 600000000)
        if (minutes >= 60)
            return Math.floor(minutes / 60) + " h " + (minutes % 60) + " min"
        return minutes + " min"
    }

    function peopleOfType(type) {
        var names = []
        var people = item.People || []
        for (var i = 0; i < people.length && names.length < 6; ++i)
            if (people[i].Type === type)
                names.push(people[i].Name)
        return names.join(", ")
    }

    function ratingText() {
        var parts = []
        if (item.CommunityRating)
            parts.push("★ " + item.CommunityRating.toFixed(1))
        if (item.OfficialRating)
            parts.push(item.OfficialRating)
        return parts.join(" · ")
    }

    function childCountText() {
        var type = item.Type || ""
        if (type === "Series" && item.RecursiveItemCount)
            return qsTr("%1 episodes").arg(item.RecursiveItemCount)
        if (type === "Season" && item.ChildCount)
            return qsTr("%1 episodes").arg(item.ChildCount)
        if (type === "MusicAlbum" && item.ChildCount)
            return qsTr("%1 tracks").arg(item.ChildCount)
        if (type === "MusicArtist" && item.RecursiveItemCount)
            return qsTr("%1 tracks").arg(item.RecursiveItemCount)
        return ""
    }

    function subtitleText() {
        var parts = []
        if ((item.Type || "") === "Episode") {
            var season = item.ParentIndexNumber || 0
            var episode = item.IndexNumber || 0
            if (season > 0 || episode > 0)
                parts.push("S" + season + " · E" + episode)
        }
        if (item.ProductionYear)
            parts.push(item.ProductionYear)
        var runtime = runtimeText(item.RunTimeTicks)
        if (runtime.length > 0)
            parts.push(runtime)
        return parts.join(" · ")
    }

    function posterUrl() {
        var type = item.Type || ""
        if (type === "Episode" && item.SeriesId)
            return jf.imageUrl(item.SeriesId, "Primary", 480, item.SeriesPrimaryImageTag || "")
        if (type === "Audio" && item.AlbumId)
            return jf.imageUrl(item.AlbumId, "Primary", 480, item.AlbumPrimaryImageTag || "")
        return jf.imageUrl(item.Id, "Primary", 480, (item.ImageTags && item.ImageTags.Primary) || "")
    }

    function childTitle(child) {
        if (child.Type === "Episode" && child.IndexNumber)
            return child.IndexNumber + ". " + child.Name
        if (child.Type === "Season" && child.IndexNumber)
            return qsTr("Season %1").arg(child.IndexNumber)
        if (child.Type === "Audio" && child.IndexNumber)
            return child.IndexNumber + ". " + child.Name
        return child.Name || ""
    }

    function childSubtitle(child) {
        var parts = []
        if (child.ProductionYear)
            parts.push(child.ProductionYear)
        var runtime = runtimeText(child.RunTimeTicks)
        if (runtime.length > 0)
            parts.push(runtime)
        if (child.Type === "Audio" && child.Artists)
            parts.push(child.Artists.join(", "))
        return parts.join(" · ")
    }

    function childThumbUrl(child) {
        return jf.imageUrl(child.Id, "Primary", 240,
                           (child.ImageTags && child.ImageTags.Primary) || "")
    }

    function openChild(child, index) {
        if (child.Type === "Audio") {
            jf.playAudioQueue(children, index)
            pageStack.push(Qt.resolvedUrl("AudioPlayerPage.qml"))
        } else if (child.Type === "Episode") {
            pageStack.push(Qt.resolvedUrl("ItemPage.qml"), {
                itemId: child.Id,
                playQueue: children,
                playQueueIndex: index
            })
        } else {
            pageStack.push(Qt.resolvedUrl("ItemPage.qml"), { itemId: child.Id })
        }
    }

    function childrenSectionTitle() {
        switch (childType) {
        case "Season": return qsTr("Seasons")
        case "Episode": return qsTr("Episodes")
        case "MusicAlbum": return qsTr("Albums")
        case "Audio": return qsTr("Tracks")
        default: return qsTr("Contents")
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem { text: qsTr("Refresh"); onClicked: page.load() }
            MenuItem {
                visible: page.isVideo()
                text: page.played ? qsTr("Mark unwatched") : qsTr("Mark watched")
                onClicked: page.togglePlayed()
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: item.Name || "" }

            PosterImage {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 2 * Theme.horizontalPageMargin
                height: Math.round(Theme.itemSizeExtraLarge * 2.6)
                fillMode: Image.PreserveAspectFit
                sourceUrl: page.posterUrl()
                fallbackText: item.Name ? item.Name.charAt(0) : "?"
                visible: !page.isVideo() || page.item.Type === "Episode" || page.item.Type === "Movie" || page.item.Type === "Video"
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: text.length > 0
                text: page.subtitleText()
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: (item.Genres || []).length > 0
                text: (item.Genres || []).join(" · ")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.isVideo() && page.played
                text: qsTr("✓ Watched")
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeSmall
            }

            Row {
                x: Theme.horizontalPageMargin
                spacing: Theme.paddingLarge
                visible: page.isPlayable() || (item.Type || "") === "MusicAlbum"

                Button {
                    visible: page.isPlayable()
                    text: qsTr("Play")
                    onClicked: page.play(false)
                }

                Button {
                    visible: page.isPlayable() && page.playbackPosition() > 0
                    text: qsTr("Resume")
                    onClicked: page.play(true)
                }

                Button {
                    visible: (item.Type || "") === "MusicAlbum" && page.children.length > 0
                    text: qsTr("Play album")
                    onClicked: page.playAlbum()
                }
            }

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.loading
                visible: running
                size: BusyIndicatorSize.Medium
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.errorText.length > 0
                text: page.errorText
                color: Theme.errorColor
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: (item.Taglines || []).length > 0
                text: (item.Taglines || [])[0] || ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                font.italic: true
                color: Theme.secondaryColor
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.ratingText().length > 0 || page.childCountText().length > 0
                text: [page.ratingText(), page.childCountText()].filter(function(s) { return s.length > 0 }).join(" · ")
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeSmall
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: (item.Overview || "").length > 0
                text: item.Overview || ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.primaryColor
            }

            SectionHeader {
                visible: page.peopleOfType("Director").length > 0
                         || page.peopleOfType("Actor").length > 0
                         || (item.Studios || []).length > 0
                         || (item.PremiereDate || "").length > 0
                text: qsTr("Details")
            }

            DetailItem {
                label: qsTr("Director")
                value: page.peopleOfType("Director")
                visible: value.length > 0
            }

            DetailItem {
                label: qsTr("Cast")
                value: page.peopleOfType("Actor")
                visible: value.length > 0
            }

            DetailItem {
                label: qsTr("Studio")
                value: (item.Studios || []).map(function(s) { return s.Name }).join(", ")
                visible: value.length > 0
            }

            DetailItem {
                label: qsTr("Premiere")
                value: (item.PremiereDate || "").substring(0, 10)
                visible: value.length > 0
            }

            DetailItem {
                label: qsTr("Status")
                value: item.Status || ""
                visible: value.length > 0
            }

            SectionHeader {
                visible: page.children.length > 0
                text: page.childrenSectionTitle()
            }

            Repeater {
                model: page.children

                ItemRow {
                    title: page.childTitle(modelData)
                    subtitle: page.childSubtitle(modelData)
                    showThumb: modelData.Type !== "Audio"
                    wideThumb: modelData.Type === "Episode"
                    thumbUrl: page.childThumbUrl(modelData)
                    onRowClicked: page.openChild(modelData, index)
                }
            }
        }

        VerticalScrollDecorator {}
    }

    Component.onCompleted: load()
}