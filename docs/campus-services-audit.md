# Campus services protocol and licensing audit

Audit date: 2026-09-11 (Asia/Singapore)

This document turns the local reference material into an implementation guide for later Shuimuli Rust vertical slices. It covers the library, campus card, INFO/news, dormitory/electricity, and classroom availability capabilities, with a short note on laundry and sports. It records source code behavior observed in fixed local snapshots; it does not claim that the referenced servers still accept the same requests.

No live account, password, cookie, ticket, CAPTCHA, or personal record was used. The external behavior described here comes from static source inspection and the pinned snapshots documented in [`docs/reference-audit-2026.md`](reference-audit-2026.md). The reference code was not copied into Shuimuli.

## How to read the evidence

The audit uses three evidence labels:

- **Confirmed fact** means that the route, field, parser assumption, or license text is visible in a cited local file or pinned reference snapshot. It does not mean that the server is currently reachable.
- **Hypothesis** means an implementation inference that still needs a fixture or an authorized live request. Hypotheses are kept separate so they cannot silently become Rust constants or UI promises.
- **Confidence** describes the usefulness of the static evidence for planning: high means the source has a clear profile and parser; medium means the source is clear but the deployment or session boundary is uncertain; low means the evidence is old, indirect, or license/protocol status is not sufficiently verified.

The pinned `thu-info-app` snapshot is the primary source for the campus service routes below. Its root `LICENSE` is Business Source License 1.1 with no Additional Use Grant, so its implementation, fixtures, mocks, assets, and copied strings are behavior-only references for Shuimuli. A route or JSON field can be recorded as an observed protocol fact without importing the source implementation.

## Current Shuimuli boundary

Shuimuli already has a useful base for these slices:

| Area | Confirmed current state | Consequence for a new slice |
| --- | --- | --- |
| INFO portal handoff | [`rust/src/info.rs`](../rust/src/info.rs) models `/b/yyfw/vyyfwxx/info/portal_fg/common/onlineAppRedirect`, the `yyfwid`, `_csrf`, and `machine=p` fields, and the `{object:{roamingurl}}` JSON shape. [`rust/src/info_client.rs`](../rust/src/info_client.rs) keeps the returned URL opaque and classifies HTML login pages separately from valid JSON. | Build news and other INFO applications on this profile, while keeping each application’s route and response parser separate. |
| Service catalog | [`rust/src/service_catalog.rs`](../rust/src/service_catalog.rs) includes the library read capabilities, including independent socket status, and the runtime catalog exposes them only after the library adapter has a verified area-tree session proof. | Seat booking, room booking, circulation, and account actions remain separate capabilities. A generic `library` status must not imply any of them. |
| Flutter boundary | [`docs/service-catalog.md`](service-catalog.md) requires safe metadata DTOs and keeps URLs, cookies, tickets, CSRF, HTML, and request plans in Rust. | All service-specific profiles, cookie reuse, redirect handling, HTML/JSON decoding, and error classification belong in Rust. Flutter should receive cleaned records and stable errors. |
| Existing live overview | [`docs/protocols.md`](protocols.md) and the runtime code cover identity, Learn, Registrar, INFO handoff, and network services. Library, Campus Card, dormitory, and classroom have no vertical slice in the current runtime; INFO/news has a standalone Rust profile/parser but no complete transport/session/Flutter slice. | The status is “unimplemented” or “not configured,” rather than empty live data. |

The main architectural rule is to treat the INFO/WebVPN login as a handoff, not as a universal service protocol. Library seat APIs, the campus card API, legacy dormitory pages, and the classroom pages use different hosts, cookies, encodings, and response shapes even when they start from the same identity session.

## Capability summary

