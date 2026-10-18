# Dorm/electricity and classroom availability protocol audit

Audit date: 2026-09-11 (Asia/Singapore)

This document records protocol evidence for two later Shuimuli Rust read-only slices:

- dormitory health and electricity;
- classroom availability.

It is an implementation audit, not a product specification. It records behavior visible in pinned source snapshots and identifies what still needs a fixture or an authorized server check. It makes no claim that any referenced endpoint is currently reachable, and it makes no user-interface or service-availability promise.

No real account, password, Cookie, ticket, payment, personal record, or live response was used for this audit.

## Evidence rules and source boundary

A **confirmed fact** is visible in a cited local audit, pinned source file, model, or transport helper. It describes observed source behavior; it does not prove current server behavior.

A **hypothesis** is an inference about deployment, field meaning, encoding, session lifetime, or a future Rust design that still needs a redacted fixture or an authorized read-only request. Hypotheses must remain outside hard-coded protocol constants until verified.

Confidence is split conceptually into two questions:

- **Static protocol confidence**: how clearly the route, selectors, and parser behavior are shown by the source.
- **Current deployment confidence**: how likely the same route and response still work now. The local evidence contains no live proof, so this is usually lower.

The primary protocol source is the pinned [thu-info-app snapshot at commit 65b9db5](https://github.com/thu-info-community/thu-info-app/tree/65b9db507e07ec142f6d6bd98988236151276306), especially:

- [dorm.ts](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/lib/dorm.ts);
- [basics.ts](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/lib/basics.ts);
- [constants/strings.ts](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/constants/strings.ts);
- [models/home/classroom.ts](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/models/home/classroom.ts);
- [utils/network.ts](https://github.com/thu-info-community/thu-info-app/blob/65b9db507e07ec142f6d6bd98988236151276306/packages/thu-info-lib/src/utils/network.ts).

The local [campus-services-audit.md](campus-services-audit.md) is the immediate route and licensing summary. The local [reference-audit-2026.md](reference-audit-2026.md) fixes the reference commit, records the current repository license boundary, and states that the work has no live proof. The attached reference notes rank thu-info-app as the strongest campus protocol source, mention THUCourseHelper as an older MIT product and empty-classroom reference, and mention thuservices as protocol archaeology with an unconfirmed license. Those notes help select and cross-check sources, but they do not provide a pinned route or response fixture for the two capabilities here; route facts below therefore come from the pinned thu-info-app files and the existing local audit.

The current Shuimuli INFO/WebVPN boundary is documented in [rust/src/info.rs](../rust/src/info.rs), [rust/src/info_client.rs](../rust/src/info_client.rs), and [rust/src/transport.rs](../rust/src/transport.rs). A future adapter should use that Rust-owned transport/session boundary. Cookies, tickets, opaque WebVPN URLs, HTML, hidden form state, and raw chart payloads must stay inside Rust.

## Shared profile facts

The two service families are reached through different roaming profiles even though both start from the identity and INFO ecosystem.

### Dormitory/electricity profile

The pinned source invokes the dormitory health operation through the identity profile family named id and the opaque target selector 0a993de7e533cd43a594459abdcab27d/0. Electricity reads use the same profile family and the selector 0a993de7e533cd43a594459abdcab27d/1. Dorm password change uses a separate selector, 051bb58cba58a1c5f67857606497387f.

After roaming, the source reuses the WebVPN Cookie jar for the service request. The selector values are observed route-profile inputs, not user data and not a general-purpose URL base. The long WebVPN mapping segments in the reference constants are deployment details; a Rust implementation should represent the service profile explicitly instead of joining arbitrary strings in a higher layer.

### Classroom profile

The classroom list and state operations use the default roaming profile with the opaque target selector 40470BB47E0849E9EF717983490BC964. Both operations then issue HTML GET requests through the same account-scoped WebVPN session.

The list and state endpoints are separate requests. A successful building list does not prove that the weekly state request is authorized or that its HTML template is still compatible.

### Transport and expiry behavior visible in the reference helper

The reference network helper:

- accepts HTTP 200 and 201 as successful statuses;
- follows redirects in its Node path with a bounded limit;
- updates a manually maintained Cookie jar;
- chooses response decoding from Content-Type when a charset is present;
- treats image, PDF, and octet-stream responses as base64-like binary output in its cross-platform helper;
- defaults to UTF-8 when no response charset is available.

These are observations of the reference helper. They are not a reason to copy the helper. Rust should retain separate status, redirect, decode, session-expiry, and parser errors so a 200 login page cannot become an empty data result.

## Dormitory health chart

### Confirmed facts

The route constant is the WebVPN HTTP profile ending in:

    /weixin/weixin_health_linechart.aspx?id=0

The first request is an HTML GET. The parser requires exactly one element matching:

    #weixin_health_linechartCtrl1_Chart1

It reads that element's src attribute, combines the returned relative path with the WebVPN root used by the reference profile, and performs a second GET for the chart payload. The source returns the second response as a string. The bundled mock is base64-like, but that mock does not prove that the live response is always base64 or that the chart value has a stable semantic scale.

The request is preceded by the identity roam described in the shared dormitory/electricity profile. The Cookie jar must remain the same across roaming, the bootstrap HTML request, and the chart fetch.

### Protocol record

| Field | Observed record |
| --- | --- |
| Evidence source | Pinned dorm.ts, constants/strings.ts, and the existing dorm/electricity section of campus-services-audit.md |
| Route/profile | Dorm identity selector 0a993de7e533cd43a594459abdcab27d/0; GET /weixin/weixin_health_linechart.aspx?id=0; follow the relative src from the chart element |
| Request encoding | The id=0 query is ASCII. No explicit GBK or GB2312 response decoder is used for the bootstrap HTML in the observed function |
| Chart encoding | The reference transport may emit image or octet-stream data as base64-like output. The actual live Content-Type and whether the chart is an image or text payload remain unverified |
| Auth/session boundary | Identity/INFO session, then dorm WebVPN roam; the bootstrap and chart fetch share the account-scoped WebVPN Cookie jar |
| Response shape/selectors | HTML bootstrap with one chart element and a src attribute, followed by a chart/image response |
| Error/expiry concerns | Missing or duplicate chart selector; missing src; relative URL that cannot be safely resolved; HTTP error; 200 HTML login page; WebVPN timeout page; non-chart Content-Type; stale chart markup |
| Static protocol confidence | High for route and selector; medium for the final payload representation |
| Current deployment confidence | Medium to low; there is no live or redacted current response |
| Safe order | 6, after the shared decoder/error fixtures and the two simple read-only electricity parsers |

A future Rust DTO should expose only a validated, bounded chart payload or a typed “unsupported payload” error. It should not expose the raw src, WebVPN root, HTML, Cookie, or roaming selector.

### Hypotheses and open questions

- The health value may be an image, an encoded chart, or another binary representation. The source's base64-like mock is evidence of one test boundary, not a confirmed wire contract.
- The chart page may use a legacy character encoding, but the observed health function does not explicitly request GBK or GB2312 for the bootstrap response. Do not force either encoding without a byte fixture or a response charset.
- Missing the chart selector is treated as an authentication failure in the reference source. A Rust adapter should preserve the distinction between a login/expiry page and a changed but authenticated page template.

### License boundary

The route, selector, and response behavior come from the current thu-info-app monorepo, whose root license is BSL 1.1 with no Additional Use Grant according to [reference-audit-2026.md](reference-audit-2026.md). They are behavior-only evidence. Do not copy its dorm parser, mocks, chart payload, constants, Cookie code, or branding. The old archived thu-info-lib MIT license does not apply to this current monorepo.

## Electricity remainder

### Confirmed facts

The route constant is the WebVPN HTTP profile ending in:

    /Netweb_List/Netweb_Home_electricity_Detail.aspx

The source performs an HTML GET after the electricity roam. It first checks for:

    #net_Default_LoginCtrl1_txtUserName

The presence of that input is treated as an unauthenticated page. It then reads:

- #Netweb_Home_electricity_DetailCtrl1_lblele for the remainder text;
- #Netweb_Home_electricity_DetailCtrl1_lbltime for the update-time text.

The observed result is a pair shaped like remainder: number and updateTime: string. The source rejects an empty remainder string but does not explicitly reject NaN or infinity after numeric conversion. A future Rust parser should be stricter.

### Protocol record

| Field | Observed record |
| --- | --- |
| Evidence source | Pinned dorm.ts, constants/strings.ts, network.ts, and campus-services-audit.md |
| Route/profile | Electricity identity selector 0a993de7e533cd43a594459abdcab27d/1; GET /Netweb_List/Netweb_Home_electricity_Detail.aspx |
| Request encoding | The route contains only ASCII path text. The observed read call does not pass an explicit request or response charset; the shared helper uses response Content-Type and otherwise UTF-8 |
| GBK support | The broader legacy electricity profile is described as GBK in the existing local audit, and the recharge form explicitly uses GBK. For this read endpoint specifically, a forced GBK decoder is a hypothesis until a GBK byte fixture or charset header is available |
| Auth/session boundary | Identity/INFO session, then electricity WebVPN roam; the same Cookie jar must be used for the HTML GET |
| Response shape/selectors | HTML page; one login marker may indicate expiry; remainder and update time are text nodes under the two exact IDs |
| Error/expiry concerns | Login marker; missing remainder selector; empty remainder; non-finite numeric value; changed labels; missing or malformed update time; HTTP error; 200 WebVPN/login HTML |
| Static protocol confidence | High for route and selectors; medium for numeric validation because the source is permissive |
| Current deployment confidence | Medium; legacy ASP.NET page and no current response proof |
| Safe order | 4, first dorm/electricity data read |

### Hypotheses and open questions

- The numeric unit is not established by the local evidence. Preserve the parsed value with its source text or unit metadata internally until a controlled response confirms the unit.
- The update time is returned as a string. Its timezone, locale, and parseable format are not guaranteed by the source; keep it as an opaque source timestamp in the first parser.
- A 200 page without the login marker can still be an expired or changed page. Selector validation is required in addition to HTTP status.

### License boundary

The route and selector facts are behavior-only observations from BSL-licensed thu-info-app. Do not copy its HTML parser, mock payload, error classes, or form/session helper. The attached notes and reference-audit entry for thuservices do not establish an additional current electricity route or a license-cleared implementation source.

## Electricity payment history

### Confirmed facts

The route constant is the WebVPN HTTP profile ending in:

    /Netweb_List/netweb_ele_pay_record.aspx

The source loads the HTML with the .myTable selector and then selects its tr descendants. It rejects a page with no matching rows. It removes the first and last selected rows, then maps each remaining data row's td elements into a six-string tuple. The local mock shows values such as an index, timestamp, amount, and status, but the reference model does not establish stable semantic names for all six positions.

The electricity roam selector is the same /1 profile used by the remainder operation. This is a read-only request and has no payment side effect.

### Protocol record

| Field | Observed record |
| --- | --- |
| Evidence source | Pinned dorm.ts, constants/strings.ts, network.ts, and the electricity section of campus-services-audit.md |
| Route/profile | Electricity identity selector 0a993de7e533cd43a594459abdcab27d/1; GET /Netweb_List/netweb_ele_pay_record.aspx |
| Request encoding | The source does not pass an explicit charset to the record GET. Decode from a declared Content-Type first; retain GBK as a fixture-supported fallback only if response bytes establish it |
| Auth/session boundary | Identity/INFO session, electricity WebVPN roam, and the same account-scoped Cookie jar |
| Response shape/selectors | HTML; .myTable tr; data rows contain six td text values after the header/footer convention used by the reference parser |
| Error/expiry concerns | No table rows; login/timeout page; stale table structure; fewer or more than six cells; unexpected nested markup; valid empty history versus missing table; HTTP error |
| Static protocol confidence | High for route, selector, and six-cell boundary; medium for field semantics |
| Current deployment confidence | Medium to low; the page is a legacy HTML table and no current response was captured |
| Safe order | 5, after remainder parsing and shared HTML/session-expiry fixtures |

### Hypotheses and open questions

- The first and last rows may be a header and footer in the observed template, but that convention should not be trusted without a fixture. A Rust parser should identify header/data/footer structure by cell shape or stable attributes where possible.
- The six tuple positions should remain positional or source-labeled until a fixture confirms names and units. Do not infer that every amount is currency or that every status string means a completed payment.
- An empty but structurally valid table should be distinguishable from a missing table and from a login page.

### License boundary

Use the BSL thu-info-app source only to understand the route, selector, and observed tuple boundary. Do not copy the source table parser or its mock history. The archived MIT repository mentioned in the local reference material is historical and does not convert this current source into MIT-licensed code.

## Electricity recharge and payment handoff

This is included to record the observed protocol boundary and its exclusion from the first read-only slice. It is not a safe first implementation target.

### Confirmed facts

The first page is:

    /netweb_user/recharge_ele.aspx

The source obtains hidden ASP.NET fields from that page, including:

- __VIEWSTATE;
- __VIEWSTATEGENERATOR.

It then posts to:

    /netweb_user/recharge_pay_ele.aspx

The observed form includes:

- __EVENTTARGET and __EVENTARGUMENT;
- the hidden ASP.NET fields;
- recharge_eleCtrl1$RadioButtonList1 with the observed Alipay label;
- write_money;
- username;
- louhao;
- room;
- student_id;
- banktype.

The response is parsed for:

    #banksubmit

The returned form is serialized and submitted to its action using a separate payment-code helper. The source explicitly uses GBK for the recharge payment-form request serialization, while response decoding remains Content-Type/default driven; the later serialized payment-form submission uses UTF-8 in the observed helper.

### Protocol record

| Field | Observed record |
| --- | --- |
| Evidence source | Pinned dorm.ts, constants/strings.ts, and network.ts |
| Route/profile | Electricity identity selector 0a993de7e533cd43a594459abdcab27d/1; GET recharge_ele.aspx; POST recharge_pay_ele.aspx; then submit the returned bank form |
| Encoding | GBK is explicit for the recharge payment-form request serialization; response decoding remains Content-Type/default driven, and the later serialized payment form uses UTF-8 |
| Auth/session boundary | Same identity/electricity WebVPN Cookie jar must carry ASP.NET hidden state into the payment handoff; external payment state begins after #banksubmit |
| Response shape/selectors | ASP.NET HTML form with hidden fields, then a bank/payment form selected by #banksubmit; this is a payment handoff, not a success receipt |
| Error/expiry concerns | Missing hidden state; expired ASP.NET view state; changed field names; missing banksubmit; non-idempotent duplicate POST; payment redirect failure; payment succeeded but page response was lost; account/room mismatch; session expiration during handoff |
| Static protocol confidence | Medium for the form sequence; low to medium for current payment behavior |
| Current deployment confidence | Low; no live payment or current response proof |
| Safe order | After all read-only capabilities, an independent authorization decision, and a post-payment verification design |

### Hypotheses and open questions

- The observed bank label, payment provider, form action, and hidden field names may be deployment or time-specific.
- A returned bank form does not prove that money was charged or that the electricity balance changed.
- Any future implementation needs an explicit idempotency strategy, confirmation boundary, and read-after-write verification using the remainder/history endpoints. A generic HTTP 200 must never be reported as payment success.

### License boundary

The route sequence is behavior-only evidence from BSL thu-info-app. Do not copy its payment helper, form serialization code, mocks, provider constants, or payment-related text. The attached notes mention thuservices as an older service-archaeology source but do not establish a license-cleared or current payment implementation.

## Dorm password reset

This is a write capability recorded for boundary completeness and excluded from the read-only plan.

### Confirmed facts

The route is:

    /Netweb_List/ChangePassword.aspx

The source first requires:

    #ChangePasswordCtrl1_txtoldpassword

It then collects hidden inputs, sets:

- __EVENTTARGET to ChangePasswordCtrl1:btnOK;
- ChangePasswordCtrl1$txtoldpassword to an empty string;
- ChangePasswordCtrl1$txtnewpassword;
- ChangePasswordCtrl1$txtnewpassword1.

The form is posted back to the same route. The observed function does not parse a typed success response or perform a read-after-write verification. It uses the separate dorm identity selector 051bb58cba58a1c5f67857606497387f.

### Protocol record

| Field | Observed record |
| --- | --- |
| Evidence source | Pinned dorm.ts and constants/strings.ts |
| Route/profile | Dorm password identity selector 051bb58cba58a1c5f67857606497387f; GET and POST /Netweb_List/ChangePassword.aspx |
| Encoding | No explicit GBK or GB2312 parameter/response decoder is used in the observed password function; current page charset needs a fixture |
| Auth/session boundary | Separate dorm password roam and the same WebVPN Cookie jar across the form GET and POST |
| Response shape/selectors | HTML form with the old-password input and hidden inputs; POST result is not typed by the source |
| Error/expiry concerns | Missing old-password selector; stale hidden state; wrong event target; silent failed POST; password policy rejection; session expiry; no safe success proof |
| Static protocol confidence | Medium for field sequence; low for success semantics |
| Current deployment confidence | Low; no authorized write check |
| Safe order | Do not include in the initial Rust bridge; revisit only after a separate write-safety review |

### Hypotheses and open questions

- The empty old-password field in the observed function may reflect a server-side flow, a trusted session assumption, or an incomplete/legacy implementation. It must not be interpreted as evidence that a real password change can omit the old password.
- A successful HTTP response is not proof that the password changed.
- The correct verification mechanism and recovery behavior are not established.

### License boundary

The route and form observations come from the BSL thu-info-app snapshot and are behavior-only. Do not copy its password form code, field constants, or write flow.

## Classroom building directory

### Confirmed facts

The list route is the WebVPN HTTP profile ending in:

    /portal3rd.do?url=/portal3rd.do&m=jasJy_Xs_Js_index

The source first rejects the observed timeout/system message:

    time out用户登陆超时或访问内容不存在。请重试

It then selects:

    .w30 a[href^="/http/"]

For each matching link it uses the link text as the display name and extracts the first matching values from:

    classroom=(.+?)&weeknumber=(\d+)

The returned record has three fields:

- name;
- searchName, the captured classroom query value;
- weekNumber, the captured numeric week.

The list operation uses the default roaming profile and the classroom selector 40470BB47E0849E9EF717983490BC964.

### Protocol record

| Field | Observed record |
| --- | --- |
| Evidence source | Pinned basics.ts, classroom model, constants/strings.ts, network.ts, and campus-services-audit.md |
| Route/profile | Default identity/INFO roam selector 40470BB47E0849E9EF717983490BC964; GET /portal3rd.do?url=/portal3rd.do&m=jasJy_Xs_Js_index |
| Encoding | The list route has no non-ASCII query value in the fixed path. The observed response is decoded by the shared Content-Type/default mechanism; no explicit GBK or GB2312 response decode is shown |
| Auth/session boundary | Existing INFO/WebVPN session, then default classroom roam; Cookie reuse is required for the HTML GET |
| Response shape/selectors | HTML links under .w30; display text plus classroom and weeknumber query captures |
| Error/expiry concerns | Timeout/system message; WebVPN login/title page; no matching links; malformed classroom/weeknumber capture; invalid week number; changed link prefix or class |
| Static protocol confidence | High for route, selector, and returned fields |
| Current deployment confidence | Medium; current page availability and markup are unverified |
| Safe order | 2, the first classroom read |

### Hypotheses and open questions

- The reference caller may pass searchName back as the building argument for the state route, but the local function signature only names the argument building. Preserve both display name and captured query value and verify the mapping with a fixture.
- The link prefix /http/ and .w30 class may be WebVPN template details. They are parser evidence, not a promise that all current pages retain the same markup.
- A zero-link result is not automatically an empty building list; it can represent an expired session or changed template.

### License boundary

The route and selector behavior comes from BSL thu-info-app. Do not copy the link parser, mock list, or WebVPN constants. The attached THUCourseHelper reference is MIT and useful for historical product context, but it is not the route evidence for this current profile. The attached thuservices entry has no confirmed license and does not add a license-cleared implementation source.

## Classroom weekly availability state

### Confirmed facts

The state route is the WebVPN HTTP profile ending in:

    /pk.classroomctrl.do?m=qyClassroomState&classroom=...&weeknumber=...

The classroom query value is encoded with GB2312 in the observed source before being appended to the route. This is explicit request-parameter evidence. It does not prove that the response HTML itself uses GB2312.

The source parses:

- #weeknumber option values as valid week numbers;
- the first seven elements selected by [colspan=6], extracting text inside parentheses as the seven dates;
- #scrollContent>table>tbody as the classroom table bodies;
- each table row's classroom name from a positional cell structure;
- status cells after the first three row children.

The status class mapping is:

| HTML class state | Observed status |
| --- | --- |
| onteaching | teaching |
| onexam | exam |
| onborrowed | borrowed |
| ondisabled | disabled |
| no class after removing colBound | available |

Each classroom model contains 42 status slots, seven days by six periods, starting Monday. The model also declares a reserved-for-compatibility status, but the observed parser has no corresponding HTML class branch; treat that value as unconfirmed.

### Protocol record

| Field | Observed record |
| --- | --- |
| Evidence source | Pinned basics.ts, models/home/classroom.ts, constants/strings.ts, and network.ts |
| Route/profile | Default identity/INFO roam selector 40470BB47E0849E9EF717983490BC964; GET /pk.classroomctrl.do with m=qyClassroomState, GB2312-encoded classroom, and weeknumber |
| Encoding | GB2312 is confirmed for the classroom query value. Response HTML decoding is not explicitly forced to GB2312 in the observed function; use response charset first and fixture evidence second |
| Auth/session boundary | Existing INFO/WebVPN session, default classroom roam, and Cookie reuse from list to state request |
| Response shape/selectors | HTML week options, seven date headers, table bodies under #scrollContent, positional classroom name, and 42 status cells |
| Error/expiry concerns | Fewer than seven dates; invalid week options; missing scrollContent; no classroom rows; unknown CSS class; multiple status classes after removing colBound; timeout/system message; WebVPN title/login page; stale row positions; HTTP error |
| Static protocol confidence | Medium to high for route, encoding, model, and recognized statuses; medium for positional selectors |
| Current deployment confidence | Medium to low; no current response proof |
| Safe order | 3, after the building list and before dorm binary/chart parsing |

### Hypotheses and open questions

- The source assumes a fixed row child layout and uses positional extraction for classroom names and status cells. A future parser should validate the layout before indexing and return a schema error when it changes.
- “No class” means available only for a status cell with no class after removing colBound. An unknown class must remain an error until a fixture defines it.
- The meaning of a status over a six-period slot, the exact period timetable, and whether the page can return multiple table bodies for one building are not fully established beyond the 42-slot model.
- The state route may accept a display name, searchName, or another server-specific value depending on how the caller uses the list result. Preserve both values until a fixture settles this.

### License boundary

The route, GB2312 parameter behavior, selectors, and status mapping are behavior-only observations from BSL thu-info-app. Do not copy its HTML parser, mock state, class constants, or assets. The MIT status of THUCourseHelper in the attached notes permits separate code reuse only under its own notice and does not change the license boundary of this BSL source.

## Safe Rust implementation order

The order below keeps account mutations and payment out of the initial read-only work.

| Order | Slice | Required evidence before promotion |
| ---: | --- | --- |
| 0 | Shared service profile and fixture boundary | Account-scoped Cookie transport; bounded redirects; explicit response charset handling; HTML login/timeout markers; no raw session fields in DTOs |
| 1 | Fixture-only encoding and parser helpers | One controlled GB2312 query vector; one GBK form-encoding vector; one response-charset vector; invalid byte and missing-charset behavior |
| 2 | Classroom building directory | Authenticated HTML fixture; timeout HTML; WebVPN login HTML; malformed link; valid empty or changed template classified separately |
| 3 | Classroom weekly state | Seven date headers; valid week options; 42 statuses; each recognized class; no-class cells; unknown class; positional-layout failure; timeout/login HTML |
| 4 | Electricity remainder | GBK candidate fixture where supported; declared-charset fixture; login marker; missing selector; non-finite number; opaque update time |
| 5 | Electricity payment history | Header/data/footer fixture; six-cell rows; valid empty history; malformed row width; login/timeout page; field semantics left source-labeled |
| 6 | Dormitory health chart | Bootstrap HTML and chart src fixture; relative URL resolution; image/octet-stream/text Content-Type variants; missing selector; login page; bounded payload size |
| 7 | Any write or payment flow | Independent authorization; current endpoint proof; idempotency and duplicate-submit handling; typed success/failure; read-after-write verification; recovery path; separate review of payment/password risk |

Every slice should keep the following inside Rust:

- service-specific route/profile values;
- identity roaming and WebVPN Cookie handling;
- request and response charset decisions;
- hidden ASP.NET state;
- HTML, chart bytes, and raw response text;
- login/expiry detection;
- parser and schema errors.

The bridge boundary should carry only cleaned, bounded records and stable error categories after the protocol fixtures pass. It should not carry raw URLs, Cookie values, tickets, CSRF values, hidden form fields, or HTML.

## Final confirmed limitations

- All route, selector, class, and encoding statements in this document are static observations of pinned source behavior.
- No real account or current campus response was used.
- GB2312 is explicitly supported for the classroom query parameter. GBK is explicitly used for the observed electricity recharge form serialization, while read-only and payment-form response decoding remains fixture- or response-header-dependent.
- The referenced source's HTTP 200 response can still be a login, timeout, or stale template page; status code alone is insufficient.
- The current Shuimuli runtime has no completed dorm/electricity or classroom vertical slice. This document guides later protocol work and does not change that implementation status.

