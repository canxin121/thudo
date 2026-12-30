#!/usr/bin/env bash
set -euo pipefail

# Package THUdo.app for macOS distribution:
# - Accepts optional --arch (arm64 / x64 / universal) or auto-detects via `lipo -info`
# - Verifies built binaries match the target architecture and thins any universal
#   Mach-O binaries/frameworks inside the .app bundle for single-arch builds
# - Applies Developer ID signing (if secrets are configured) or ad-hoc signing
# - Produces a portable ZIP preserving symlinks/permissions
# - Produces a compressed UDZO DMG with an /Applications symlink
# - Optionally notarizes and staples the DMG when Apple credentials are set

APP_NAME="THUdo"
APP_PATH="build/macos/Build/Products/Release/${APP_NAME}.app"
VERSION=""
OUT_DIR="dist"
REQUESTED_ARCH=""

usage() {
  cat <<EOF
Usage: $(basename "$0") --version <version> [options]

Options:
  --app <path>        Path to built .app bundle (default: ${APP_PATH})
  --version <ver>     Release version string without leading 'v' (required)
  --arch <arch>       Target architecture: arm64, x64 (or x86_64), or universal
                      (default: auto-detected from main executable via lipo)
  --out-dir <dir>     Output directory for DMG and ZIP (default: ${OUT_DIR})
  --app-name <name>   Application / volume name (default: ${APP_NAME})
  -h, --help          Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --app)
      APP_PATH="$2"
      shift 2
      ;;
    --version)
      VERSION="$2"
      shift 2
      ;;
    --arch)
      REQUESTED_ARCH="$2"
      shift 2
      ;;
    --out-dir)
      OUT_DIR="$2"
      shift 2
      ;;
    --app-name)
      APP_NAME="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ -z "$VERSION" ]; then
  echo "Error: --version is required." >&2
  usage >&2
  exit 1
fi

if [ -n "$REQUESTED_ARCH" ]; then
  case "$REQUESTED_ARCH" in
    arm64|aarch64)
      REQUESTED_ARCH="arm64"
      ;;
    x64|x86_64|amd64)
      REQUESTED_ARCH="x64"
      ;;
    universal)
      REQUESTED_ARCH="universal"
      ;;
    *)
      echo "Error: Unsupported --arch value '${REQUESTED_ARCH}' (expected arm64, x64, x86_64, or universal)." >&2
      exit 1
      ;;
  esac
fi

VERSION="${VERSION#v}"

if [ ! -d "$APP_PATH" ]; then
  echo "Error: App bundle not found at: $APP_PATH" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

WORK_DIR="$(mktemp -d)"
KEYCHAIN_PATH=""

cleanup() {
  if [ -n "$KEYCHAIN_PATH" ] && [ -f "$KEYCHAIN_PATH" ]; then
    security delete-keychain "$KEYCHAIN_PATH" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

# Locate the main executable inside the .app bundle
EXECUTABLE_NAME=""
if [ -x /usr/libexec/PlistBuddy ] && [ -f "${APP_PATH}/Contents/Info.plist" ]; then
  EXECUTABLE_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "${APP_PATH}/Contents/Info.plist" 2>/dev/null || true)"
fi
EXECUTABLE_NAME="${EXECUTABLE_NAME:-$APP_NAME}"
BIN_PATH="${APP_PATH}/Contents/MacOS/${EXECUTABLE_NAME}"

if [ ! -f "$BIN_PATH" ]; then
  echo "Error: Main executable not found at: $BIN_PATH" >&2
  exit 1
fi

# Detect architecture(s) via lipo -info / lipo -archs
LIPO_INFO="$(lipo -info "$BIN_PATH")"
BIN_ARCHS="$(lipo -archs "$BIN_PATH")"
echo "Binary architectures: ${LIPO_INFO}"

if [[ " ${BIN_ARCHS} " == *" arm64 "* && " ${BIN_ARCHS} " == *" x86_64 "* ]]; then
  DETECTED_ARCH="universal"