| Capability | Evidence source | Known route/profile | Auth/session prerequisite | Response shape observed in source | Static confidence | Shuimuli implementation status |
| --- | --- | --- | --- | --- | --- | --- |
| Library areas, seats, socket state, and seat booking | `thu-info-app@65b9db5`, `library.ts`, `constants/strings.ts`, library models | WebVPN library home; `api.php/areas/...`, `api.php/areadays/...`, `api.php/spaces_old`, `api.php/spaces/{id}/book`; separate `app.cs.tsinghua.edu.cn/api/socket` | Identity/INFO WebVPN session; seat booking also needs an `access_token` extracted from the library home HTML | JSON `data.list`, nested `childArea`, day arrays, seat arrays, socket status arrays; booking JSON with status/message | High for static route and fields; medium for deployment | Read-only areas/seats/socket status are implemented with strict Rust proofs; booking remains unconfigured |
| Library catalog/search and room booking | Same snapshot, `reserves-lib.ts` and the room-booking part of `library.ts` | `/Search/ResBooks`, `/Search/BookDetail`; separate `cab.lib.tsinghua.cn`/`ic-web` profile | Catalog uses the identity/WebVPN path; room booking performs an additional CAB SSO and verifies `auth/userInfo` | Catalog and room pages are HTML; CAB APIs use `{code,message,data}`; room records are arrays | Medium; these are separate systems under the library product label | Not configured; do not confuse seat bookings with circulation loans/fines |
| Campus card | `thu-info-app@65b9db5`, `card.ts`, card models, `constants/strings.ts` | Card SSO payload `eea30c.../0?/userindex`; direct `card.tsinghua.edu.cn` business APIs | Identity session plus card-specific SSO cookie/token; `getUserInfoFromToken` is checked before each operation | JSON envelope `{success,resultData,data}`; failure may contain AES-encrypted JSON; card info contains `baseAccount` and `cardInfos`; transactions contain `rows` | High for static route and parser assumptions; medium for current API | Not configured; implement read-only balance/transactions first |
| INFO portal handoff | Current Shuimuli `info.rs`/`info_client.rs`, cross-checked against the same BSL snapshot | `/b/yyfw/vyyfwxx/info/portal_fg/common/onlineAppRedirect` | Authenticated INFO/WebVPN cookie and CSRF; `yyfwid` identifies the application | `{object:{roamingurl:string}}` with the URL retained as an opaque value; a 200 HTML login page is not success | High for Shuimuli’s parser boundary; medium for deployment mapping | Partially implemented as a generic handoff, with no news adapter |
| INFO/news feed and subscriptions | `thu-info-app@65b9db5`, `news.ts`, `constants/strings.ts`, news models | `/b/info/xxfb_fg/xnzx/template/more`, search route, detail route, source/channel/subscription routes | Existing INFO/WebVPN session and XSRF/CSRF value; source assumes login can be reused | List JSON has `object.dataList` or `object.resultsList`; items carry title, URL, ID, time, source, channel, top/favorite flags; mutations return `{result:"success"}` | High for static route and shape; medium for current deployment | Shuimuli has a standalone `info_news` profile/parser, but no shared INFO transport/session, Flutter DTO, or complete news adapter |
| Dormitory health and electricity | `thu-info-app@65b9db5`, `dorm.ts`, `constants/strings.ts` | WebVPN HTTP profile for `weixin_health_linechart.aspx`, `netweb_user/recharge_ele.aspx`, `Netweb_List/...` | Identity/INFO session followed by dorm/electricity roaming; legacy ASP.NET cookies and form state | Health starts with HTML containing a chart element and ends in an image/chart payload; electricity remainder and history are HTML; recharge uses hidden fields and a payment form | High for static paths and HTML selectors; low-to-medium for current deployment | No catalog entry; add a separate dorm/electricity service only after read-only proof |
| Classroom availability | `thu-info-app@65b9db5`, `basics.ts`, classroom model, `constants/strings.ts` | `portal3rd.do?url=/portal3rd.do&m=jasJy_Xs_Js_index`; `pk.classroomctrl.do?m=qyClassroomState&classroom=...&weeknumber=...` | Existing INFO/WebVPN session; building parameter is GB2312 encoded in the observed source | HTML is parsed into building/week records and a classroom-by-42-slot status matrix | Medium-to-high for static parser; medium for current deployment | Not configured; suitable as a separate read-only service |

## Library

### Confirmed facts from the reference source

The pinned [`library.ts`](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/lib/library.ts) separates at least three library systems:

1. A seat/area service behind the WebVPN library home.
2. A seat socket-status endpoint on `app.cs.tsinghua.edu.cn`.
3. A room-booking system under `cab.lib.tsinghua.cn` with its own `ic-web` API and SSO handoff.

The route profile in the pinned [`constants/strings.ts`](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/constants/strings.ts) uses these path families:

| Operation | Observed route/profile | Observed request/response behavior |
| --- | --- | --- |
| Library bootstrap | WebVPN target ending in `/home/web/f_second` | The HTML is searched for `access_token`. The token is later sent with seat booking. |
| Library list | `/api.php/areas/1/tree/1` | The parser expects `JSON.parse(body).data.list`, then maps `id`, `name`, `nameMerge`, `enname`, `ennameMerge`, and `isValid`. |
| Floors/sections | `/api.php/areas/{id}` and `/api.php/areas/{id}/date/{YYYY-MM-DD}` | The same `data.list` convention is used. Nodes contain `childArea`; section fields include `TotalCount`, `UnavailableSpace`, `point_x2`, and `point_y2`. The client derives available seats as `TotalCount - UnavailableSpace`. |
| Day segments | `/api.php/areadays/{sectionId}` | The parser expects an array with `day`, `startTime`, `endTime`, and `id`; it selects today or the next day and uses the segment ID in the seat request. |
| Seats | `/api.php/spaces_old?area=...&segment=...&day=...&startTime=...&endTime=...` | The parser expects a list of nodes with `id`, `name`, `status`, and `area_type`. It combines this with `https://app.cs.tsinghua.edu.cn/api/socket?sectionid=...`, whose elements are matched by `seatId` and expose a socket `status`. |
| Seat booking | `/api.php/spaces/{seatId}/book` | The observed body includes `access_token`, `userid`, `segment`, `type`, and `operateChannel=2`. The response is parsed as JSON and returned as a `{status,msg}` object. |
| Seat booking records | WebVPN target ending in `/user/index/book` | The observed response is HTML. Rows under a `tbody` are mapped to booking ID, position, time, status, and an optional cancellation ID. This is a seat booking record, not proof of a circulation-loan API. |
| Library catalog search | WebVPN target ending in `/Search/ResBooks?bookName=...&page=...` | The response is HTML. `.p-fbox` entries are mapped to `bookId`, title, ISBN, author, publisher, and a WebVPN image URL. Pagination text is parsed from a Chinese “count/pages” string. |
| Catalog book detail | WebVPN target ending in `/Search/BookDetail?bookId=...` | The response is HTML. A table is mapped to title, author, publisher, ISBN, version, volume, and chapter links. A page containing “请您登录个人INFO账户查看教参全文” is treated as requiring login. |
| Room booking SSO | `ic-web/auth/address` followed by a CAB root; then `ic-web/auth/userInfo` | The source replaces the CAB origin with the WebVPN CAB profile, resolves an identity login URL, and calls the `cab` roaming policy. It verifies `pid` against the INFO user ID and stores `accNo`. |
| Room inventory and records | `ic-web/roomDevice/roomInfos`, `ic-web/reserve?sysKind=1...`, `ic-web/reserve/resvInfo?...` | The CAB JSON envelope is `{code,message,data}` and success requires `code === 0`. `data` is a room-kind list, a resource list with reservation rules/usage, or a booking-record list. |

The library models make the response boundary concrete. An area/section has a numeric ID, bilingual names, validity, counts, and optional coordinates. A seat has an ID, name, validity, an internal `type`, and a socket status of `available`, `unavailable`, or `unknown`. A CAB room resource has room/device IDs, reservation rules, opening times, and a list of existing usage intervals.

The route and shape evidence is strong enough to design a parser, but the meaning of some fields is not. In the reference model, `area_type` is explicitly described as unknown and intended for internal use. Shuimuli should keep it as an opaque numeric field until a fixture or live response establishes its semantics.

### Auth and session prerequisite

The source’s normal wrapper requires a non-empty INFO user/session and reuses the existing cookie jar. The library seat endpoints are called through WebVPN, so a Rust adapter needs the identity-to-INFO handoff and the library WebVPN cookies in one transport. Seat booking additionally depends on the token extracted from the library home HTML.

Room booking is a separate service session layered on the same identity. The adapter must not assume that a successful library seat request proves that the CAB session exists. The `auth/userInfo` response is the session proof in the observed implementation: `pid` must match the authenticated user and `accNo` is needed for booking.

### Hypotheses and open questions

- The route fragments and field names may still be deployed behind different WebVPN mappings. The long mapping component in the reference constants is a deployment detail and must not become a global Shuimuli URL constant.
- `getBookingRecords` is visibly a seat-reservation history. It does not prove the existence or shape of circulation loans, fines, or a personal library account endpoint. The current Shuimuli catalog advertises `read_library_loans` and `read_library_fines`; keep those capabilities `not_configured` until a dedicated route and response fixture is found.
- The reference source’s seat operation is a write. Its JSON `{status,msg}` result needs a post-write read-back or an equivalent server proof before Shuimuli reports a successful booking.
- The catalog search parser and the seat/room service may use different session cookies. Treat them as separate profiles until one authorized session trace proves otherwise.

### Recommended Rust vertical slice

Start with a read-only `LibraryClient` that can:

1. establish or verify the library WebVPN session;
2. parse the area tree and date/segment list with strict JSON shape checks;
3. fetch seat state and optionally merge socket state as a separately sourced field;
4. return cleaned `LibraryArea`, `LibrarySection`, `LibrarySeat`, and `LibraryDay` DTOs;
5. classify a 200 login page, missing `data.list`, malformed date values, and an expired session separately.

Add the catalog search as a separate profile after the seat read path. Add CAB room booking only after its `code/message/data` parser and SSO state machine have fixtures. Keep all booking actions behind a distinct capability and do not map a successful read-only library status to booking availability.

### License boundary

The evidence source is the current `thu-info-app` monorepo at BSL 1.1. Use its routes, field names, state transitions, and response shapes as behavior-only references. Do not copy `library.ts`, its mocks, its HTML selectors as code, its fixtures, or its UI/assets into Shuimuli. If direct reuse is ever proposed, the BSL text and the specific file boundary need separate review; it is not covered by the old archived MIT license of `thu-info-lib`.

## Campus card

### Confirmed facts from the reference source

