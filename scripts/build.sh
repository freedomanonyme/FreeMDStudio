#!/bin/zsh
# Builds build/FreeMDStudio.app (Apple Silicon + Intel), ad-hoc signed.
set -e
cd "${0:A:h}/.."
APP=build/FreeMDStudio.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
rm -rf build/FreeMDStudio.app build/FreeMDStudio-* && mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
for arch in arm64 x86_64; do
  swiftc -O -target $arch-apple-macos13 Sources/*.swift -o build/FreeMDStudio-$arch \
    -framework Cocoa -framework WebKit 2>&1 | grep -v "ld: warning" || true
done
lipo -create build/FreeMDStudio-arm64 build/FreeMDStudio-x86_64 -output $APP/Contents/MacOS/FreeMDStudio
cp Info.plist $APP/Contents/
cp -R Resources/viewer.html Resources/app.js Resources/web Resources/AppIcon.icns Resources/MarkdownDocument.icns $APP/Contents/Resources/
# Sign with the project's stable certificate when available (keeps users' permissions across updates);
# otherwise ad-hoc, which is fine for local builds.
KC="$HOME/Library/Keychains/freemdstudio-signing.keychain-db"
if [ -f "$KC" ] && [ -f "$HOME/.config/freemdstudio/keychain-password" ]; then
  security unlock-keychain -p "$(cat "$HOME/.config/freemdstudio/keychain-password")" "$KC"
  codesign --force --deep --keychain "$KC" -s "FreeMDStudio Developer" $APP
else
  codesign --force --deep -s - $APP
fi
echo "Built $APP ($VERSION)"
