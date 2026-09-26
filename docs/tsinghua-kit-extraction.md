# TsinghuaKit extraction and App integration status

The Rust service implementation and Flutter FFI plugin live in the public
repository [canxin121/TsinghuaKit](https://github.com/canxin121/TsinghuaKit),
checked out locally at `./TsinghuaKit`. The public Rust SDK and Flutter package
are both named `tsinghua_kit`. This independent checkout is the working copy
for Rust implementation, SDK tests and backend checks. `tools/tsinghua_kit_source.py`
validates its location and remote without fetching, switching branches, or
replacing local changes.

THYou remains pinned to public tag `v0.1.1` in `pubspec.yaml`. Its production
code still uses the legacy `CampusRuntime` bridge. The intermediate `7bec…`
revision brought in `flutter_secure_storage`; it is not used by the app and is
not the selected persistence design. The current SDK checkout removes that
dependency and stores explicitly selected credentials, Identity snapshots,
and network profiles through Rust-managed files under app-private directories.
The SDK-managed file persistence is not yet consumed by the THYou App.

This dependency pin is temporary while the App migrates to the new public
`Client` API. THYou's
`campusRuntimeProvider` still creates the legacy `CampusRuntime`, production
features still call `FrbCampusRuntimeGateway`, and `lib/` does not import the
new facade from `package:tsinghua_kit`. The App must move its provider and
repositories/controllers to one SDK `Client` before updating the dependency
revision or removing the legacy bridge. The detailed migration proposal is in
[`tsinghua-kit-api-reorganization-20260926.md`](tsinghua-kit-api-reorganization-20260926.md).

The public package contains `rust/` and the Cargokit-based Android, iOS, Linux,
macOS, and Windows plugin glue. THYou keeps the generated Dart bindings under
`lib/src/rust/` while they are needed by the legacy app runtime. Generated
bindings are not hand-edited.

For an SDK bridge change, run codegen from the SDK checkout:

```sh
cd TsinghuaKit
flutter_rust_bridge_codegen generate
```

Do not run codegen from the THYou root: its checked-in generated bindings
still describe the old App bridge, while the root-level SDK checkout exposes
the new `sdk_api`. Use the SDK's pinned `flutter_rust_bridge` 2.13.0 tool and
do not edit generated files by hand. After the App migration, update the
public Git revision, run `flutter pub get`, and regenerate only the bindings
whose bridge contract changed.

Historical repair notes may still mention the former in-repository `rust/`
path. Their recorded source revisions and validation evidence refer to the
versions at the time and are not changed by this extraction.