The pinned [`card.ts`](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/lib/card.ts) uses a card-specific SSO and direct card service APIs. The observed route profile is:

| Operation | Observed route/profile | Observed request/response behavior |
| --- | --- | --- |
| Card SSO | Identity `card` policy with payload `eea30cbedcaf97c69d28b2d92f22a259/0?/userindex` | After the identity handoff, the source calls `https://card.tsinghua.edu.cn/login/getUserInfoFromToken` and stores `loginuser`. |
| Card information | `https://card.tsinghua.edu.cn/business/getCardUserinfo` | JSON request `{idserial: loginuser}`. The returned object is mapped from `baseAccount` and the first element of `cardInfos`. |
| Photo | `https://card.tsinghua.edu.cn/myaccount/showDbImage?idserial=...` | The URL is constructed from the current card ID. This is an opaque image endpoint and should not be fetched by Flutter directly. |
| Transactions | `https://card.tsinghua.edu.cn/business/querySelfTradeList` | JSON request includes `idserial`, `starttime`, `endtime`, `tradetype`, `pageSize=10000`, and `pageNumber=0`. The parser expects `resultData.rows`. |
| API version | `https://app.cs.tsinghua.edu.cn/api/CardIVersion` | The source uses a numeric `version` to decide whether card recharge support is available. This is not a card data response. |
| Account actions | `modifyPwdByPhoneVerify`, `modifyCardMaxConsamt`, `cardReportLoss`, `solutionHang`, and recharge routes under `card.tsinghua.edu.cn` | These are write or payment actions and are outside the first Shuimuli slice. |

The common response wrapper is unusual and must remain a card-specific parser. The source first parses `{data, success, resultData}`. When `success` is true it returns `resultData`. When it is false, it treats the first 16 characters of `data` as an AES key and the remainder as ciphertext, decrypts with AES-ECB/PKCS7, parses a nested object, requires nested `success === true`, and returns nested `resultData`. This behavior is an observation of the reference parser, not a license to copy its cryptographic implementation.

The mapped card-info record contains identity fields, department fields, validity timestamps, `baseAccount.balance`, and the first card’s ID, status, last transaction time, daily limit, and one-time limit. The source divides balance and transaction amounts by 100. A transaction record contains ID, summary, timestamp, post-transaction balance, amount, merchant address/name, and transaction name. The observed transaction type values are `-1` for any, `1` for consumption, `2` for recharge, and `3` for subsidy.

### Auth and session prerequisite

The card adapter depends on two layers:

1. a valid identity session capable of the card SSO handoff; and
2. a card service session/token whose `getUserInfoFromToken` result matches the current identity.

The source calls the token check before card reads and re-runs the card SSO if the account is missing or does not match. Shuimuli should keep this check inside Rust and bind it to the same account-scoped runtime. A card cookie or token must not be persisted in the catalog DTO or sent over the Flutter bridge.

### Hypotheses and open questions

- The direct `card.tsinghua.edu.cn` API and its encrypted fallback were observed in the pinned source, but no live response was captured in this workspace. The exact JSON types, date formats, and encryption fallback behavior need redacted fixtures and an authorized read-only check.
- It is not established whether the card service will continue to accept a card SSO obtained from the current INFO/WebVPN flow on every platform. Keep the SSO profile configurable and keep HTTP status, redirect, outer `success`, nested `success`, and account mismatch as distinct errors.
- Card balance amounts are represented as cents in the observed raw fields, but Shuimuli should verify this against a controlled response before exposing a currency amount.
- Card recharging, loss reporting, password change, and limit changes can have financial or account consequences. They require independent product and protocol design after read-only status is stable.

### Recommended Rust vertical slice

Implement only:

- `CampusCardSession` for card SSO and account identity verification;
- `get_card_info` with strict `baseAccount`/`cardInfos` validation;
- `list_card_transactions` with bounded date windows and pagination rather than the reference’s unbounded `pageSize=10000` default;
- redacted debug output and account mismatch handling;
- fixtures for plaintext success, encrypted fallback success, nested failure, malformed `cardInfos`, and an expired card session.

The bridge should expose cleaned balance/transaction DTOs and a stable “reauthenticate card service” state. It should not expose the raw encrypted `data`, card cookies, photo URL, or direct API host.

### License boundary

The card route and parser evidence comes from BSL 1.1 `thu-info-app`, so it is behavior-only. Do not copy `card.ts`, its AES helper code, card mocks, or card UI. The route names, field names, and observed envelope can guide an independently written Rust profile. The BSL license remains relevant even though the card service itself is operated by the university.

## INFO portal and news

### INFO portal handoff: confirmed facts

Shuimuli’s current [`InfoPortalProfile`](../rust/src/info.rs) already captures the stable part of the INFO handoff:

