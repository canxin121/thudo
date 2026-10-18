# Campus card balance and transaction read

This document describes the implemented read-only campus-card vertical slice.
The public request profile and record parser are in
[`rust/src/campus_card_read.rs`](../rust/src/campus_card_read.rs); the
Cookie-aware HTTP adapter and card-service response decoder are in
[`rust/src/campus_card_adapter.rs`](../rust/src/campus_card_adapter.rs).

The slice is deliberately limited to session verification, card/account
metadata, balance, and transactions. It does not expose recharge, loss
reporting, password changes, spending-limit changes, photos, or any other
write operation.

## Session and SSO contract

The card portal has its own SSO handoff. A successful primary identity login
alone does not prove that the card portal can be used. The current profile is:

| Item | Value |
| --- | --- |
| identity policy | `card` |
| identity target | `eea30cbedcaf97c69d28b2d92f22a259/0?/userindex` |
| identity login route | `/do/off/ui/auth/login/form/{target}` |
| card session proof | `POST /login/getUserInfoFromToken` |

The runtime performs the identity form handoff and the direct card-origin GET
using the same `CampusHttpTransport` that owns the primary identity Cookie
jar. `CampusCardClient` receives that transport by value; cloning it shares
the jar rather than creating a second session. The adapter does not accept a
Cookie, ticket, or credential from Flutter.

The card session is considered established only after all of these conditions
hold:

1. the card-origin handoff has completed on the shared transport;
2. `POST /login/getUserInfoFromToken` returns an accepted JSON envelope;
3. `success` is a JSON boolean `true` and `resultData` is an object;
4. `resultData.loginuser` is a non-empty account identifier; and
5. when the identity username is available, that identifier matches it.

The HTTP status of the probe is not proof. The live unauthenticated service
currently returns HTTP 200 with a failure envelope, and the business routes
can return HTTP 200 containing an identity HTML page. Both cases remain
unauthenticated in the adapter. A final URL or `Location` that leaves the
configured card origin is rejected as `UnexpectedOrigin`, so a successful
status from another host cannot become an account or an empty transaction
result.

The adapter also confines the final URL and any same-origin `Location` to the
configured card base path. A valid JSON envelope returned after a redirect to
an unrelated same-origin route is rejected as `UnexpectedPath`; a login route
or an HTTP 200 HTML login page remains `SessionExpired`. This check applies to
the session proof and both business POSTs.

`CampusCardSession` is private to the Rust-side client boundary. It keeps the
verified account serial and an owner marker so a session from another client
cannot be passed to this client. Before every business request, the adapter
also validates the owner and the account binding. A card account response is
compared with the account returned by the session probe even when the caller
uses the convenience `read_account` method without a second expected binding.
The `loginuser` value is first accepted through the same normalized
`CampusCardAccountBinding` constructor and the normalized value is stored for
all later `idserial` bodies, so comparison and request construction cannot
drift apart.

## Request profile

All three card endpoints are JSON POST requests on the configured card origin.
The adapter uses the same Cookie-aware `reqwest::Client` and the configured
user agent for every request.

| Operation | Method | Path | JSON body |
| --- | --- | --- | --- |
| session proof | `POST` | `/login/getUserInfoFromToken` | `{}` |
| account/balance | `POST` | `/business/getCardUserinfo` | `{"idserial": "<verified account>"}` |
| transactions | `POST` | `/business/querySelfTradeList` | `idserial`, `starttime`, `endtime`, `tradetype`, `pageSize`, `pageNumber` |

The transaction body uses the observed wire names and integer type values:

| Field | Meaning |
| --- | --- |
| `starttime` | `YYYY-MM-DD` start date |
| `endtime` | `YYYY-MM-DD` end date |
| `tradetype` | `-1` any, `1` consumption, `2` recharge, `3` subsidy |
| `pageSize` | bounded positive page size, at most 500 in this profile |
| `pageNumber` | zero-based page number, at most 10,000 |

Dates are calendar-validated, including leap years and month lengths. The
profile limits the elapsed date span to 31 days. A reversed range, invalid
date, oversized range, zero page size, or page number over the bound fails
before a network request. The account serial is never part of the public
request plan or its debug representation; it is inserted only inside the
adapter after the session proof.

The local bound is intentional: the reference client requests `pageSize=10000`
without a bound, while the runtime chooses a smaller page. This adapter keeps
the reference field names and type values but prevents an accidental
unbounded read. A caller that needs another page constructs another validated
query; an absent page is never represented as a fabricated empty result.

## Response envelope and failure handling

The card service uses this outer shape:

~~~json
{
  "success": true,
  "resultData": {},
  "data": null
}
~~~

Only HTTP 200 and HTTP 201 are accepted as candidate responses. HTTP 401,
HTTP 403, and redirects are classified as an expired card session. Other
statuses are returned as a stable status error. A 202 or 204 response cannot
become a successful empty account or transaction list.

For `success: true`, `resultData` must be present and non-null. For
`success: false`, the adapter follows the card service's observed encrypted
fallback independently:

1. `data` must be a string;
2. its first 16 bytes must be an ASCII AES key;
3. the remainder must be strict base64 with valid padding;
4. the ciphertext must be AES-128-ECB with PKCS#7 padding;
5. the decrypted value must be JSON with `success: true`; and
6. the nested `resultData` must be present and non-null.

An encrypted nested failure is classified as session expiry when its safe
failure fields contain a login/session marker. Other encrypted failures keep a
generic stable classification. The key, ciphertext, decrypted message, raw
HTML, and raw response body never appear in an error or debug value.

The parser also recognizes an HTML response as a session/login response before
trying to use JSON. This matters because the deployed card service can return
an HTTP 200 identity page after a missing or expired card Cookie. JSON failure
envelopes with login markers are classified the same way. A valid non-session
outer failure remains distinct from expiry for business calls, while the
session-proof operation maps any failed proof to `SessionExpired`. UTF-8 BOM is
removed before this HTML check, so a BOM-prefixed HTTP 200 login page cannot be
misclassified as malformed JSON.

## Clean account and balance record

`parse_card_account_response` requires the observed account shape:

- `idserial` for account binding;
- `username`, optional `engname`, `departname`, optional `engdepartname`,
  `departid`, optional `sex`, `identifyeffectdate`, and `validatevalue`;
- `baseAccount.balance`; and
- a non-empty `cardInfos` array whose first card contains `cardid`,
  `accstatus`, `lasttxdate`, `maxconstolamt`, and `maxconsamt`.

The raw monetary fields are integer cents, matching the reference behavior.
The Rust DTO therefore exposes `balance_cents`, `daily_limit_cents`, and
`one_time_limit_cents` as signed 64-bit integers without floating-point
rounding. JSON integers and digit-only integer strings are accepted. Missing,
fractional, negative, overflowing, or otherwise invalid monetary fields fail
the parse; no field is replaced with zero.

The returned record omits `idserial`, card ID, phone number, photo filename,
Cookie values, SSO values, and the raw response. Text fields are normalized
for ordinary whitespace and non-breaking spaces; control characters and
empty required text fail the parse.

## Clean transaction record

`resultData.rows` must be an array. Every row must contain:

| Wire field | Clean field |
| --- | --- |
| `id` | `transaction_id` |
| `summary` | `summary` |
| `txdate` | `occurred_at` |
| `balance` | `post_balance_cents` |
| `txamt` | `amount_cents` |
| `meraddr` | `merchant_address` |
| `mername` | `merchant_name` (optional/null allowed) |
| `txname` | `transaction_name` |

`balance` and `txamt` use the same strict integer-cent rules as the account
record. Required row text and identifiers cannot be null or silently coerced.
An explicit `rows: []` is a successful empty transaction report. Missing
`rows`, a null rows value, a malformed row, or a bad field is an error and is
never converted into an empty list.

## Stable errors and verification

The public parser and adapter errors contain only operation/field/status
classification. They do not contain credentials, Cookies, tickets, CSRF
values, account serials, encrypted data, HTML, or raw financial values.

The in-file tests cover, including requests sent through a local `reqwest`
server:

- the exact session/account/transaction paths and JSON request shapes;
- Cookie reuse from a card SSO handoff into `getUserInfoFromToken`;
- rejection of a session without a valid `loginuser` proof;
- account mismatch between the session proof and account response;
- HTTP 200 login pages, explicit session markers, encrypted fallback success,
  encrypted session failure, and malformed encrypted data;
- same-origin redirects that leave the configured card path, including a valid
  JSON response from the unrelated route;
- AES decryption against a NIST block vector and strict base64 padding;
- a live adapter request that receives a malformed encrypted failure envelope
  and proves it is rejected rather than mapped to an empty transaction list;
- strict date, type, page, amount, and text handling; and
- valid empty transaction rows versus missing or malformed rows.

The protocol comparison is behavior-only. The local reference implementation
was checked for route names, field names, SSO target, envelope shape, and
integer-cent conversion; its source, fixtures, UI, and encrypted payloads are
not copied into Shuimuli.
