#!/bin/zsh
# Builds Brio.app, Brio.zip (the updater's archive) and Brio.dmg (the installer) into ./build.noindex (".noindex" keeps Spotlight from listing build copies).
# Set CODESIGN_IDENTITY to sign with your Developer ID; otherwise the app is signed ad hoc with a designated
# requirement pinned to its identifier.
#
# The bundle is assembled and signed outside the project: on a Desktop synced by iCloud, File Provider can add Finder
# attributes at any moment, which makes codesign refuse the bundle.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
BUILD="$ROOT/build.noindex"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/brio-build.XXXXXX")"
APP="$STAGE/Brio.app"
trap 'rm -rf "$STAGE"' EXIT
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
ID="app.brio.Brio"

# GitHub "owner/repo" the app checks for updates: UPDATE_REPOSITORY, else the git remote.
if [[ -z "${UPDATE_REPOSITORY:-}" ]]; then
  REMOTE="$(git -C "$ROOT" remote get-url origin 2>/dev/null || true)"
  UPDATE_REPOSITORY="$(sed -E 's#^(https://github\.com/|git@github\.com:)##; s#\.git$##' <<< "$REMOTE")"
  [[ "$UPDATE_REPOSITORY" == */* && "$REMOTE" == *github.com* ]] || UPDATE_REPOSITORY=""
fi

swift build -c release
BIN="$(swift build -c release --show-bin-path)"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Brio" "$APP/Contents/MacOS/Brio"

ICON_WORK="$STAGE/icon"
mkdir -p "$ICON_WORK/Brio.iconset"
swift "$ROOT/Scripts/make-icon.swift" "$ICON_WORK/icon.png"
for s in 16 32 128 256 512; do
  sips -z $s $s "$ICON_WORK/icon.png" --out "$ICON_WORK/Brio.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$ICON_WORK/icon.png" --out "$ICON_WORK/Brio.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICON_WORK/Brio.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Brio</string>
  <key>CFBundleDisplayName</key><string>Brio</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleExecutable</key><string>Brio</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleDevelopmentRegion</key><string>fr</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>BrioUpdateRepository</key><string>$UPDATE_REPOSITORY</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>$ID</string>
      <key>CFBundleURLSchemes</key><array><string>brio</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

xattr -cr "$APP"
if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
  codesign --force --options runtime --sign "$CODESIGN_IDENTITY" "$APP"
else
  codesign --force --sign - --requirements "=designated => identifier \"$ID\"" "$APP"
fi
codesign --verify --deep --strict -R="identifier \"$ID\"" "$APP"

mkdir -p "$BUILD"
rm -rf "$BUILD/Brio.app" "$BUILD/Brio.zip" "$BUILD/Brio.dmg"
ditto -c -k --keepParent "$APP" "$BUILD/Brio.zip"
ditto "$APP" "$BUILD/Brio.app"
# The disk image people download: a window with Brio and a shortcut to Applications to drag it onto.
[[ -n "${SKIP_DMG:-}" ]] || "$ROOT/Scripts/make-dmg.sh" "$APP" "$BUILD/Brio.dmg"
echo "Built $BUILD/Brio.app (version $VERSION${UPDATE_REPOSITORY:+, updates from $UPDATE_REPOSITORY})"