- path: `/b/yyfw/vyyfwxx/info/portal_fg/common/onlineAppRedirect`;
- parameters: `yyfwid`, `_csrf`, and `machine=p`;
- supported placement: query or form, because deployments and callers can differ;
- response proof: a JSON object containing a non-empty string at `object.roamingurl`;
- safety boundary: the returned WebVPN URL is opaque, and its host mapping is not reconstructed in the INFO parser.

The pinned BSL source uses the same service route under its WebVPN mapping and obtains an `XSRF-TOKEN` through a cookie endpoint before making INFO calls. Its general roaming behavior parses `object.roamingurl`, follows the service-specific handoff, and reuses the cookie jar. The current Shuimuli client similarly requires a caller-owned Cookie transport and rejects a successful HTTP 200 HTML login page when the JSON proof is absent.

### News routes and response shape

The pinned [`news.ts`](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/lib/news.ts) and its route constants describe a read-first news profile:

| Operation | Observed route/profile | Observed response shape |
| --- | --- | --- |
| News list | `/b/info/xxfb_fg/xnzx/template/more`; query contains `oType=xs`, `lydw`, `lmid`, `currentPage`, `length`, and `_csrf` | `{object:{dataList:[...]}}`. Each item has encoded `bt`, `url`, `xxid`, `time`, `dwmc_show`, `yxzd`, `lmid`, and `sfsc`. The source decodes title and URL and derives `topped` from `yxzd`. |
| News search | `/b/xnzx/search/info/xxfb_fg/teacher/getMobilePageList`; `_csrf` is in the URL and `esParamClass` carries JSON containing keyword/filter/order/page | `{object:{resultsList:[...]}}` with the same core fields; title HTML is stripped after decoding. |
| News detail | `/b/info/xxfb_fg/xnzx/template/detail`; PDF/download prefixes are separate | Detail handling is HTML or a linked/redirected document. It is not a stable JSON record. |
| Channel/source lists | `/b/info/xxfb_fg/teacher/lm/subscribe/getlmListByDwh` and `/b/info/gxfw_fg/common/querySubscribeInformationUnitList` | Channel response is `{object:{lmlist:[{id,title_zh,title_en}]}}`; source response is `{object:[{id,text}]}`. |
| Subscription list | `/b/info/gxfw_fg/common/querySubscribeConditionNameList/XXFB` | `{object:[{id,fbdwmcList,lmmcList,pxz,titile,bt}]}` mapped to a subscription record. |
| Subscription feed | `/b/info/gxfw_fg/common/querySubscribeInfomationPageList` | `{object:{resultList:[...]}}` and a page/subscription request body. |
| Favorite/subscription mutation | `addFavorite`, `delFavorite`, `addSubscribeCondition`, `deleteSubscribeCondition/{id}/XXFB` | The source treats `{result:"success"}` as success. These are write capabilities. |

The source’s channel identifiers include `LM_BGTG`, `LM_ZYGG`, `LM_JWGG`, `LM_KYTZ`, `LM_HB`, `LM_TTGGG`, `LM_JYGG`, and other channel tags. The IDs are useful for a future profile, but the UI should receive localized channel metadata from the parsed channel list rather than hard-code source names.

### Auth and session prerequisite

The feed functions assume that the INFO login has already established the WebVPN/service cookie. They obtain a CSRF value from the WebVPN cookie helper and attach it to requests. In Shuimuli, the portal handoff and the news application should share the Rust Cookie transport, but the news adapter should not reuse the INFO `onlineAppRedirect` response parser for news data. News list/search/detail each need their own response classification.

### Hypotheses and open questions

- The news route family and JSON keys are clear in the pinned source, but no current-server response was captured. The source may be using deployment-specific `lydw` or `lmid` values that are not stable across years.
- A 200 HTML login page, a WebVPN error page, and a valid news JSON response can all be returned through the same proxy. Content type and body shape must be checked together; status code alone is insufficient.
- News detail URLs and PDF/download paths can be external or WebVPN-wrapped. They must be treated as server-provided opaque links and subject to redirect policy before any document fetch.
- The current Shuimuli catalog’s `ReadAnnouncements` capability is a product-level promise only. It should remain unavailable until a Rust news adapter produces validated `NewsItem` records.

### Recommended Rust vertical slice

Implement the following in a new news-specific module that consumes the existing INFO transport:

1. list the default news page with a bounded page size;
2. validate `object.dataList`, required string fields, channel IDs, and encoded title/URL values;
3. normalize titles and dates while retaining the source ID and channel;
4. classify login HTML, malformed JSON, missing lists, HTTP errors, and expired CSRF separately;
5. add detail retrieval only after a safe document/HTML policy is defined.

Defer favorites and subscriptions. They are writes, and the source’s `{result:"success"}` response needs a state read-back or a strong idempotency policy before the UI reports success.

### License boundary

The news source is BSL 1.1 and is behavior-only. The separate `InfoTsinghuaRSS` project listed in the local reference material is recorded as GPL-3.0; it may be consulted for feed behavior, but its parser, server code, fixtures, and deployment assets must not be copied or linked into a non-GPL Shuimuli application. The current audit did not use that project as route evidence, so its details do not override the pinned `thu-info-app` snapshot.

