//! Read-only academic-grade profile and parser for the Registrar service.
//!
//! This module deliberately stops at a request plan and a typed HTML parser.
//! It does not own the ALL_ZHJW ticket exchange, cookies, authentication, or
//! HTTP transport.  A later integration can attach [`RegistrarGradesRequest`]
//! to the existing Registrar session without exposing those credentials to a
//! caller that only needs grade data.
//!
//! The profile is based on the locally audited Registrar report route:
//! `/cj.cjCjbAll.do`.  Undergraduate and graduate reports use different `m`
//! values and different table column offsets.  The parser keeps those offsets
//! explicit rather than guessing from a row or silently accepting a shifted
//! response.

use crate::protocol::AcademicStage;
use serde::{Deserialize, Serialize};
use thiserror::Error;

/// The read-only Registrar report endpoint observed in the local reference
/// audit.  The base host is intentionally owned by the existing Registrar
/// client; this module exposes only a path.
pub const GRADES_PATH: &str = "/cj.cjCjbAll.do";

const REPORT_TYPE_PARAMETER: &str = "cjdlx";
const REPORT_TYPE_VALUE: &str = "zw";

/// Undergraduate report selector used by the Registrar's `flag=diN` query
/// parameter.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum UndergraduateReportKind {
    /// The first-degree report (`flag=di1`).
    FirstDegree,
    /// The second-degree report (`flag=di2`).
    SecondDegree,
    /// The minor report (`flag=di3`).
    Minor,
}

impl UndergraduateReportKind {
    const fn wire_flag(self) -> &'static str {
        match self {
            Self::FirstDegree => "di1",
            Self::SecondDegree => "di2",
            Self::Minor => "di3",
        }
    }
}

/// Errors caused by combining a stage with an incompatible report selector.
#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum RegistrarGradesProfileError {
    #[error("an undergraduate profile must select a report kind")]
    MissingUndergraduateReportKind,

    #[error("a graduate profile cannot select an undergraduate report kind")]
    GraduateReportKind,
}

/// Stable, transport-free profile for one Registrar grade report.
///
/// Use [`Self::undergraduate`] or [`Self::graduate`] to construct a valid
/// profile.  The fields remain private so a future integration can keep the
/// stage and query shape consistent.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct RegistrarGradesProfile {
    stage: AcademicStage,
    undergraduate_report: Option<UndergraduateReportKind>,
}

impl RegistrarGradesProfile {
    /// Creates a first-degree, second-degree, or minor undergraduate profile.
    pub const fn undergraduate(report: UndergraduateReportKind) -> Self {
        Self {
            stage: AcademicStage::Undergraduate,
            undergraduate_report: Some(report),
        }
    }

    /// Creates the graduate report profile.
    pub const fn graduate() -> Self {
        Self {
            stage: AcademicStage::Graduate,
            undergraduate_report: None,
        }
    }

    /// Creates a profile from stable domain values and validates their
    /// combination.  This is useful when the values came from serialized
    /// configuration rather than one of the constructors above.
    pub const fn for_stage(
        stage: AcademicStage,
        undergraduate_report: Option<UndergraduateReportKind>,
    ) -> Result<Self, RegistrarGradesProfileError> {
        match (stage, undergraduate_report) {
            (AcademicStage::Undergraduate, Some(report)) => Ok(Self {
                stage,
                undergraduate_report: Some(report),
            }),
            (AcademicStage::Undergraduate, None) => {
                Err(RegistrarGradesProfileError::MissingUndergraduateReportKind)
            }
            (AcademicStage::Graduate, Some(_)) => {
                Err(RegistrarGradesProfileError::GraduateReportKind)
            }
            (AcademicStage::Graduate, None) => Ok(Self {
                stage,
                undergraduate_report: None,
            }),
        }
    }

    pub const fn stage(self) -> AcademicStage {
        self.stage
    }

    pub const fn undergraduate_report(self) -> Option<UndergraduateReportKind> {
        self.undergraduate_report
    }

    const fn method(self) -> &'static str {
        match self.stage {
            AcademicStage::Undergraduate => "bks_cjdcx",
            AcademicStage::Graduate => "yjs_cjdcx",
        }
    }

    fn validate(self) -> Result<(), RegistrarGradesProfileError> {
        match (self.stage, self.undergraduate_report) {
            (AcademicStage::Undergraduate, Some(_)) | (AcademicStage::Graduate, None) => Ok(()),
            (AcademicStage::Undergraduate, None) => {
                Err(RegistrarGradesProfileError::MissingUndergraduateReportKind)
            }
            (AcademicStage::Graduate, Some(_)) => {
                Err(RegistrarGradesProfileError::GraduateReportKind)
            }
        }
    }

    /// Builds the deterministic GET plan for this report.
    ///
    /// The plan contains only the endpoint path and non-secret query values.
    /// The caller must execute it with the existing authenticated Registrar
    /// Cookie session.
    pub fn request(self) -> Result<RegistrarGradesRequest, RegistrarGradesProfileError> {
        self.validate()?;

        let mut query = vec![
            RegistrarQueryParameter {
                name: "m".to_owned(),
                value: self.method().to_owned(),
            },
            RegistrarQueryParameter {
                name: REPORT_TYPE_PARAMETER.to_owned(),
                value: REPORT_TYPE_VALUE.to_owned(),
            },
        ];
        if let Some(report) = self.undergraduate_report {
            query.push(RegistrarQueryParameter {
                name: "flag".to_owned(),
                value: report.wire_flag().to_owned(),
            });
        }

        Ok(RegistrarGradesRequest {
            method: RegistrarRequestMethod::Get,
            path: GRADES_PATH.to_owned(),
            query,
            authentication: RegistrarGradesAuthentication::ExistingRegistrarSession,
        })
    }

    /// Parses one response using the stage-specific table layout.
    pub fn parse_html(self, body: &str) -> Result<RegistrarGradeReport, RegistrarGradesParseError> {
        self.validate()?;
        parse_grades_html(self, body)
    }
}

