# TsinghuaKit public API and Shuimuli migration proposal

Status: proposed architecture based on the checked-out source on 2026-09-26.
This is a design and migration plan, not evidence of live campus-account
validation. The public SDK dependency is pinned in Shuimuli, but App production
requests still use the legacy bridge.

## Recommendation

Keep one Rust `Client` as the only owner of authentication, service sessions,
HTTP transport, Cookie state, parsing, validation, read caches, opaque
references, retry classification, and backend errors. Make the Flutter API a
small, typed view of that same `Client`, organized by domain. Make Shuimuli own
only UI state and layout, navigation, display preferences, and high-level
composition such as an overview screen.

Do not solve the migration with two live runtimes or an adapter that creates a
second Client. A temporary `KitCampusRuntimeAdapter` is acceptable only as a
mechanical transition layer around the one `TsinghuaKitClient`; repositories
must still make every backend call through that Client. Remove the adapter and
the legacy gateway after the last feature migrates.

## What is confusing today

- The Rust crate already has domain modules (`auth`, `network`, `service_hall`,
  `registrar`, `calendar`, `news`, `learn`, `library`, `classrooms`,
  `campus_card`, and `electricity`), but its client implementations are
  concentrated in a large `client.rs` and the root exports nearly every
  client. The module paths and root-level shortcuts need one clear policy.
- The Flutter public API is exposed through focused entrypoints, but most
  declarations are `part` files of a single large `tsinghua_kit.dart`
  library. This makes domain ownership hard to see and makes the umbrella
  import look like the only supported entrypoint.
- Shuimuli still has the old `CampusRuntimeGateway` surface: the migration matrix
  inventories 72 async gateway methods. The current production provider
  creates the old `CampusRuntime`; a consumer smoke file proves that the new
  package imports compile, but it does not prove production calls use it.
- Both Auth domains, local network profiles, session snapshots, saved
  credentials, and business caches need to be described as separate data
  lifecycles. Treating all of them as “accounts” would give users the wrong
  mental model.
- The extraction note still described the former `v0.1.1` App pin even though
  `pubspec.yaml` now points at `5ba172a`. The extraction status is corrected in
  this change; the package API itself and the App provider are not changed by
  this proposal.

## Target account and network model

There are exactly two Auth accounts:

1. **Identity** is the Unified Identity account. It owns its username,
   password preference, login challenge, second-factor interaction, and
   Identity session status.
2. **SelfService** is the independent network self-service account. It owns a
   separate username, password preference, image-captcha flow, and service
   status. It may depend on the shared Identity/WebVPN access route, but its
   account identity and credentials remain separate. If Identity closes the
   shared access route, SelfService must report expired rather than imply its
   data is still reachable.

TUNet Portal and Tsinghua Secure/EAP are **local network profiles**, never a
third Auth domain:

- A Portal profile holds values intended for an explicit TUNet Portal
  operation. The SDK may observe TUNet's registration status for the current
  local address and may perform a user-requested Portal connect/disconnect
  through its shared Rust transport.
- A `systemWifiEap` profile holds values the user may explicitly fill into an
  operating-system Wi-Fi form. macOS, iOS, Android, or another OS owns the
  actual EAP connection and its live status. TsinghuaKit must not submit those
  values to TUNet, claim it connected Wi-Fi, or treat a working EAP network as
  an Auth session.
- Network usernames and passwords may differ from both Auth accounts,
  including when their displayed usernames happen to match. Their storage and
  UI must remain separately labelled.

```mermaid
flowchart TD
  App[Shuimuli UI and feature repositories]
  Kit[One TsinghuaKitClient]
  Rust[One Rust Client and Runtime]
  Identity[Identity Auth slot]
  SelfService[SelfService Auth slot]
  Profiles[Local Portal and EAP profiles]
  Services[Typed service clients]
  OS[Operating system Wi-Fi and EAP]
  App --> Kit --> Rust
  Rust --> Identity
  Rust --> SelfService
  Rust --> Profiles
  Rust --> Services
  Profiles -. explicit EAP form fill only .-> OS
```

## Public API shape

Keep the existing conceptual entry points and make them the documented,
reviewed surface. Rust should use `Client::builder()` and domain methods;
Flutter should use `TsinghuaKit.createClient()` and the same domain concepts.
Generated FRB types, `ClientHandle`, protocol values, URLs, Cookie values,
CSRF tokens, selectors, and raw backend IDs remain internal.

Recommended Flutter entrypoint ownership:

| Public entrypoint | Exports |
| --- | --- |
| `core.dart` | `TsinghuaKit`, `TsinghuaKitClient`, persistence policies, and the stable public exception |
| `auth.dart` | Auth status, Identity login and second-factor flow, SelfService captcha flow, and Auth persistence policy |
| `network.dart` | Portal/EAP local profile CRUD and explicit preparation/fill; narrow TUNet Portal observation and actions |
| `read.dart` | `ReadResult`, source, freshness, coverage, and incomplete-read reasons |
| `service_hall.dart`, `registrar_calendar.dart`, `news.dart`, `learn.dart`, `self_service.dart`, `library.dart`, `classrooms.dart`, `campus_card.dart`, `electricity.dart` | One domain's client, result models, typed selections, and references |
| `tsinghua_kit.dart` | Optional convenience umbrella; examples and application code should prefer focused imports |

