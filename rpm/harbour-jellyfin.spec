Name:       harbour-jellyfin
Summary:    Jellyfin media server client
Version:    0.3.0
Release:    2
License:    MIT
URL:        https://github.com/protongit/harbour-jellyfin
Source0:    %{name}-%{version}.tar.bz2
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   qt5-qtmultimedia
BuildRequires:  pkgconfig(sailfishapp) >= 1.0.2
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Network)
BuildRequires:  pkgconfig(Qt5Multimedia)
BuildRequires:  pkgconfig(Qt5DBus)
BuildRequires:  desktop-file-utils

%description
Native Sailfish OS client for the Jellyfin media server. Sign in to your
server, browse libraries (movies, shows, music), search the catalogue,
resume playback and stream video and audio with Silica controls.
%if 0%{?_chum}
Title: Jellyfin
Type: desktop-application
DeveloperName: protongit
Categories:
 - AudioVideo
 - Player
Custom:
 Repo: https://github.com/protongit/harbour-jellyfin
PackageIcon: https://raw.githubusercontent.com/protongit/harbour-jellyfin/main/icons/256x256/harbour-jellyfin.png
Links:
 Homepage: https://github.com/protongit/harbour-jellyfin
 Bugtracker: https://github.com/protongit/harbour-jellyfin/issues
%endif

%prep
%setup -q -n %{name}-%{version}

%build
%qmake5
%make_build

%install
%qmake5_install

desktop-file-install --delete-original       \
  --dir %{buildroot}%{_datadir}/applications             \
   %{buildroot}%{_datadir}/applications/*.desktop

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/86x86/apps/%{name}.png
%{_datadir}/icons/hicolor/108x108/apps/%{name}.png
%{_datadir}/icons/hicolor/128x128/apps/%{name}.png
%{_datadir}/icons/hicolor/172x172/apps/%{name}.png
%{_datadir}/icons/hicolor/256x256/apps/%{name}.png