## Dormitory, electricity, and laundry

### Confirmed facts from the reference source

The pinned [`dorm.ts`](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/lib/dorm.ts) covers a dormitory health page and an electricity subsystem. Its constants use a WebVPN HTTP profile with these paths:

| Operation | Observed route/profile | Observed response shape |
| --- | --- | --- |
| Dormitory health score | `/weixin/weixin_health_linechart.aspx?id=0` | The first HTML page must contain `#weixin_health_linechartCtrl1_Chart1`; its `src` is combined with the WebVPN root and fetched as the chart/image payload. |
| Electricity recharge page | `/netweb_user/recharge_ele.aspx` | Legacy ASP.NET HTML form. The following request depends on hidden `__VIEWSTATE` and `__VIEWSTATEGENERATOR` values. |
| Electricity payment form | `/netweb_user/recharge_pay_ele.aspx` | The source posts `write_money`, room/student fields, a payment choice, and ASP.NET hidden fields, then parses `#banksubmit` and forwards a payment form. |
| Electricity payment history | `/Netweb_List/netweb_ele_pay_record.aspx` | HTML table `.myTable`; the parser returns six text values per data row. |
| Electricity remainder | `/Netweb_List/Netweb_Home_electricity_Detail.aspx` | HTML labels `#Netweb_Home_electricity_DetailCtrl1_lblele` and `#Netweb_Home_electricity_DetailCtrl1_lbltime` are mapped to `{remainder:number,updateTime:string}`. A login-page input is treated as an auth error. |
| Dorm password reset | `/Netweb_List/ChangePassword.aspx` | HTML form with hidden inputs and an event target; this is a write action and is out of scope for the first slice. |

The source uses an identity roaming payload for the dorm/electricity service and reuses the authenticated WebVPN cookie. The electricity forms are read as GBK in the observed implementation. That encoding is part of the profile and must not be replaced by UTF-8 without a fixture showing that the current deployment changed.

### Auth and session prerequisite

The read functions require the INFO identity session, then roam into the dorm/electricity WebVPN target. A successful identity login alone is not proof that the dorm page is authenticated: the page must have the expected chart or electricity fields. For the remainder endpoint, the presence of `net_Default_LoginCtrl1_txtUserName` is explicit evidence of an unauthenticated page in the reference parser.

### Hypotheses and open questions

- The ASP.NET page IDs, GBK encoding, and WebVPN target mappings may be legacy deployment details. They are sufficient to build fixtures but not to promise current availability.
- The health-score return value is represented as a string in the source and its mock is base64-like. Shuimuli should model the final chart as an opaque byte/image payload only after checking the transport’s content-type and encoding rather than assuming that every string is base64.
- Electricity remainder/history is a reasonable first read-only capability. Recharge, payment, and password reset must remain disabled until a separate authorization and post-action verification design exists.
- The local reference table mentions `zrt/thu-xiyi` for dormitory laundry status and idle reminders, but the current local audit does not contain a pinned route, response fixture, or license file for that project. No laundry endpoint or response shape is confirmed here. Treat laundry as a separate low-confidence profile, never as an extension of the electricity client.

### Recommended Rust vertical slice

Start with `DormElectricityClient` for:

- remainder only;
- payment-history read only;
- strict GBK/HTML parsing with selector and login-page checks;
- bounded, account-scoped cache entries with an observation timestamp;
- explicit errors for missing fields, login pages, malformed numbers, and stale page templates.

Add health score after the binary/image response boundary is tested. Keep recharge, payment, and password reset out of the initial bridge. If laundry becomes a product priority, first obtain a current, license-cleared protocol source and an authorized response capture; create a separate `LaundryProfile` with its own authentication and polling limits.

### License boundary

The electricity and health evidence in this section is from BSL 1.1 `thu-info-app` and is behavior-only. The local reference material treats `thu-xiyi` as an old/uncertain project; its license and current protocol are not confirmed in this audit, so it is also behavior-only. Do not copy its cloud functions, mini-program code, API constants, icons, or notification logic.

## Classroom availability: an additional useful read-only service

### Confirmed facts from the reference source

The pinned [`basics.ts`](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/lib/basics.ts) provides a useful read-only capability independent of personal course data:

- list route: a WebVPN page ending in `portal3rd.do?url=/portal3rd.do&m=jasJy_Xs_Js_index`;
- state route: a WebVPN page ending in `pk.classroomctrl.do?m=qyClassroomState&classroom=...&weeknumber=...`;
- the building value is encoded as GB2312 in the observed URL;
- the list parser extracts a building name, `searchName`, and a week number from links;
- the state parser extracts valid week numbers, seven dates, and each classroom’s status array.

