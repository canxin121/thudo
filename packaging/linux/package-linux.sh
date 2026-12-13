#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

VERSION="${VERSION:-}"
ARCH="${ARCH:-}"
BUNDLE_DIR="${BUNDLE_DIR:-}"
OUT_DIR="${OUT_DIR:-${REPO_ROOT}/dist}"
RELEASE="${RELEASE:-1}"
ICON_PATH="${ICON_PATH:-${REPO_ROOT}/assets/icon/app_icon.png}"

usage() {
  cat <<'EOF'
Usage: package-linux.sh --version <version> --arch <x64|arm64> [options]

Options:
  --version <ver>      Package version (e.g. 0.1.0 or 0.1.0-beta.1)
  --arch <x64|arm64>   Target Linux architecture
  --bundle-dir <path>  Path to Flutter Linux release bundle directory
  --out-dir <path>     Output directory for packaged artifacts (default: <repo>/dist)
  --release <num>      Package release/build number (default: 1)
  --icon <path>        Path to app icon PNG (default: <repo>/assets/icon/app_icon.png)
  -h, --help           Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      VERSION="$2"
      shift 2
      ;;
    --arch)
      ARCH="$2"
      shift 2
      ;;
    --bundle-dir)
      BUNDLE_DIR="$2"
      shift 2
      ;;
    --out-dir)
      OUT_DIR="$2"
      shift 2
      ;;
    --release)
      RELEASE="$2"
      shift 2
      ;;
    --icon)
      ICON_PATH="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "${VERSION}" || -z "${ARCH}" ]]; then
  echo "Error: --version and --arch are required." >&2
  usage >&2
  exit 1
fi

VERSION="${VERSION#v}"

case "${ARCH}" in
  x64|x86_64|amd64)
    ARCH="x64"
    NFPM_ARCH="amd64"
    APPIMAGE_ARCH="x86_64"
    ;;
  arm64|aarch64)
    ARCH="arm64"
    NFPM_ARCH="arm64"
    APPIMAGE_ARCH="aarch64"
    ;;
  *)
    echo "Error: unsupported architecture '${ARCH}' (expected x64 or arm64)." >&2
    exit 1
    ;;
esac

if [[ -z "${BUNDLE_DIR}" ]]; then
  BUNDLE_DIR="${REPO_ROOT}/build/linux/${ARCH}/release/bundle"
fi

if [[ ! -d "${BUNDLE_DIR}" || ! -f "${BUNDLE_DIR}/thudo" ]]; then
  echo "Error: Flutter Linux bundle not found at '${BUNDLE_DIR}'." >&2
  exit 1
fi

if [[ ! -f "${ICON_PATH}" ]]; then
  echo "Error: App icon not found at '${ICON_PATH}'." >&2
  exit 1
fi

for tool in nfpm appimagetool tar python3; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "Error: required tool '${tool}' not found in PATH." >&2
    exit 1
  fi
done

chmod +x "${BUNDLE_DIR}/thudo"

if command -v desktop-file-validate >/dev/null 2>&1; then
  desktop-file-validate "${SCRIPT_DIR}/thudo.desktop"
fi

mkdir -p "${OUT_DIR}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

BASE_NAME="THUdo-${VERSION}-linux-${ARCH}"

export VERSION
export RELEASE
export NFPM_ARCH
export BUNDLE_DIR
export PACKAGING_DIR="${SCRIPT_DIR}"
export ICON_PATH

NFPM_CONFIG="${WORK_DIR}/nfpm.rendered.yaml"
python3 - "${SCRIPT_DIR}/nfpm.yaml" "${NFPM_CONFIG}" <<'PY'
import os, sys
src, dst = sys.argv[1], sys.argv[2]
text = open(src, encoding="utf-8").read()
for k in ("VERSION", "RELEASE", "NFPM_ARCH", "BUNDLE_DIR", "PACKAGING_DIR", "ICON_PATH"):
    text = text.replace(f"${{{k}}}", os.environ[k])
with open(dst, "w", encoding="utf-8") as fh:
    fh.write(text)
PY

echo "==> Packaging ${BASE_NAME} from ${BUNDLE_DIR}"

