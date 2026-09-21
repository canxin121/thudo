//! Interactive, fresh-runtime endpoint acceptance. No App cookies are loaded.
//! Raw records are kept only in memory; reports contain fixed keys and counts.
use super::*;
use serde::{Deserialize, Serialize};
use std::{
    collections::{BTreeMap, BTreeSet},
    path::{Path, PathBuf},
    time::Instant,
};

#[derive(Clone, Copy, Debug, Serialize)]
pub struct CheckSpec {
    pub id: &'static str,
    pub service: &'static str,
    pub label: &'static str,
    pub dependencies: &'static [&'static str],
}

#[cfg(test)]
#[path = "cli_validation_tests.rs"]
mod tests;
macro_rules! check {($id:literal,$service:literal,$label:literal,[$($dep:literal),*])=>{CheckSpec{id:$id,service:$service,label:$label,dependencies:&[$($dep),*]}};}
pub const CHECKS: &[CheckSpec] = &[
    check!("identity_session", "identity", "统一身份认证", []),
    check!(
        "portal_bootstrap",
        "webvpn",
        "WebVPN 门户票据与业务证明",
        ["identity_session"]
    ),
    check!(
        "learn_session",
        "learn",
        "学堂会话与 CSRF",
        ["portal_bootstrap"]
    ),
    check!(
        "learn_courses",
        "learn",
        "当前学期课程列表",
        ["learn_session"]
    ),
    check!(
        "learn_announcements",
        "learn",
        "首门真实课程公告",
        ["learn_courses"]
    ),
    check!(
        "learn_todos",
        "learn",
        "首门真实课程三个作业列表",
        ["learn_courses"]
    ),
    check!(
        "registrar_session",
        "registrar",
        "教务票据与课表证明",
        ["learn_session"]
    ),
    check!(
        "registrar_schedule",
        "registrar",
        "当日课表",
        ["registrar_session"]
    ),
    check!(
        "registrar_grades",
        "registrar",
        "成绩读取",
        ["registrar_session"]
    ),
    check!(
        "registrar_exams",
        "registrar",
        "本科考试页面",
        ["registrar_session"]
    ),
    check!(
        "info_session",
        "info",
        "INFO 业务会话",
        ["portal_bootstrap"]
    ),
    check!("info_news", "info", "INFO 新闻第一页", ["info_session"]),
    check!(
        "info_search",
        "info",
        "INFO 固定关键词搜索",
        ["info_session"]
    ),
    check!("info_detail", "info", "首条真实新闻详情", ["info_news"]),
    check!(
        "library_session",
        "library",
        "图书馆区域证明",
        ["info_session"]
    ),
    check!(
        "library_area_tree",
        "library",
        "图书馆区域树",
        ["library_session"]
    ),
    check!(
        "library_day_segments",
        "library",
        "首个真实区域开放时段",
        ["library_area_tree"]
    ),
    check!(
        "library_seats",
        "library",
        "真实开放时段座位",
        ["library_day_segments"]
    ),
    check!(
        "library_socket_status",
        "library",
        "首个真实区域插座",
        ["library_area_tree"]
    ),
    check!(
        "classroom_session",
        "classroom",
        "教室业务证明",
        ["info_session"]
    ),
    check!(
        "classroom_buildings",
        "classroom",
        "教室楼栋列表",
        ["classroom_session"]
    ),
    check!(
        "classroom_state",
        "classroom",
        "首栋楼当前周教室状态",
        ["classroom_buildings"]
    ),
    check!(
        "electricity_session",
        "electricity",
        "电费业务证明",
        ["info_session"]
    ),
    check!(
        "electricity_remainder",
        "electricity",
        "电费余额",
        ["electricity_session"]
    ),
    check!(
        "electricity_history",
        "electricity",
        "电费缴费记录",
        ["electricity_session"]
    ),
    check!(
        "campus_card_session",
        "campus_card",
        "校园卡独立业务证明",
        ["identity_session"]
    ),
    check!(
        "campus_card_account",
        "campus_card",
        "校园卡账户读取",
        ["campus_card_session"]
    ),
    check!(
        "campus_card_transactions",
        "campus_card",
        "最近七天完整有界交易读取",
        ["campus_card_session"]
    ),
    check!(
        "usereg_session",
        "usereg",
        "可选：网络自助交互登录",
        ["identity_session"]
    ),
    check!(
        "usereg_account",
        "usereg",
        "网络自助账户绑定",
        ["usereg_session"]
    ),
    check!(
        "usereg_balance",
        "usereg",
        "网络自助用量与余额",
        ["usereg_session"]
    ),
    check!(
        "usereg_devices",
        "usereg",
        "网络自助设备只读列表",
        ["usereg_session"]
    ),
    check!(
        "tunet_status",
        "tunet",
        "校园网请求出口状态（不证明本机 IP 在线）",
        []
    ),
    check!(
        "overview_live_inputs",
        "overview",
        "概览独立数据源证据复用",
        ["learn_courses", "learn_todos", "registrar_schedule"]
    ),
];

