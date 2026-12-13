#!/usr/bin/env python3
"""Build the App bridge from the same ThuKit workspace as backend-check.

No Runtime is created and no account state is read by this packaging step.
"""
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from urllib.parse import unquote, urljoin, urlparse

ROOT = Path(__file__).resolve().parents[1]
LIBRARY_NAME = "libthudo_campus_runtime.dylib"


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def source_configuration():
    config = ROOT / ".dart_tool/package_config.json"
    package = next(item for item in json.loads(config.read_text())["packages"]
                   if item["name"] == "thukit")
    sdk = Path(unquote(urlparse(urljoin(config.as_uri(), package["rootUri"])).path)).resolve()
    if not (sdk / "rust/crates/thukit-app-bridge/Cargo.toml").is_file():
        raise RuntimeError(f"Resolved ThuKit package at {sdk} is missing rust/crates/thukit-app-bridge")
    bridge = sdk / "rust/crates/thukit-app-bridge"
    engine = sdk / "rust/crates/thukit-engine"
    manifest = (bridge / "Cargo.toml").read_text()
    source_path = re.search(r'^path\s*=\s*"([^"]+)"', manifest, re.M)
    if not source_path or (bridge / source_path[1]).resolve() != (engine / "src/lib.rs").resolve():
        raise RuntimeError("App bridge is not compiling the backend-check engine source")
    dart = (ROOT / "lib/src/rust/frb_generated.dart").read_text()
    rust = (bridge / "src/frb_generated.rs").read_text()
    dart_hash = re.search(r"rustContentHash\s*=>\s*(-?\d+)", dart)
    rust_hash = re.search(r"FLUTTER_RUST_BRIDGE_CODEGEN_CONTENT_HASH:\s*i32\s*=\s*(-?\d+)", rust)
    if not dart_hash or not rust_hash or dart_hash[1] != rust_hash[1]:
        raise RuntimeError("App Dart/Rust bridge differs; regenerate with flutter_rust_bridge_codegen generate")
    digest = hashlib.sha256()
    paths = sorted([*engine.rglob("*.rs"), bridge / "src/frb_generated.rs",
                    engine / "Cargo.toml", bridge / "Cargo.toml", sdk / "rust/Cargo.lock"])
    for path in paths:
        digest.update(str(path.relative_to(sdk)).encode())
        digest.update(b"\0")
        digest.update(path.read_bytes())
    provenance = {
        "source": "ThuKit workspace",
        "revision": (
            output("git", "-C", str(sdk), "rev-parse", "HEAD")
            if (sdk / ".git").exists()
            else sdk.name
        ),
        "engine_and_bridge_sha256": digest.hexdigest(),
        "bridge_content_hash": int(dart_hash[1]),
    }
    return sdk, provenance


def main():
    sdk, provenance = source_configuration()
    cargo = shutil.which("cargo") or str(Path.home() / ".cargo/bin/cargo")
    targets = {"arm64": "aarch64-apple-darwin", "x86_64": "x86_64-apple-darwin"}
    architectures = list(dict.fromkeys(os.environ["ARCHS"].split()))
    target_root = ROOT / "build/campus-runtime"
    libraries = []
    for architecture in architectures:
        target = targets[architecture]
        subprocess.run([cargo, "build", "--manifest-path", str(sdk / "rust/Cargo.toml"),
                        "-p", "thukit_app_bridge", "--lib", "--release", "--locked",
                        "--target", target, "--target-dir", str(target_root)],
                       check=True, stdout=subprocess.DEVNULL)
        libraries.append(target_root / target / "release" / LIBRARY_NAME)
    frameworks = Path(os.environ["TARGET_BUILD_DIR"]) / os.environ["FRAMEWORKS_FOLDER_PATH"]
    frameworks.mkdir(parents=True, exist_ok=True)
    library = frameworks / LIBRARY_NAME
    if len(libraries) == 1:
        shutil.copy2(libraries[0], library)
    else:
        subprocess.run(["lipo", "-create", *map(str, libraries), "-output", str(library)], check=True)
    subprocess.run(["install_name_tool", "-id", "@rpath/" + LIBRARY_NAME, str(library)], check=True)
    if os.environ.get("CODE_SIGNING_ALLOWED") != "NO":
        subprocess.run(["codesign", "--force", "--sign",
                        os.environ.get("EXPANDED_CODE_SIGN_IDENTITY") or "-", str(library)], check=True)
    if output("uname", "-m") in architectures:
        native = ctypes.CDLL(str(library))
        get_hash = native.frb_get_rust_content_hash
        get_hash.restype = ctypes.c_int32
        if get_hash() != provenance["bridge_content_hash"]:
            raise RuntimeError("Packaged campus native bridge hash differs from Dart")
    # Remove the obsolete artifact from incremental builds; it is no longer a
    # candidate for any loader, and must not be shipped as a second backend.
    for obsolete_name in (
        "libthyou_legacy_runtime.dylib",
        "libthyou_campus_runtime.dylib",
        "libshuimuli_legacy_runtime.dylib",
        "libshuimuli_campus_runtime.dylib",
        "libthudo_legacy_runtime.dylib",
    ):
        obsolete = frameworks / obsolete_name
        if obsolete.exists():
            obsolete.unlink()
    resources = frameworks.parent / "Resources"
    resources.mkdir(exist_ok=True)
    (resources / "campus-runtime-build.json").write_text(json.dumps(provenance, indent=2) + "\n")
    print("Bundled campus runtime from current ThuKit engine; generated and native hashes verified")


if __name__ == "__main__":
    main()
