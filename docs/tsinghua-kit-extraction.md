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
`7d28a586ae8771bb6f926b4d32ff98d94c6217cb` (`0.2.0-alpha.1`) in `pubspec.yaml`.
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

For an SDK bridge change, run codegen from the SDK checkout:

```sh
cd ../TsinghuaKit
flutter_rust_bridge_codegen generate
```

Do not run codegen from the THYou root: its checked-in generated bindings
still describe the old App bridge, while the sibling SDK checkout exposes
the new `sdk_api`. Use the SDK's pinned `flutter_rust_bridge` 2.13.0 tool and
do not edit generated files by hand. After the App migration, update the
public Git revision, run `flutter pub get`, and regenerate only the bindings
whose bridge contract changed.

Historical repair notes may still mention the former in-repository `rust/`
path. Their recorded source revisions and validation evidence refer to the
versions at the time and are not changed by this extraction.
