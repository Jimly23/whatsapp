use argon2::password_hash::SaltString;
use argon2::{Argon2, PasswordHash, PasswordHasher, PasswordVerifier};
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use chrono::Utc;
use rand_core::OsRng;
use serde_json::{Value, json};
use uuid::Uuid;

use crate::error::{AppError, AppResult};
use crate::middleware::{AuthUser, create_token};
use crate::models::{AuthResponse, LoginRequest, RegisterRequest, UserDto, UserRow};
use crate::state::AppState;

pub async fn register(
    State(state): State<AppState>,
    Json(payload): Json<RegisterRequest>,
) -> AppResult<(StatusCode, Json<AuthResponse>)> {
    let email = payload.email.trim().to_lowercase();
    let display_name = payload.display_name.trim().to_string();
    let password = payload.password;

    if email.is_empty() || !email.contains('@') {
        return Err(AppError::BadRequest(
            "Masukkan email yang valid.".to_string(),
        ));
    }
    if password.len() < 6 {
        return Err(AppError::BadRequest(
            "Password minimal 6 karakter.".to_string(),
        ));
    }
    if display_name.is_empty() {
        return Err(AppError::BadRequest("Nama wajib diisi.".to_string()));
    }

    let existing: Option<(String,)> = sqlx::query_as("SELECT id FROM users WHERE email = ?")
        .bind(&email)
        .fetch_optional(&state.pool)
        .await?;
    if existing.is_some() {
        return Err(AppError::Conflict("Email sudah terdaftar.".to_string()));
    }

    let password_hash = tokio::task::spawn_blocking(move || {
        let salt = SaltString::generate(&mut OsRng);
        Argon2::default()
            .hash_password(password.as_bytes(), &salt)
            .map(|h| h.to_string())
            .map_err(|e| AppError::Internal(format!("password hash failed: {e}")))
    })
    .await
    .map_err(|e| AppError::Internal(format!("hash task join error: {e}")))??;

    let user_id = Uuid::new_v4().to_string();
    let now = Utc::now().to_rfc3339();
    let about = "Hey there! I am using WhatsApp Clone.".to_string();

    sqlx::query(
        r#"
        INSERT INTO users (id, email, password_hash, display_name, about, avatar_url, is_online, last_seen, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, NULL, 1, ?, ?, ?)
        "#,
    )
    .bind(&user_id)
    .bind(&email)
    .bind(&password_hash)
    .bind(&display_name)
    .bind(&about)
    .bind(&now)
    .bind(&now)
    .bind(&now)
    .execute(&state.pool)
    .await?;

    let token = create_token(
        &user_id,
        &email,
        &state.config.jwt_secret,
        state.config.jwt_expires_in_hours,
    )?;

    let user = UserDto {
        uid: user_id,
        email,
        display_name,
        about,
        avatar_url: None,
        is_online: true,
        last_seen: now,
    };

    Ok((StatusCode::CREATED, Json(AuthResponse { token, user })))
}

pub async fn login(
    State(state): State<AppState>,
    Json(payload): Json<LoginRequest>,
) -> AppResult<Json<AuthResponse>> {
    let email = payload.email.trim().to_lowercase();
    let password = payload.password;

    if email.is_empty() || password.is_empty() {
        return Err(AppError::BadRequest(
            "Email dan password wajib diisi.".to_string(),
        ));
    }

    let row: UserRow = sqlx::query_as(
        "SELECT id, email, password_hash, display_name, about, avatar_url, is_online, last_seen FROM users WHERE email = ?",
    )
    .bind(&email)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::Unauthorized("Email atau password salah.".to_string()))?;

    let hash_clone = row.password_hash.clone();
    let valid = tokio::task::spawn_blocking(move || {
        let parsed = PasswordHash::new(&hash_clone)
            .map_err(|e| AppError::Internal(format!("invalid password hash: {e}")))?;
        Ok::<bool, AppError>(
            Argon2::default()
                .verify_password(password.as_bytes(), &parsed)
                .is_ok(),
        )
    })
    .await
    .map_err(|e| AppError::Internal(format!("verify task join error: {e}")))??;

    if !valid {
        return Err(AppError::Unauthorized(
            "Email atau password salah.".to_string(),
        ));
    }

    let now = Utc::now().to_rfc3339();
    sqlx::query("UPDATE users SET is_online = 1, last_seen = ?, updated_at = ? WHERE id = ?")
        .bind(&now)
        .bind(&now)
        .bind(&row.id)
        .execute(&state.pool)
        .await?;

    state.ws_hub.broadcast_all(&json!({
        "event": "user:presence",
        "userId": row.id,
        "isOnline": true,
        "lastSeen": now,
    }));

    let token = create_token(
        &row.id,
        &row.email,
        &state.config.jwt_secret,
        state.config.jwt_expires_in_hours,
    )?;

    let mut user: UserDto = row.into();
    user.is_online = true;
    user.last_seen = now;

    Ok(Json(AuthResponse { token, user }))
}

pub async fn logout(State(state): State<AppState>, auth: AuthUser) -> AppResult<Json<Value>> {
    let now = Utc::now().to_rfc3339();
    sqlx::query("UPDATE users SET is_online = 0, last_seen = ?, updated_at = ? WHERE id = ?")
        .bind(&now)
        .bind(&now)
        .bind(&auth.user_id)
        .execute(&state.pool)
        .await?;

    state.ws_hub.broadcast_all(&json!({
        "event": "user:presence",
        "userId": auth.user_id,
        "isOnline": false,
        "lastSeen": now,
    }));

    Ok(Json(json!({ "ok": true })))
}

pub async fn me(State(state): State<AppState>, auth: AuthUser) -> AppResult<Json<UserDto>> {
    let row: UserRow = sqlx::query_as(
        "SELECT id, email, password_hash, display_name, about, avatar_url, is_online, last_seen FROM users WHERE id = ?",
    )
    .bind(&auth.user_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Pengguna tidak ditemukan.".to_string()))?;

    Ok(Json(row.into()))
}