/// HTTP method exposed by a read-only Registrar request plan.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "UPPERCASE")]
pub enum RegistrarRequestMethod {
    Get,
}

/// Authentication boundary for the grades request.
///
/// The value is intentionally a capability marker.  It does not contain the
/// ticket, Cookie, CSRF token, or any other session material.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RegistrarGradesAuthentication {
    ExistingRegistrarSession,
}

/// One deterministic query parameter in a Registrar request plan.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RegistrarQueryParameter {
    pub name: String,
    pub value: String,
}

/// A read-only request plan ready for later use by the existing Registrar
/// transport.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RegistrarGradesRequest {
    pub method: RegistrarRequestMethod,
    pub path: String,
    pub query: Vec<RegistrarQueryParameter>,
    pub authentication: RegistrarGradesAuthentication,
}

/// A normalized report returned by [`RegistrarGradesProfile::parse_html`].
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RegistrarGradeReport {
    pub stage: AcademicStage,
    pub undergraduate_report: Option<UndergraduateReportKind>,
    pub courses: Vec<RegistrarCourseGrade>,
}

/// Stable course-grade DTO independent of the Registrar table layout.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RegistrarCourseGrade {
    pub course_name: String,
    pub credit: f64,
    pub grade: String,
    pub grade_point: Option<f64>,
    pub semester: String,
}

/// The field represented by a required table cell.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RegistrarGradeField {
    CourseName,
    Credit,
    Grade,
    GradePoint,
    Semester,
}

impl std::fmt::Display for RegistrarGradeField {
    fn fmt(&self, formatter: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        formatter.write_str(match self {
            Self::CourseName => "course name",
            Self::Credit => "credit",
            Self::Grade => "grade",
            Self::GradePoint => "grade point",
            Self::Semester => "semester",
        })
    }
}

