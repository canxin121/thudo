# Registrar academic grades profile

This document describes the standalone read only grade slice in [`rust/src/registrar_academic.rs`](../rust/src/registrar_academic.rs). Examination lookup is a separate slice documented in [`registrar-exam-read.md`](registrar-exam-read.md), because a calendar item whose title or category contains “考试” is not sufficient proof that it is an examination record.

## Confirmed request shape

The current local reference audit records a grade report endpoint at `/cj.cjCjbAll.do`. The report is an HTML page, not the JSONP calendar response handled by the existing `registrar_client` module.

The academic read ownership is intentionally split:

| Product read | Verified source in this project | Status |
| --- | --- | --- |
| Courses | Learn course-list response | Owned by the Learn adapter; Registrar has no separate course reader here |
| Schedule | Registrar `/jxmh_out.do` JSONP | Enabled after the Registrar calendar proof |
| Grades | Registrar `/cj.cjCjbAll.do` HTML report | Enabled through the existing Registrar Cookie session |
| Examination schedule | `/jxmh.do?url=%2Fjxmh.do&m=bks_ksSearch` HTML page | Enabled only for the independently verified undergraduate page; the calendar response is never filtered into exams |

| Academic stage | Method | Parameters | Meaning |
| --- | --- | --- | --- |
| Undergraduate | `GET` | `m=bks_cjdcx&cjdlx=zw&flag=di1` | First degree report |
| Undergraduate | `GET` | `m=bks_cjdcx&cjdlx=zw&flag=di2` | Second degree report |
| Undergraduate | `GET` | `m=bks_cjdcx&cjdlx=zw&flag=di3` | Minor report |
| Graduate | `GET` | `m=yjs_cjdcx&cjdlx=zw` | Graduate report |

The module emits these values as an ordered, typed request plan. It emits the path only, leaving the base host and URL encoding to the existing Registrar transport. It does not include a ticket, Cookie, CSRF token, WebVPN mapping, or raw response body.

The profile deliberately exposes only the base report. The reference implementation optionally makes a second read request to `m=bks_yxkccj` or `m=yjs_yxkccj` when it filters for required or restricted courses. That supplemental table has a separate shape and is not silently treated as the grade report by this parser.

## Authentication and session boundary

The report requires an already authenticated Registrar Cookie session. The existing Shuimuli handoff is the evidence-backed sequence:

1. Authenticate to the identity service and roam into Learn.
2. Use the Learn session and its bound CSRF token to request `/b/wlxt/common/auth/gnt` with `appId=ALL_ZHJW`.
3. Pass the one-time ticket to the Registrar login path `/j_acegi_login.do`, normally with `url=/`, using the same Cookie-aware transport.
4. Use that Registrar session for the grade `GET`.

`registrar_academic.rs` does not repeat this flow. The existing `registrar_session` code keeps Learn and Registrar sessions separate and promotes the Registrar session only after a verified read response. A future integration should preserve that session ownership and should classify an HTML login page as an expired session even if the HTTP status is `200`.

The calendar route remains a separate concern. `/jxmh_out.do` uses `bks_jxrl_all` or `yjs_jxrl_all` and is split into inclusive windows of at most 28 days by the existing `registrar.rs` and `registrar_client.rs`. It is a schedule read and must not be reinterpreted as an examination API. The grades route has no date parameters and no 28 day window constraint; the new module does not reuse the calendar window planner.

## Runtime and bridge integration

`CampusLiveDataSource::list_grades` now executes this GET through the
already-authenticated `RegistrarClient` transport. It only accepts a
`RegistrarGradesProfile`, uses the configured Registrar origin, and passes the
profile's non-secret query values to the Cookie-aware client. It does not create
another login flow or accept a ticket, Cookie, or CSRF value from Flutter.

After identity login, Learn roaming/CSRF validation, and Registrar calendar
session proof have completed, `CampusRuntime` retains the same live source and
exposes `load_grades`. The runtime selects first-degree undergraduate grades or
the graduate report from its configured academic stage. The bridge maps the
normalized report to `CampusGradeReportDto`, whose fields are limited to stage,
report kind, course name, credit, grade, grade point, and semester. Raw HTML,
request plans, session credentials, and protocol diagnostics do not cross the
bridge.

