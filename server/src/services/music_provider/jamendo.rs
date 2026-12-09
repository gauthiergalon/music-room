//! Jamendo (https://developer.jamendo.com/v3.0): a free catalogue of
//! independent music under Creative Commons licences, free to use for
//! non-commercial projects with a `client_id`. Tracks are full-length files
//! (MP3 or FLAC), streamed straight from Jamendo's servers.

use std::{
    collections::HashMap,
    sync::Mutex,
    time::{Duration, Instant},
};

use async_trait::async_trait;
use reqwest::{Client, Url};
use serde::Deserialize;

use super::MusicProvider;
use crate::{
    dtos::music::{AlbumData, ArtistData, TrackItem},
    errors::{AppError, ErrorMessage},
};

pub const DEFAULT_API_URL: &str = "https://api.jamendo.com/v3.0";
const SEARCH_LIMIT: &str = "25";
const COVER_SIZE: &str = "300";

const CONNECT_TIMEOUT: Duration = Duration::from_secs(5);
const REQUEST_TIMEOUT: Duration = Duration::from_secs(15);
/// Every listener of a room asks for the stream URL of a track when it
/// starts: a cache turns that burst into one request to Jamendo.
const STREAM_URL_TTL: Duration = Duration::from_secs(10 * 60);
const STREAM_CACHE_MAX_ENTRIES: usize = 1000;

/// The audio Jamendo streams, chosen when the backend is deployed
/// (`JAMENDO_AUDIO_FORMAT`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AudioFormat {
    /// MP3 with a variable bitrate, around 192 kbps: light, good quality.
    Mp32,
    /// Lossless FLAC: several times heavier, exact seeking.
    Flac,
}

impl AudioFormat {
    fn as_str(self) -> &'static str {
        match self {
            Self::Mp32 => "mp32",
            Self::Flac => "flac",
        }
    }

    fn parse(value: &str) -> Option<Self> {
        match value.trim().to_ascii_lowercase().as_str() {
            "mp32" | "mp3" => Some(Self::Mp32),
            "flac" => Some(Self::Flac),
            _ => None,
        }
    }
}

pub struct JamendoProvider {
    client: Client,
    api_url: String,
    client_id: String,
    audio_format: AudioFormat,
    stream_urls: Mutex<HashMap<i64, (Instant, String)>>,
}

impl JamendoProvider {
    pub fn new(
        api_url: impl Into<String>,
        client_id: impl Into<String>,
        audio_format: AudioFormat,
    ) -> Self {
        let client = Client::builder()
            .pool_max_idle_per_host(5)
            .connect_timeout(CONNECT_TIMEOUT)
            .timeout(REQUEST_TIMEOUT)
            .build()
            .expect("the HTTP client configuration is valid");

        Self {
            client,
            api_url: api_url.into().trim_end_matches('/').to_string(),
            client_id: client_id.into(),
            audio_format,
            stream_urls: Mutex::new(HashMap::new()),
        }
    }

    /// `JAMENDO_CLIENT_ID` (required), `JAMENDO_AUDIO_FORMAT` (`mp32`, the
    /// default, or `flac`) and `JAMENDO_API_URL` (to point at a stand-in).
    pub fn from_env() -> Result<Self, String> {
        let var = |name: &str| {
            std::env::var(name)
                .ok()
                .map(|value| value.trim().to_string())
                .filter(|value| !value.is_empty())
        };

        let client_id = var("JAMENDO_CLIENT_ID").ok_or(
            "JAMENDO_CLIENT_ID must be set: create a free application on https://devportal.jamendo.com",
        )?;
        let audio_format = match var("JAMENDO_AUDIO_FORMAT") {
            None => AudioFormat::Mp32,
            Some(value) => AudioFormat::parse(&value).ok_or_else(|| {
                format!("JAMENDO_AUDIO_FORMAT must be mp32 or flac, not {value:?}")
            })?,
        };
        let api_url = var("JAMENDO_API_URL").unwrap_or_else(|| DEFAULT_API_URL.to_string());

        tracing::info!("Music provider: Jamendo, {} audio", audio_format.as_str());
        Ok(Self::new(api_url, client_id, audio_format))
    }