echo "==> [1/5] Building .deb package"
nfpm pkg \
  --config "${NFPM_CONFIG}" \
  --packager deb \
  --target "${OUT_DIR}/${BASE_NAME}.deb"

echo "==> [2/5] Building .rpm package"
nfpm pkg \
  --config "${NFPM_CONFIG}" \
  --packager rpm \
  --target "${OUT_DIR}/${BASE_NAME}.rpm"

echo "==> [3/5] Building Arch Linux .pkg.tar.zst package"
nfpm pkg \
  --config "${NFPM_CONFIG}" \
  --packager archlinux \
  --target "${OUT_DIR}/${BASE_NAME}.pkg.tar.zst"

echo "==> [4/5] Building .AppImage"
APPDIR="${WORK_DIR}/AppDir"
mkdir -p \
  "${APPDIR}/usr/bin" \
  "${APPDIR}/usr/share/applications" \
  "${APPDIR}/usr/share/icons/hicolor/512x512/apps"

cp -a "${BUNDLE_DIR}/." "${APPDIR}/usr/bin/"
chmod +x "${APPDIR}/usr/bin/thudo"

cat > "${APPDIR}/AppRun" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
HERE="$(dirname "$(readlink -f "${0}")")"
export LD_LIBRARY_PATH="${HERE}/usr/bin/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
export XDG_DATA_DIRS="${HERE}/usr/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
exec "${HERE}/usr/bin/thudo" "$@"
EOF
chmod +x "${APPDIR}/AppRun"

sed 's|^Exec=.*|Exec=thudo %u|' "${SCRIPT_DIR}/thudo.desktop" \
  > "${APPDIR}/io.github.canxin121.thudo.desktop"
cp -f "${APPDIR}/io.github.canxin121.thudo.desktop" \
  "${APPDIR}/usr/share/applications/io.github.canxin121.thudo.desktop"

cp -f "${ICON_PATH}" "${APPDIR}/thudo.png"
ln -sf "thudo.png" "${APPDIR}/.DirIcon"
cp -f "${ICON_PATH}" "${APPDIR}/usr/share/icons/hicolor/512x512/apps/thudo.png"

APPIMAGE_EXTRACT_AND_RUN=1 ARCH="${APPIMAGE_ARCH}" \
  appimagetool --no-appstream "${APPDIR}" "${OUT_DIR}/${BASE_NAME}.AppImage"
chmod +x "${OUT_DIR}/${BASE_NAME}.AppImage"

echo "==> [5/5] Building portable .tar.gz archive"
TAR_STAGE="${WORK_DIR}/${BASE_NAME}"
mkdir -p "${TAR_STAGE}"
cp -a "${BUNDLE_DIR}/." "${TAR_STAGE}/"
cp -f "${SCRIPT_DIR}/thudo.desktop" "${TAR_STAGE}/thudo.desktop"
cp -f "${ICON_PATH}" "${TAR_STAGE}/app_icon.png"
cp -f "${SCRIPT_DIR}/install-desktop.sh" "${TAR_STAGE}/install-desktop.sh"
chmod +x "${TAR_STAGE}/thudo" "${TAR_STAGE}/install-desktop.sh"

cat > "${TAR_STAGE}/README.txt" <<EOF
THUdo ${VERSION} (Linux ${ARCH})
================================

Quick Start:
  1. Run directly from this directory:
       ./thudo

  2. Optional — register THUdo in your desktop application menu and ~/.local/bin:
       ./install-desktop.sh

  3. To remove desktop registration later:
       ./install-desktop.sh --uninstall

System Requirements:
  - GTK 3 (libgtk-3-0 / libgtk-3-0t64 / gtk3)
  - WebKitGTK 4.1 (libwebkit2gtk-4.1-0 / webkit2gtk4.1 / webkit2gtk-4.1)
  - XZ / liblzma (liblzma5 / xz-libs / xz)
EOF

tar -C "${WORK_DIR}" -czf "${OUT_DIR}/${BASE_NAME}.tar.gz" "${BASE_NAME}"

echo "==> Linux packaging complete:"
ls -lh "${OUT_DIR}/${BASE_NAME}."*