/// Strict parser failures for an HTML grade report.
#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum RegistrarGradesParseError {
    #[error(transparent)]
    InvalidProfile(#[from] RegistrarGradesProfileError),

    #[error("the Registrar grade response is empty")]
    EmptyResponse,

    #[error("the Registrar session appears to have expired")]
    SessionExpired,

    #[error("the Registrar grade table is missing")]
    MissingGradeTable,

    #[error("the Registrar grade response returned a business failure: {message}")]
    BusinessFailure { message: String },

    #[error("the Registrar grade table has no header row")]
    MissingHeaderRow,

    #[error("the Registrar grade table header at column {column} is not {expected:?}")]
    InvalidHeader {
        column: usize,
        expected: &'static str,
    },

    #[error("grade row {row} has {actual} cells; at least {expected} are required")]
    WrongColumnCount {
        row: usize,
        actual: usize,
        expected: usize,
    },

    #[error("grade row {row} has an empty {field}")]
    EmptyField {
        row: usize,
        field: RegistrarGradeField,
    },

    #[error("grade row {row} has an invalid {field}: {value}")]
    InvalidNumber {
        row: usize,
        field: RegistrarGradeField,
        value: String,
    },

    #[error("the Registrar grade table is malformed: {context}")]
    MalformedHtml { context: &'static str },
}

#[derive(Debug, Clone, Copy)]
struct GradeColumnLayout {
    course_name: usize,
    credit: usize,
    grade: usize,
    grade_point: usize,
    semester: usize,
}

impl GradeColumnLayout {
    const fn minimum_cells(self) -> usize {
        self.semester + 1
    }
}

fn column_layout(stage: AcademicStage) -> GradeColumnLayout {
    match stage {
        // The audited undergraduate report reads name/credit/grade/point/
        // semester from cells 3/5/7/9/11.
        AcademicStage::Undergraduate => GradeColumnLayout {
            course_name: 3,
            credit: 5,
            grade: 7,
            grade_point: 9,
            semester: 11,
        },
        // The graduate report shifts grade, point, and semester two cells to
        // the right: 3/5/9/11/13.
        AcademicStage::Graduate => GradeColumnLayout {
            course_name: 3,
            credit: 5,
            grade: 9,
            grade_point: 11,
            semester: 13,
        },
    }
}

/// Parses the known Registrar HTML table into stable course-grade records.
///
/// The parser considers tables whose opening tag has `cellspacing="1"` (or an
/// equivalent unquoted/single-quoted value), selects the one whose first row
/// matches the audited header, and uses the explicit stage-specific column
/// layout above. It does not search arbitrary tables or infer columns from
/// labels.
pub fn parse_grades_html(
    profile: RegistrarGradesProfile,
    body: &str,
) -> Result<RegistrarGradeReport, RegistrarGradesParseError> {
    profile.validate()?;
    if body.trim().is_empty() {
        return Err(RegistrarGradesParseError::EmptyResponse);
    }

    // Login and timeout templates are often malformed, and some contain a
    // decorative table. Classify them before table discovery so a dead
    // session cannot be reported as a missing or malformed grade table.
    if looks_like_expired_session(body) {
        return Err(RegistrarGradesParseError::SessionExpired);
    }
    if let Some(message) = grade_business_failure_reason(body) {
        return Err(RegistrarGradesParseError::BusinessFailure { message });
    }

    let layout = column_layout(profile.stage);
    let tables = find_grade_tables(body)
        .map_err(|context| RegistrarGradesParseError::MalformedHtml { context })?;

    // Registrar pages contain other tables around the report. Select the
    // table by its audited header rather than assuming that the first
    // `cellspacing=1` table is the grade report. This is especially important
    // for the login/error layouts, which can contain a table with the same
    // presentation attribute.
    let mut selected_rows = None;
    let mut first_candidate_error = None;
    for table in tables.iter().copied() {
        let rows = match extract_rows(table) {
            Ok(rows) => rows,
            Err(context) => {
                if first_candidate_error.is_none() {
                    first_candidate_error =
                        Some(RegistrarGradesParseError::MalformedHtml { context });
                }
                continue;
            }
        };
        let Some(header) = rows.first() else {
            if first_candidate_error.is_none() {
                first_candidate_error = Some(RegistrarGradesParseError::MissingHeaderRow);
            }
            continue;
        };
        if header.len() < layout.minimum_cells() {
            if first_candidate_error.is_none() {
                first_candidate_error = Some(RegistrarGradesParseError::WrongColumnCount {
                    row: 0,
                    actual: header.len(),
                    expected: layout.minimum_cells(),
                });
            }
            continue;
        }
        match validate_grade_header(header, layout) {
            Ok(()) => {
                selected_rows = Some(rows);
                break;
            }
            Err(error) => {
                if first_candidate_error.is_none() {
                    first_candidate_error = Some(error);
                }
            }
        }
    }

    let rows = match selected_rows {
        Some(rows) => rows,
        None => {
            return Err(
                first_candidate_error.unwrap_or(RegistrarGradesParseError::MissingGradeTable)
            );
        }
    };

    let mut courses = Vec::with_capacity(rows.len().saturating_sub(1));
    for (row_index, row) in rows.iter().enumerate().skip(1) {
        if row.iter().all(|cell| normalize_text(cell).is_empty()) {
            continue;
        }
        if row.len() < layout.minimum_cells() {
            return Err(RegistrarGradesParseError::WrongColumnCount {
                row: row_index,
                actual: row.len(),
                expected: layout.minimum_cells(),
            });
        }

        let course_name = required_text(
            row_index,
            RegistrarGradeField::CourseName,
            &row[layout.course_name],
        )?;
        let credit_text =
            required_text(row_index, RegistrarGradeField::Credit, &row[layout.credit])?;
        let credit = parse_number(row_index, RegistrarGradeField::Credit, &credit_text)?;
        if credit <= 0.0 {
            return Err(RegistrarGradesParseError::InvalidNumber {
                row: row_index,
                field: RegistrarGradeField::Credit,
                value: credit_text,
            });
        }

        let grade = required_text(row_index, RegistrarGradeField::Grade, &row[layout.grade])?;
        let grade = normalize_grade(&grade);

        let grade_point_text = normalize_text(&row[layout.grade_point]);
        let grade_point = if grade_point_text.is_empty()
            || matches!(grade_point_text.as_str(), "-" | "—" | "–" | "－")
        {
            None
        } else {
            let parsed = parse_number(
                row_index,
                RegistrarGradeField::GradePoint,
                &grade_point_text,
            )?;
            if !parsed.is_finite() || parsed < 0.0 {
                return Err(RegistrarGradesParseError::InvalidNumber {
                    row: row_index,
                    field: RegistrarGradeField::GradePoint,
                    value: grade_point_text,
                });
            }
            Some(parsed)
        };

        let semester = required_text(
            row_index,
            RegistrarGradeField::Semester,
            &row[layout.semester],
        )?;

        courses.push(RegistrarCourseGrade {
            course_name,
            credit,
            grade,
            grade_point,
            semester: normalize_semester(&semester),
        });
    }

    Ok(RegistrarGradeReport {
        stage: profile.stage,
        undergraduate_report: profile.undergraduate_report,
        courses,
    })
}

fn validate_grade_header(
    header: &[String],
    layout: GradeColumnLayout,
) -> Result<(), RegistrarGradesParseError> {
    let expected = [
        (layout.course_name, ["课程名称", "课程名"].as_slice()),
        (layout.credit, ["学分"].as_slice()),
        (layout.grade, ["成绩"].as_slice()),
        (layout.grade_point, ["绩点"].as_slice()),
        (layout.semester, ["学期"].as_slice()),
    ];
    for (column, candidates) in expected {
        let actual = normalize_text(&header[column]);
        if !candidates.iter().any(|candidate| actual == *candidate) {
            return Err(RegistrarGradesParseError::InvalidHeader {
                column,
                expected: candidates[0],
            });
        }
    }

    // The five value columns above are the stable extraction contract. A
    // second set of identity headers keeps an unrelated report with the same
    // value labels from being accepted merely because it happens to use the
    // same offsets.
    let identity_headers = [
        (0, ["序号", "编号"].as_slice()),
        (1, ["课程号", "课程代码"].as_slice()),
        (2, ["课程类别", "课程性质", "课程类型", "课序号"].as_slice()),
    ];
    for (column, candidates) in identity_headers {
        let actual = normalize_text(&header[column]);
        if !candidates.iter().any(|candidate| actual == *candidate) {
            return Err(RegistrarGradesParseError::InvalidHeader {
                column,
                expected: candidates[0],
            });
        }
    }
    Ok(())
}

fn required_text(
    row: usize,
    field: RegistrarGradeField,
    value: &str,
) -> Result<String, RegistrarGradesParseError> {
    let value = normalize_text(value);
    if value.is_empty() {
        return Err(RegistrarGradesParseError::EmptyField { row, field });
    }
    Ok(value)
}

fn parse_number(
    row: usize,
    field: RegistrarGradeField,
    value: &str,
) -> Result<f64, RegistrarGradesParseError> {
    if value.is_empty()
        || !value.chars().any(|character| character.is_ascii_digit())
        || value
            .chars()
            .any(|character| !character.is_ascii_digit() && character != '.')
        || value.matches('.').count() > 1
    {
        return Err(RegistrarGradesParseError::InvalidNumber {
            row,
            field,
            value: value.to_owned(),
        });
    }

    let parsed = value
        .parse::<f64>()
        .ok()
        .filter(|number| number.is_finite())
        .ok_or_else(|| RegistrarGradesParseError::InvalidNumber {
            row,
            field,
            value: value.to_owned(),
        })?;
    Ok(parsed)
}

fn normalize_grade(value: &str) -> String {
    let value = normalize_text(value);
    if value.is_ascii() {
        value.to_ascii_uppercase()
    } else {
        value
    }
}

fn normalize_semester(value: &str) -> String {
    let value =
        normalize_text(value).replace(['－', '‐', '‑', '‒', '–', '—', '﹘', '﹣', '－'], "-");
    if value.contains('-') {
        value
            .split('-')
            .map(str::trim)
            .collect::<Vec<_>>()
            .join("-")
    } else {
        value
    }
}

fn normalize_text(value: &str) -> String {
    let mut result = String::new();
    let mut pending_space = false;
    for character in value.chars() {
        if character.is_whitespace() || character == '\u{a0}' {
            pending_space = !result.is_empty();
            continue;
        }
        if pending_space {
            result.push(' ');
            pending_space = false;
        }
        result.push(character);
    }
    result.trim().to_owned()
}

fn looks_like_expired_session(body: &str) -> bool {
    let lower = body.to_ascii_lowercase();
    lower.contains("j_acegi_login")
        || lower.contains("timeout.jsp")
        || lower.contains("time out用户登陆超时")
        || lower.contains("用户登陆超时或访问内容不存在")
        || lower.contains("登录超时")
        || lower.contains("登陆超时")
        || lower.contains("登录失效")
        || lower.contains("请先登录")
        || lower.contains("未登录")
        || lower.contains("清华大学webvpn")
        || lower.contains("webvpn")
        || lower.contains("统一身份认证")
        || lower.contains("sso")
        || lower.contains("session expired")
        || lower.contains("session timeout")
        || lower.contains("authentication required")
        || lower.contains("unauthorized")
        || (lower.contains("<form") && lower.contains("password"))
}

fn grade_business_failure_reason(body: &str) -> Option<String> {
    let lower = body.to_ascii_lowercase();
    [
        ("查询失败", "upstream grade query failed"),
        ("系统错误", "upstream grade system error"),
        ("系统异常", "upstream grade system exception"),
        ("无权访问", "upstream grade access denied"),
        ("没有权限", "upstream grade access denied"),
        ("service unavailable", "upstream grade service unavailable"),
        ("服务不可用", "upstream grade service unavailable"),
        ("暂时不可用", "upstream grade service unavailable"),
        ("网络失败", "upstream grade network failure"),
        ("请求失败", "upstream grade request failed"),
        ("internal server error", "upstream grade server error"),
        ("permission denied", "upstream grade access denied"),
        ("access denied", "upstream grade access denied"),
    ]
    .into_iter()
    .find_map(|(marker, message)| lower.contains(marker).then(|| message.to_owned()))
}

#[derive(Debug, Clone, Copy)]
struct TagSpan {
    start: usize,
    end: usize,
}

fn find_grade_tables(body: &str) -> Result<Vec<&str>, &'static str> {
    let mut tables = Vec::new();
    let mut cursor = 0;
    while let Some(open) = find_open_tag(body, "table", cursor) {
        let opening = &body[open.start..open.end];
        let matching = attribute_value(opening, "cellspacing")
            .is_some_and(|value| normalize_text(&value) == "1");
        let close = find_close_tag(body, "table", open.end).ok_or("unclosed table")?;
        if matching {
            tables.push(&body[open.end..close.start]);
        }
        cursor = close.end;
    }
    Ok(tables)
}

