use axum::Json;
use axum::extract::{Path, State};
use chrono::Utc;
use serde::Deserialize;
use serde_json::{Value, json};

use crate::error::{AppError, AppResult};
use crate::middleware::AuthUser;
use crate::models::{UpdateProfileRequest, UserDto, UserRow};
use crate::state::AppState;

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PresenceRequest {
    pub is_online: bool,
}

pub async fn list_users(
    State(state): State<AppState>,
    auth: AuthUser,
) -> AppResult<Json<Vec<UserDto>>> {
    let rows: Vec<UserRow> = sqlx::query_as(
        "SELECT id, phone_number, password_hash, display_name, about, avatar_url, is_online, last_seen FROM users WHERE id != ? ORDER BY display_name ASC",
    )
    .bind(&auth.user_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(rows.into_iter().map(Into::into).collect()))
}

pub async fn get_user(
    State(state): State<AppState>,
    _auth: AuthUser,
    Path(user_id): Path<String>,
) -> AppResult<Json<UserDto>> {
    let row: UserRow = sqlx::query_as(
        "SELECT id, phone_number, password_hash, display_name, about, avatar_url, is_online, last_seen FROM users WHERE id = ?",
    )
    .bind(&user_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Pengguna tidak ditemukan.".to_string()))?;

    Ok(Json(row.into()))
}

pub async fn update_me(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(payload): Json<UpdateProfileRequest>,
) -> AppResult<Json<UserDto>> {
    let current: UserRow = sqlx::query_as(
        "SELECT id, phone_number, password_hash, display_name, about, avatar_url, is_online, last_seen FROM users WHERE id = ?",
    )
    .bind(&auth.user_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Pengguna tidak ditemukan.".to_string()))?;

    let display_name = payload
        .display_name
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or(current.display_name);
    let about = payload
        .about
        .map(|s| s.trim().to_string())
        .unwrap_or(current.about);
    let avatar_url = match payload.avatar_url {
        Some(url) => {
            let trimmed = url.trim().to_string();
            if trimmed.is_empty() {
                None
            } else {
                Some(trimmed)
            }
        }
        None => current.avatar_url,
    };
    let now = Utc::now().to_rfc3339();

    sqlx::query(
        "UPDATE users SET display_name = ?, about = ?, avatar_url = ?, updated_at = ? WHERE id = ?",
    )
    .bind(&display_name)
    .bind(&about)
    .bind(&avatar_url)
    .bind(&now)
    .bind(&auth.user_id)
    .execute(&state.pool)
    .await?;

    let updated: UserRow = sqlx::query_as(
        "SELECT id, phone_number, password_hash, display_name, about, avatar_url, is_online, last_seen FROM users WHERE id = ?",
    )
    .bind(&auth.user_id)
    .fetch_one(&state.pool)
    .await?;

    Ok(Json(updated.into()))
}

pub async fn update_presence(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(payload): Json<PresenceRequest>,
) -> AppResult<Json<Value>> {
    let now = Utc::now().to_rfc3339();
    let online_int: i64 = if payload.is_online { 1 } else { 0 };
    sqlx::query("UPDATE users SET is_online = ?, last_seen = ?, updated_at = ? WHERE id = ?")
        .bind(online_int)
        .bind(&now)
        .bind(&now)
        .bind(&auth.user_id)
        .execute(&state.pool)
        .await?;

    state.ws_hub.broadcast_all(&json!({
        "event": "user:presence",
        "userId": auth.user_id,
        "isOnline": payload.is_online,
        "lastSeen": now,
    }));

    Ok(Json(
        json!({ "ok": true, "isOnline": payload.is_online, "lastSeen": now }),
    ))
}
