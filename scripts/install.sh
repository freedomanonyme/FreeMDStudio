#!/bin/zsh
# One-line install for people comfortable with the Terminal:
#   curl -fsSL https://raw.githubusercontent.com/freedomanonyme/FreeMDStudio/main/scripts/install.sh | zsh
# Downloads the latest release, installs FreeMDStudio.app, no Gatekeeper prompt (curl does not quarantine).
set -e
REPO="freedomanonyme/FreeMDStudio"
URL=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | cut -d'"' -f4)
[ -n "$URL" ] || { echo "No release found."; exit 1; }
TMP=$(mktemp -d)
curl -fsSL "$URL" -o "$TMP/FreeMDStudio.dmg"
MNT=$(hdiutil attach -nobrowse -readonly "$TMP/FreeMDStudio.dmg" | tail -1 | cut -f3)
DEST=/Applications; [ -w "$DEST" ] || DEST="$HOME/Applications"; mkdir -p "$DEST"
rm -rf "$DEST/FreeMDStudio.app"
ditto "$MNT/FreeMDStudio.app" "$DEST/FreeMDStudio.app"
hdiutil detach -quiet "$MNT"; rm -rf "$TMP"
echo "FreeMDStudio installed in $DEST."
open "$DEST/FreeMDStudio.app"
