#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

NO_INSTALL=false
for arg in "$@"; do
    case "$arg" in
        --no-install) NO_INSTALL=true ;;
    esac
done

# Auto-select compatible macOS SDK when CommandLineTools defaults to an SDK
# lacking the SwiftUIMacros plugin (e.g., MacOSX27.x CLT without full Xcode).
if [ -z "${SDKROOT:-}" ]; then
    DEFAULT_SDK="$(xcrun --show-sdk-path 2>/dev/null || true)"
    RESOLVED_SDK="$(cd "$DEFAULT_SDK" 2>/dev/null && pwd -P || echo "$DEFAULT_SDK")"
    if [[ "$RESOLVED_SDK" == *"/CommandLineTools/SDKs/MacOSX27"* ]] && [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
        export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
        echo "Using compatible CLT SDK: $SDKROOT"
    fi
fi

echo "Building Tachi (release)..."
# SwiftPM 6.4+ defaults to the swiftbuild build system, which can fail to
# initialize on some CLT/SDK combinations ("Unknown error parsing property
# list"). Fall back to the legacy native build system when that happens.
# Remove this fallback once swiftbuild works here, since native is deprecated.
if ! swift build -c release 2>&1; then
    echo "Default build system failed; retrying with --build-system native..."
    swift build -c release --build-system native 2>&1
fi

EXEC=".build/release/Tachi"
APP_BUNDLE="Tachi.app"
APP_DIR="$APP_BUNDLE/Contents/MacOS"
APP_RESOURCES="$APP_BUNDLE/Contents/Resources"
INSTALL_APP="/Applications/$APP_BUNDLE"
LEGACY_APP_BUNDLES=("Monolith.app")

rm -rf "$APP_BUNDLE"
for legacy_bundle in "${LEGACY_APP_BUNDLES[@]}"; do
    rm -rf "$legacy_bundle"
done
mkdir -p "$APP_DIR"
mkdir -p "$APP_RESOURCES"
cp -X "$EXEC" "$APP_DIR/"
cp -X Info.plist "$APP_BUNDLE/Contents/"
cp -X Resources/AppIcon.icns "$APP_RESOURCES/"
if [ -d Resources/Fonts ]; then
    mkdir -p "$APP_RESOURCES/Fonts"
    cp -X Resources/Fonts/* "$APP_RESOURCES/Fonts/"
fi

# Sign with Apple Developer ID when CODESIGN_IDENTITY is provided; otherwise ad-hoc sign.
if [ -n "${CODESIGN_IDENTITY:-}" ]; then
    echo "Signing with Developer ID: $CODESIGN_IDENTITY"
    codesign --force --options runtime --timestamp --sign "$CODESIGN_IDENTITY" --deep "$APP_BUNDLE"
    if [ -n "${NOTARY_PROFILE:-}" ]; then
        ZIP_PATH="${APP_BUNDLE}.zip"
        rm -f "$ZIP_PATH"
        ditto -c -k --keepParent "$APP_BUNDLE" "$ZIP_PATH"
        echo "Submitting for notarization (profile: $NOTARY_PROFILE)..."
        xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$APP_BUNDLE"
        rm -f "$ZIP_PATH"
    fi
else
    codesign --force --sign - --deep "$APP_BUNDLE"
fi

echo ""
echo "Build complete: $(pwd)/$APP_BUNDLE"

if [ "$NO_INSTALL" = false ]; then
    echo "Installing to $INSTALL_APP..."
    rm -rf "$INSTALL_APP"
    for legacy_bundle in "${LEGACY_APP_BUNDLES[@]}"; do
        rm -rf "/Applications/$legacy_bundle"
    done
    ditto --noextattr --noqtn "$APP_BUNDLE" "$INSTALL_APP"
    echo "Installed to: $INSTALL_APP"
    echo "Run with: open \"$INSTALL_APP\""
else
    echo "Skipped /Applications install (--no-install). Run with: open \"$(pwd)/$APP_BUNDLE\""
fi
