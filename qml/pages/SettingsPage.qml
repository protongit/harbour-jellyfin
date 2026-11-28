import QtQuick 2.2
import Sailfish.Silica 1.0

Page {
    id: page
    objectName: "settings"
    // Native Sailfish look: transparent so lipstick paints the ambience.
    // Solid only for headless screenshot captures (solidBackground context prop).
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("Settings") }

            DetailItem { label: qsTr("Server"); value: jf.serverUrl }
            DetailItem { label: qsTr("Server name"); value: jf.serverName.length > 0 ? jf.serverName : qsTr("Unknown") }
            DetailItem { label: qsTr("Server version"); value: jf.serverVersion.length > 0 ? jf.serverVersion : qsTr("Unknown") }
            DetailItem { label: qsTr("User"); value: jf.username }

            TextSwitch {
                text: qsTr("Force transcoding")
                description: qsTr("Stream video as H.264/AAC MP4. Enable this if direct playback fails or the format is not supported by the device.")
                checked: jf.transcode
                onClicked: jf.transcode = checked
            }

            TextSwitch {
                text: qsTr("Direct playback")
                description: qsTr("Play the original file without server transcoding. Use it if your server cannot transcode or remuxing fails.")
                checked: jf.directPlay
                onClicked: jf.directPlay = checked
            }

            TextSwitch {
                text: qsTr("Always transcode (HLS)")
                description: qsTr("Skip direct playback and always let the server transcode to HLS. Enabled automatically if direct playback fails once on this device.")
                checked: jf.preferHls
                onClicked: jf.preferHls = checked
            }

            TextSwitch {
                text: qsTr("Auto-advance")
                description: qsTr("Automatically play the next episode or track when the current one ends.")
                checked: jf.autoAdvance
                onClicked: jf.autoAdvance = checked
            }

            SectionHeader { text: qsTr("Session") }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Sign out")
                onClicked: remorse.execute(page, qsTr("Signing out"), function() { jf.logout() }, 3000)
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: qsTr("Jellyfin for Sailfish %1").arg(jf.version)
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                horizontalAlignment: Text.AlignHCenter
            }
        }

        VerticalScrollDecorator {}
    }

    RemorseItem { id: remorse }
}