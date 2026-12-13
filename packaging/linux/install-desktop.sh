#!/usr/bin/env bash
set -euo pipefail

APP_ID="io.github.canxin121.thudo"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
DESKTOP_DIR="${XDG_DATA_HOME}/applications"
ICON_DIR="${XDG_DATA_HOME}/icons/hicolor/512x512/apps"
BIN_DIR="${HOME}/.local/bin"

DESKTOP_TARGET="${DESKTOP_DIR}/${APP_ID}.desktop"
ICON_TARGET="${ICON_DIR}/thudo.png"
BIN_TARGET="${BIN_DIR}/thudo"

refresh_caches() {
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "${DESKTOP_DIR}" >/dev/null 2>&1 || true
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t "${XDG_DATA_HOME}/icons/hicolor" >/dev/null 2>&1 || true
  fi
}

if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" ]]; then
  rm -f "${DESKTOP_TARGET}" "${ICON_TARGET}" "${BIN_TARGET}"
  refresh_caches
  echo "Uninstalled THUdo desktop integration."
  exit 0
fi

if [[ ! -x "${SCRIPT_DIR}/thudo" ]]; then
  echo "Error: '${SCRIPT_DIR}/thudo' not found or not executable." >&2
  exit 1
fi

mkdir -p "${DESKTOP_DIR}" "${ICON_DIR}" "${BIN_DIR}"

if [[ -f "${SCRIPT_DIR}/app_icon.png" ]]; then
  cp -f "${SCRIPT_DIR}/app_icon.png" "${ICON_TARGET}"
  chmod 0644 "${ICON_TARGET}"
fi

# Escape path for Exec line in .desktop file
ESCAPED_EXEC="${SCRIPT_DIR}/thudo"
ESCAPED_EXEC="${ESCAPED_EXEC//\\/\\\\}"
ESCAPED_EXEC="${ESCAPED_EXEC//\"/\\\"}"

if [[ -f "${SCRIPT_DIR}/thudo.desktop" ]]; then
  sed -e "s|^Exec=.*|Exec=\"${ESCAPED_EXEC}\" %u|" \
      -e "s|^Icon=.*|Icon=thudo|" \
      "${SCRIPT_DIR}/thudo.desktop" > "${DESKTOP_TARGET}"
else
  cat > "${DESKTOP_TARGET}" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=THUdo
GenericName=Tsinghua Campus Companion
Comment=Your Tsinghua campus day, powered by Flutter and Rust
Exec="${ESCAPED_EXEC}" %u
Icon=thudo
Terminal=false
Categories=Education;Utility;
StartupNotify=true
StartupWMClass=${APP_ID}
EOF
fi
chmod 0644 "${DESKTOP_TARGET}"

ln -sfn "${SCRIPT_DIR}/thudo" "${BIN_TARGET}"
refresh_caches

echo "Installed THUdo desktop entry:"
echo "  Desktop file: ${DESKTOP_TARGET}"
echo "  Icon:         ${ICON_TARGET}"
echo "  Symlink:      ${BIN_TARGET} -> ${SCRIPT_DIR}/thudo"
echo "Run './install-desktop.sh --uninstall' to remove."
