import QtQuick 2.2
import Sailfish.Silica 1.0

// Generic list row: optional thumbnail, title and subtitle.
ListItem {
    id: row

    property string title: ""
    property string subtitle: ""
    property string thumbUrl: ""
    property bool showThumb: true
    property bool wideThumb: false

    signal rowClicked()

    width: parent ? parent.width : 0
    contentHeight: Math.max(Theme.itemSizeMedium,
                            (showThumb ? thumb.height : 0) + 2 * Theme.paddingSmall)
    onClicked: rowClicked()

    Row {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        spacing: Theme.paddingLarge
        anchors.verticalCenter: parent.verticalCenter

        PosterImage {
            id: thumb
            visible: row.showThumb
            width: row.wideThumb ? Math.round(Theme.itemSizeLarge * 1.6) : Theme.itemSizeLarge
            height: Theme.itemSizeLarge
            sourceUrl: row.thumbUrl
            fallbackText: row.title.length > 0 ? row.title.charAt(0) : "?"
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            width: parent.width - (row.showThumb ? thumb.width + parent.spacing : 0)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.paddingSmall / 2

            Label {
                width: parent.width
                text: row.title
                truncationMode: TruncationMode.Fade
                color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
            }
            Label {
                width: parent.width
                visible: text.length > 0
                text: row.subtitle
                truncationMode: TruncationMode.Fade
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
            }
        }
    }
}