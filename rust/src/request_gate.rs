//! Process-wide dispatch pacing for real campus requests.
//! Loopback fixtures are exempt; credentials and response bodies never enter
//! the gate. A 429 delays subsequent dispatches but never replays a request.

use std::{
    net::IpAddr,
    sync::{
        OnceLock,
        atomic::{AtomicBool, Ordering},
    },
    time::{Duration, Instant},
};

use chrono::{DateTime, Utc};
use reqwest::{
    StatusCode, Url,
    header::{HeaderMap, RETRY_AFTER},
};
use tokio::sync::{Mutex, MutexGuard};

const MIN_REQUEST_GAP: Duration = Duration::from_secs(2);
const DEFAULT_RATE_LIMIT_COOLDOWN: Duration = Duration::from_secs(60);
static TERMINAL_POLICY: AtomicBool = AtomicBool::new(false);
pub(crate) fn enable_terminal_policy() {
    TERMINAL_POLICY.store(true, Ordering::Relaxed);
}

pub(crate) struct RequestGate {
    gap: Duration,
    next_dispatch: Mutex<Instant>,
}

impl RequestGate {
    fn new(gap: Duration) -> Self {
        Self {
            gap,
            next_dispatch: Mutex::new(Instant::now()),
        }
    }

    /// Held through receipt of response headers, including each redirect hop.
    pub(crate) async fn acquire(&self) -> MutexGuard<'_, Instant> {
        let mut next = self.next_dispatch.lock().await;
        if let Some(delay) = next.checked_duration_since(Instant::now()) {
            tracing::trace!(target:"thyou::http",event="rate_limit_wait",wait_ms=delay.as_millis() as u64);
            tokio::time::sleep(delay).await;
        }
        let gap = if TERMINAL_POLICY.load(Ordering::Relaxed) {
            self.gap.max(Duration::from_secs(3))
        } else {
            self.gap
        };
        *next = Instant::now() + gap;
        next
    }

    pub(crate) fn observe(&self, next: &mut Instant, status: StatusCode, headers: &HeaderMap) {
        if let Some(delay) = retry_after(status, headers, Utc::now()) {
            tracing::warn!(target:"thyou::http",event="rate_limit_cooldown",http_status=status.as_u16(),cooldown_ms=delay.as_millis().min(u64::MAX as u128) as u64);
            if let Some(deadline) = Instant::now().checked_add(delay) {
                *next = (*next).max(deadline);
            }
        }
    }
}

pub(crate) fn campus_request_gate() -> &'static RequestGate {
    static GATE: OnceLock<RequestGate> = OnceLock::new();
    GATE.get_or_init(|| {
        let configured = std::env::var("THYOU_REQUEST_INTERVAL_MS")
            .ok()
            .and_then(|s| s.parse::<u64>().ok())
            .map(Duration::from_millis)
            .unwrap_or(MIN_REQUEST_GAP);
        RequestGate::new(configured.clamp(MIN_REQUEST_GAP, Duration::from_secs(60)))
    })
}

pub(crate) fn is_loopback(url: &Url) -> bool {
    url.host_str().is_some_and(|host| {
        host.eq_ignore_ascii_case("localhost")
            || host
                .trim_matches(['[', ']'])
                .parse::<IpAddr>()
                .is_ok_and(|ip| ip.is_loopback())
    })
}

fn retry_after(status: StatusCode, headers: &HeaderMap, now: DateTime<Utc>) -> Option<Duration> {
    if !matches!(
        status,
        StatusCode::TOO_MANY_REQUESTS | StatusCode::SERVICE_UNAVAILABLE
    ) {
        return None;
    }
    let advertised = headers
        .get(RETRY_AFTER)
        .and_then(|s| s.to_str().ok())
        .and_then(|s| {
            s.trim()
                .parse::<u64>()
                .ok()
                .map(Duration::from_secs)
                .or_else(|| {
                    DateTime::parse_from_rfc2822(s.trim()).ok().map(|until| {
                        (until.with_timezone(&Utc) - now)
                            .to_std()
                            .unwrap_or_default()
                    })
                })
        });
    advertised.or_else(|| {
        (status == StatusCode::TOO_MANY_REQUESTS).then_some(DEFAULT_RATE_LIMIT_COOLDOWN)
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use reqwest::header::HeaderValue;

    #[test]
    fn backend_repair_429_defers_following_dispatches_without_replaying() {
        let gate = RequestGate::new(MIN_REQUEST_GAP);
        let mut next = Instant::now();
        gate.observe(&mut next, StatusCode::TOO_MANY_REQUESTS, &HeaderMap::new());
        assert!(next.duration_since(Instant::now()) >= Duration::from_secs(59));
        assert_eq!(MIN_REQUEST_GAP, Duration::from_secs(2));
    }

    #[tokio::test]
    async fn backend_repair_dispatches_observe_a_shared_minimum_gap() {
        let gate = RequestGate::new(Duration::from_millis(20));
        let started = Instant::now();
        drop(gate.acquire().await);
        drop(gate.acquire().await);
        assert!(started.elapsed() >= Duration::from_millis(20));
    }

    #[test]
    fn backend_repair_retry_after_supports_seconds_and_http_dates() {
        let now = DateTime::parse_from_rfc3339("2026-09-13T12:00:00Z")
            .unwrap()
            .with_timezone(&Utc);
        let mut headers = HeaderMap::new();
        headers.insert(RETRY_AFTER, HeaderValue::from_static("120"));
        assert_eq!(
            retry_after(StatusCode::TOO_MANY_REQUESTS, &headers, now),
            Some(Duration::from_secs(120))
        );
        headers.insert(
            RETRY_AFTER,
            HeaderValue::from_static("Sun, 13 Sep 2026 12:01:30 GMT"),
        );
        assert_eq!(
            retry_after(StatusCode::SERVICE_UNAVAILABLE, &headers, now),
            Some(Duration::from_secs(90))
        );
        headers.clear();
        assert_eq!(
            retry_after(StatusCode::TOO_MANY_REQUESTS, &headers, now),
            Some(Duration::from_secs(60))
        );
        assert_eq!(
            retry_after(StatusCode::SERVICE_UNAVAILABLE, &headers, now),
            None
        );
        assert_eq!(retry_after(StatusCode::OK, &headers, now), None);
    }

    #[test]
    fn backend_repair_only_actual_loopback_fixtures_skip_pacing() {
        for endpoint in [
            "http://127.0.0.1:8080/",
            "http://[::1]/",
            "http://localhost/",
        ] {
            assert!(is_loopback(&Url::parse(endpoint).unwrap()));
        }
        for endpoint in [
            "https://id.tsinghua.edu.cn/",
            "https://webvpn.tsinghua.edu.cn/",
            "http://localhost.evil.invalid/",
        ] {
            assert!(!is_loopback(&Url::parse(endpoint).unwrap()));
        }
    }
}
