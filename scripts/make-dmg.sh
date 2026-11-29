#!/bin/zsh
# Builds the app, then dist/FreeMDStudio-<version>.dmg (needs: python3; installs dmgbuild in build/.venv).
set -e
cd "${0:A:h}/.."
scripts/build.sh
scripts/test.sh || { echo "Tests en échec : pas de .dmg."; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
[ -x build/.venv/bin/dmgbuild ] || { python3 -m venv build/.venv && build/.venv/bin/pip install -q dmgbuild==1.6.1; }
mkdir -p dist
rm -f dist/FreeMDStudio-$VERSION.dmg
build/.venv/bin/dmgbuild -s dmg/settings.py -D app=build/FreeMDStudio.app "FreeMDStudio" dist/FreeMDStudio-$VERSION.dmg
shasum -a 256 dist/FreeMDStudio-$VERSION.dmg
