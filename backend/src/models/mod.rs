use std::collections::HashMap;

use serde::{Deserialize, Serialize};
use sqlx::FromRow;

pub fn private_chat_id(uid_a: &str, uid_b: &str) -> String {
    let mut pair = [uid_a, uid_b];
    pair.sort();
    format!("{}_{}", pair[0], pair[1])
}

#[derive(Debug, Clone, FromRow)]
pub struct UserRow {
    pub id: String,
    pub phone_number: String,
    pub password_hash: String,
    pub display_name: String,
    pub about: String,
    pub avatar_url: Option<String>,
    pub is_online: i64,
    pub last_seen: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UserDto {
    pub uid: String,
    pub phone_number: String,
    pub display_name: String,
    pub about: String,
    pub avatar_url: Option<String>,
    pub is_online: bool,
    pub last_seen: String,
}

impl From<UserRow> for UserDto {
    fn from(row: UserRow) -> Self {
        Self {
            uid: row.id,
            phone_number: row.phone_number,
            display_name: row.display_name,
            about: row.about,
            avatar_url: row.avatar_url,
            is_online: row.is_online != 0,
            last_seen: row.last_seen,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AuthResponse {
    pub token: String,
    pub user: UserDto,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RegisterRequest {
    pub phone_number: String,
    pub password: String,
    pub display_name: String,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LoginRequest {
    pub phone_number: String,
    pub password: String,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UpdateProfileRequest {
    pub display_name: Option<String>,
    pub about: Option<String>,
    pub avatar_url: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CreatePrivateChatRequest {
    pub other_user_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ChatThreadDto {
    pub id: String,
    pub participants: Vec<String>,
    pub last_message: String,
    pub last_message_sender_id: String,
    pub last_message_time: Option<String>,
    pub unread_counts: HashMap<String, i64>,
    pub typing: HashMap<String, String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReplyToDto {
    pub message_id: String,
    pub sender_id: String,
    pub sender_name: String,
    pub text: String,
    pub r#type: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MessageDto {
    pub id: String,
    pub chat_id: String,
    pub sender_id: String,
    pub text: String,
    pub timestamp: String,
    pub status: String,
    pub r#type: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_url: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reply_to: Option<ReplyToDto>,
    pub is_forwarded: bool,
    pub is_deleted: bool,
    pub deleted_for: Vec<String>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SendMessageRequest {
    pub text: Option<String>,
    pub r#type: Option<String>,
    pub image_url: Option<String>,
    pub reply_to: Option<ReplyToDto>,
    pub is_forwarded: Option<bool>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StatusDto {
    pub id: String,
    pub user_id: String,
    pub user_name: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub user_avatar_url: Option<String>,
    pub r#type: String,
    pub text: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_url: Option<String>,
    pub background_color: i64,
    pub created_at: String,
    pub expires_at: String,
    pub viewed_by: Vec<String>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CreateStatusRequest {
    pub r#type: String,
    pub text: Option<String>,
    pub image_url: Option<String>,
    pub background_color: Option<i64>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct UploadMediaResponse {
    pub url: String,
    pub filename: String,
}