The parser and DTO/runtime mapping are covered by local Rust tests. A passing
test does not prove that a real account can complete the upstream identity,
roaming, Registrar ticket, or grades request flow; production verification
still requires an authorized account and a current deployment response.

The runtime keeps the examination bridge separate from the grade and calendar
paths. `CampusRuntime::load_exams(start_date, end_date)` delegates to the
verified undergraduate page through the existing Registrar Cookie session only
when both date arguments are empty. The route has no confirmed date filtering
semantics, so any non-empty date is rejected before network access; no year is
inferred from the page's month/day text. Graduate requests remain unsupported.
The result is a strict `CampusExamReportDto` containing page fields rather than
calendar timestamps, and the Flutter action does not turn those rows into
schedule events.

## Response shape and normalization

The audited grade reader selects the table with `cellspacing=1`, skips its first row as a header, and reads fixed cells from each subsequent row. The new parser makes those positions explicit:

| Field | Undergraduate cell | Graduate cell | Output |
| --- | ---: | ---: | --- |
| Course name | 3 | 3 | Trimmed and whitespace collapsed text |
| Credit | 5 | 5 | Finite positive `f64` |
| Grade | 7 | 9 | Trimmed text; ASCII values normalized to uppercase |
| Grade point | 9 | 11 | Optional finite nonnegative `f64`; blank or dash becomes `None` |
| Semester | 11 | 13 | Trimmed text; whitespace around hyphens is removed |

The parser accepts normal HTML tags inside a cell and decodes the small set of named and numeric entities needed by the fixture boundary. It requires a balanced table, row, and cell structure, a header row, enough cells for the selected stage, nonempty course name, grade, and semester, and strict decimal syntax for credit and grade point. It does not infer a layout from labels or accept a shifted graduate row as an undergraduate row.

An empty report is represented by a valid header-only table with an empty `courses` vector. A missing table, malformed markup, missing required field, invalid number, or insufficient row width is an error. A recognizable WebVPN/login or timeout page is returned as `SessionExpired` rather than as an empty report.

The stable output is `RegistrarGradeReport` containing the selected academic stage, the undergraduate report selector when applicable, and `RegistrarCourseGrade` records. No raw HTML, endpoint URL, Cookie, ticket, CSRF value, or request plan is included in the grade DTO.

## Evidence and uncertainty

The profile was derived from these local sources:

- `rust/src/registrar.rs` and `rust/src/registrar_client.rs` establish the existing Registrar host boundary, `ALL_ZHJW` handoff, stage split, and 28 day calendar limitation.
- `rust/src/registrar_session.rs` establishes that the Registrar Cookie session must be promoted only after a verified read and must remain separate from the Learn session.
- `docs/protocols.md` records the same ticket, session, stage, and calendar constraints.
- The locally audited `thu-info-app` reference records `GET_BKS_REPORT_URL` as `/cj.cjCjbAll.do?m=bks_cjdcx&cjdlx=zw`, `GET_YJS_REPORT_URL` as `/cj.cjCjbAll.do?m=yjs_cjdcx&cjdlx=zw`, undergraduate `flag=di1/2/3`, and the stage-specific table indexes. Its current repository license is BSL-1.1, so this module uses only observed protocol behavior and independently written parsing code.

The route and column positions are static-source evidence, not a live account proof. The reference URLs are expressed through a WebVPN mapping, while Shuimuli's existing Registrar client owns the direct service base and ticket login. The server may change field labels, table markup, or route behavior. The current runtime integration therefore remains strict: only the fixed undergraduate page contract is enabled, while graduate and old JSONP routes stay fail closed. A real authorized account is still required to prove the current deployment's identity handoff, Registrar ticket, and examination table response.

This slice is read only. It contains no grade submission, teaching evaluation submission, course selection, withdrawal, or other mutation route.