    /// GET `/tracks/` with the common parameters, and check the envelope.
    async fn tracks(&self, params: &[(&str, &str)]) -> Result<Vec<JamendoTrack>, AppError> {
        let common = [
            ("client_id", self.client_id.as_str()),
            ("format", "json"),
            ("audioformat", self.audio_format.as_str()),
            ("imagesize", COVER_SIZE),
        ];
        let url = Url::parse_with_params(
            &format!("{}/tracks/", self.api_url),
            common.iter().chain(params),
        )
        .map_err(|e| invalid_upstream(format!("invalid Jamendo URL: {e}")))?;

        let response: TracksResponse = self
            .client
            .get(url)
            .send()
            .await?
            .error_for_status()?
            .json()
            .await
            .map_err(|e| invalid_upstream(format!("unreadable response: {e}")))?;

        if response.headers.code != 0 {
            // Invalid client id, rate limit, suspended application...
            return Err(invalid_upstream(format!(
                "error {}: {}",
                response.headers.code, response.headers.error_message
            )));
        }
        Ok(response.results)
    }

    async fn track(&self, track_id: i64) -> Result<JamendoTrack, AppError> {
        let id = track_id.to_string();
        self.tracks(&[("id", &id)])
            .await?
            .into_iter()
            .next()
            .ok_or(AppError::NotFound(ErrorMessage::TrackNotFound))
    }

    fn cached_stream_url(&self, track_id: i64) -> Option<String> {
        let cache = self.stream_urls.lock().ok()?;
        cache
            .get(&track_id)
            .filter(|(stored_at, _)| stored_at.elapsed() < STREAM_URL_TTL)
            .map(|(_, url)| url.clone())
    }

    fn cache_stream_url(&self, track_id: i64, url: &str) {
        if let Ok(mut cache) = self.stream_urls.lock() {
            if cache.len() >= STREAM_CACHE_MAX_ENTRIES {
                cache.retain(|_, (stored_at, _)| stored_at.elapsed() < STREAM_URL_TTL);
            }
            cache.insert(track_id, (Instant::now(), url.to_string()));
        }
    }
}

#[async_trait]
impl MusicProvider for JamendoProvider {
    async fn search_tracks(&self, query: &str) -> Result<Vec<TrackItem>, AppError> {
        let tracks = self
            .tracks(&[("search", query), ("limit", SEARCH_LIMIT)])
            .await?;

        // Only tracks that can be played: a pick nobody can hear is useless.
        Ok(tracks
            .into_iter()
            .filter(|track| !track.audio.is_empty())
            .filter_map(JamendoTrack::into_item)
            .collect())
    }

    async fn get_track_info(&self, track_id: i64) -> Result<TrackItem, AppError> {
        self.track(track_id)
            .await?
            .into_item()
            .ok_or_else(|| invalid_upstream(format!("track {track_id} has an invalid id")))
    }

    async fn get_stream_url(&self, track_id: i64) -> Result<String, AppError> {
        if let Some(url) = self.cached_stream_url(track_id) {
            return Ok(url);
        }

        let track = self.track(track_id).await?;
        if track.audio.is_empty() {
            return Err(AppError::NotFound(ErrorMessage::TrackNotStreamable));
        }
        self.cache_stream_url(track_id, &track.audio);
        Ok(track.audio)
    }
}

#[derive(Deserialize)]
struct TracksResponse {
    headers: Headers,
    #[serde(default)]
    results: Vec<JamendoTrack>,
}

#[derive(Deserialize)]
struct Headers {
    code: i64,
    #[serde(default)]
    error_message: String,
}

#[derive(Deserialize)]
struct JamendoTrack {
    /// A number, sent as a string.
    id: String,
    name: String,
    #[serde(default)]
    duration: i32,
    #[serde(default)]
    artist_name: String,
    /// Empty for singles.
    #[serde(default)]
    album_name: String,
    /// The cover: the album's, or the single's own.
    #[serde(default)]
    image: String,
    /// The stream URL, in the requested `audioformat`.
    #[serde(default)]
    audio: String,
}

impl JamendoTrack {
    fn into_item(self) -> Option<TrackItem> {
        let non_empty = |value: String| (!value.trim().is_empty()).then_some(value);
        let album = non_empty(self.album_name);
        let cover = non_empty(self.image);

        Some(TrackItem {
            id: self.id.trim().parse().ok()?,
            title: self.name,
            duration: self.duration,
            album: (album.is_some() || cover.is_some()).then_some(AlbumData {
                title: album,
                cover,
            }),
            artists: non_empty(self.artist_name).map(|name| vec![ArtistData { name: Some(name) }]),
        })
    }
}

/// Jamendo answered, but not with something usable.
fn invalid_upstream(reason: impl Into<String>) -> AppError {
    tracing::error!("Jamendo API: {}", reason.into());
    AppError::BadGateway(ErrorMessage::UpstreamUnavailable)
}

#[cfg(test)]
mod tests {
    use serde_json::{Value, json};
    use wiremock::{
        Mock, MockServer, ResponseTemplate,
        matchers::{method, path, query_param},
    };

    use super::*;

