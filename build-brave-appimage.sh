#!/usr/bin/env bash
# Brave Stable AppImage Builder (ByHannsMadrid)
# Copyright (c) 2026 Hanns Madrid (HannsMadrid)
# Homepage: https://dev-hanns.madrid.im | Contact: dev-hanns@madrid.im
# Licensed under the MIT License

set -euo pipefail

APP_NAME="Brave-Stable-ByHannsMadrid"
GITHUB_USER="HannsMadrid"
REPO_NAME="brave-appimage-builder"
WORK_DIR="$PWD/brave-build"
APPDIR="$WORK_DIR/$APP_NAME.AppDir"

echo "=== [1/5] Installing Dependencies & FUSE ==="
install_deps() {
    if command -v apt-get &> /dev/null; then
        sudo apt-get update
        sudo apt-get install -y curl wget jq unzip libfuse2t64 || sudo apt-get install -y curl wget jq unzip libfuse2
    elif command -v dnf &> /dev/null; then
        sudo dnf install -y curl wget jq unzip fuse fuse-libs
    elif command -v pacman &> /dev/null; then
        sudo pacman -Sy --noconfirm curl wget jq unzip fuse2
    else
        echo "Unsupported package manager. Ensure curl, wget, jq, unzip, and libfuse2 are installed."
    fi
}
install_deps

echo "=== [2/5] Configuring AppArmor Profile for Chromium/Brave Sandbox ==="
setup_apparmor() {
    if command -v apparmor_parser &> /dev/null && [ -d /etc/apparmor.d ]; then
        echo "Creating AppArmor profile to allow unprivileged user namespaces for Brave-Stable-ByHannsMadrid..."
        sudo tee /etc/apparmor.d/brave-appimage > /dev/null << 'EOF'
abi <abi/4.0>,
include <tunables/global>

profile brave-appimage /**/Brave-Stable-ByHannsMadrid*.AppImage flags=(unconfined) {
  userns,
  include if exists <local/brave-appimage>
}
EOF
        sudo apparmor_parser -r /etc/apparmor.d/brave-appimage || true
    fi
}
setup_apparmor

echo "=== [3/5] Fetching Latest Brave Stable Release ==="
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/icons/hicolor/256x256/apps" "$APPDIR/usr/share/metainfo"
cd "$WORK_DIR"

LATEST_TAG=$(curl -s "https://api.github.com/repos/brave/brave-browser/releases/latest" | jq -r '.tag_name')
VERSION="${LATEST_TAG#v}"

if [ -z "$VERSION" ] || [ "$VERSION" == "null" ]; then
    echo "Error: Could not find a Brave Stable release tag on GitHub."
    exit 1
fi

ZIP_URL="https://github.com/brave/brave-browser/releases/download/${LATEST_TAG}/brave-browser-${VERSION}-linux-amd64.zip"

echo "Downloading Brave Stable v${VERSION}..."
wget -q --show-progress "$ZIP_URL" -O brave.zip
unzip -q brave.zip -d "$APPDIR/usr/bin/"
rm brave.zip

echo "=== [4/5] Configuring Persistence (.config), AppStream Metadata & Wrapper ==="
cp "$APPDIR/usr/bin/product_logo_256.png" "$APPDIR/brave.png"
cp "$APPDIR/usr/bin/product_logo_256.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/brave.png"