Keep the Rust module hierarchy similarly explicit. Either make module paths
the canonical documented imports (`tsinghua_kit::auth`,
`tsinghua_kit::network`, and so on) or retain a very small root convenience
surface for `Client`, `ClientBuilder`, `Error`, and `Result`. Do not expose
internal engine or `ffi_compat` symbols as ordinary public APIs. Split the
large Dart implementation into ordinary domain libraries where practical;
keep any cross-domain bridge plumbing under `lib/src/`, and expose it only
through curated entrypoints. Do not break a stable name merely to create more
files.

Every business read should return the same provenance contract:

```dart
final result = await client.serviceHall.pending(
  policy: ServiceHallReadPolicy.preferFreshCache,
);
final source = result.metadata.source;
final tasks = result.data.tasks;
```

The stable error surface should preserve service, code, optional retry delay,
and diagnostic ID, without raw response bodies, URLs, or secrets. Do not keep
parallel legacy/result variants for the same read: converge them on the typed
`ReadResult<T>` and keep display-specific conversion in Shuimuli.

Any selector whose validity depends on a prior read must remain opaque and
Client-bound: service-hall phase references, Learn course/homework/file
references, INFO article/channel references, library locations/windows/seats,
classroom buildings, and SelfService devices. Flutter may keep the returned
reference alongside a row for later selection, but it must not reconstruct a
reference from an array index, free-form URL, ID, or response text.

## Storage and lifecycle boundaries

| Data | Owner and default | Explicit persistence rule |
| --- | --- | --- |
| Identity and SelfService live sessions | One Rust Client; memory-only by default | Logout/expiry is domain-scoped. Auth passwords are not session snapshots. |
| Identity cookie/session snapshot | Rust Identity session policy; disabled by default | Restored state starts unverified and requires an explicit read-only validation. The current shared Cookie jar can contain cookies already present at the Identity checkpoint; document that it is not a per-domain cookie partition. |
| Saved Identity and SelfService passwords | Distinct Auth credential namespaces; disabled by default | Save only after successful Auth, only after explicit opt-in, and never interchange records for same-named accounts. The SDK work tree now supports `HostSecureStorage`, with separate Identity and SelfService keys held in Flutter Secure Storage and encrypted files in the app-private directory; the legacy encrypted-directory option still stores its key beside ciphertext. Shuimuli must update to a published SDK commit and explicitly offer the remember option before enabling this policy. Saved SelfService login still requires a user-entered captcha. |
| TUNet Portal and Tsinghua Secure/EAP profile values | Rust network-profile store; memory-only by default | Persist only after the user explicitly chooses to save. Use a separate OS secure-store key and namespace from both Auth domains. EAP profile edits do not connect/disconnect Wi-Fi. |
| Business response cache | Rust Client cache; private temporary/memory-backed by default | If persisted, keep it separate from Auth snapshots and network profiles. Every result retains source, freshness, and coverage. |
| UI preferences, labels, routes, service-card order | Shuimuli | May use app preferences; must not contain credentials or service proof. |

`TsinghuaKitClient` is created once in the application-scoped provider and
disposed once at provider teardown. Domain facades are views over this Client,
not constructors for separate runtimes. All real HTTP still passes through
Rust `CampusHttpTransport` and its shared admission/Retry-After policy.
Identity login, second-factor submissions, captcha submission, and other
one-shot mutable operations remain serialized; independent reads may use the
bounded dispatcher. No screen should create its own Client to get around
queueing or session ownership.

## Shuimuli migration sequence

### 0. Freeze the call inventory and public contract

Update the migration matrix from the current App source and mark every old
Gateway method as `mapped`, `App-only`, or `removed`. For each public API,
record required Auth domain, reference source, cache policy, and expected error
codes. Decide the final names before converting screens. Keep the new package
in its current `0.2.0-alpha` compatibility window while this surface is
changing.

**Exit:** there is one current matrix, consumer examples use only supported
public entrypoints, and `dartdoc`/Rustdoc describe the two Auth domains and
local network profiles consistently.

### 1. Establish one Client owner and migrate Auth

Replace `campusRuntimeProvider`'s production factory with one provider that
creates a single `TsinghuaKitClient` using app-private storage paths and
independent policies. Tie `client.dispose()` to provider disposal. Adapt
Identity login stage selection, second factor, status, logout, and explicit
restored-session validation. Add the independent SelfService captcha flow
without sharing the Identity username/password. Remove Rust-backed service
pre-session calls; each actual read should perform its normal lazy handoff.

