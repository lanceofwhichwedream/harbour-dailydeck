Name:           harbour-dailydeck
Version:        1.0.4
Release:        1
Summary:        Daily Deck — unofficial keypad-first reader for Kagi News (Callback 8020)
License:        MIT
URL:            https://github.com/lanceofwhichwedream/harbour-dailydeck
Source0:        %{name}-%{version}.tar.gz
BuildRequires:  golang >= 1.21
Requires:       libsailfishapp
Obsoletes:      harbour-kaginews < 1.0.3

%define _build_id_links none
%global debug_package %{nil}

%description
Daily Deck is an unofficial, keypad-first native Sailfish OS reader for
Kagi News (news.kagi.com) built for the Commodore Callback 8020, backed by
a socket-activated Go engine with offline SQLite caching, configurable
categories, collapsed story sections, Save for Later queue, and a 3x3 F1
App Switcher Glance Card.

%if "%{?vendor}" == "chum"
Title: Daily Deck
Type: desktop-application
Categories:
 - News
 - Network
DeveloperName: Lance Zeligman
PackagedBy: lanceofwhichwedream
Custom:
  Repo: https://github.com/lanceofwhichwedream/harbour-dailydeck
Icon: https://raw.githubusercontent.com/lanceofwhichwedream/harbour-dailydeck/main/icons/harbour-dailydeck-128.png
Links:
  Homepage: https://github.com/lanceofwhichwedream/harbour-dailydeck
  Help: https://github.com/lanceofwhichwedream/harbour-dailydeck/issues
  Bugtracker: https://github.com/lanceofwhichwedream/harbour-dailydeck/issues
%endif

%prep
%setup -q -n %{name}-%{version}

%build
mkdir -p build
CGO_ENABLED=0 go build -mod=vendor -trimpath -ldflags "-s -w" -o build/dailydeck .

%install
install -Dm755 build/dailydeck %{buildroot}/usr/bin/dailydeck

install -Dm644 harbour-dailydeck.desktop %{buildroot}/usr/share/applications/harbour-dailydeck.desktop

install -Dm644 qml/harbour-dailydeck.qml %{buildroot}/usr/share/harbour-dailydeck/qml/harbour-dailydeck.qml
install -Dm644 qml/cover/CoverPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/cover/CoverPage.qml
install -Dm644 qml/pages/FeedPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/pages/FeedPage.qml
install -Dm644 qml/pages/StoryPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/pages/StoryPage.qml
install -Dm644 qml/pages/CategoryPickerPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/pages/CategoryPickerPage.qml
install -Dm644 qml/pages/SavedLinksPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/pages/SavedLinksPage.qml
install -Dm644 qml/pages/SettingsPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/pages/SettingsPage.qml
install -Dm644 qml/pages/KeyMapPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/pages/KeyMapPage.qml
install -Dm644 qml/pages/CreditsPage.qml %{buildroot}/usr/share/harbour-dailydeck/qml/pages/CreditsPage.qml

install -Dm644 icons/harbour-dailydeck-86.png %{buildroot}/usr/share/icons/hicolor/86x86/apps/harbour-dailydeck.png
install -Dm644 icons/harbour-dailydeck-108.png %{buildroot}/usr/share/icons/hicolor/108x108/apps/harbour-dailydeck.png
install -Dm644 icons/harbour-dailydeck-128.png %{buildroot}/usr/share/icons/hicolor/128x128/apps/harbour-dailydeck.png

install -Dm644 systemd/harbour-dailydeck.socket %{buildroot}/usr/lib/systemd/user/harbour-dailydeck.socket
install -Dm644 systemd/harbour-dailydeck.service %{buildroot}/usr/lib/systemd/user/harbour-dailydeck.service
mkdir -p %{buildroot}/usr/lib/systemd/user/sockets.target.wants
ln -sf ../harbour-dailydeck.socket %{buildroot}/usr/lib/systemd/user/sockets.target.wants/harbour-dailydeck.socket

%posttrans
if id defaultuser >/dev/null 2>&1; then
    UID_NUM=$(id -u defaultuser)
    BUS=""
    if [ -S "/run/user/${UID_NUM}/dbus/user_bus_socket" ]; then
        BUS="unix:path=/run/user/${UID_NUM}/dbus/user_bus_socket"
    elif [ -S "/run/user/${UID_NUM}/bus" ]; then
        BUS="unix:path=/run/user/${UID_NUM}/bus"
    fi
    if [ -n "$BUS" ] || [ -d "/run/user/${UID_NUM}/systemd" ]; then
        su - defaultuser -c "XDG_RUNTIME_DIR=/run/user/${UID_NUM} DBUS_SESSION_BUS_ADDRESS=${BUS} systemctl --user stop harbour-kaginews.service harbour-kaginews.socket" >/dev/null 2>&1 || :
        su - defaultuser -c "XDG_RUNTIME_DIR=/run/user/${UID_NUM} DBUS_SESSION_BUS_ADDRESS=${BUS} systemctl --user daemon-reload && XDG_RUNTIME_DIR=/run/user/${UID_NUM} DBUS_SESSION_BUS_ADDRESS=${BUS} systemctl --user restart harbour-dailydeck.socket" >/dev/null 2>&1 || :
    fi
fi

%preun
if [ "$1" = "0" ] && id defaultuser >/dev/null 2>&1; then
    UID_NUM=$(id -u defaultuser)
    BUS=""
    if [ -S "/run/user/${UID_NUM}/dbus/user_bus_socket" ]; then
        BUS="unix:path=/run/user/${UID_NUM}/dbus/user_bus_socket"
    elif [ -S "/run/user/${UID_NUM}/bus" ]; then
        BUS="unix:path=/run/user/${UID_NUM}/bus"
    fi
    if [ -n "$BUS" ] || [ -d "/run/user/${UID_NUM}/systemd" ]; then
        su - defaultuser -c "XDG_RUNTIME_DIR=/run/user/${UID_NUM} DBUS_SESSION_BUS_ADDRESS=${BUS} systemctl --user stop harbour-dailydeck.service harbour-dailydeck.socket" >/dev/null 2>&1 || :
    fi
fi

%files
/usr/bin/dailydeck
/usr/share/applications/harbour-dailydeck.desktop
/usr/share/harbour-dailydeck/qml/harbour-dailydeck.qml
/usr/share/harbour-dailydeck/qml/cover/CoverPage.qml
/usr/share/harbour-dailydeck/qml/pages/FeedPage.qml
/usr/share/harbour-dailydeck/qml/pages/StoryPage.qml
/usr/share/harbour-dailydeck/qml/pages/CategoryPickerPage.qml
/usr/share/harbour-dailydeck/qml/pages/SavedLinksPage.qml
/usr/share/harbour-dailydeck/qml/pages/SettingsPage.qml
/usr/share/harbour-dailydeck/qml/pages/KeyMapPage.qml
/usr/share/harbour-dailydeck/qml/pages/CreditsPage.qml
/usr/share/icons/hicolor/86x86/apps/harbour-dailydeck.png
/usr/share/icons/hicolor/108x108/apps/harbour-dailydeck.png
/usr/share/icons/hicolor/128x128/apps/harbour-dailydeck.png
/usr/lib/systemd/user/harbour-dailydeck.socket
/usr/lib/systemd/user/harbour-dailydeck.service
/usr/lib/systemd/user/sockets.target.wants/harbour-dailydeck.socket