elif [[ " ${BIN_ARCHS} " == *" arm64 "* ]]; then
  DETECTED_ARCH="arm64"
elif [[ " ${BIN_ARCHS} " == *" x86_64 "* ]]; then
  DETECTED_ARCH="x64"
else
  echo "Error: Unsupported binary architecture(s): ${BIN_ARCHS}" >&2
  exit 1
fi

if [ -n "$REQUESTED_ARCH" ]; then
  ARCH="$REQUESTED_ARCH"
else
  ARCH="$DETECTED_ARCH"
fi
echo "Resolved macOS package arch: ${ARCH} (detected: ${DETECTED_ARCH})"

# Verify architecture compatibility and thin universal Mach-O binaries for single-arch builds
if [ "$ARCH" = "universal" ]; then
  if [ "$DETECTED_ARCH" != "universal" ]; then
    echo "Error: Requested universal package, but main executable only has: ${BIN_ARCHS}" >&2
    exit 1
  fi
else
  if [ "$ARCH" = "arm64" ]; then
    TARGET_LIPO_ARCH="arm64"
  else
    TARGET_LIPO_ARCH="x86_64"
  fi

  if [[ " ${BIN_ARCHS} " != *" ${TARGET_LIPO_ARCH} "* ]]; then
    echo "Error: Requested arch '${ARCH}' (${TARGET_LIPO_ARCH}), but main executable only has: ${BIN_ARCHS}" >&2
    exit 1
  fi

  echo "Verifying and thinning Mach-O binaries in ${APP_PATH} to ${TARGET_LIPO_ARCH}..."
  THINNED_COUNT=0
  VERIFIED_COUNT=0
  while IFS= read -r -d '' file; do
    FILE_ARCHS="$(lipo -archs "$file" 2>/dev/null || true)"
    if [ -z "$FILE_ARCHS" ]; then
      continue
    fi
    # Normalize whitespace
    FILE_ARCHS="$(echo "$FILE_ARCHS" | xargs)"
    if [[ " ${FILE_ARCHS} " != *" ${TARGET_LIPO_ARCH} "* ]]; then
      echo "Error: Mach-O binary '${file}' has architecture(s) '${FILE_ARCHS}', missing required '${TARGET_LIPO_ARCH}'." >&2
      exit 1
    fi
    if [ "$FILE_ARCHS" != "$TARGET_LIPO_ARCH" ]; then
      ORIG_MODE="$(stat -f '%Lp' "$file")"
      THIN_TMP="${file}.thin"
      lipo "$file" -thin "$TARGET_LIPO_ARCH" -output "$THIN_TMP"
      chmod "$ORIG_MODE" "$THIN_TMP"
      mv -f "$THIN_TMP" "$file"
      THINNED_COUNT=$((THINNED_COUNT + 1))
    fi
    VERIFIED_COUNT=$((VERIFIED_COUNT + 1))
  done < <(find "$APP_PATH" -type f -print0)

  echo "Mach-O check complete: verified ${VERIFIED_COUNT} binary/binaries, thinned ${THINNED_COUNT} universal binary/binaries to ${TARGET_LIPO_ARCH}."

  FINAL_BIN_ARCHS="$(lipo -archs "$BIN_PATH" | xargs)"
  if [ "$FINAL_BIN_ARCHS" != "$TARGET_LIPO_ARCH" ]; then
    echo "Error: Final executable '${BIN_PATH}' has architecture(s) '${FINAL_BIN_ARCHS}', expected '${TARGET_LIPO_ARCH}'." >&2
    exit 1
  fi
  echo "Final main executable: $(lipo -info "$BIN_PATH")"
fi