The internal status mapping has 42 slots per classroom, starting Monday, with classes for teaching, exams, borrowed rooms, disabled rooms, and available rooms. The parser rejects unknown CSS classes and treats an HTML page containing the WebVPN title or timeout message as an error rather than as an empty building list.

### Auth, response shape, and confidence

The source calls the classroom operations through the default INFO roaming policy, so they require the existing INFO/WebVPN session. Both responses are HTML and must be parsed as HTML, not treated as JSON. The static route and model are medium-to-high confidence because the parser and model agree; current deployment availability is unverified.

### Recommended slice and license boundary

This is a good first “other campus capability” after INFO/news because it is read-only and has no payment or account mutation. Implement a separate profile with GB2312 query encoding, a seven-day/42-slot DTO, and strict handling of login pages and unknown status classes. The source is BSL 1.1, so the route/profile and state semantics are behavior-only; do not port its HTML parser or mock data.

## Other candidates and exclusions

### Sports reservation

The same BSL snapshot contains a sports profile under `gymbook`, `gymsite/cacheAction`, and `pay/payAction`. Its read response is HTML with embedded JavaScript calls such as `resourceArray.push`, `addCost`, `markResStatus`, and `markStatusColor`; the parser maps these to resource IDs, time sessions, field names, costs, booking locks, user type, and payment status. The observed read path uses the default INFO roaming policy. Reservation and payment cross several GBK HTML forms, CAPTCHA, payment checks, and payment-code redirects. This is medium-confidence behavior evidence and a poor first write slice. Keep it separate from classroom availability and mark it unavailable until read-only fixtures exist.

### Laundry

No current, license-cleared route or response shape is confirmed in the local evidence. The old `thu-xiyi` reference can inform the idea of polling machine status and notifying on an idle machine, but it is an unknown-license/old behavior reference. Do not invent a route from its name or merge it into dormitory electricity.

### Sources that do not establish THU campus routes

`BenderBlog/traintime_pda` is an XDU application. Its MPL-2.0 UI/repository structure can inform responsive layouts, but its endpoints and data fields are for Xidian and are not protocol evidence for Tsinghua. `NextTHUxk` is a useful product reference for selection workflows, but the pinned local audit found no root `LICENSE` and GitHub reported no recognized license; its README’s MIT phrase does not establish a code license. Neither source should supply a campus-services adapter without a separate route audit.

## Licensing and source-use matrix

The table records the boundary used for this audit. “Behavior-only” means that the source may be read to compare routes, response shapes, error states, and product behavior; it does not authorize copying source code, tests, fixtures, assets, data, or branding.

