#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  package-ios.sh --app <path/to/Runner.app> --output <path/to/output.ipa>
  package-ios.sh --version <version> [--app <path/to/Runner.app>] [--output-dir <dir>]

Packages an unsigned iOS .app bundle into a clean .ipa archive (Payload/Runner.app)
without macOS resource forks or Finder metadata.
EOF
}

APP_PATH="build/ios/iphoneos/Runner.app"
OUTPUT_PATH=""
OUTPUT_DIR="dist"
VERSION=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app)
      APP_PATH="${2:-}"
      shift 2
      ;;
    --output)
      OUTPUT_PATH="${2:-}"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="${2:-}"
      shift 2
      ;;
    --version)
      VERSION="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$OUTPUT_PATH" ]]; then
  if [[ -z "$VERSION" ]]; then
    echo "Error: either --output or --version must be specified." >&2
    usage >&2
    exit 2
  fi
  OUTPUT_PATH="${OUTPUT_DIR}/THUdo-${VERSION}-ios-arm64-unsigned.ipa"
fi

if [[ ! -d "$APP_PATH" ]]; then
  echo "Error: iOS app bundle not found at: $APP_PATH" >&2
  exit 1
fi

if [[ ! -f "${APP_PATH}/Info.plist" ]]; then
  echo "Error: Info.plist not found inside app bundle: ${APP_PATH}" >&2
  exit 1
fi

APP_NAME="$(basename "$APP_PATH")"
OUTPUT_PARENT="$(dirname "$OUTPUT_PATH")"
mkdir -p "$OUTPUT_PARENT"
ABS_OUTPUT="$(cd "$OUTPUT_PARENT" && pwd)/$(basename "$OUTPUT_PATH")"

STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/thudo-ipa.XXXXXX")"
cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

mkdir -p "${STAGE_DIR}/Payload"
cp -R "$APP_PATH" "${STAGE_DIR}/Payload/${APP_NAME}"

# Strip macOS Finder metadata, resource forks, and extended attributes
find "${STAGE_DIR}/Payload" \( -name '.DS_Store' -o -name '._*' \) -delete
if command -v xattr >/dev/null 2>&1; then
  xattr -cr "${STAGE_DIR}/Payload" 2>/dev/null || true
fi

rm -f "$ABS_OUTPUT"

export COPYFILE_DISABLE=1
(
  cd "$STAGE_DIR"
  zip -qry -X "$ABS_OUTPUT" Payload -x '*.DS_Store' '*__MACOSX*' '*/._*'
)

if [[ ! -s "$ABS_OUTPUT" ]]; then
  echo "Error: failed to create non-empty IPA at: $ABS_OUTPUT" >&2
  exit 1
fi

# Verify archive integrity and expected Payload layout (including embedded WidgetKit extension)
unzip -tq "$ABS_OUTPUT" >/dev/null
if ! unzip -Z1 "$ABS_OUTPUT" | grep -qx "Payload/${APP_NAME}/Info.plist"; then
  echo "Error: generated IPA is missing Payload/${APP_NAME}/Info.plist" >&2
  exit 1
fi
if ! unzip -Z1 "$ABS_OUTPUT" | grep -qx "Payload/${APP_NAME}/PlugIns/ThudoWidgets.appex/Info.plist"; then
  echo "Error: generated IPA is missing embedded WidgetKit extension Payload/${APP_NAME}/PlugIns/ThudoWidgets.appex/Info.plist" >&2
  exit 1
fi

echo "Packaged unsigned IPA: $ABS_OUTPUT ($(du -h "$ABS_OUTPUT" | awk '{print $1}'))"
