# Learn read-only capability audit

This note records the verified read-only boundary for the Learn service. The
current Shuimuli implementation has evidence-backed Learn roaming, CSRF
extraction, course records, student assignment records, and a separate course
announcement adapter. Learn announcements are not INFO news and are never
used as an INFO fallback.

## Confirmed session boundary

The existing Learn flow uses the Cookie-aware identity handoff and keeps the
Learn session separate from the Registrar session. The current student roaming
profile is `/b/j_spring_security_thauth_roaming_entry`; the reference audit also
records a historical `/f` variant. That difference remains deployment data and
must not be silently folded into a fallback route. Authenticated Learn pages
must provide CSRF evidence before a read adapter can use a CSRF-protected
operation.

The existing Rust modules are the integration points:

- `rust/src/learn_client.rs` owns role-specific course profiles, login-page
  classification, CSRF evidence, and strict course JSON parsing.
- `rust/src/learn_session.rs` promotes the Learn session only after roaming
  proof and binds the CSRF token to that session.
- `rust/src/learn_todos.rs` reads the verified student assignment wrappers and
  maps them to safe todo records.
- `rust/src/learn_announcements.rs` reads the active and expired course
  announcement lists through the Learn Cookie session and requires a verified
  success envelope before returning records.
- `rust/src/transport.rs` owns the strict JSONP boundary used by services that
  actually return JSONP.

## Learn-only runtime wiring

After Learn roaming, course-home proof, CSRF binding, and semester validation
complete, `CampusRuntime::establish_learn_runtime` builds a
`LearnTodoSource` with the same `LearnClient`, the same Cookie-aware
`CampusHttpTransport`, and the `ServiceId::Learn`-bound CSRF token. It passes
that adapter into `CampusLiveDataSource::new`; the small `RegistrarClient`
created at this stage only exposes the shared transport and does not establish
a Registrar session.

This keeps Learn course and assignment reads available while Registrar is
still anonymous. The combined overview and Registrar grade reads still have
their own Registrar proof requirements. A normal `LearnTodoSource::list_todos`
call returns an error when any assignment provider fails, so a failed provider
cannot be represented as an empty todo list. The report form retains explicit
provider failures only for callers that can display section-level errors.

## Evidence status for announcements

The route and response contract for course announcements was cross-checked
against `thu-learn-lib` at commit
`d74784aeb39ef05a9f8e77782ecb492cc0c011a5` (2026-09-09) and against local
redacted HTTP fixtures. The role-specific routes are:

- student active: `/b/wlxt/kcgg/wlkc_ggb/student/pageListXsbyWgq`
- student expired: `/b/wlxt/kcgg/wlkc_ggb/student/pageListXsbyYgq`
- teacher active: `/b/wlxt/kcgg/wlkc_ggb/teacher/pageListbyWgq`
- teacher expired: `/b/wlxt/kcgg/wlkc_ggb/teacher/pageListbyYgq`

Each request is a POST. The course id is sent in the `aoData` form field as a
JSON array containing the `wlkcid` value, and the bound Learn CSRF token is
sent as a query parameter. The adapter requires HTTP 200, the final URL to
remain on the Learn origin, and `result: "success"` with an explicit
`object.aaData` or `object.resultsList` array. Only that explicit array may
produce an empty result. A missing collection, business failure, malformed
record, invalid date, invalid content encoding, login page, or expired session
is an error.

The runtime entry point is `CampusLiveDataSource::list_learn_announcements()`.
It reuses the existing Learn Cookie transport and bound CSRF evidence, fetches
both active and expired buckets, removes duplicate announcement ids, and sorts
by publication time. It does not add the capability to the service catalog or
Flutter in this audit, so the adapter is available to the Rust live source
without claiming a UI integration.

## Fixture and session proof boundary

The local fixtures cover the request method, four route variants, `aoData`,
CSRF query placement, shared Cookie behavior, both response collection names,
valid empty arrays, business failures, malformed rows, invalid content,
HTTP-200 login pages, foreign or missing CSRF, and Learn session expiry. They
prove the parser and request boundary only. Runtime fixtures in
`rust/src/api/runtime.rs` additionally prove that the Learn-only source reads
courses and todos before Registrar proof exists, reuses the shared transport,
and keeps a provider failure as an error. None of these fixtures prove that a
real account currently succeeds against the live service.

The Learn runtime proof also performs a fresh GET of the course landing page
after a successful roaming response. Learn is promoted only when that page is
same-origin, HTTP 200, clearly authenticated, and provides a CSRF token. This
prevents a roaming page without a usable Learn session from becoming a false
authenticated state.

## Deliberately unimplemented capabilities

The announcement detail page and attachment download are not part of the
stable Rust DTO or local response contract. Learn Inbox aggregation, unread
counts, offline policy, files, discussions, Q&A, questionnaires, and other
content types also remain unconnected. Assignment reads remain read-only;
submission and state-changing operations are not implemented. A missing or
unverified capability must remain an explicit error or be hidden rather than
returning an empty array.

No real account, password, Cookie, ticket, CSRF value, or private response was
used or saved for this audit. The implementation was written from the public
reference behavior and redacted local fixtures, with the reference license
boundary preserved by reimplementing the Rust adapter.