| Source | License status in the local evidence | Use in Shuimuli |
| --- | --- | --- |
| [`thu-info-app@65b9db5`](https://github.com/thu-info-community/thu-info-app/tree/65b9db507e07ec142f6d6bd98988236151276306) | Root `LICENSE` is BSL 1.1; licensor `UNIDY2002`; Additional Use Grant `None`; four-year Change Date; Change License MIT. | Behavior-only for all campus service routes in this document. Do not copy or link its library/card/news/dorm parsers, mocks, fixtures, assets, or branding. The old archived `thu-info-lib` MIT license does not apply to this current monorepo. |
| [`InfoTsinghuaRSS`](https://github.com/84634E1A607A/InfoTsinghuaRSS) | Recorded in the local reference material as GPL-3.0; not used as the primary route evidence in this audit. | Behavior-only feed/product reference. Do not copy, link, or port its parser/server implementation into Shuimuli. |
| [`GoAuthing`](https://github.com/z4yx/GoAuthing) | GPL-3.0 in the local license audit. | Wire-level behavior comparison only for network authentication. Do not copy or link its implementation into a non-GPL Shuimuli binary. |
| [`thuservices/thuservices`](https://github.com/thuservices/thuservices) | License not confirmed in the local evidence. | Protocol archaeology only. Do not copy code, scripts, endpoints as current facts, data, or assets. |
| [`zrt/thu-xiyi`](https://github.com/zrt/thu-xiyi) | Old/uncertain source; license and current route were not confirmed in this audit. | Laundry behavior idea only. Do not copy code, cloud functions, mini-program resources, or API constants. |
| [`smartThise/NextTHUxk@9c8488a`](https://github.com/smartThise/NextTHUxk/tree/9c8488a888601cb2f48c1f5d26fc9129b0d607e4) | No root `LICENSE`; GitHub license metadata was null. README mentions MIT for the project, but code license remains unverified; evaluation data is separately described as CC BY-NC 4.0. | Behavior-only for selection UX/protocol ideas. Do not copy code or evaluation data until both licenses are independently cleared. |
| [`BenderBlog/traintime_pda@c40c4e2`](https://github.com/BenderBlog/traintime_pda/tree/c40c4e226784a09b497dfce1e10fb9534dfc821d) | MPL-2.0 root license with file-level SPDX variants recorded in the local audit. It is an XDU project. | UI/layout and state organization reference only. If code is ever reused, preserve the applicable file-level MPL/Apache/MIT obligations and notices; its endpoints are not THU evidence. |
| [`thu-learn-lib@d74784a`](https://github.com/Harry-Chen/thu-learn-lib/tree/d74784aeb39ef05a9f8e77782ecb492cc0c011a5) | MIT. | Adjacent Learn protocol reference. Direct code reuse would require retaining the MIT notice; the campus-service slices in this document do not copy it. |
| [`thu-calendar-sync@519b81c`](https://github.com/ZelinZhou-THU/thu-calendar-sync/tree/519b81c5fdc7ed1d1f6d6b86e0349b0c097ae744) | MIT. | Identity/Registrar behavior reference. Retain the MIT notice if code is ever reused; do not use its `/f` Learn roaming route to settle the separate `/b`/`/f` deployment difference. |
| [`tunet-rust@9727f20`](https://github.com/Berrysoft/tunet-rust/tree/9727f20667c4a54ff8d93a766f3b14b0fa73971a) | MIT. | Network protocol and Rust layering reference. Retain the MIT notice if code is reused; its digest implementation is not a fallback for unrelated services. |
| [`thu-info-lib@622d54c`](https://github.com/thu-info-community/thu-info-lib) | Archived historical repository with MIT license; the README says it migrated to the current BSL monorepo. The audited commit is `622d54caf750c90670af8f6a242dcde39667da`. | Historical API-evolution reference only. Do not treat it as current server evidence or as permission to copy current BSL code. |

For future implementation work, keep a small source ledger next to the Rust adapter in review notes: repository URL, fixed commit, file path, license text, whether any code was reused, and any required MIT/MPL notices. The current source should be rewritten from the protocol facts and verified with Shuimuli-owned fixtures.

## Recommended implementation order and acceptance evidence

The order below keeps the first slices read-only and uses the strongest existing Shuimuli boundary:

1. **INFO/news list.** Reuse the existing INFO Cookie/CSRF and opaque-redirect transport, but add a separate news parser. Acceptance evidence: valid `object.dataList`, an expired-session HTML page, malformed JSON, an empty valid list, and a server error.
2. **Library seat and socket read.** Implement area, day, section, seat, and independent socket reads before any booking. Acceptance evidence: nested `childArea`, missing `data.list`, a login page with HTTP 200, socket merge and standalone socket status, an invalid date, and an expired WebVPN session.
3. **Campus card read.** Implement SSO verification, balance, and transaction reads. Acceptance evidence: outer success, encrypted fallback, nested failure, account mismatch, cents conversion, and bounded transaction dates.
4. **Dorm electricity read.** Implement remainder and payment-history parsing with the observed encoding. Acceptance evidence: GBK HTML, login page, missing selector, invalid numeric remainder, and a valid empty history table.
5. **Classroom availability.** Implement building list and weekly state as a separate profile. Acceptance evidence: GB2312 building query, seven dates, 42 statuses, unknown CSS class, and timeout/login HTML.
6. **Library catalog and CAB room booking.** Add only after the seat adapter has a stable session abstraction. Acceptance evidence: CAB `code/message/data`, `pid` mismatch, room inventory, date range, and booking read-back.
7. **Writes and payments.** Keep seat booking, news subscriptions/favorites, card actions, electricity recharge, dorm password changes, sports booking, and laundry notifications out of the first bridge. Each needs its own idempotency, confirmation, and post-action verification design.

Every adapter should preserve these Rust-owned boundaries:

- one account-scoped Cookie transport per authenticated runtime;
- service-specific route/profile types rather than a shared URL constant;
- strict HTML/JSON/JSONP envelope validation;
- explicit distinction between a 200 login page and a valid empty result;
- no raw cookies, tickets, CSRF values, HTML, encrypted card payloads, or opaque WebVPN URLs in Flutter DTOs;
- `unknown`, `requires_authentication`, `degraded`, and `not_configured` statuses that reflect evidence rather than optimistic UI availability.

## Local paths and fixed sources

The following workspace paths were checked while preparing this audit:

- [`docs/reference-audit-2026.md`](reference-audit-2026.md)
- [`docs/protocols.md`](protocols.md)
- [`docs/service-catalog.md`](service-catalog.md)
- [`rust/src/info.rs`](../rust/src/info.rs)
- [`rust/src/info_client.rs`](../rust/src/info_client.rs)
- [`rust/src/service_catalog.rs`](../rust/src/service_catalog.rs)

The primary external snapshot is [`thu-info-app@65b9db5`](https://github.com/thu-info-community/thu-info-app/tree/65b9db507e07ec142f6d6bd98988236151276306). The local checkout used for static inspection was `/tmp/shuimuli-reference-audit-20260911/thu-info-app`; it is outside the Shuimuli workspace and was not modified.
