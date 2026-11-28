import QtQuick 2.2
import Sailfish.Silica 1.0

// Poster/thumbnail with a graceful placeholder while loading or when missing.
Item {
    id: root

    property string sourceUrl: ""
    property string fallbackText: "?"
    property int fillMode: Image.PreserveAspectCrop

    Rectangle {
        anchors.fill: parent
        color: Theme.rgba(Theme.highlightColor, 0.12)
        visible: image.status !== Image.Ready

        Label {
            anchors.centerIn: parent
            text: root.fallbackText
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeLarge
        }
    }

    Image {
        id: image
        anchors.fill: parent
        source: root.sourceUrl
        fillMode: root.fillMode
        asynchronous: true
        clip: true
        visible: status === Image.Ready
    }
}