//! Exact selector policies extracted from the pinned THUInfo news.ts.
//! Only DOM reading; no script evaluation, URL fetching or invented content.
use super::*;
use std::sync::OnceLock;
type Policy = (String, [String; 2]);
static POLICIES: OnceLock<Vec<Policy>> = OnceLock::new();
fn policies() -> &'static [Policy] {
    POLICIES.get_or_init(|| {
        serde_json::from_str(include_str!("reference_news_policies.json"))
            .expect("checked source-owned news policies")
    })
}
fn selector(value: &str) -> Result<(scraper::Selector, usize), NewsParseError> {
    let (value, index) = if let Some(value) = value.strip_suffix(":nth(1)") {
        (value, 1)
    } else if let Some(value) = value.strip_suffix(":nth(3)") {
        (value, 3)
    } else {
        (value.strip_suffix(":first").unwrap_or(value), 0)
    };
    let value = value
        .replace("[colspan=4]", "[colspan='4']")
        .replace("[width=95%]", "[width='95%']")
        .replace("[height=40]", "[height='40']");
    scraper::Selector::parse(&value)
        .map(|selector| (selector, index))
        .map_err(|_| detail_malformed("legacy.policy", "unsupported source-owned selector"))
}

pub(crate) fn parse_news_legacy_detail_for_url(
    body: &str,
    url: &str,
) -> Result<NewsDetail, NewsParseError> {
    let Some((_, selectors)) = policies().iter().find(|(key, _)| url.contains(key)) else {
        return parse_news_legacy_detail(body);
    };
    match classify_html(body) {
        Some(NewsHtmlClassification::LoginPage) => return Err(NewsParseError::HtmlLoginPage),
        Some(NewsHtmlClassification::OtherHtml) => {}
        None => return Err(NewsParseError::HtmlPage),
    }
    if body.len() > 4 * 1024 * 1024 {
        return Err(detail_malformed(
            "legacy.html",
            "article document exceeds limit",
        ));
    }
    let document = scraper::Html::parse_document(body);
    let title = if selectors[0].is_empty() {
        String::new()
    } else {
        let (query, index) = selector(&selectors[0])?;
        let element = document.select(&query).nth(index).ok_or_else(|| {
            detail_malformed("legacy.title", "reference title selector has no match")
        })?;
        collapse_whitespace(&element.text().collect::<String>())
    };
    let (query, index) = selector(&selectors[1])?;
    let element = document.select(&query).nth(index).ok_or_else(|| {
        detail_malformed("legacy.content", "reference body selector has no match")
    })?;
    let content_html = sanitize_legacy_fragment(&element.inner_html())
        .map_err(|reason| detail_malformed("legacy.content", &reason))?;
    validate_detail_html(&content_html)
        .map_err(|reason| detail_malformed("legacy.content", &reason))?;
    let summary =
        legacy_text(&content_html).map_err(|reason| detail_malformed("legacy.content", &reason))?;
    if summary.is_empty() {
        return Err(detail_malformed(
            "legacy.content",
            "reference-selected article body is empty",
        ));
    }
    Ok(NewsDetail {
        id: String::new(),
        title,
        content_html,
        summary,
        attachments: Vec::new(),
    })
}
