Name:           harbour-kaginews
Version:        1.0.2
Release:        1
Summary:        Native Sailfish OS Kagi News reader for Commodore Callback 8020
License:        MIT
Requires:       libsailfishapp

%define _build_id_links none
%global debug_package %{nil}

%description
Keypad-first native Sailfish OS reader for Kagi News (news.kagi.com),
backed by a socket-activated Go engine with offline SQLite caching,
configurable categories, collapsed story sections, Save for Later queue,
and a 3x3 F1 App Switcher Glance Card.

%install
install -Dm755 %{_sourcedir}/build/kaginews %{buildroot}/usr/bin/kaginews

install -Dm644 %{_sourcedir}/harbour-kaginews.desktop %{buildroot}/usr/share/applications/harbour-kaginews.desktop

install -Dm644 %{_sourcedir}/qml/harbour-kaginews.qml %{buildroot}/usr/share/harbour-kaginews/qml/harbour-kaginews.qml
install -Dm644 %{_sourcedir}/qml/cover/CoverPage.qml %{buildroot}/usr/share/harbour-kaginews/qml/cover/CoverPage.qml
install -Dm644 %{_sourcedir}/qml/pages/FeedPage.qml %{buildroot}/usr/share/harbour-kaginews/qml/pages/FeedPage.qml
install -Dm644 %{_sourcedir}/qml/pages/StoryPage.qml %{buildroot}/usr/share/harbour-kaginews/qml/pages/StoryPage.qml
install -Dm644 %{_sourcedir}/qml/pages/CategoryPickerPage.qml %{buildroot}/usr/share/harbour-kaginews/qml/pages/CategoryPickerPage.qml
install -Dm644 %{_sourcedir}/qml/pages/SavedLinksPage.qml %{buildroot}/usr/share/harbour-kaginews/qml/pages/SavedLinksPage.qml
install -Dm644 %{_sourcedir}/qml/pages/SettingsPage.qml %{buildroot}/usr/share/harbour-kaginews/qml/pages/SettingsPage.qml
install -Dm644 %{_sourcedir}/qml/pages/KeyMapPage.qml %{buildroot}/usr/share/harbour-kaginews/qml/pages/KeyMapPage.qml

install -Dm644 %{_sourcedir}/icons/harbour-kaginews-86.png %{buildroot}/usr/share/icons/hicolor/86x86/apps/harbour-kaginews.png
install -Dm644 %{_sourcedir}/icons/harbour-kaginews-108.png %{buildroot}/usr/share/icons/hicolor/108x108/apps/harbour-kaginews.png
install -Dm644 %{_sourcedir}/icons/harbour-kaginews-128.png %{buildroot}/usr/share/icons/hicolor/128x128/apps/harbour-kaginews.png

install -Dm644 %{_sourcedir}/systemd/harbour-kaginews.socket %{buildroot}/usr/lib/systemd/user/harbour-kaginews.socket
install -Dm644 %{_sourcedir}/systemd/harbour-kaginews.service %{buildroot}/usr/lib/systemd/user/harbour-kaginews.service
mkdir -p %{buildroot}/usr/lib/systemd/user/sockets.target.wants
ln -sf ../harbour-kaginews.socket %{buildroot}/usr/lib/systemd/user/sockets.target.wants/harbour-kaginews.socket

%post
if id defaultuser >/dev/null 2>&1; then
    UID_NUM=$(id -u defaultuser)
    if [ -d "/run/user/${UID_NUM}" ]; then
        su - defaultuser -c "XDG_RUNTIME_DIR=/run/user/${UID_NUM} DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${UID_NUM}/bus systemctl --user daemon-reload && XDG_RUNTIME_DIR=/run/user/${UID_NUM} DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${UID_NUM}/bus systemctl --user restart harbour-kaginews.socket" >/dev/null 2>&1 || :
    fi
fi

%preun
if [ "$1" -eq 0 ] && id defaultuser >/dev/null 2>&1; then
    UID_NUM=$(id -u defaultuser)
    if [ -d "/run/user/${UID_NUM}" ]; then
        su - defaultuser -c "XDG_RUNTIME_DIR=/run/user/${UID_NUM} DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${UID_NUM}/bus systemctl --user stop harbour-kaginews.service harbour-kaginews.socket" >/dev/null 2>&1 || :
    fi
fi

%files
/usr/bin/kaginews
/usr/share/applications/harbour-kaginews.desktop
/usr/share/harbour-kaginews/qml/harbour-kaginews.qml
/usr/share/harbour-kaginews/qml/cover/CoverPage.qml
/usr/share/harbour-kaginews/qml/pages/FeedPage.qml
/usr/share/harbour-kaginews/qml/pages/StoryPage.qml
/usr/share/harbour-kaginews/qml/pages/CategoryPickerPage.qml
/usr/share/harbour-kaginews/qml/pages/SavedLinksPage.qml
/usr/share/harbour-kaginews/qml/pages/SettingsPage.qml
/usr/share/harbour-kaginews/qml/pages/KeyMapPage.qml
/usr/share/icons/hicolor/86x86/apps/harbour-kaginews.png
/usr/share/icons/hicolor/108x108/apps/harbour-kaginews.png
/usr/share/icons/hicolor/128x128/apps/harbour-kaginews.png
/usr/lib/systemd/user/harbour-kaginews.socket
/usr/lib/systemd/user/harbour-kaginews.service
/usr/lib/systemd/user/sockets.target.wants/harbour-kaginews.socket
