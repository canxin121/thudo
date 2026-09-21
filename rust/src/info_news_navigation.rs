use super::*;
use std::collections::HashSet;
// Derived from pinned THUInfo news.ts policyList and publication endpoints.
const REFERENCE_NEWS_MAPPINGS: &[&str] = &[
    "77726476706e69737468656265737421e0f852882e3e6e5f301c9aa596522b2043f84ba24ebecaf8",
    "77726476706e69737468656265737421e3f5468534367f1e6d119aafd641303ceb8f9190006d6afc78336870",
    "77726476706e69737468656265737421e4ff459d207e6b597d469dbf915b243de94c4812e5c2e1599f",
    "77726476706e69737468656265737421e7e056d234297b437c0bc7b88b5c2d3212b31e4d37621d4714d6",
    "77726476706e69737468656265737421e8e442d23323615e79009cadd6502720f9b87b",
    "77726476706e69737468656265737421e8ef439b69336153301c9aa596522b20e1a870705b76e399",
    "77726476706e69737468656265737421e9fd528569336153301c9aa596522b20735d12f268e561f0",
    "77726476706e69737468656265737421f2fa598421322653770bc7b88b5c2d32530b094045c3bd5cabf3",
    "77726476706e69737468656265737421f3f65399222226446d0187ab9040227b8e4026c4ffd2",
    "77726476706e69737468656265737421f8e60f8834396657761d88e29d51367b523e",
    "77726476706e69737468656265737421f9f9479369247b59700f81b9991b2631506205de",
    "77726476706e69737468656265737421fcfe43d23323615e79009cadd6502720703f47",
    "77726476706e69737468656265737421fdee49932a3526446d0187ab9040227bca90a6e14cc9",
    "77726476706e69737468656265737421e2e442d23323615e79009cadd650272001f8dd",
    "77726476706e69737468656265737421fae0429e207e6b597d469dbf915b243d8ae9128e1cdcffb247",
];

impl InfoSessionAdapter {
    pub(super) fn approved_news_mapping(&self, url: &Url) -> Result<String, InfoSessionError> {
        if !same_origin(&self.config.webvpn_base_url, url)
            || !url.username().is_empty()
            || url.password().is_some()
        {
            return Err(InfoSessionError::NewsUnexpectedOrigin);
        }
        // Navigating an article must never carry a caller/INFO CSRF token;
        // dedicated read endpoints attach their own token outside this loop.
        if url.query_pairs().any(|(key, value)| {
            key.eq_ignore_ascii_case("_csrf")
                || key.eq_ignore_ascii_case("csrf")
                || key.chars().any(char::is_control)
                || value.chars().any(char::is_control)
        }) {
            return Err(InfoSessionError::NewsUnexpectedPath);
        }
        if url.fragment().is_some() && safe_publication_fragment(url.fragment())?.is_none() {
            return Err(InfoSessionError::NewsUnexpectedPath);
        }
        let prefix = self.mapping_prefix_for_absolute_path(url.path())?;
        if !safe_news_mapping_path(url.path(), &prefix)
            || invalid_percent_encoding(url.query().unwrap_or_default())
        {
            return Err(InfoSessionError::NewsUnexpectedPath);
        }
        if prefix == self.config.target_prefix {
            return Ok(prefix);
        }
        let mut segments = prefix.trim_start_matches('/').split('/');
        let (Some(protocol), Some(mapping), None) =
            (segments.next(), segments.next(), segments.next())
        else {
            return Err(InfoSessionError::NewsUnexpectedPath);
        };
        if !matches!(protocol, "http" | "https" | "http-80" | "https-443")
            || !REFERENCE_NEWS_MAPPINGS.contains(&mapping)
        {
            return Err(InfoSessionError::NewsUnexpectedPath);
        }
        Ok(prefix)
    }

    pub(super) async fn get_reference_news_document(
        &self,
        mut next: Url,
    ) -> Result<NewsDocumentResponse, InfoSessionError> {
        let mut visited = HashSet::new();
        let mut previous_mapping: Option<String> = None;
        for hop in 0..=10 {
            let mapping = match self.approved_news_mapping(&next) {
                Ok(mapping) => mapping,
                Err(error) => {
                    tracing::warn!(target:"thyou::security",event="news_navigation_boundary",service="info",reason="info_news_redirect_rejected",hop=hop as u64);
                    return Err(error);
                }
            };
            if previous_mapping
                .as_ref()
                .is_some_and(|previous| previous != &mapping)
                && next
                    .query_pairs()
                    .any(|(name, _)| matches!(name.as_ref(), "_csrf" | "csrf"))
            {
                return Err(InfoSessionError::NewsUnexpectedPath);
            }
            if !visited.insert(next.as_str().to_owned()) {
                return Err(InfoSessionError::NewsNavigationCycle);
            }
            // Only fresh GETs. No password, CSRF, Authorization or old Cookie
            // header is forwarded; the shared scoped jar is consulted afresh.
            let request = self
                .transport
                .client()
                .get(next)
                .build()
                .map_err(TransportError::Request)?;
            let response = self
                .transport
                .execute_once(self.transport.client(), request)
                .await
                .map_err(TransportError::Request)?;
            let status = response.status();
            if matches!(status.as_u16(), 301 | 302 | 303 | 307 | 308) {
                if hop == 10 {
                    return Err(InfoSessionError::NewsNavigationLimit);
                }
                let location = response
                    .headers()
                    .get(LOCATION)
                    .and_then(|value| value.to_str().ok())
                    .ok_or(InfoSessionError::NewsUnexpectedPath)?;
                if location.chars().any(char::is_control) || invalid_percent_encoding(location) {
                    return Err(InfoSessionError::NewsUnexpectedPath);
                }
                next = response
                    .url()
                    .join(location)
                    .map_err(|_| InfoSessionError::NewsUnexpectedOrigin)?;
                previous_mapping = Some(mapping);
                tracing::debug!(target:"thyou::auth",event="news_navigation_boundary",service="info",reason="info_news_redirect_followed",hop=hop as u64);
                continue;
            }
            if !matches!(status.as_u16(), 200 | 201) {
                return Err(InfoSessionError::NewsHttpStatus { status });
            }
            let binary = is_pdf_response(
                response.url(),
                response
                    .headers()
                    .get(CONTENT_TYPE)
                    .and_then(|v| v.to_str().ok()),
            );
            return self.read_news_response(response, binary).await;
        }
        Err(InfoSessionError::NewsNavigationLimit)
    }
}