fn extract_rows(table: &str) -> Result<Vec<Vec<String>>, &'static str> {
    let mut rows = Vec::new();
    let mut cursor = 0;
    while let Some(open) = find_open_tag(table, "tr", cursor) {
        let close = find_close_tag(table, "tr", open.end).ok_or("unclosed row")?;
        let row_body = &table[open.end..close.start];
        let cells = extract_cells(row_body)?;
        if !cells.is_empty() {
            rows.push(cells);
        }
        cursor = close.end;
    }
    Ok(rows)
}

#[derive(Debug, Clone, Copy)]
struct CellSpan {
    tag: TagSpan,
    is_header: bool,
}

fn extract_cells(row: &str) -> Result<Vec<String>, &'static str> {
    let mut cells = Vec::new();
    let mut cursor = 0;
    while let Some(open) = find_next_cell(row, cursor) {
        let close_tag = if open.is_header { "th" } else { "td" };
        let close = find_close_tag(row, close_tag, open.tag.end).ok_or("unclosed cell")?;
        let raw = &row[open.tag.end..close.start];
        cells.push(html_cell_text(raw)?);
        cursor = close.end;
    }
    Ok(cells)
}

fn find_next_cell(row: &str, from: usize) -> Option<CellSpan> {
    let td = find_open_tag(row, "td", from).map(|tag| CellSpan {
        tag,
        is_header: false,
    });
    let th = find_open_tag(row, "th", from).map(|tag| CellSpan {
        tag,
        is_header: true,
    });
    match (td, th) {
        (Some(td), Some(th)) if td.tag.start < th.tag.start => Some(td),
        (Some(_), Some(th)) => Some(th),
        (Some(td), None) => Some(td),
        (None, Some(th)) => Some(th),
        (None, None) => None,
    }
}

