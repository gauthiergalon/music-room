pub mod jamendo;

use async_trait::async_trait;

use crate::{dtos::music::TrackItem, errors::AppError};

#[async_trait]
pub trait MusicProvider: Send + Sync {
    async fn search_tracks(&self, query: &str) -> Result<Vec<TrackItem>, AppError>;
    /// Metadata of one track, fetched from the provider (no caching here).
    async fn get_track_info(&self, track_id: i64) -> Result<TrackItem, AppError>;
    /// Where the audio of a track can be loaded: a URL every client (app or
    /// browser) plays directly.
    async fn get_stream_url(&self, track_id: i64) -> Result<String, AppError>;
}
