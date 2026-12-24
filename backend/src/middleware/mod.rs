use axum::extract::FromRequestParts;
use axum::http::header::AUTHORIZATION;
use axum::http::request::Parts;
use chrono::{Duration, Utc};
use jsonwebtoken::{DecodingKey, EncodingKey, Header, Validation, decode, encode};
use serde::{Deserialize, Serialize};

use crate::error::{AppError, AppResult};
use crate::state::AppState;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Claims {
    pub sub: String,
    pub phone_number: String,
    pub exp: usize,
    pub iat: usize,
}

#[derive(Debug, Clone)]
pub struct AuthUser {
    pub user_id: String,
    pub phone_number: String,
}

pub fn create_token(
    user_id: &str,
    phone_number: &str,
    secret: &str,
    expires_in_hours: i64,
) -> AppResult<String> {
    let now = Utc::now();
    let exp = (now + Duration::hours(expires_in_hours)).timestamp() as usize;
    let claims = Claims {
        sub: user_id.to_string(),
        phone_number: phone_number.to_string(),
        iat: now.timestamp() as usize,
        exp,
    };
    encode(
        &Header::default(),
        &claims,
        &EncodingKey::from_secret(secret.as_bytes()),
    )
    .map_err(|e| AppError::Internal(format!("JWT encode failed: {e}")))
}

pub fn verify_token(token: &str, secret: &str) -> AppResult<AuthUser> {
    let token_data = decode::<Claims>(
        token,
        &DecodingKey::from_secret(secret.as_bytes()),
        &Validation::default(),
    )
    .map_err(|_| AppError::Unauthorized("Token tidak valid atau sudah kedaluwarsa.".to_string()))?;

    Ok(AuthUser {
        user_id: token_data.claims.sub,
        phone_number: token_data.claims.phone_number,
    })
}

impl FromRequestParts<AppState> for AuthUser {
    type Rejection = AppError;

    async fn from_request_parts(
        parts: &mut Parts,
        state: &AppState,
    ) -> Result<Self, Self::Rejection> {
        let header_value = parts
            .headers
            .get(AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .ok_or_else(|| {
                AppError::Unauthorized("Header Authorization tidak ditemukan.".to_string())
            })?;

        let token = header_value
            .strip_prefix("Bearer ")
            .map(str::trim)
            .filter(|t| !t.is_empty())
            .ok_or_else(|| {
                AppError::Unauthorized("Format token harus Bearer <token>.".to_string())
            })?;

        verify_token(token, &state.config.jwt_secret)
    }
}