# Verify WidgetKit extension is embedded before signing/packaging
WIDGET_APPEX="${APP_PATH}/Contents/PlugIns/ThudoWidgets.appex"
if [ ! -d "$WIDGET_APPEX" ] || [ ! -f "${WIDGET_APPEX}/Contents/Info.plist" ]; then
  echo "Error: Expected embedded WidgetKit extension not found at: ${WIDGET_APPEX}" >&2
  exit 1
fi
if [ -x /usr/libexec/PlistBuddy ]; then
  EXT_POINT="$(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "${WIDGET_APPEX}/Contents/Info.plist" 2>/dev/null || true)"
  if [ "$EXT_POINT" != "com.apple.widgetkit-extension" ]; then
    echo "Error: Unexpected NSExtensionPointIdentifier in ${WIDGET_APPEX}: '${EXT_POINT}'" >&2
    exit 1
  fi
fi
echo "Verified embedded WidgetKit extension: ${WIDGET_APPEX}"

# Helper for inside-out signing (avoids deprecated `codesign --deep` which can
# clobber nested .appex entitlements and break macOS WidgetKit registration).
sign_bundle_inside_out() {
  local identity="$1"
  local use_runtime="$2"
  local extra_flags=()
  if [ "$use_runtime" = "true" ]; then
    extra_flags+=(--options runtime --timestamp)
  fi

  # 1. Sign nested frameworks and dylibs inside Contents/Frameworks
  if [ -d "${APP_PATH}/Contents/Frameworks" ]; then
    while IFS= read -r -d '' item; do
      codesign --force ${extra_flags[@]+"${extra_flags[@]}"} --sign "$identity" "$item"
    done < <(find "${APP_PATH}/Contents/Frameworks" -maxdepth 2 \( -name "*.dylib" -o -name "*.framework" \) -print0)
  fi

  # 2. Sign embedded App Extensions (.appex) preserving their sandbox entitlements
  if [ -d "${APP_PATH}/Contents/PlugIns" ]; then
    while IFS= read -r -d '' appex; do
      codesign --force ${extra_flags[@]+"${extra_flags[@]}"} \
        --preserve-metadata=entitlements \
        --sign "$identity" \
        "$appex"
    done < <(find "${APP_PATH}/Contents/PlugIns" -maxdepth 1 -name "*.appex" -print0)
  fi

  # 3. Sign the outer .app bundle preserving its entitlements
  codesign --force ${extra_flags[@]+"${extra_flags[@]}"} \
    --preserve-metadata=entitlements \
    --sign "$identity" \
    "$APP_PATH"
}

# Regression guard: macOS Sequoia+ rejects non-TeamID-prefixed App Group
# entitlements (`group.*`) on ad-hoc / unsigned bundles, which triggers a
# tccd -> chronod `appAuthChanged-immediate-free` infinite widget reload storm.
verify_safe_macos_entitlements() {
  local target="$1"
  local ent_xml
  ent_xml="$(codesign -d --entitlements :- "$target" 2>/dev/null || true)"
  if echo "$ent_xml" | grep -q "com.apple.security.application-groups"; then
    if [ "$HAS_DEV_SIGNING" != "true" ] || echo "$ent_xml" | grep -q "<string>group\."; then
      echo "Error: Unsafe com.apple.security.application-groups entitlement detected in ${target}." >&2
      echo "macOS widgets must use the shared file store without non-TeamID App Groups to prevent tccd/chronod reload loops." >&2
      exit 1
    fi
  fi
}