fn html_cell_text(value: &str) -> Result<String, &'static str> {
    let mut result = String::new();
    let mut cursor = 0;
    while cursor < value.len() {
        let remaining = &value[cursor..];
        if remaining.starts_with('<') {
            let tag_end = find_tag_end(value, cursor).ok_or("unclosed cell tag")?;
            let tag = &value[cursor..tag_end];
            if tag_name(tag).is_some_and(|name| matches!(name, "br" | "p" | "div" | "li" | "tr")) {
                result.push(' ');
            }
            cursor = tag_end;
            continue;
        }
        if remaining.starts_with('&') {
            if let Some(relative_end) = remaining.find(';') {
                let end = cursor + relative_end + 1;
                let entity = &value[cursor + 1..end - 1];
                if let Some(decoded) = decode_entity(entity) {
                    result.push(decoded);
                } else {
                    result.push_str(&value[cursor..end]);
                }
                cursor = end;
                continue;
            }
        }
        let character = remaining.chars().next().ok_or("invalid cell text")?;
        result.push(character);
        cursor += character.len_utf8();
    }
    Ok(normalize_text(&result))
}

fn decode_entity(entity: &str) -> Option<char> {
    match entity.to_ascii_lowercase().as_str() {
        "nbsp" => Some(' '),
        "amp" => Some('&'),
        "lt" => Some('<'),
        "gt" => Some('>'),
        "quot" => Some('"'),
        "apos" | "#39" => Some('\''),
        value if value.starts_with("#x") => u32::from_str_radix(&value[2..], 16)
            .ok()
            .and_then(char::from_u32),
        value if value.starts_with('#') => value[1..].parse().ok().and_then(char::from_u32),
        _ => None,
    }
}

fn find_open_tag(input: &str, wanted: &str, from: usize) -> Option<TagSpan> {
    let mut cursor = from;
    while cursor < input.len() {
        let relative = input[cursor..].find('<')?;
        let start = cursor + relative;
        let mut name_start = start + 1;
        while name_start < input.len() && input.as_bytes()[name_start].is_ascii_whitespace() {
            name_start += 1;
        }
        if name_start >= input.len() || matches!(input.as_bytes()[name_start], b'/' | b'!' | b'?') {
            cursor = start + 1;
            continue;
        }
        let name_end = ascii_name_end(input, name_start);
        if name_end > name_start
            && input[name_start..name_end].eq_ignore_ascii_case(wanted)
            && tag_name_boundary(input, name_end)
        {
            let end = find_tag_end(input, start)?;
            return Some(TagSpan { start, end });
        }
        cursor = start + 1;
    }
    None
}