# Desktop Entry with Full Author, Brand, Channel, and URL Metadata
cat > "$APPDIR/brave.desktop" << EOF
[Desktop Entry]
Version=1.0
Name=Brave Browser Stable (Unofficial ByHannsMadrid)
GenericName=Web Browser (Stable)
Comment=Unofficial Brave Browser Stable AppImage packaged ByHannsMadrid (https://dev-hanns.madrid.im)
Exec=brave-browser %U
StartupNotify=true
Terminal=false
Icon=brave
Type=Application
Categories=Network;WebBrowser;
MimeType=text/html;text/xml;application/xhtml+xml;x-scheme-handler/http;x-scheme-handler/https;
X-AppImage-Version=${VERSION}
X-AppImage-Author=Hanns Madrid (ByHannsMadrid)
X-AppImage-Homepage=https://dev-hanns.madrid.im
X-AppImage-Contact=dev-hanns@madrid.im
X-AppImage-Channel=Stable
EOF

# AppStream Metainfo XML (Shows in GNOME Software, KDE Discover, and AppImage inspectors)
cat > "$APPDIR/usr/share/metainfo/im.madrid.dev_hanns.brave.appdata.xml" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>im.madrid.dev_hanns.brave</id>
  <metadata_license>MIT</metadata_license>
  <project_license>MPL-2.0</project_license>
  <name>Brave Browser Stable (Unofficial ByHannsMadrid)</name>
  <summary>Unofficial Brave Browser Stable AppImage (ByHannsMadrid)</summary>
  <description>
    <p>Portable AppImage build of Brave Browser (Stable channel) packaged and maintained by Hanns Madrid (ByHannsMadrid).</p>
    <p>Includes isolated portable profile persistence (.config) and AppArmor sandbox support.</p>
  </description>
  <url type="homepage">https://dev-hanns.madrid.im</url>
  <url type="bugtracker">https://github.com/HannsMadrid/brave-appimage-builder/issues</url>
  <developer id="im.madrid.dev-hanns">
    <name>Hanns Madrid (ByHannsMadrid)</name>
  </developer>
  <update_contact>dev-hanns@madrid.im</update_contact>
  <releases>
    <release version="${VERSION}" date="$(date +%Y-%m-%d)" />
  </releases>
</component>
EOF

cat > "$APPDIR/AppRun" << 'EOF'
#!/usr/bin/env bash
HERE="$(dirname "$(readlink -f "${0}")")"

# Portable Persistence: Store bookmarks, extensions, and settings next to the AppImage
if [ -n "$APPIMAGE" ]; then
    PORTABLE_CONFIG="$(dirname "$APPIMAGE")/$(basename "$APPIMAGE").config"
else
    PORTABLE_CONFIG="$HERE/brave.config"
fi
mkdir -p "$PORTABLE_CONFIG"

# Info Flag (--about-builder)
if [[ "${1:-}" == "--about-builder" ]]; then
    echo "Package: Brave-Stable-ByHannsMadrid"
    echo "Channel: Stable"
    echo "Maintainer: Hanns Madrid (ByHannsMadrid)"
    echo "Homepage: https://dev-hanns.madrid.im"
    echo "Repository: https://github.com/HannsMadrid/brave-appimage-builder"
    echo "Contact: dev-hanns@madrid.im"
    exit 0
fi

# Manual Update Flag (--update-appimage)
if [[ "${1:-}" == "--update-appimage" ]]; then
    echo "Checking for Brave Stable (ByHannsMadrid) updates..."
    if command -v appimageupdatetool &> /dev/null; then
        appimageupdatetool "$APPIMAGE"
        exit 0
    else
        echo "appimageupdatetool not found. Re-run update.sh or build-brave-appimage.sh to pull the newest release."
        exit 1
    fi
fi

# Launch Brave using the isolated portable config directory
exec "$HERE/usr/bin/brave-browser" --user-data-dir="$PORTABLE_CONFIG" "$@"
EOF
chmod +x "$APPDIR/AppRun"

echo "=== [5/5] Packaging AppImage ==="
wget -q "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage" -O appimagetool
chmod +x appimagetool

UPDATE_INFO="gh-releases-zsync|${GITHUB_USER}|${REPO_NAME}|latest|${APP_NAME}-*-x86_64.AppImage.zsync"

ARCH=x86_64 ./appimagetool --appimage-extract-and-run -u "$UPDATE_INFO" "$APPDIR" "$PWD/${APP_NAME}-${VERSION}-x86_64.AppImage"

echo "Build complete: $WORK_DIR/${APP_NAME}-${VERSION}-x86_64.AppImage"
echo "Bookmarks and profile data will automatically persist in ${APP_NAME}-${VERSION}-x86_64.AppImage.config"
