import QtQuick 2.2
import Sailfish.Silica 1.0
import "../playback"

CoverBackground {
    id: cover

    function videoActive() { return Playback.active }
    function audioActive() { return !Playback.active && jf.audioActive }
    function playing() {
        return videoActive() ? Playback.state === 1 : jf.audioState === 1
    }
    function positionMs() {
        return videoActive() ? Playback.positionMs : jf.audioPosition
    }
    function durationMs() {
        return videoActive() ? Playback.durationMs : jf.audioDuration
    }
    function title() {
        return videoActive() ? Playback.title : jf.audioTitle
    }
    function subtitle() {
        return videoActive() ? qsTr("Video") : jf.audioArtist
    }
    function toggle() {
        if (videoActive())
            Playback.toggle()
        else
            jf.toggleAudio()
    }
    function stop() {
        if (videoActive())
            Playback.stopAndReport()
        else
            jf.stopAudio()
    }
    function hasNext() {
        return videoActive() ? Playback.hasNext
                             : (jf.audioQueueIndex >= 0 && jf.audioQueueIndex + 1 < jf.audioQueue.length)
    }
    function next() {
        if (videoActive())
            Playback.next()
        else
            jf.nextAudio()
    }
    function formatTime(ms) {
        if (!(ms > 0))
            ms = 0
        var seconds = Math.floor(ms / 1000)
        var minutes = Math.floor(seconds / 60)
        var secs = seconds % 60
        return minutes + ":" + (secs < 10 ? "0" : "") + secs
    }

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
            visible: cover.videoActive() || cover.audioActive()
            horizontalAlignment: Text.AlignHCenter
            text: cover.title()
            color: Theme.primaryColor
            font.pixelSize: Theme.fontSizeSmall
            truncationMode: TruncationMode.Fade
        }

        Label {
            width: parent.width
            visible: (cover.videoActive() || cover.audioActive()) && cover.subtitle().length > 0
            horizontalAlignment: Text.AlignHCenter
            text: cover.subtitle()
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            truncationMode: TruncationMode.Fade
        }

        Rectangle {
            width: parent.width
            height: Theme.paddingSmall / 2
            visible: cover.videoActive() || cover.audioActive()
            color: Theme.rgba(Theme.secondaryColor, 0.3)

            Rectangle {
                width: cover.durationMs() > 0
                       ? parent.width * Math.min(cover.positionMs() / cover.durationMs(), 1)
                       : 0
                height: parent.height
                color: Theme.highlightColor
            }
        }

        Label {
            width: parent.width
            visible: cover.videoActive() || cover.audioActive()
            horizontalAlignment: Text.AlignHCenter
            text: cover.formatTime(cover.positionMs()) + " / " + cover.formatTime(cover.durationMs())
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
        }

        Label {
            width: parent.width
            visible: !cover.videoActive() && !cover.audioActive()
            horizontalAlignment: Text.AlignHCenter
            text: jf.ready ? jf.username : qsTr("Not connected")
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
            truncationMode: TruncationMode.Fade
        }

        Label {
            width: parent.width
            visible: !cover.videoActive() && !cover.audioActive() && jf.ready && jf.serverName.length > 0
            horizontalAlignment: Text.AlignHCenter
            text: jf.serverName
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            truncationMode: TruncationMode.Fade
        }
    }

    CoverActionList {
        enabled: cover.videoActive() || cover.audioActive()

        CoverAction {
            iconSource: cover.playing() ? "image://theme/icon-m-pause" : "image://theme/icon-m-play"
            onTriggered: cover.toggle()
        }

        CoverAction {
            iconSource: cover.hasNext() ? "image://theme/icon-m-next" : "image://theme/icon-m-remove"
            onTriggered: cover.hasNext() ? cover.next() : cover.stop()
        }
    }
}