fn find_close_tag(input: &str, wanted: &str, from: usize) -> Option<TagSpan> {
    let mut cursor = from;
    while cursor < input.len() {
        let relative = input[cursor..].find("</")?;
        let start = cursor + relative;
        let name_start = start + 2;
        let name_end = ascii_name_end(input, name_start);
        if name_end > name_start
            && input[name_start..name_end].eq_ignore_ascii_case(wanted)
            && tag_name_boundary(input, name_end)
        {
            let end = find_tag_end(input, start)?;
            return Some(TagSpan { start, end });
        }
        cursor = start + 2;
    }
    None
}

fn ascii_name_end(input: &str, start: usize) -> usize {
    let mut end = start;
    while end < input.len() {
        let character = input.as_bytes()[end];
        if character.is_ascii_alphanumeric()
            || character == b':'
            || character == b'_'
            || character == b'-'
        {
            end += 1;
        } else {
            break;
        }
    }
    end
}

fn tag_name_boundary(input: &str, position: usize) -> bool {
    position >= input.len()
        || input.as_bytes()[position].is_ascii_whitespace()
        || matches!(input.as_bytes()[position], b'>' | b'/')
}

fn find_tag_end(input: &str, start: usize) -> Option<usize> {
    let mut quote = None;
    for (offset, character) in input.as_bytes()[start..].iter().copied().enumerate() {
        match (quote, character) {
            (Some(expected), value) if value == expected => quote = None,
            (None, b'\'' | b'"') => quote = Some(character),
            (None, b'>') => return Some(start + offset + 1),
            _ => {}
        }
    }
    None
}

fn tag_name(tag: &str) -> Option<&str> {
    let mut start = 1;
    while start < tag.len() && tag.as_bytes()[start].is_ascii_whitespace() {
        start += 1;
    }
    if start < tag.len() && tag.as_bytes()[start] == b'/' {
        start += 1;
    }
    let end = ascii_name_end(tag, start);
    (end > start).then(|| &tag[start..end])
}