#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum CheckStatus {
    Pending,
    Running,
    Passed,
    Failed,
    Blocked,
    Skipped,
    Interrupted,
}
impl CheckStatus {
    pub fn key(self) -> &'static str {
        match self {
            Self::Pending => "pending",
            Self::Running => "running",
            Self::Passed => "passed",
            Self::Failed => "failed",
            Self::Blocked => "blocked",
            Self::Skipped => "skipped",
            Self::Interrupted => "interrupted",
        }
    }
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct CheckResult {
    pub status: CheckStatus,
    pub reason: String,
    pub duration_ms: u64,
    pub requests: u64,
    pub count: Option<usize>,
    pub attempts: u32,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct CheckReport {
    pub schema: u32,
    pub run_id: String,
    #[serde(default)]
    pub build_revision: String,
    #[serde(default)]
    pub logging_complete: Option<bool>,
    pub started_at: chrono::DateTime<Utc>,
    pub finished_at: Option<chrono::DateTime<Utc>>,
    pub mode: String,
    pub graduate: bool,
    pub sample_policy: String,
    pub cases: BTreeMap<String, CheckResult>,
    pub request_count: u64,
    pub session_reusable_after_exit: bool,
}
pub struct ReportWriter {
    pub report: CheckReport,
    path: PathBuf,
    request_origin: u64,
    active: Option<(String, Instant, u64)>,
}
impl ReportWriter {
    pub fn new(
        path: PathBuf,
        run_id: String,
        selected: &BTreeSet<String>,
        graduate: bool,
    ) -> Result<Self, String> {
        if selected.is_empty()
            || selected
                .iter()
                .any(|id| !CHECKS.iter().any(|spec| spec.id == id))
            || CHECKS
                .iter()
                .filter(|spec| selected.contains(spec.id))
                .any(|spec| spec.dependencies.iter().any(|dep| !selected.contains(*dep)))
        {
            return Err("invalid_report_plan".into());
        }
        if path.exists() {
            return Err("report_already_exists".into());
        }
        let cases = CHECKS
            .iter()
            .filter(|c| selected.contains(c.id))
            .map(|c| {
                (
                    c.id.to_owned(),
                    CheckResult {
                        status: CheckStatus::Pending,
                        reason: "not_started".into(),
                        duration_ms: 0,
                        requests: 0,
                        count: None,
                        attempts: 0,
                    },
                )
            })
            .collect();
        let revision = option_env!("THYOU_BUILD_REVISION")
            .filter(|s| s.len() == 64 && s.bytes().all(|b| b.is_ascii_hexdigit()))
            .unwrap_or("unrecorded");
        let writer = Self {
            path,
            request_origin: crate::telemetry::request_count(),
            active: None,
            report: CheckReport {
                schema: 1,
                run_id,
                build_revision: revision.into(),
                logging_complete: None,
                started_at: Utc::now(),
                finished_at: None,
                mode: "terminal_read_only".into(),
                graduate,
                sample_policy: "one_real_course_one_article_one_area_one_building_seven_card_days"
                    .into(),
                cases,
                request_count: 0,
                session_reusable_after_exit: false,
            },
        };
        writer.save()?;
        Ok(writer)
    }
    fn save(&self) -> Result<(), String> {
        crate::telemetry::write_private_json(&self.path, &self.report)
            .map_err(|_| "report_write_failed".into())
    }
    pub fn set_graduate(&mut self, graduate: bool) -> Result<(), String> {
        if self.report.graduate != graduate {
            self.report.graduate = graduate;
            self.save()?;
        }
        Ok(())
    }
    pub fn start(&mut self, id: &str) -> Result<(), String> {
        let row = self.report.cases.get_mut(id).ok_or("unknown_case")?;
        if row.status != CheckStatus::Pending {
            return Err("case_already_attempted".into());
        }
        row.status = CheckStatus::Running;
        row.reason = "in_progress".into();
        row.attempts = 1;
        self.active = Some((
            id.to_owned(),
            Instant::now(),
            crate::telemetry::request_count(),
        ));
        self.save()
    }
    fn end(
        &mut self,
        id: &str,
        status: CheckStatus,
        reason: &str,
        count: Option<usize>,
        elapsed: u64,
        requests: u64,
    ) -> Result<(), String> {
        let row = self.report.cases.get_mut(id).ok_or("unknown_case")?;
        if row.status != CheckStatus::Running && row.status != CheckStatus::Pending {
            return Err("immutable_case_result".into());
        }
        *row = CheckResult {
            status,
            reason: reason.into(),
            count,
            duration_ms: elapsed,
            requests,
            attempts: row.attempts,
        };
        self.report.request_count += requests;
        self.active = None;
        self.save()
    }
    pub fn finish(&mut self) -> Result<(), String> {
        self.report.finished_at = Some(Utc::now());
        self.save()
    }
    pub fn interrupted(&mut self) -> Result<(), String> {
        if let Some((id, start, before)) = self.active.take()
            && let Some(row) = self.report.cases.get_mut(&id)
        {
            row.duration_ms = start.elapsed().as_millis() as u64;
            row.requests = crate::telemetry::request_count().saturating_sub(before);
        }
        for row in self.report.cases.values_mut() {
            if matches!(row.status, CheckStatus::Running | CheckStatus::Pending) {
                row.status = CheckStatus::Interrupted;
                row.reason = "user_or_process_stopped".into();
            }
        }
        self.report.request_count =
            crate::telemetry::request_count().saturating_sub(self.request_origin);
        self.finish()
    }
    pub fn exit_code(&self) -> u8 {
        if self.report.cases.values().any(|r| {
            matches!(
                r.status,
                CheckStatus::Failed
                    | CheckStatus::Interrupted
                    | CheckStatus::Running
                    | CheckStatus::Pending
            )
        }) {
            1
        } else if self
            .report
            .cases
            .values()
            .any(|r| r.status == CheckStatus::Blocked)
        {
            3
        } else {
            0
        }
    }
}
impl Drop for ReportWriter {
    fn drop(&mut self) {
        if self.report.finished_at.is_none() {
            let _ = self.interrupted();
        }
    }
}

pub fn select_cases(requested: &[String]) -> Result<BTreeSet<String>, String> {
    let mut selected: BTreeSet<String> = if requested.is_empty() {
        CHECKS.iter().map(|s| s.id.to_owned()).collect()
    } else {
        requested.iter().cloned().collect()
    };
    if selected.iter().any(|id| !CHECKS.iter().any(|s| s.id == id)) {
        return Err("unknown_case_selection".into());
    }
    loop {
        let count = selected.len();
        for spec in CHECKS {
            if selected.contains(spec.id) {
                selected.extend(spec.dependencies.iter().map(|d| (*d).to_owned()));
            }
        }
        if selected.len() == count {
            break;
        }
    }
    Ok(selected)
}

/// Retry unfinished cases and their fresh in-process prerequisites. Prior
/// successes are never imported as cookies, data or current session proofs.
pub fn retry_plan(path: &Path) -> Result<(BTreeSet<String>, bool), String> {
    use std::io::Read;
    let meta = fs::symlink_metadata(path).map_err(|_| "retry_report_unreadable")?;
    if !meta.is_file() || meta.file_type().is_symlink() || meta.len() > 1024 * 1024 {
        return Err("retry_report_unsafe".into());
    }
    let mut bytes = Vec::new();
    fs::File::open(path)
        .map_err(|_| "retry_report_unreadable")?
        .take(1024 * 1024 + 1)
        .read_to_end(&mut bytes)
        .map_err(|_| "retry_report_unreadable")?;
    if bytes.len() > 1024 * 1024 {
        return Err("retry_report_unsafe".into());
    }
    let report: CheckReport = serde_json::from_slice(&bytes).map_err(|_| "retry_report_invalid")?;
    if report.schema != 1
        || report.mode != "terminal_read_only"
        || report
            .cases
            .keys()
            .any(|id| !CHECKS.iter().any(|spec| spec.id == id))
    {
        return Err("retry_report_invalid".into());
    }
    let requested = report
        .cases
        .iter()
        .filter(|(_, row)| !matches!(row.status, CheckStatus::Passed | CheckStatus::Skipped))
        .map(|(id, _)| id.clone())
        .collect::<Vec<_>>();
    // An empty selection means "all" to select_cases. Never accidentally
    // rerun an already successful report or force declined optional logins.
    if requested.is_empty() {
        return Err("retry_report_has_no_unfinished_cases".into());
    }
    Ok((select_cases(&requested)?, report.graduate))
}

/// Prompts are a terminal presentation boundary, not a source of reports.
/// Implementations MUST NOT echo/store secret inputs or print raw errors.
pub trait UserPrompts {
    fn secret(&mut self, label: &'static str) -> Result<String, String>;
    fn confirm(&mut self, label: &'static str) -> Result<bool, String>;
    fn choose_factor(&mut self, methods: &[String]) -> Result<String, String>;
    fn show_captcha(&mut self, bytes: &[u8], content_type: &str) -> Result<(), String>;
    fn clear_captcha(&mut self);
    fn progress(&mut self, spec: &CheckSpec, status: CheckStatus, reason: &str);
    fn device_trust_status(&mut self, _status: &str) {}
}

fn confirm_terminal_device_trust(prompt: &mut impl UserPrompts) -> Result<bool, String> {
    prompt.confirm("信任此终端设备以减少重复验证？仅保存随机设备标识，不保存密码、验证码或 Cookie；学校仍可要求验证。")
}

pub async fn complete_interactive_factor(
    runtime: &mut CampusRuntime,
    prompt: &mut impl UserPrompts,
) -> Result<(), String> {
    let status = runtime.status();
    if status.state != "requires_second_factor" {
        return Err("no_pending_challenge".into());
    }
    let method = prompt.choose_factor(&status.second_factor_methods)?;
    if !status.second_factor_methods.contains(&method) {
        return Err("factor_method_not_advertised".into());
    }
    if method != "totp"
        && prompt.confirm("发送一次验证码？选择否可输入你已收到的验证码；不会自动重发。")?
    {
        tracing::info!(target:"thyou::auth",event="factor_send_requested",method=method.as_str());
        runtime.send_second_factor_code(method.clone()).await?;
    }
    let code = prompt.secret("请输入当前验证码（不回显，留空取消）：")?;
    if code.trim().is_empty() || code.len() > 64 {
        return Err("user_cancelled_factor".into());
    }
    tracing::info!(target:"thyou::auth",event="factor_submission",method=method.as_str());
    runtime.complete_second_factor(method, code).await?;
    if runtime.status().state == "requires_second_factor" {
        return Err("factor_still_pending".into());
    }
    Ok(())
}

#[derive(Default)]
struct Evidence {
    courses: Vec<String>,
    article: Option<String>,
    area: Option<u64>,
    segment: Option<crate::library_read::LibraryDaySegmentDto>,
    building: Option<(u32, u32)>,
}
enum Outcome {
    Passed(Option<usize>),
    ObservedNetwork(&'static str),
    Skipped(&'static str),
}

async fn establish(
    runtime: &mut CampusRuntime,
    prompt: &mut impl UserPrompts,
    service: &str,
) -> Result<(), String> {
    let result = runtime.establish_service_session(service.to_owned()).await;
    if runtime.status().state == "requires_second_factor" {
        complete_interactive_factor(runtime, prompt).await?;
        // This is explicit continuation after a new verified factor, not a
        // retry of an unknown ticket. Only the selected target is completed.
        let advertised = runtime
            .service_catalog()
            .services
            .into_iter()
            .find(|s| s.id == service);
        if advertised.is_some_and(|s| s.availability == "available") {
            return Ok(());
        }
        return Err("service_proof_missing_after_factor".into());
    }
    result.map(|_| ())
}

async fn execute_case(
    runtime: &mut CampusRuntime,
    prompt: &mut impl UserPrompts,
    evidence: &mut Evidence,
    id: &str,
    include_usereg: bool,
) -> Result<Outcome, String> {
    let today = campus_date_at(Utc::now());
    match id {
        "identity_session" => {
            let username = prompt.secret("校园账号（不回显）：")?;
            let password = prompt.secret("校园密码（不回显）：")?;
            if username.trim().is_empty()
                || password.is_empty()
                || username.len() > 128
                || password.len() > 4096
            {
                return Err("invalid_terminal_credentials".into());
            }
            let trust_device = confirm_terminal_device_trust(prompt)?;
            // Terminal validation keeps the automatic Reference-rule stage
            // detection unless the command has an explicit stage option.
            runtime
                .login(username, password, None, false, trust_device, false)
                .await?;
            if runtime.status().state == "requires_second_factor" {
                complete_interactive_factor(runtime, prompt).await?;
            }
            if !runtime.service_session_is_proven(ServiceId::Identity) {
                return Err("identity_not_proven".into());
            }
        }
        "portal_bootstrap" => {
            let user = runtime
                .coordinator
                .registry()
                .snapshot_for(ServiceId::Identity)
                .user
                .ok_or("identity_not_proven")?;
            let result = runtime.ensure_portal_bootstrap(&user).await;
            if runtime.status().state == "requires_second_factor" {
                complete_interactive_factor(runtime, prompt).await?;
            } else {
                result?;
            }
            if !runtime.portal_bootstrapped {
                return Err("portal_not_proven".into());
            }
        }
        "learn_session" => establish(runtime, prompt, "learn").await?,
        "learn_courses" => {
            let rows = runtime.load_learn_courses().await?;
            evidence.courses = rows.courses.into_iter().map(|r| r.course_id).collect();
            return Ok(Outcome::Passed(Some(evidence.courses.len())));
        }
        "learn_announcements" => {
            let Some(id) = evidence.courses.first().cloned() else {
                return Ok(Outcome::Skipped("no_course_selector"));
            };
            return runtime
                .load_learn_announcements(id)
                .await
                .map(|r| Outcome::Passed(Some(r.len())));
        }
        "learn_todos" => {
            let Some(source) = runtime.learn_source.clone() else {
                return Err("learn_source_unavailable".into());
            };
            let Some(courses) = runtime.learn_course_records.clone() else {
                return Err("course_evidence_unavailable".into());
            };
            let Some(first) = courses.first().cloned() else {
                return Ok(Outcome::Skipped("no_course_selector"));
            };
            let csrf = runtime
                .coordinator
                .bound_csrf(ServiceId::Learn)
                .ok_or("csrf_proof_missing")?;
            let mut todos = LearnTodoSource::new(
                source.learn().clone(),
                source.registrar().transport().clone(),
                LearnTodoConfig::new(runtime.semester.clone()).with_language("zh"),
            )
            .map_err(|_| "todo_config_failed")?
            .with_proven_courses(vec![first]);
            todos
                .with_csrf(csrf, "_csrf")
                .map_err(|_| "csrf_proof_missing")?;
            return todos
                .list_todos(TodoFilter::default())
                .await
                .map(|r| Outcome::Passed(Some(r.len())))
                .map_err(|error| error.to_string());
        }
        "registrar_session" => establish(runtime, prompt, "registrar").await?,
        "registrar_schedule" => {
            // Establishment has just performed the same actual calendar read.
            // Its dedicated case documents proof reuse, not a second request.
            if !runtime.service_session_is_proven(ServiceId::Registrar) {
                return Err("registrar_not_proven".into());
            }
        }
        "registrar_grades" => {
            return runtime
                .load_grades()
                .await
                .map(|r| Outcome::Passed(Some(r.courses.len())));
        }
        "registrar_exams" => {
            if runtime.stage == AcademicStage::Graduate {
                return Ok(Outcome::Skipped("graduate_exam_not_implemented"));
            }
            return runtime
                .load_exams(String::new(), String::new())
                .await
                .map(|r| Outcome::Passed(Some(r.exams.len())));
        }
        "info_session" => establish(runtime, prompt, "info").await?,
        "info_news" => {
            let page = runtime.load_info_news(1, 10, None, None).await?;
            evidence.article = page.items.first().map(|i| i.link.clone());
            return Ok(Outcome::Passed(Some(page.items.len())));
        }
        "info_search" => {
            return runtime
                .search_info_news(1, "清华".into(), None, false)
                .await
                .map(|r| Outcome::Passed(Some(r.items.len())));
        }
        "info_detail" => {
            let Some(id) = evidence.article.clone() else {
                return Ok(Outcome::Skipped("no_article_selector"));
            };
            runtime.load_info_news_detail(id).await?;
        }
        "library_session" => establish(runtime, prompt, "library").await?,
        "library_area_tree" => {
            let tree = runtime.load_library_area_tree().await?;
            // /areas/1/tree/1 lists libraries, not seat sections. Mirror the
            // reference: library -> floors -> today's sections before areadays.
            evidence.area = match tree.areas.iter().find(|area| area.is_valid != Some(false)) {
                Some(library) => {
                    let adapter = runtime
                        .library_adapter
                        .as_ref()
                        .ok_or("library_adapter_missing")?;
                    let floors = adapter
                        .read_area_children(library.id)
                        .await
                        .map_err(|error| error.diagnostic_code())?;
                    match floors
                        .areas
                        .iter()
                        .find(|floor| floor.is_valid != Some(false))
                    {
                        Some(floor) => {
                            let sections = adapter
                                .read_area_for_day(floor.id, &today.to_string())
                                .await
                                .map_err(|error| error.diagnostic_code())?;
                            sections
                                .areas
                                .iter()
                                .find(|section| section.is_valid != Some(false))
                                .map(|section| section.id)
                        }
                        None => None,
                    }
                }
                None => None,
            };
            return Ok(Outcome::Passed(Some(tree.areas.len())));
        }
        "library_day_segments" => {
            let Some(id) = evidence.area else {
                return Ok(Outcome::Skipped("no_area_selector"));
            };
            let rows = runtime.load_library_day_segments(id).await?;
            evidence.segment = rows
                .segments
                .iter()
                .find(|s| s.day == today.to_string())
                .cloned();
            return Ok(Outcome::Passed(Some(rows.segments.len())));
        }
        "library_seats" => {
            let (Some(id), Some(s)) = (evidence.area, evidence.segment.clone()) else {
                return Ok(Outcome::Skipped("no_open_segment"));
            };
            return runtime
                .load_library_seats(id, s.id, s.day, s.start_time, s.end_time)
                .await
                .map(|r| Outcome::Passed(Some(r.seats.len())));
        }
        "library_socket_status" => {
            let Some(id) = evidence.area else {
                return Ok(Outcome::Skipped("no_area_selector"));
            };
            return runtime
                .load_library_socket_status(id)
                .await
                .map(|r| Outcome::Passed(Some(r.records.len())));
        }
        "classroom_session" => establish(runtime, prompt, "classroom").await?,
        "classroom_buildings" => {
            let rows = runtime.load_classroom_buildings().await?;
            evidence.building = rows
                .iter()
                .enumerate()
                .find(|(_, b)| b.week_number > 0)
                .map(|(i, b)| (i as u32, b.week_number));
            return Ok(Outcome::Passed(Some(rows.len())));
        }
        "classroom_state" => {
            let Some((index, week)) = evidence.building else {
                return Ok(Outcome::Skipped("no_building_selector"));
            };
            return runtime
                .load_classroom_state(index, week)
                .await
                .map(|r| Outcome::Passed(Some(r.classroom_states.len())));
        }
        "electricity_session" => establish(runtime, prompt, "electricity").await?,
        "electricity_remainder" => {
            runtime.load_electricity_remainder().await?;
        }
        "electricity_history" => {
            return runtime
                .load_electricity_payment_history()
                .await
                .map(|r| Outcome::Passed(Some(r.records.len())));
        }
        "campus_card_session" => establish(runtime, prompt, "campus_card").await?,
        "campus_card_account" => {
            runtime.load_campus_card_account().await?;
        }
        "campus_card_transactions" => {
            return runtime
                .load_campus_card_transactions(
                    (today - chrono::Duration::days(6)).to_string(),
                    today.to_string(),
                )
                .await
                .map(|r| Outcome::Passed(Some(r.len())));
        }
        "usereg_session" => {
            if !include_usereg {
                return Ok(Outcome::Skipped("optional_login_not_selected"));
            }
            let username = prompt.secret("网络自助账号（可与统一认证不同，不回显）：")?;
            let password = prompt.secret("网络自助密码（不回显）：")?;
            let image = runtime.start_usereg_login(username, password).await?;
            prompt.show_captcha(&image.bytes, &image.content_type)?;
            let code = prompt.secret("请输入图片验证码（不回显）：")?;
            let result = runtime.complete_usereg_login(code, None).await;
            prompt.clear_captcha();
            result?;
            if !runtime.service_session_is_proven(ServiceId::Usereg) {
                return Err("usereg_not_proven".into());
            }
        }
        "usereg_account" => {
            runtime.load_usereg_account().await?;
        }
        "usereg_balance" => {
            runtime.load_usereg_balance().await?;
        }
        "usereg_devices" => {
            return runtime
                .load_usereg_devices()
                .await
                .map(|r| Outcome::Passed(Some(r.len())));
        }
        "tunet_status" => {
            let client = TunetClient::auth4().map_err(|_| "tunet_config_failed")?;
            let record = client
                .status_for_request_origin()
                .await
                .map_err(|_| "tunet_status_unconfirmed")?;
            return network_observation_outcome(&record);
        }
        "overview_live_inputs" => {}
        _ => return Err("unknown_case_selection".into()),
    }
    Ok(Outcome::Passed(None))
}

fn network_observation_outcome(record: &TunetStatusRecord) -> Result<Outcome, String> {
    if record.is_online_proven() {
        Ok(Outcome::ObservedNetwork("tunet_request_origin_online"))
    } else if record.is_offline_proven() {
        Ok(Outcome::ObservedNetwork("tunet_request_origin_offline"))
    } else {
        Err("tunet_state_unproven".into())
    }
}

/// Exactly one attempt per selected case in this process. A prerequisite
/// failure blocks dependents, while unrelated services continue. No restored
/// report can manufacture fresh proof for a newly logged-in account.
pub async fn run(
    runtime: &mut CampusRuntime,
    prompt: &mut impl UserPrompts,
    report: &mut ReportWriter,
    include_usereg: bool,
) -> Result<(), String> {
    if runtime.persist_sessions {
        return Err("fresh_terminal_runtime_required".into());
    }
    crate::request_gate::enable_terminal_policy();
    let mut evidence = Evidence::default();
    let mut last_trust_notice: Option<String> = None;
    for spec in CHECKS {
        let Some(row) = report.report.cases.get(spec.id) else {
            continue;
        };
        if row.status != CheckStatus::Pending {
            continue;
        }
        if spec.service == "usereg" && !include_usereg {
            report.end(
                spec.id,
                CheckStatus::Skipped,
                "optional_login_not_selected",
                None,
                0,
                0,
            )?;
            prompt.progress(spec, CheckStatus::Skipped, "optional_login_not_selected");
            continue;
        }
        if spec.dependencies.iter().any(|d| {
            !report
                .report
                .cases
                .get(*d)
                .is_some_and(|r| r.status == CheckStatus::Passed)
        }) {
            report.end(
                spec.id,
                CheckStatus::Blocked,
                "dependency_not_passed",
                None,
                0,
                0,
            )?;
            prompt.progress(spec, CheckStatus::Blocked, "dependency_not_passed");
            continue;
        }
        if spec.id != "identity_session"
            && spec.id != "tunet_status"
            && runtime.status().state == "requires_second_factor"
        {
            report.end(
                spec.id,
                CheckStatus::Blocked,
                "unresolved_factor",
                None,
                0,
                0,
            )?;
            prompt.progress(spec, CheckStatus::Blocked, "unresolved_factor");
            continue;
        }
        report.start(spec.id)?;
        prompt.progress(spec, CheckStatus::Running, "in_progress");
        let before = crate::telemetry::request_count();
        let start = Instant::now();
        tracing::info!(target:"thyou::validation",event="case_started",case=spec.id,service=spec.service);
        let result = crate::telemetry::observe(
            spec.service,
            spec.id,
            Box::pin(execute_case(
                runtime,
                prompt,
                &mut evidence,
                spec.id,
                include_usereg,
            )),
        )
        .await;
        if let Some(status) = runtime.trusted_device_status.as_deref()
            && last_trust_notice.as_deref() != Some(status)
        {
            prompt.device_trust_status(status);
            last_trust_notice = Some(status.to_owned());
        }
        let (status, reason, count) = match result {
            Ok(Outcome::Passed(count)) => (CheckStatus::Passed, "verified", count),
            Ok(Outcome::ObservedNetwork(reason)) => (CheckStatus::Passed, reason, None),
            Ok(Outcome::Skipped(reason)) => (CheckStatus::Skipped, reason, None),
            Err(error) => (
                CheckStatus::Failed,
                crate::telemetry::diagnostic_reason(&error),
                None,
            ),
        };
        if let Some(stage) = runtime.resolved_academic_stage() {
            report.set_graduate(stage == AcademicStage::Graduate)?;
        }
        let duration_ms = start.elapsed().as_millis() as u64;
        let requests = crate::telemetry::request_count() - before;
        report.end(spec.id, status, reason, count, duration_ms, requests)?;
        tracing::info!(target:"thyou::validation",event="case_finished",case=spec.id,service=spec.service,outcome=status.key(),reason,duration_ms,request_count=requests);
        prompt.progress(spec, status, reason);
    }
    prompt.clear_captcha();
    report.finish()
}

pub fn write_markdown(report: &CheckReport, path: &Path) -> Result<(), String> {
    let mut text = format!(
        "# THYou 真实只读验收\n\n运行 ID：`{}`\n\n范围：每个接口族的有限真实样本，不等于所有账户记录全量测试。\n\n| 检查 | 状态 | 原因 | 耗时 ms | HTTP 请求 |\n|---|---|---|---:|---:|\n",
        report.run_id
    );
    for spec in CHECKS {
        if let Some(row) = report.cases.get(spec.id) {
            text.push_str(&format!(
                "| {} | {} | {} | {} | {} |\n",
                spec.label,
                row.status.key(),
                row.reason,
                row.duration_ms,
                row.requests
            ));
        }
    }
    text.push_str("\n密码、验证码、Cookie、票据、姓名、课程/成绩/交易等正文均未写入本报告。终端仅复用随机设备标识；进程退出后会话不可恢复。设备信任登记结果以日志中的固定状态为准，不等于所有服务永久免验证码。\n");
    if report
        .cases
        .get("tunet_status")
        .is_some_and(|row| row.reason.starts_with("tunet_request_origin_"))
    {
        text.push_str("\n校园网项只证明状态接口返回了明确的请求出口在线/离线状态；不证明本机某个 IP 或主认证账号在线，不会自动登录、退出或修改代理/VPN。\n");
    }
    text.push_str(match report.logging_complete {
        Some(true) => "\n日志队列已完成刷新，未检测到文件写入失败。\n",
        Some(false) => "\n警告：日志写入不完整；业务项结果不能替代完整的诊断证据。\n",
        None => "\n日志完整性尚未确认，可能因进程中断而缺少末尾事件。\n",
    });
    let mut file = crate::telemetry::new_private_file(path)
        .map_err(|_| "markdown_report_exists_or_unavailable")?;
    use std::io::Write;
    file.write_all(text.as_bytes())
        .and_then(|_| file.sync_all())
        .map_err(|_| "markdown_report_write_failed".into())
}
