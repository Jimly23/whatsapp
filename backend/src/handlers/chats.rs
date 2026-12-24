use std::collections::HashMap;

use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use chrono::Utc;
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::FromRow;
use uuid::Uuid;

use crate::error::{AppError, AppResult};
use crate::middleware::AuthUser;
use crate::models::{
    ChatThreadDto, CreatePrivateChatRequest, MessageDto, ReplyToDto, SendMessageRequest,
    private_chat_id,
};
use crate::state::AppState;

#[derive(Debug, FromRow)]
struct ChatRow {
    id: String,
    last_message: String,
    last_message_sender_id: String,
    last_message_time: Option<String>,
}

#[derive(Debug, FromRow)]
struct ParticipantRow {
    user_id: String,
    unread_count: i64,
}

#[derive(Debug, FromRow)]
struct MessageRow {
    id: String,
    chat_id: String,
    sender_id: String,
    text: String,
    r#type: String,
    status: String,
    image_url: Option<String>,
    reply_to_json: Option<String>,
    is_forwarded: i64,
    is_deleted: i64,
    created_at: String,
}

#[derive(Debug, Deserialize)]
pub struct MessagesQuery {
    pub limit: Option<i64>,
    pub before: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct DeleteMessageQuery {
    pub scope: Option<String>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TypingRequest {
    pub is_typing: bool,
}

async fn ensure_participant(state: &AppState, chat_id: &str, user_id: &str) -> AppResult<()> {
    let exists: Option<(String,)> =
        sqlx::query_as("SELECT user_id FROM chat_participants WHERE chat_id = ? AND user_id = ?")
            .bind(chat_id)
            .bind(user_id)
            .fetch_optional(&state.pool)
            .await?;
    if exists.is_none() {
        return Err(AppError::Forbidden(
            "Anda bukan peserta dalam percakapan ini.".to_string(),
        ));
    }
    Ok(())
}

async fn build_chat_dto(state: &AppState, row: ChatRow) -> AppResult<ChatThreadDto> {
    let part_rows: Vec<ParticipantRow> =
        sqlx::query_as("SELECT user_id, unread_count FROM chat_participants WHERE chat_id = ?")
            .bind(&row.id)
            .fetch_all(&state.pool)
            .await?;

    let mut participants = Vec::with_capacity(part_rows.len());
    let mut unread_counts = HashMap::with_capacity(part_rows.len());
    for p in part_rows {
        participants.push(p.user_id.clone());
        unread_counts.insert(p.user_id, p.unread_count);
    }

    let typing = state.ws_hub.active_typing_for_chat(&row.id);

    Ok(ChatThreadDto {
        id: row.id,
        participants,
        last_message: row.last_message,
        last_message_sender_id: row.last_message_sender_id,
        last_message_time: row.last_message_time,
        unread_counts,
        typing,
    })
}

async fn build_message_dto(state: &AppState, row: MessageRow) -> AppResult<MessageDto> {
    let deleted_for: Vec<String> =
        sqlx::query_scalar("SELECT user_id FROM message_deletions WHERE message_id = ?")
            .bind(&row.id)
            .fetch_all(&state.pool)
            .await?;

    let reply_to: Option<ReplyToDto> = row
        .reply_to_json
        .as_deref()
        .and_then(|raw| serde_json::from_str::<ReplyToDto>(raw).ok());

    Ok(MessageDto {
        id: row.id,
        chat_id: row.chat_id,
        sender_id: row.sender_id,
        text: row.text,
        timestamp: row.created_at,
        status: row.status,
        r#type: row.r#type,
        image_url: row.image_url,
        reply_to,
        is_forwarded: row.is_forwarded != 0,
        is_deleted: row.is_deleted != 0,
        deleted_for,
    })
}

pub async fn list_chats(
    State(state): State<AppState>,
    auth: AuthUser,
) -> AppResult<Json<Vec<ChatThreadDto>>> {
    let rows: Vec<ChatRow> = sqlx::query_as(
        r#"
        SELECT c.id, c.last_message, c.last_message_sender_id, c.last_message_time
        FROM chats c
        INNER JOIN chat_participants cp ON cp.chat_id = c.id
        WHERE cp.user_id = ?
        ORDER BY COALESCE(c.last_message_time, c.created_at) DESC
        "#,
    )
    .bind(&auth.user_id)
    .fetch_all(&state.pool)
    .await?;

    let mut result = Vec::with_capacity(rows.len());
    for row in rows {
        result.push(build_chat_dto(&state, row).await?);
    }

    Ok(Json(result))
}

pub async fn get_chat(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(chat_id): Path<String>,
) -> AppResult<Json<ChatThreadDto>> {
    ensure_participant(&state, &chat_id, &auth.user_id).await?;
    let row: ChatRow = sqlx::query_as(
        "SELECT id, last_message, last_message_sender_id, last_message_time FROM chats WHERE id = ?",
    )
    .bind(&chat_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Percakapan tidak ditemukan.".to_string()))?;

    Ok(Json(build_chat_dto(&state, row).await?))
}

pub async fn get_or_create_private_chat(
    State(state): State<AppState>,
    auth: AuthUser,
    Json(payload): Json<CreatePrivateChatRequest>,
) -> AppResult<Json<ChatThreadDto>> {
    let other_id = payload.other_user_id.trim().to_string();
    if other_id.is_empty() || other_id == auth.user_id {
        return Err(AppError::BadRequest(
            "ID pengguna lawan tidak valid.".to_string(),
        ));
    }

    let other_exists: Option<(String,)> = sqlx::query_as("SELECT id FROM users WHERE id = ?")
        .bind(&other_id)
        .fetch_optional(&state.pool)
        .await?;
    if other_exists.is_none() {
        return Err(AppError::NotFound("Pengguna tidak ditemukan.".to_string()));
    }

    let chat_id = private_chat_id(&auth.user_id, &other_id);
    let existing: Option<ChatRow> = sqlx::query_as(
        "SELECT id, last_message, last_message_sender_id, last_message_time FROM chats WHERE id = ?",
    )
    .bind(&chat_id)
    .fetch_optional(&state.pool)
    .await?;

    let row = if let Some(row) = existing {
        row
    } else {
        let now = Utc::now().to_rfc3339();
        let mut tx = state.pool.begin().await?;
        sqlx::query(
            "INSERT OR IGNORE INTO chats (id, last_message, last_message_sender_id, last_message_time, created_at) VALUES (?, '', '', ?, ?)",
        )
        .bind(&chat_id)
        .bind(&now)
        .bind(&now)
        .execute(&mut *tx)
        .await?;

        sqlx::query(
            "INSERT OR IGNORE INTO chat_participants (chat_id, user_id, unread_count) VALUES (?, ?, 0)",
        )
        .bind(&chat_id)
        .bind(&auth.user_id)
        .execute(&mut *tx)
        .await?;

        sqlx::query(
            "INSERT OR IGNORE INTO chat_participants (chat_id, user_id, unread_count) VALUES (?, ?, 0)",
        )
        .bind(&chat_id)
        .bind(&other_id)
        .execute(&mut *tx)
        .await?;

        tx.commit().await?;

        ChatRow {
            id: chat_id,
            last_message: String::new(),
            last_message_sender_id: String::new(),
            last_message_time: Some(now),
        }
    };

    Ok(Json(build_chat_dto(&state, row).await?))
}

pub async fn list_messages(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(chat_id): Path<String>,
    Query(query): Query<MessagesQuery>,
) -> AppResult<Json<Vec<MessageDto>>> {
    ensure_participant(&state, &chat_id, &auth.user_id).await?;
    let limit = query.limit.unwrap_or(100).clamp(1, 500);

    let rows: Vec<MessageRow> = if let Some(before) = query.before {
        sqlx::query_as(
            r#"
            SELECT id, chat_id, sender_id, text, type, status, image_url, reply_to_json, is_forwarded, is_deleted, created_at
            FROM messages
            WHERE chat_id = ? AND created_at < ?
            ORDER BY created_at DESC
            LIMIT ?
            "#,
        )
        .bind(&chat_id)
        .bind(&before)
        .bind(limit)
        .fetch_all(&state.pool)
        .await?
    } else {
        sqlx::query_as(
            r#"
            SELECT id, chat_id, sender_id, text, type, status, image_url, reply_to_json, is_forwarded, is_deleted, created_at
            FROM messages
            WHERE chat_id = ?
            ORDER BY created_at DESC
            LIMIT ?
            "#,
        )
        .bind(&chat_id)
        .bind(limit)
        .fetch_all(&state.pool)
        .await?
    };

    let mut result = Vec::with_capacity(rows.len());
    for row in rows {
        result.push(build_message_dto(&state, row).await?);
    }

    Ok(Json(result))
}

pub async fn send_message(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(chat_id): Path<String>,
    Json(payload): Json<SendMessageRequest>,
) -> AppResult<(StatusCode, Json<MessageDto>)> {
    ensure_participant(&state, &chat_id, &auth.user_id).await?;

    let msg_type = payload
        .r#type
        .as_deref()
        .unwrap_or("text")
        .trim()
        .to_lowercase();
    if msg_type != "text" && msg_type != "image" {
        return Err(AppError::BadRequest("Tipe pesan tidak valid.".to_string()));
    }

    let text = payload.text.unwrap_or_default().trim().to_string();
    let image_url = payload.image_url.filter(|u| !u.trim().is_empty());
    let has_image = msg_type == "image" && image_url.is_some();

    if text.is_empty() && !has_image {
        return Err(AppError::BadRequest(
            "Pesan tidak boleh kosong.".to_string(),
        ));
    }

    let message_id = Uuid::new_v4().to_string();
    let now = Utc::now().to_rfc3339();
    let is_forwarded = payload.is_forwarded.unwrap_or(false);
    let reply_to_json = payload
        .reply_to
        .as_ref()
        .and_then(|r| serde_json::to_string(r).ok());

    let preview = if msg_type == "image" {
        if text.is_empty() {
            "📷 Foto".to_string()
        } else {
            format!("📷 {text}")
        }
    } else {
        text.clone()
    };

    let mut tx = state.pool.begin().await?;
    sqlx::query(
        r#"
        INSERT INTO messages (id, chat_id, sender_id, text, type, status, image_url, reply_to_json, is_forwarded, is_deleted, created_at)
        VALUES (?, ?, ?, ?, ?, 'sent', ?, ?, ?, 0, ?)
        "#,
    )
    .bind(&message_id)
    .bind(&chat_id)
    .bind(&auth.user_id)
    .bind(&text)
    .bind(&msg_type)
    .bind(&image_url)
    .bind(&reply_to_json)
    .bind(if is_forwarded { 1_i64 } else { 0_i64 })
    .bind(&now)
    .execute(&mut *tx)
    .await?;

    sqlx::query(
        "UPDATE chats SET last_message = ?, last_message_sender_id = ?, last_message_time = ? WHERE id = ?",
    )
    .bind(&preview)
    .bind(&auth.user_id)
    .bind(&now)
    .bind(&chat_id)
    .execute(&mut *tx)
    .await?;

    sqlx::query(
        "UPDATE chat_participants SET unread_count = unread_count + 1 WHERE chat_id = ? AND user_id != ?",
    )
    .bind(&chat_id)
    .bind(&auth.user_id)
    .execute(&mut *tx)
    .await?;

    tx.commit().await?;

    state.ws_hub.set_typing(&chat_id, &auth.user_id, false);

    let dto = MessageDto {
        id: message_id,
        chat_id: chat_id.clone(),
        sender_id: auth.user_id.clone(),
        text,
        timestamp: now,
        status: "sent".to_string(),
        r#type: msg_type,
        image_url,
        reply_to: payload.reply_to,
        is_forwarded,
        is_deleted: false,
        deleted_for: Vec::new(),
    };

    let chat_row: ChatRow = sqlx::query_as(
        "SELECT id, last_message, last_message_sender_id, last_message_time FROM chats WHERE id = ?",
    )
    .bind(&chat_id)
    .fetch_one(&state.pool)
    .await?;
    let chat_dto = build_chat_dto(&state, chat_row).await?;

    state.ws_hub.send_to_users(
        &chat_dto.participants,
        &json!({
            "event": "message:new",
            "chatId": chat_id,
            "message": dto,
        }),
    );
    state.ws_hub.send_to_users(
        &chat_dto.participants,
        &json!({
            "event": "typing:update",
            "chatId": chat_id,
            "userId": auth.user_id,
            "isTyping": false,
        }),
    );
    state.ws_hub.send_to_users(
        &chat_dto.participants,
        &json!({
            "event": "chat:updated",
            "chat": chat_dto,
        }),
    );

    Ok((StatusCode::CREATED, Json(dto)))
}

pub async fn mark_chat_as_read(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(chat_id): Path<String>,
) -> AppResult<Json<Value>> {
    ensure_participant(&state, &chat_id, &auth.user_id).await?;

    let mut tx = state.pool.begin().await?;
    sqlx::query("UPDATE chat_participants SET unread_count = 0 WHERE chat_id = ? AND user_id = ?")
        .bind(&chat_id)
        .bind(&auth.user_id)
        .execute(&mut *tx)
        .await?;

    sqlx::query(
        "UPDATE messages SET status = 'read' WHERE chat_id = ? AND sender_id != ? AND status != 'read'",
    )
    .bind(&chat_id)
    .bind(&auth.user_id)
    .execute(&mut *tx)
    .await?;

    tx.commit().await?;

    let chat_row: ChatRow = sqlx::query_as(
        "SELECT id, last_message, last_message_sender_id, last_message_time FROM chats WHERE id = ?",
    )
    .bind(&chat_id)
    .fetch_one(&state.pool)
    .await?;
    let chat_dto = build_chat_dto(&state, chat_row).await?;

    state.ws_hub.send_to_users(
        &chat_dto.participants,
        &json!({
            "event": "message:read",
            "chatId": chat_id,
            "readerId": auth.user_id,
        }),
    );
    state.ws_hub.send_to_users(
        &chat_dto.participants,
        &json!({
            "event": "chat:updated",
            "chat": chat_dto,
        }),
    );

    Ok(Json(json!({ "ok": true })))
}

pub async fn set_typing_http(
    State(state): State<AppState>,
    auth: AuthUser,
    Path(chat_id): Path<String>,
    Json(payload): Json<TypingRequest>,
) -> AppResult<Json<Value>> {
    ensure_participant(&state, &chat_id, &auth.user_id).await?;

    let participants: Vec<String> =
        sqlx::query_scalar("SELECT user_id FROM chat_participants WHERE chat_id = ?")
            .bind(&chat_id)
            .fetch_all(&state.pool)
            .await?;

    state
        .ws_hub
        .set_typing(&chat_id, &auth.user_id, payload.is_typing);
    state.ws_hub.send_to_users(
        &participants,
        &json!({
            "event": "typing:update",
            "chatId": chat_id,
            "userId": auth.user_id,
            "isTyping": payload.is_typing,
        }),
    );

    Ok(Json(json!({ "ok": true })))
}

pub async fn delete_message(
    State(state): State<AppState>,
    auth: AuthUser,
    Path((chat_id, message_id)): Path<(String, String)>,
    Query(query): Query<DeleteMessageQuery>,
) -> AppResult<Json<Value>> {
    ensure_participant(&state, &chat_id, &auth.user_id).await?;

    let msg: MessageRow = sqlx::query_as(
        r#"
        SELECT id, chat_id, sender_id, text, type, status, image_url, reply_to_json, is_forwarded, is_deleted, created_at
        FROM messages
        WHERE id = ? AND chat_id = ?
        "#,
    )
    .bind(&message_id)
    .bind(&chat_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Pesan tidak ditemukan.".to_string()))?;

    let scope = query.scope.unwrap_or_else(|| "me".to_string());
    let participants: Vec<String> =
        sqlx::query_scalar("SELECT user_id FROM chat_participants WHERE chat_id = ?")
            .bind(&chat_id)
            .fetch_all(&state.pool)
            .await?;

    match scope.as_str() {
        "everyone" => {
            if msg.sender_id != auth.user_id {
                return Err(AppError::Forbidden(
                    "Hanya pengirim yang dapat menghapus pesan untuk semua orang.".to_string(),
                ));
            }

            let latest_id: Option<String> = sqlx::query_scalar(
                "SELECT id FROM messages WHERE chat_id = ? ORDER BY created_at DESC LIMIT 1",
            )
            .bind(&chat_id)
            .fetch_optional(&state.pool)
            .await?;

            let mut tx = state.pool.begin().await?;
            sqlx::query(
                r#"
                UPDATE messages
                SET is_deleted = 1, text = '', type = 'text', image_url = NULL, reply_to_json = NULL
                WHERE id = ?
                "#,
            )
            .bind(&message_id)
            .execute(&mut *tx)
            .await?;

            if latest_id.as_deref() == Some(message_id.as_str()) {
                sqlx::query(
                    "UPDATE chats SET last_message = 'Pesan ini telah dihapus' WHERE id = ?",
                )
                .bind(&chat_id)
                .execute(&mut *tx)
                .await?;
            }

            tx.commit().await?;

            state.ws_hub.send_to_users(
                &participants,
                &json!({
                    "event": "message:deleted",
                    "chatId": chat_id,
                    "messageId": message_id,
                    "scope": "everyone",
                    "userId": auth.user_id,
                }),
            );

            let chat_row: ChatRow = sqlx::query_as(
                "SELECT id, last_message, last_message_sender_id, last_message_time FROM chats WHERE id = ?",
            )
            .bind(&chat_id)
            .fetch_one(&state.pool)
            .await?;
            let chat_dto = build_chat_dto(&state, chat_row).await?;
            state.ws_hub.send_to_users(
                &participants,
                &json!({
                    "event": "chat:updated",
                    "chat": chat_dto,
                }),
            );
        }
        "me" => {
            sqlx::query(
                "INSERT OR IGNORE INTO message_deletions (message_id, user_id) VALUES (?, ?)",
            )
            .bind(&message_id)
            .bind(&auth.user_id)
            .execute(&state.pool)
            .await?;

            state.ws_hub.send_to_user(
                &auth.user_id,
                &json!({
                    "event": "message:deleted",
                    "chatId": chat_id,
                    "messageId": message_id,
                    "scope": "me",
                    "userId": auth.user_id,
                }),
            );
        }
        _ => {
            return Err(AppError::BadRequest(
                "Parameter scope harus 'me' atau 'everyone'.".to_string(),
            ));
        }
    }

    Ok(Json(json!({ "ok": true, "scope": scope })))
}
