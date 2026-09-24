# TsinghuaKit extraction

Rust service logic and the Flutter FFI build plugin now live in the public repository [canxin121/TsinghuaKit](https://github.com/canxin121/TsinghuaKit). The Cargo package and Flutter package are both named `tsinghua_kit`; the initial app integration is pinned to tag `v0.1.1` at commit `46b4461fe22cc730e046e7bcdbc631b677beaf94`.

The Flutter app keeps its generated Dart bindings under `lib/src/rust/` and consumes the public plugin through the Git dependency in `pubspec.yaml`. The public package contains `rust/` plus the Cargokit-based Android, iOS, Linux, macOS, and Windows plugin glue. The App repository no longer carries another tracked copy of the Rust implementation.

For bridge generation and backend verifier commands, run:

```sh
flutter pub get
python3 tools/tsinghua_kit_source.py
flutter_rust_bridge_codegen generate
```

The helper checks out only the exact Git revision recorded in `pubspec.lock` under the ignored `.local/tsinghua-kit-source/` directory. It refuses a modified checkout so local Rust edits are not discarded. Use a separate TsinghuaKit clone to edit Rust source, then publish a tag and update the app lock. The generated bindings must be regenerated with the pinned `flutter_rust_bridge` 2.13.0 tool; they are not hand-edited.

To update the library, publish a new tag in TsinghuaKit, update the app's Git `ref`, run `flutter pub get`, then regenerate the bindings. Historical repair notes may still mention the former in-repository path `rust/`; their recorded source revisions and validation evidence refer to the versions at the time and are not changed by this extraction.
