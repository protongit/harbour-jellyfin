import QtQuick 2.2
import Sailfish.Silica 1.0

Page {
    id: page
    objectName: "login"
    // Native Sailfish look: transparent so lipstick paints the ambience.
    // Solid only for headless screenshot captures (solidBackground context prop).
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)
    allowedOrientations: Orientation.All

    function doLogin() {
        errorLabel.text = ""
        jf.login(serverField.text, userField.text, passField.text)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge

            PageHeader { title: qsTr("Jellyfin") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: qsTr("Connect to your Jellyfin server to browse and play your media.")
                color: Theme.secondaryColor
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }

            TextField {
                id: serverField
                width: parent.width
                label: qsTr("Server address")
                placeholderText: "https://jellyfin.example.org:8096"
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                text: jf.serverUrl
                Keys.onReturnPressed: userField.forceActiveFocus()
            }

            TextField {
                id: userField
                width: parent.width
                label: qsTr("Username")
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                Keys.onReturnPressed: passField.forceActiveFocus()
            }

            TextField {
                id: passField
                width: parent.width
                label: qsTr("Password")
                echoMode: TextInput.Password
                Keys.onReturnPressed: doLogin()
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Sign in")
                enabled: !jf.busy && serverField.text.length > 0 && userField.text.length > 0
                onClicked: doLogin()
            }

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: jf.busy
                visible: running
                size: BusyIndicatorSize.Medium
            }

            Label {
                id: errorLabel
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: text.length > 0
                color: Theme.errorColor
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        VerticalScrollDecorator {}
    }

    Connections {
        target: jf
        onLoginFailed: errorLabel.text = message
    }
}