    fn track(id: &str, audio: &str) -> Value {
        json!({
            "id": id,
            "name": format!("Track {id}"),
            "duration": 272,
            "artist_name": "Artist",
            "album_name": "Album",
            "image": format!("https://usercontent.jamendo.com?type=album&id=1&width=300&trackid={id}"),
            "audio": audio,
        })
    }

    fn ok(results: Vec<Value>) -> ResponseTemplate {
        ResponseTemplate::new(200).set_body_json(json!({
            "headers": { "status": "success", "code": 0, "error_message": "", "warnings": "", "results_count": results.len() },
            "results": results,
        }))
    }

    async fn provider(format: AudioFormat) -> (MockServer, JamendoProvider) {
        let server = MockServer::start().await;
        let provider = JamendoProvider::new(server.uri(), "test-client", format);
        (server, provider)
    }

    #[tokio::test]
    async fn search_maps_tracks_and_leaves_out_unplayable_ones() {
        let (server, provider) = provider(AudioFormat::Mp32).await;
        Mock::given(method("GET"))
            .and(path("/tracks/"))
            .and(query_param("client_id", "test-client"))
            .and(query_param("search", "night drive"))
            .and(query_param("audioformat", "mp32"))
            .respond_with(ok(vec![
                track(
                    "1848357",
                    "https://prod-1.storage.jamendo.com/?trackid=1848357&format=mp32",
                ),
                track("42", ""),
                track("not-a-number", "https://example.test/a.mp3"),
            ]))
            .mount(&server)
            .await;

        let items = provider.search_tracks("night drive").await.unwrap();

        assert_eq!(items.len(), 1);
        let item = &items[0];
        assert_eq!(item.id, 1_848_357);
        assert_eq!(item.title, "Track 1848357");
        assert_eq!(item.duration, 272);
        assert_eq!(
            item.artists.as_ref().unwrap()[0].name.as_deref(),
            Some("Artist")
        );
        let album = item.album.as_ref().unwrap();
        assert_eq!(album.title.as_deref(), Some("Album"));
        assert!(
            album
                .cover
                .as_deref()
                .unwrap()
                .starts_with("https://usercontent.jamendo.com")
        );
    }

    #[tokio::test]
    async fn stream_url_uses_the_deployed_format_and_is_cached() {
        let (server, provider) = provider(AudioFormat::Flac).await;
        Mock::given(method("GET"))
            .and(path("/tracks/"))
            .and(query_param("id", "7"))
            .and(query_param("audioformat", "flac"))
            .respond_with(ok(vec![track(
                "7",
                "https://prod-1.storage.jamendo.com/?trackid=7&format=flac",
            )]))
            .expect(1)
            .mount(&server)
            .await;

        for _ in 0..3 {
            assert_eq!(
                provider.get_stream_url(7).await.unwrap(),
                "https://prod-1.storage.jamendo.com/?trackid=7&format=flac"
            );
        }
    }

    #[tokio::test]
    async fn unknown_and_unplayable_tracks_are_not_found() {
        let (server, provider) = provider(AudioFormat::Mp32).await;
        Mock::given(method("GET"))
            .and(path("/tracks/"))
            .and(query_param("id", "404"))
            .respond_with(ok(vec![]))
            .mount(&server)
            .await;
        Mock::given(method("GET"))
            .and(path("/tracks/"))
            .and(query_param("id", "403"))
            .respond_with(ok(vec![track("403", "")]))
            .mount(&server)
            .await;

        assert!(matches!(
            provider.get_track_info(404).await,
            Err(AppError::NotFound(ErrorMessage::TrackNotFound))
        ));
        assert!(matches!(
            provider.get_stream_url(403).await,
            Err(AppError::NotFound(ErrorMessage::TrackNotStreamable))
        ));
    }

    #[tokio::test]
    async fn an_error_envelope_is_a_gateway_error() {
        let (server, provider) = provider(AudioFormat::Mp32).await;
        Mock::given(method("GET"))
            .and(path("/tracks/"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "headers": { "status": "failed", "code": 5, "error_message": "Invalid Client Id", "results_count": 0 },
                "results": [],
            })))
            .mount(&server)
            .await;

        assert!(matches!(
            provider.search_tracks("anything").await,
            Err(AppError::BadGateway(ErrorMessage::UpstreamUnavailable))
        ));
    }

    #[test]
    fn audio_format_accepts_the_two_versions_only() {
        assert_eq!(AudioFormat::parse("mp32"), Some(AudioFormat::Mp32));
        assert_eq!(AudioFormat::parse(" FLAC "), Some(AudioFormat::Flac));
        assert_eq!(AudioFormat::parse("ogg"), None);
    }
}
