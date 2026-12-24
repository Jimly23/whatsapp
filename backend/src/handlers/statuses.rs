use axum::Json;
use axum::extract::{Path, State};
use axum::http::StatusCode;
use chrono::{Duration, Utc};
use serde_json::{Value, json};
use sqlx::FromRow;
use uuid::Uuid;

use crate::error::{AppError, AppResult};
use crate::middleware::AuthUser;
use crate::models::{CreateStatusRequest, StatusDto};
use crate::state::AppState;

#[derive(Debug, FromRow)]
struct StatusRow {
    id: String,
    user_id: String,
    user_name: String,
    user_avatar_url: Option<String>,
    r#type: String,
    text: String,
    image_url: Option<String>,
    background_color: i64,
    created_at: String,
    expires_at: String,
}

async fn build_status_dto(state: &AppState, row: StatusRow) -> AppResult<StatusDto> {
    let viewed_by: Vec<String> =
        sqlx::query_scalar("SELECT viewer_id FROM status_views WHERE status_id = ?")
            .bind(&row.id)
            .fetch_all(&state.pool)
            .await?;

    Ok(StatusDto {
        id: row.id,
        user_id: row.user_id,
        user_name: row.user_name,
        user_avatar_url: row.user_avatar_url,
        r#type: row.r#type,
        text: row.text,
        image_url: row.image_url,
        background_color: row.background_color,
        created_at: row.created_at,
        expires_at: row.expires_at,
        viewed_by,
    })
}

pub async fn list_statuses(
    State(state): State<AppState>,
    _auth: AuthUser,
) -> AppResult<Json<Vec<StatusDto>>> {
    let now = Utc::now().to_rfc3339();
    let rows: Vec<StatusRow> = sqlx::query_as(
        r#"
        SELECT s.id, s.user_id, u.display_name AS user_name, u.avatar_url AS user_avatar_url,
               s.type, s.text, s.image_url, s.background_color, s.created_at, s.expires_at
        FROM statuses s
        INNER JOIN users u ON u.id = s.user_id
        WHERE s.expires_at > ?
        ORDER BY s.created_at ASC
        "#,
    )
    .bind(&now)
    .fetch_all(&state.pool)
    .await?;

    let mut result = Vec::with_capacity(rows.len());
    for row in rows {
        result.push(build_status_dto(&state, row).await?);
    }
    Ok(Json(result))
}

pub async fn create_status(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(payload): Json<CreateStatusRequest>,
) -> AppResult<(StatusCode, Json<StatusDto>)> {
    let status_type = payload.r#type.trim().to_lowercase();
    if status_type != "text" && status_type != "image" {
        return Err(AppError::BadRequest("Tipe status tidak valid.".to_string()));
    }

    let text = payload.text.unwrap_or_default().trim().to_string();
    let image_url = payload.image_url.filter(|u| !u.trim().is_empty());

    if status_type == "text" && text.is_empty() {
        return Err(AppError::BadRequest(
            "Teks status tidak boleh kosong.".to_string(),
        ));
    }
    if status_type == "image" && image_url.is_none() {
        return Err(AppError::BadRequest(
            "Gambar status wajib diunggah.".to_string(),
        ));
    }

    let bg_color = payload.background_color.unwrap_or(0xFF07_5E54_i64);
    let now_dt = Utc::now();
    let created_at = now_dt.to_rfc3339();
    let expires_at = (now_dt + Duration::hours(24)).to_rfc3339();
    let status_id = Uuid::new_v4().to_string();

    sqlx::query(
        r#"
        INSERT INTO statuses (id, user_id, type, text, image_url, background_color, created_at, expires_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        "#,
    )
    .bind(&status_id)
    .bind(&auth.user_id)
    .bind(&status_type)
    .bind(&text)
    .bind(&image_url)
    .bind(bg_color)
    .bind(&created_at)
    .bind(&expires_at)
    .execute(&state.pool)
    .await?;

    let row: StatusRow = sqlx::query_as(
        r#"
        SELECT s.id, s.user_id, u.display_name AS user_name, u.avatar_url AS user_avatar_url,
               s.type, s.text, s.image_url, s.background_color, s.created_at, s.expires_at
        FROM statuses s
        INNER JOIN users u ON u.id = s.user_id
        WHERE s.id = ?
        "#,
    )
    .bind(&status_id)
    .fetch_one(&state.pool)
    .await?;

    let dto = build_status_dto(&state, row).await?;

    state.ws_hub.broadcast_all(&json!({
        "event": "status:new",
        "status": dto,
    }));

    Ok((StatusCode::CREATED, Json(dto)))
}

pub async fn mark_status_viewed(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(status_id): Path<String>,
) -> AppResult<Json<Value>> {
    let exists: Option<(String,)> = sqlx::query_as("SELECT id FROM statuses WHERE id = ?")
        .bind(&status_id)
        .fetch_optional(&state.pool)
        .await?;
    if exists.is_none() {
        return Err(AppError::NotFound("Status tidak ditemukan.".to_string()));
    }

    let now = Utc::now().to_rfc3339();
    sqlx::query(
        "INSERT OR IGNORE INTO status_views (status_id, viewer_id, viewed_at) VALUES (?, ?, ?)",
    )
    .bind(&status_id)
    .bind(&auth.user_id)
    .bind(&now)
    .execute(&state.pool)
    .await?;

    state.ws_hub.broadcast_all(&json!({
        "event": "status:viewed",
        "statusId": status_id,
        "viewerId": auth.user_id,
    }));

    Ok(Json(json!({ "ok": true })))
}

pub async fn delete_status(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(status_id): Path<String>,
) -> AppResult<Json<Value>> {
    let owner: Option<(String,)> = sqlx::query_as("SELECT user_id FROM statuses WHERE id = ?")
        .bind(&status_id)
        .fetch_optional(&state.pool)
        .await?;
    let Some((owner_id,)) = owner else {
        return Err(AppError::NotFound("Status tidak ditemukan.".to_string()));
    };
    if owner_id != auth.user_id {
        return Err(AppError::Forbidden(
            "Anda hanya dapat menghapus status milik sendiri.".to_string(),
        ));
    }

    sqlx::query("DELETE FROM statuses WHERE id = ?")
        .bind(&status_id)
        .execute(&state.pool)
        .await?;

    state.ws_hub.broadcast_all(&json!({
        "event": "status:deleted",
        "statusId": status_id,
    }));

    Ok(Json(json!({ "ok": true })))
}