fn attribute_value(tag: &str, wanted: &str) -> Option<String> {
    let mut cursor = 1;
    while cursor < tag.len() && tag.as_bytes()[cursor].is_ascii_whitespace() {
        cursor += 1;
    }
    cursor = ascii_name_end(tag, cursor);
    while cursor < tag.len() {
        while cursor < tag.len()
            && (tag.as_bytes()[cursor].is_ascii_whitespace()
                || matches!(tag.as_bytes()[cursor], b'/' | b'>'))
        {
            cursor += 1;
        }
        if cursor >= tag.len() || tag.as_bytes()[cursor] == b'>' {
            break;
        }
        let name_start = cursor;
        let name_end = ascii_name_end(tag, name_start);
        if name_end == name_start {
            cursor += 1;
            continue;
        }
        cursor = name_end;
        while cursor < tag.len() && tag.as_bytes()[cursor].is_ascii_whitespace() {
            cursor += 1;
        }
        if cursor >= tag.len() || tag.as_bytes()[cursor] != b'=' {
            continue;
        }
        cursor += 1;
        while cursor < tag.len() && tag.as_bytes()[cursor].is_ascii_whitespace() {
            cursor += 1;
        }
        let value = if cursor < tag.len() && matches!(tag.as_bytes()[cursor], b'\'' | b'"') {
            let quote = tag.as_bytes()[cursor];
            cursor += 1;
            let value_start = cursor;
            while cursor < tag.len() && tag.as_bytes()[cursor] != quote {
                cursor += 1;
            }
            let value = tag[value_start..cursor].to_owned();
            if cursor < tag.len() {
                cursor += 1;
            }
            value
        } else {
            let value_start = cursor;
            while cursor < tag.len()
                && !tag.as_bytes()[cursor].is_ascii_whitespace()
                && tag.as_bytes()[cursor] != b'>'
            {
                cursor += 1;
            }
            tag[value_start..cursor].to_owned()
        };
        if tag[name_start..name_end].eq_ignore_ascii_case(wanted) {
            return Some(value);
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::protocol::AcademicStage;

    const UNDERGRADUATE_FIXTURE: &str = r#"
        <html><body>
        <table id="table1" cellspacing="1">
          <tr>
            <th>序号</th><th>课程号</th><th>课程类别</th><th>课程名称</th>
            <th>属性</th><th>学分</th><th>学时</th><th>成绩</th>
            <th>备注</th><th>绩点</th><th>教师</th><th>学期</th>
          </tr>
          <tr>
            <td>1</td><td>30240512</td><td>必修</td><td><a>线性&nbsp;代数</a></td>
            <td>必修</td><td>4.0</td><td>64</td><td> a+ </td>
            <td></td><td>4.0</td><td>张老师</td><td>2024 - 秋</td>
          </tr>
          <tr>
            <td>2</td><td>30240513</td><td>选修</td><td>程序设计&lt;基础&gt;</td>
            <td>选修</td><td>2</td><td>32</td><td>通过</td>
            <td></td><td>—</td><td>李老师</td><td>2025-春</td>
          </tr>
        </table>
        </body></html>
    "#;

    const GRADUATE_FIXTURE: &str = r#"
        <table cellspacing='1'>
          <tr>
            <th>序号</th><th>课程号</th><th>课程类别</th><th>课程名称</th>
            <th>属性</th><th>学分</th><th>学时</th><th>考核方式</th>
            <th>备注</th><th>成绩</th><th>教师</th><th>绩点</th>
            <th>类别</th><th>学期</th>
          </tr>
          <tr>
            <td>1</td><td>70510012</td><td>学位课</td><td><span>量子力学</span></td>
            <td>必修</td><td>3</td><td>48</td><td>考试</td>
            <td></td><td>88</td><td>王老师</td><td>3.7</td>
            <td>学位</td><td>2024/2025-1</td>
          </tr>
        </table>
    "#;

    #[test]
    fn request_profiles_keep_stage_routes_and_query_order_explicit() {
        let undergraduate =
            RegistrarGradesProfile::undergraduate(UndergraduateReportKind::SecondDegree)
                .request()
                .expect("valid undergraduate request");
        assert_eq!(undergraduate.method, RegistrarRequestMethod::Get);
        assert_eq!(undergraduate.path, GRADES_PATH);
        assert_eq!(
            undergraduate.query,
            vec![
                RegistrarQueryParameter {
                    name: "m".to_owned(),
                    value: "bks_cjdcx".to_owned(),
                },
                RegistrarQueryParameter {
                    name: "cjdlx".to_owned(),
                    value: "zw".to_owned(),
                },
                RegistrarQueryParameter {
                    name: "flag".to_owned(),
                    value: "di2".to_owned(),
                },
            ]
        );

        let graduate = RegistrarGradesProfile::graduate()
            .request()
            .expect("valid graduate request");
        assert_eq!(
            graduate.query,
            vec![
                RegistrarQueryParameter {
                    name: "m".to_owned(),
                    value: "yjs_cjdcx".to_owned(),
                },
                RegistrarQueryParameter {
                    name: "cjdlx".to_owned(),
                    value: "zw".to_owned(),
                },
            ]
        );
        assert_eq!(
            graduate.authentication,
            RegistrarGradesAuthentication::ExistingRegistrarSession
        );
    }

    #[test]
    fn rejects_invalid_deserialized_profile_combinations() {
        assert_eq!(
            RegistrarGradesProfile::for_stage(AcademicStage::Undergraduate, None),
            Err(RegistrarGradesProfileError::MissingUndergraduateReportKind)
        );
        assert_eq!(
            RegistrarGradesProfile::for_stage(
                AcademicStage::Graduate,
                Some(UndergraduateReportKind::Minor),
            ),
            Err(RegistrarGradesProfileError::GraduateReportKind)
        );
    }

    #[test]
    fn parses_and_normalizes_undergraduate_rows() {
        let report = RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
            .parse_html(UNDERGRADUATE_FIXTURE)
            .expect("undergraduate fixture parses");
        assert_eq!(report.stage, AcademicStage::Undergraduate);
        assert_eq!(report.courses.len(), 2);
        assert_eq!(
            report.courses[0],
            RegistrarCourseGrade {
                course_name: "线性 代数".to_owned(),
                credit: 4.0,
                grade: "A+".to_owned(),
                grade_point: Some(4.0),
                semester: "2024-秋".to_owned(),
            }
        );
        assert_eq!(report.courses[1].grade, "通过");
        assert_eq!(report.courses[1].grade_point, None);
        assert_eq!(report.courses[1].course_name, "程序设计<基础>");
    }

    #[test]
    fn uses_graduate_column_offsets_and_allows_empty_grade_point() {
        let report = RegistrarGradesProfile::graduate()
            .parse_html(GRADUATE_FIXTURE)
            .expect("graduate fixture parses");
        assert_eq!(report.stage, AcademicStage::Graduate);
        assert_eq!(report.courses.len(), 1);
        assert_eq!(report.courses[0].course_name, "量子力学");
        assert_eq!(report.courses[0].grade, "88");
        assert_eq!(report.courses[0].grade_point, Some(3.7));
        assert_eq!(report.courses[0].semester, "2024/2025-1");
    }

    #[test]
    fn accepts_a_header_only_report_as_a_valid_empty_result() {
        let header_only = r#"
            <table cellspacing="1">
              <tr>
                <th>序号</th><th>课程号</th><th>课程类别</th><th>课程名称</th>
                <th>属性</th><th>学分</th><th>学时</th><th>成绩</th>
                <th>备注</th><th>绩点</th><th>教师</th><th>学期</th>
              </tr>
            </table>
        "#;
        let report = RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
            .parse_html(header_only)
            .expect("header-only report parses");
        assert!(report.courses.is_empty());
    }

    #[test]
    fn rejects_a_same_sized_non_grade_table_instead_of_returning_empty_data() {
        let unrelated = r#"
            <table cellspacing="1">
              <tr><th>a</th><th>b</th><th>c</th><th>d</th><th>e</th><th>f</th>
                <th>g</th><th>h</th><th>i</th><th>j</th><th>k</th><th>l</th></tr>
            </table>
        "#;
        assert!(matches!(
            RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
                .parse_html(unrelated),
            Err(RegistrarGradesParseError::InvalidHeader { column: 3, .. })
        ));
    }

    #[test]
    fn selects_the_matching_grade_table_after_an_unrelated_table() {
        let body = format!(
            r#"
                <table cellspacing="1">
                  <tr><th>layout</th><th>metadata</th></tr>
                </table>
                {UNDERGRADUATE_FIXTURE}
            "#
        );
        let report = RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
            .parse_html(&body)
            .expect("the matching grade table is not necessarily first");
        assert_eq!(report.courses.len(), 2);
        assert_eq!(report.courses[0].course_name, "线性 代数");
    }

    #[test]
    fn rejects_login_pages_malformed_tables_and_shifted_rows() {
        assert_eq!(
            RegistrarGradesProfile::graduate().parse_html(
                "<html><title>清华大学WebVPN</title><form>login password</form></html>"
            ),
            Err(RegistrarGradesParseError::SessionExpired)
        );
        assert_eq!(
            RegistrarGradesProfile::graduate().parse_html("<table cellspacing=\"1\"><tr><td>x"),
            Err(RegistrarGradesParseError::MalformedHtml {
                context: "unclosed table"
            })
        );

        let shifted = r#"
            <table cellspacing="1">
              <tr><th>序号</th><th>课程号</th><th>课程类别</th><th>课程名称</th><th>属性</th><th>学分</th><th>学时</th><th>成绩</th><th>备注</th><th>绩点</th><th>教师</th><th>学期</th></tr>
              <tr><td>1</td><td>2</td><td>3</td><td>name</td><td>5</td><td>not-a-number</td><td>7</td><td>A</td><td>9</td><td>4</td><td>11</td><td>2024-秋</td></tr>
            </table>
        "#;
        assert!(matches!(
            RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
                .parse_html(shifted),
            Err(RegistrarGradesParseError::InvalidNumber {
                field: RegistrarGradeField::Credit,
                ..
            })
        ));
    }

    #[test]
    fn rejects_non_numeric_and_empty_required_values() {
        let invalid = r#"
            <table cellspacing="1">
              <tr><th>序号</th><th>课程号</th><th>课程类别</th><th>课程名称</th><th>属性</th><th>学分</th><th>学时</th><th>成绩</th><th>备注</th><th>绩点</th><th>教师</th><th>学期</th></tr>
              <tr><td>1</td><td>2</td><td>3</td><td></td><td>5</td><td>2</td><td>7</td><td>A</td><td>9</td><td>4x</td><td>11</td><td>2024-秋</td></tr>
            </table>
        "#;
        assert_eq!(
            RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
                .parse_html(invalid),
            Err(RegistrarGradesParseError::EmptyField {
                row: 1,
                field: RegistrarGradeField::CourseName,
            })
        );
    }

    #[test]
    fn rejects_negative_grade_points_and_explicit_upstream_failures() {
        let negative_point = r#"
            <table cellspacing="1">
              <tr><th>序号</th><th>课程号</th><th>课程类别</th><th>课程名称</th><th>属性</th><th>学分</th><th>学时</th><th>成绩</th><th>备注</th><th>绩点</th><th>教师</th><th>学期</th></tr>
              <tr><td>1</td><td>2</td><td>3</td><td>课程</td><td>5</td><td>2</td><td>7</td><td>A</td><td>9</td><td>-1</td><td>11</td><td>2024-秋</td></tr>
            </table>
        "#;
        assert!(matches!(
            RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
                .parse_html(negative_point),
            Err(RegistrarGradesParseError::InvalidNumber {
                field: RegistrarGradeField::GradePoint,
                ..
            })
        ));

        assert!(matches!(
            RegistrarGradesProfile::graduate()
                .parse_html("<html><body><div>成绩查询失败：系统异常</div></body></html>"),
            Err(RegistrarGradesParseError::BusinessFailure { .. })
        ));
    }

    #[test]
    fn report_dto_round_trips_without_transport_fields() {
        let report = RegistrarGradesProfile::undergraduate(UndergraduateReportKind::FirstDegree)
            .parse_html(UNDERGRADUATE_FIXTURE)
            .expect("fixture parses");
        let encoded = serde_json::to_string(&report).expect("report serializes");
        assert!(!encoded.contains("ticket"));
        assert!(!encoded.contains("Cookie"));
        let decoded: RegistrarGradeReport = serde_json::from_str(&encoded).expect("report decodes");
        assert_eq!(decoded, report);
    }
}
