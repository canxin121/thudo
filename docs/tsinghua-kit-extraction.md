# TsinghuaKit extraction and App integration status

The Rust service implementation and Flutter FFI plugin live in the public
repository [canxin121/TsinghuaKit](https://github.com/canxin121/TsinghuaKit),
checked out as the sibling directory `../TsinghuaKit` next to the THYou
project root. The public Rust SDK and Flutter package
are both named `tsinghua_kit`. This independent checkout is the working copy
for Rust implementation, SDK tests and backend checks. `tools/tsinghua_kit_source.py`
confirms that sibling checkout is an independent repository with the expected
origin, without fetching, switching branches, or replacing local changes.

THYou currently pins the public revision
`d8db9765935bf90928bf8a5d72824aba8dfe53fe` (short `d8db976`, `0.2.0-alpha.1`) in
`pubspec.yaml`, and `pubspec.lock` resolves to that same revision.
Its production routes still use the legacy `CampusRuntime` bridge, but the App
now also carries a full set of `tsinghua_kit_*` read/auth adapters that call the
new `Client` facade: `lib/state/tsinghua_kit_client_provider.dart` creates one
`TsinghuaKitClient` backed by Rust-managed file persistence (cache,
credentials, Identity session, network profiles), and the
`lib/data/tsinghua_kit_*.dart` readers plus their controllers resolve it
through `tsinghuaKitClientProvider`. Those adapters are wired and covered by
tests, but no page or route reads them yet, so the legacy runtime remains the
only live request runtime. The intermediate `7bec…`
revision brought in `flutter_secure_storage`; it is not used by the app and is
not the selected persistence design. The current SDK removes that
dependency and stores explicitly selected credentials, Identity snapshots,
and network profiles through Rust-managed files under app-private directories.

This dependency pin is temporary while the App completes the route cutover to
the new public `Client` API. `campusRuntimeProvider` still creates the legacy
`CampusRuntime`, production pages still call `FrbCampusRuntimeGateway`, and the
SDK adapters stay unreferenced by `lib/main.dart`. The App must move its
provider and repositories/controllers to the one SDK `Client` before removing
the legacy bridge. The detailed migration proposal is in
[`tsinghua-kit-api-reorganization-20260926.md`](tsinghua-kit-api-reorganization-20260926.md);
the outstanding cutover steps are listed in
[`tsinghua-kit-migration-checklist-20260927.md`](tsinghua-kit-migration-checklist-20260927.md).

The public package contains `rust/` and the Cargokit-based Android, iOS, Linux,
macOS, and Windows plugin glue. THYou keeps the generated Dart bindings under
`lib/src/rust/` while they are needed by the legacy app runtime. Generated
bindings are not hand-edited.

## Two bridges, and which one each artifact belongs to

The App contains two independent Rust bridges, and confusing them is what makes
a refresh look blocked:

- **The SDK bridge** (`d8db976`). `pubspec.yaml` pins the git dependency, and
  `package:tsinghua_kit/*.dart` is that checkout's own `lib/` in the pub cache
  (`~/.pub-cache/git/TsinghuaKit-d8db976…/`). It carries its own generated
  bindings and loads its own dylib through
  `rust/target/release/` under the SDK checkout. Nothing in THYou serves it.
- **The App bridge** (`lib/src/rust/`). `frb_generated.dart`,
  `api/runtime.dart`, `api/{academic,campus,experience,service_catalog,thos}.dart`
  and `{campus_card_read,library_read,webvpn_identity,cache}.dart` are THYou's
  own generated bindings for the legacy `CampusRuntime` FFI. Its loader config
  (`frb_generated.dart`, `kDefaultExternalLibraryLoaderConfig`) is what
  `ioDirectory: '.local/tsinghua-kit-source/rust/target/release/'` belongs to.

`.local/tsinghua-kit-source/` is the git-ignored vendored SDK checkout that the
App bridge builds against: `flutter_rust_bridge.yaml` sets
`rust_root: .local/tsinghua-kit-source/rust/` and `dart_output: lib/src/rust`,
so the App bridge's Rust side is `crate::api` inside *that* tree, not inside
`../TsinghuaKit`.

That tree must therefore stay on the last pre-split revision. The split at
`6275bbe` ("refactor: split public SDK from protocol engine") removed
`rust/src/api` from the public repository and replaced it with
`rust/src/{sdk_api.rs,frb_generated.rs,lib.rs}` plus `rust/crates/`, so `main`
has no `crate::api` for the App bridge to generate from. `46b4461`
("fix: regenerate TsinghuaKit bridge artifacts", 2026-09-24) is the latest
revision that still has the pre-split layout, is an ancestor of `main`, and is
what the vendored tree is checked out at. It is deliberately *not* synced to
`main`; syncing it would delete the layout the App bridge needs and break the
legacy runtime before the SDK route cutover has happened.

A build that needs the built dylib uses the vendored Cargo workspace:

```sh
cd .local/tsinghua-kit-source
cargo build --manifest-path rust/Cargo.toml --release
```

`rust/target/` is git-ignored, so a fresh vendored checkout has no dylib until
this runs; that is why a plain `flutter run` can fail to load
`libtsinghua_kit.dylib` even though the tree is intact.

For an SDK bridge change, run codegen from the SDK checkout:

```sh
cd ../TsinghuaKit
flutter_rust_bridge_codegen generate
```

Do not run codegen from the THYou root for SDK work: the App bridge is a
different crate, a different layout, and a different generated output. Use the
SDK's pinned `flutter_rust_bridge` 2.13.0 tool and do not edit generated files
by hand. Regenerating the App bridge only becomes possible after the vendored
tree is moved forward past `6275bbe` and `rust_input` is pointed at whatever
new module exposes the legacy `CampusRuntime` surface, which is the same step
as finishing the route cutover — until then the App bridge is regenerated from
the vendored pre-split tree, exactly as `46b4461` did.

After the App migration, drop the pin's need for the vendored tree entirely:
update the public Git revision, run `flutter pub get`, and regenerate only the
bindings whose bridge contract changed.

Historical repair notes may still mention the former in-repository `rust/`
path. Their recorded source revisions and validation evidence refer to the
versions at the time and are not changed by this extraction.
