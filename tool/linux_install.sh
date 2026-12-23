#!/usr/bin/env bash
# Installs the Linux app for the current user, from
# build/linux/x64/release/bundle (flutter build linux --release, after
# tool/select_app.dart): the bundle in ~/.local/share/<binary>, a .desktop
# file and the icon. The .desktop file also makes the app the handler of
# zulip:// links, which is how a sign-in in the browser comes back to it
# (lib/auth/browser_sign_in.dart).
set -euo pipefail
cd "$(dirname "$0")/.."

header=linux/runner/app_name.h
value() { sed -n "s/^#define $1 \"\(.*\)\"$/\1/p" "$header"; }
ID=$(value APP_ID)
NAME=$(value APP_NAME)
BIN=$(value APP_BINARY)
SCHEME=$(value APP_LOGIN_SCHEME)
BUNDLE=build/linux/x64/release/bundle
[ -x "$BUNDLE/$BIN" ] || { echo "no $BUNDLE/$BIN: build the app first" >&2; exit 1; }

data=${XDG_DATA_HOME:-$HOME/.local/share}
dest=$data/$BIN
rm -rf "$dest"
mkdir -p "$dest" "$data/applications"
cp -a "$BUNDLE/." "$dest/"
# The icons in the icon theme (linux/packaging/icons: <size>.png, and
# tray-<size>.png, the tray's), as tool/select_app.dart left them.
for f in linux/packaging/icons/*.png; do
  base=$(basename "$f" .png)
  size=${base#tray-}
  name=$ID
  [ "$base" != "$size" ] && name=$ID-tray
  mkdir -p "$data/icons/hicolor/${size}x${size}/apps"
  cp "$f" "$data/icons/hicolor/${size}x${size}/apps/$name.png"
done
cat > "$data/applications/$ID.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=$NAME
Comment=Zulip chat
Exec=$dest/$BIN %u
Icon=$ID
Terminal=false
Categories=Network;InstantMessaging;Chat;
MimeType=x-scheme-handler/$SCHEME;
StartupWMClass=$ID
StartupNotify=true
DESKTOP
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
command -v xdg-mime >/dev/null && xdg-mime default "$ID.desktop" "x-scheme-handler/$SCHEME" || true
echo "installed $NAME in $dest"
