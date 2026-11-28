TARGET = harbour-jellyfin

CONFIG += sailfishapp c++11 link_pkgconfig sailfishapp_i18n
QT += quick network multimedia dbus

# sailfishapp is added by the feature, but adding it explicitly avoids a
# link line that is missing -lsailfishapp.
PKGCONFIG += sailfishapp

SOURCES += \
    src/main.cpp \
    src/jellyfinclient.cpp \
    src/selftest.cpp

HEADERS += \
    src/jellyfinclient.h \
    src/selftest.h

DISTFILES += \
    qml/harbour-jellyfin.qml \
    qml/pages/LoginPage.qml \
    qml/pages/HomePage.qml \
    qml/pages/LibraryPage.qml \
    qml/pages/ItemPage.qml \
    qml/pages/PlayerPage.qml \
    qml/pages/AudioPlayerPage.qml \
    qml/pages/SearchPage.qml \
    qml/pages/SettingsPage.qml \
    qml/components/PosterImage.qml \
    qml/components/ItemRow.qml \
    qml/playback/Playback.qml \
    qml/playback/qmldir \
    qml/images/fullscreen-enter.png \
    qml/images/fullscreen-exit.png \
    qml/cover/CoverPage.qml \
    harbour-jellyfin.desktop \
    rpm/harbour-jellyfin.spec \
    README.md \
    LICENSE \
    CHANGELOG.md

TRANSLATIONS += translations/harbour-jellyfin-es.ts

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172 256x256