# Code signing
HAS_DEV_SIGNING="false"
if [ -n "${MACOS_CERT_BASE64:-}" ] && [ -n "${MACOS_CERT_PASSWORD:-}" ] && [ -n "${MACOS_SIGNING_IDENTITY:-}" ]; then
  HAS_DEV_SIGNING="true"
  echo "Importing Developer ID certificate into temporary keychain..."

  CERT_PATH="${WORK_DIR}/certificate.p12"
  KEYCHAIN_PATH="${WORK_DIR}/build-signing.keychain-db"
  KEYCHAIN_PASS="$(openssl rand -base64 32)"

  echo "$MACOS_CERT_BASE64" | base64 --decode > "$CERT_PATH"

  security create-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN_PATH"
  security set-keychain-settings -lut 21600 "$KEYCHAIN_PATH"
  security unlock-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN_PATH"

  security import "$CERT_PATH" \
    -k "$KEYCHAIN_PATH" \
    -P "$MACOS_CERT_PASSWORD" \
    -T /usr/bin/codesign \
    -T /usr/bin/security

  security set-key-partition-list \
    -S apple-tool:,apple:,codesign: \
    -s -k "$KEYCHAIN_PASS" \
    "$KEYCHAIN_PATH"

  # Prepend temporary keychain to user search list while preserving existing ones
  EXISTING_KEYCHAINS=()
  while IFS= read -r kc; do
    kc="${kc#"${kc%%[![:space:]]*}"}"
    kc="${kc%\"}"
    kc="${kc#\"}"
    if [ -n "$kc" ]; then
      EXISTING_KEYCHAINS+=("$kc")
    fi
  done < <(security list-keychains -d user)

  security list-keychains -d user -s "$KEYCHAIN_PATH" ${EXISTING_KEYCHAINS[@]+"${EXISTING_KEYCHAINS[@]}"}

  echo "Signing ${APP_PATH} (inside-out) with Developer ID identity..."
  sign_bundle_inside_out "$MACOS_SIGNING_IDENTITY" "true"

  verify_safe_macos_entitlements "$WIDGET_APPEX"
  verify_safe_macos_entitlements "$APP_PATH"
  codesign --verify --strict --verbose=2 "$WIDGET_APPEX"
  codesign --verify --deep --strict --verbose=2 "$APP_PATH"
else
  echo "Developer ID secrets not configured; applying inside-out ad-hoc signature..."
  sign_bundle_inside_out "-" "false"

  verify_safe_macos_entitlements "$WIDGET_APPEX"
  verify_safe_macos_entitlements "$APP_PATH"
  codesign --verify --strict "$WIDGET_APPEX"
  codesign --verify --deep --strict "$APP_PATH"
fi

# Package portable ZIP (preserving symlinks, resource forks, and permissions)
ZIP_PATH="${OUT_DIR}/${APP_NAME}-${VERSION}-macos-${ARCH}.zip"
rm -f "$ZIP_PATH"
echo "Creating portable ZIP: ${ZIP_PATH}"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"

# Package clean DMG with /Applications symlink
DMG_PATH="${OUT_DIR}/${APP_NAME}-${VERSION}-macos-${ARCH}.dmg"
STAGING_DIR="${WORK_DIR}/dmg-staging"
mkdir -p "$STAGING_DIR"

ditto "$APP_PATH" "${STAGING_DIR}/$(basename "$APP_PATH")"
ln -s /Applications "${STAGING_DIR}/Applications"

rm -f "$DMG_PATH"
echo "Creating DMG: ${DMG_PATH}"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

# Sign and optionally notarize DMG when Developer ID credentials are configured
if [ "$HAS_DEV_SIGNING" = "true" ]; then
  echo "Signing DMG with Developer ID identity..."
  codesign --force --timestamp --sign "$MACOS_SIGNING_IDENTITY" "$DMG_PATH"

  if [ -n "${APPLE_ID:-}" ] && [ -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ] && [ -n "${APPLE_TEAM_ID:-}" ]; then
    echo "Submitting DMG for Apple notarization..."
    xcrun notarytool submit "$DMG_PATH" \
      --apple-id "$APPLE_ID" \
      --password "$APPLE_APP_SPECIFIC_PASSWORD" \
      --team-id "$APPLE_TEAM_ID" \
      --wait

    echo "Stapling notarization ticket to DMG..."
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
  else
    echo "Notarization secrets not configured; skipping notarization."
  fi
fi

echo "macOS packaging complete:"
ls -lh "$DMG_PATH" "$ZIP_PATH"
