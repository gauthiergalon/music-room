use axum::{
    Extension, Json,
    extract::{Path, State},
};

use crate::{
    dtos::music::{SearchResponse, StreamUrlResponse},
    errors::AppError,
    middleware::auth::Claims,
    state::AppState,
};

#[utoipa::path(get, path = "/music/search/{query}", responses((status = 200, body = SearchResponse), (status = 502)), tag = "Music")]
pub async fn search(
    State(state): State<AppState>,
    Path(query): Path<String>,
    Extension(_claims): Extension<Claims>,
) -> Result<Json<SearchResponse>, AppError> {
    let items = state.music_provider.search_tracks(&query).await?;

    Ok(Json(SearchResponse { items }))
}

/// Where the client can load the audio of a track: a file URL of the music
/// provider, played directly by the apps and by browsers.
#[utoipa::path(get, path = "/music/track/{id}/stream-url", responses((status = 200, body = StreamUrlResponse), (status = 404, description = "Unknown track, or track not available for streaming"), (status = 502)), tag = "Music")]
pub async fn get_stream_url(
    State(state): State<AppState>,
    Path(track_id): Path<i64>,
    Extension(_claims): Extension<Claims>,
) -> Result<Json<StreamUrlResponse>, AppError> {
    let stream_url = state.music_provider.get_stream_url(track_id).await?;

    Ok(Json(StreamUrlResponse { stream_url }))
}
