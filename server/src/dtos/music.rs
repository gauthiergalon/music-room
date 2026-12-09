use serde::{Deserialize, Serialize};

/// Tracks matching a search, playable ones only.
#[derive(Debug, Serialize, Deserialize, utoipa::ToSchema)]
pub struct SearchResponse {
    pub items: Vec<TrackItem>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
#[derive(utoipa::ToSchema)]
pub struct TrackItem {
    pub id: i64,
    pub title: String,
    pub duration: i32,
    pub album: Option<AlbumData>,
    pub artists: Option<Vec<ArtistData>>,
}

impl TrackItem {
    /// Builds a track from the metadata cached in the `tracks` table. A track
    /// that is not cached still gets a displayable placeholder.
    pub fn from_cache(
        id: i64,
        title: Option<String>,
        artist: Option<String>,
        album: Option<String>,
        cover: Option<String>,
        duration: Option<i32>,
    ) -> Self {
        Self {
            id,
            title: title.unwrap_or_else(|| format!("Track {id}")),
            duration: duration.unwrap_or(0),
            album: (album.is_some() || cover.is_some()).then_some(AlbumData {
                title: album,
                cover,
            }),
            artists: artist.map(|name| vec![ArtistData { name: Some(name) }]),
        }
    }
}

#[derive(Debug, Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
#[derive(utoipa::ToSchema)]
pub struct AlbumData {
    pub title: Option<String>,
    pub cover: Option<String>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
#[derive(utoipa::ToSchema)]
pub struct ArtistData {
    pub name: Option<String>,
}

#[derive(Debug, Serialize, Deserialize, utoipa::ToSchema)]
pub struct StreamUrlResponse {
    pub stream_url: String,
}