Keep `CampusAuthState` a presentation model, but make it derive from the two
SDK `AccountStatus` values. Do not compress SelfService into
`CampusAuthPhase` or treat TUNet/EAP profile state as signed-in status.
Clarify whether Shuimuli retains automatic password recovery. The SDK's saved
credential API and explicit revalidation are not permission for Flutter to
read a password or silently replay a login. Until a backend-owned safe recovery
flow exists, use explicit session revalidation and ask the user to sign in
when required.

**Exit:** every production Auth operation uses the app-scoped public SDK
Client; Identity and SelfService can use different accounts; no automatic
login, captcha retry, or one-shot request replay is introduced.

### 2. Migrate the service-hall todo and the first reads

Move THOS pending, task views, service directory, returned items, and phase
details to `client.serviceHall`. Move Registrar, INFO news, and news detail to
their domain repositories next. Keep UI-specific service cards in Shuimuli.
Compose the Overview by scheduling these typed reads on the same Client;
retain per-section errors and provenance instead of turning a failed read into
an empty list. Delete `establishServiceSession` calls because handoff belongs
to the service request inside Rust.

**Exit:** pending tasks/detail use Rust-bound references; a failed service
read remains a visible error; the overview makes no independent runtime or
preflight authentication call.

### 3. Migrate the remaining read domains by repository

Migrate Learn (courses before announcements/homework/files/discussions), then
Library (directory to floors/sections/windows/seats/sockets), Classrooms
(building directory before matrix), and finally CampusCard and Electricity.
Move SelfService account/device/usage reads through the SelfService facade and
resolve a disconnect action against the latest `DeviceRef`. Preserve date
limits, completeness, provenance, and explicit file target selection.

For each repository, remove free-form IDs from new backend calls. If an
existing widget still needs a display ID, keep that value only as presentation
data and retain the SDK opaque reference separately for the action.

**Exit:** no production feature silently consumes a stale list as live, and
all selector-bearing actions use references produced by the current Client.

### 4. Split network settings from account settings

Replace the old combined TUNet status/login/logout UI with two explicit
sections. “Campus Accounts” manages Identity and SelfService. “Campus Network
Profiles” manages Portal and system Wi-Fi/EAP fill profiles. The network page
must label its observation narrowly as TUNet Portal registration; operating
system Wi-Fi controls remain responsible for Tsinghua Secure connection and
status. Portal connect/disconnect are explicit actions. Never save a network
password into either Auth slot or derive online status from an Auth state.

**Exit:** user can choose, save, edit, or explicitly fill a Portal/EAP profile
without logging in; Portal actions reject EAP profiles; leaving Auth does not
delete profiles or disconnect the OS-managed network.

### 5. Remove the compatibility layer from production

Once every row in the migration matrix is done, delete the production
`FrbCampusRuntimeGateway`, old Rust `CampusRuntime` API, duplicate DTOs, and
Shuimuli's generated bridge output. Keep generated FRB code inside TsinghuaKit's
Flutter plugin only. Keep small fake repository interfaces in tests where
they help, but make them model public typed results rather than reintroducing
the old all-in-one gateway contract.

**Exit:** `lib/` has no production imports of the old `shuimuli/src/rust/api/*`
bridge; exactly one provider creates the SDK Client; there is no legacy
Runtime fallback or duplicate background request path.

## Validation and rollout gates

1. **Public Rust crate:** compile Rustdoc examples and tests using only
   `tsinghua_kit`, run formatting and crate-specific tests, and verify stable
   errors, references, storage separation, and no secret-bearing Debug output.
2. **Flutter package:** run `dartdoc`/analysis and consumer tests that import
   only documented package entrypoints. Keep the smoke test construction-only
   and add targeted fake-bridge tests for Auth-domain separation, opaque
   reference invalidation, and dispose behavior.
3. **Shuimuli App:** run focused controller/repository tests per migrated domain;
   analyze the App and build macOS Debug after switching its production
   provider. Add a static guard that rejects production imports of the old
   bridge after removal.
4. **Backend verification:** backend regression, live read-only acceptance,
   and their sanitized records are owned by TsinghuaKit. Follow its
   [current backend-check guide](../../TsinghuaKit/docs/backend-check.md);
   Shuimuli must not invoke a retired local backend checker or treat historical
   reports as current service evidence.
5. **Shuimuli App integration:** run focused Flutter/controller/repository tests,
   analyze the App, and build macOS Debug after switching its production
   provider. Any App-run verification is evidence about App integration only,
   not a substitute for TsinghuaKit backend acceptance.
6. **Release:** pin Shuimuli to an exact public SDK commit, run dependency
   resolution and platform builds, merge that reviewed commit to the branch
   that triggers GitHub Pages, then verify the published Rustdoc URL. A
   feature-branch push alone does not prove Pages deployment.

## Completion definition

The refactor is complete only when the public package has one documented
domain-oriented API, the App's production provider owns exactly one
`TsinghuaKitClient`, every production service operation uses that Client, Auth
and local network profiles remain separate, all applicable gates pass, and
the old App Runtime/bridge is removed. A pinned dependency, compile smoke,
successful App build, or old report alone does not meet this definition.
