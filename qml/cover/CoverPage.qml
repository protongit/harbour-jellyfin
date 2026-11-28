import QtQuick 2.2
import Sailfish.Silica 1.0

CoverBackground {
    Column {
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.paddingLarge
        spacing: Theme.paddingMedium

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Theme.itemSizeSmall
            height: width
            radius: width / 5
            color: Theme.rgba(Theme.highlightColor, 0.35)

            Label {
                anchors.centerIn: parent
                text: "▶"
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeLarge
            }
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Jellyfin"
            font.pixelSize: Theme.fontSizeMedium
            color: Theme.highlightColor
        }

        Label {
            width: parent.width
            visible: jf.audioActive
            horizontalAlignment: Text.AlignHCenter
            text: jf.audioTitle
            color: Theme.primaryColor
            font.pixelSize: Theme.fontSizeSmall
            truncationMode: TruncationMode.Fade
        }

        Label {
            width: parent.width
            visible: jf.audioActive && jf.audioArtist.length > 0
            horizontalAlignment: Text.AlignHCenter
            text: jf.audioArtist
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            truncationMode: TruncationMode.Fade
        }

        Label {
            width: parent.width
            visible: !jf.audioActive
            horizontalAlignment: Text.AlignHCenter
            text: jf.ready ? jf.username : qsTr("Not connected")
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
            truncationMode: TruncationMode.Fade
        }

        Label {
            width: parent.width
            visible: !jf.audioActive && jf.ready && jf.serverName.length > 0
            horizontalAlignment: Text.AlignHCenter
            text: jf.serverName
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            truncationMode: TruncationMode.Fade
        }
    }

    CoverActionList {
        enabled: jf.audioActive

        CoverAction {
            iconSource: jf.audioState === 1 ? "image://theme/icon-m-pause" : "image://theme/icon-m-play"
            onTriggered: jf.toggleAudio()
        }
    }
}