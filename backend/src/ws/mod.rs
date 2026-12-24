pub mod hub;

use axum::extract::ws::{Message, WebSocket};
use axum::extract::{Query, State, WebSocketUpgrade};
use axum::response::Response;
use chrono::Utc;
use futures_util::{SinkExt, StreamExt};
use serde::Deserialize;
use serde_json::json;
use tokio::sync::mpsc;
use uuid::Uuid;

use crate::error::AppResult;
use crate::middleware::verify_token;
use crate::state::AppState;

#[derive(Debug, Deserialize)]
pub struct WsQuery {
    pub token: String,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct ClientWsEvent {
    r#type: String,
    chat_id: Option<String>,
}

pub async fn ws_handler(
    ws: WebSocketUpgrade,
    Query(query): Query<WsQuery>,
    State(state): State<AppState>,
) -> AppResult<Response> {
    let auth = verify_token(&query.token, &state.config.jwt_secret)?;
    Ok(ws.on_upgrade(move |socket| handle_socket(socket, state, auth.user_id)))
}

async fn handle_socket(socket: WebSocket, state: AppState, user_id: String) {
    let conn_id = Uuid::new_v4().to_string();
    let (tx, mut rx) = mpsc::unbounded_channel::<String>();

    let went_online = state.ws_hub.register(&user_id, conn_id.clone(), tx);
    if went_online {
        let now = Utc::now().to_rfc3339();
        let _ = sqlx::query(
            "UPDATE users SET is_online = 1, last_seen = ?, updated_at = ? WHERE id = ?",
        )
        .bind(&now)
        .bind(&now)
        .bind(&user_id)
        .execute(&state.pool)
        .await;

        state.ws_hub.broadcast_all(&json!({
            "event": "user:presence",
            "userId": user_id,
            "isOnline": true,
            "lastSeen": now,
        }));
    }

    let (mut sender, mut receiver) = socket.split();

    let send_task = tokio::spawn(async move {
        while let Some(msg) = rx.recv().await {
            if sender.send(Message::Text(msg.into())).await.is_err() {
                break;
            }
        }
    });

    while let Some(Ok(frame)) = receiver.next().await {
        match frame {
            Message::Text(text) => {
                if let Ok(event) = serde_json::from_str::<ClientWsEvent>(&text) {
                    handle_client_event(&state, &user_id, event).await;
                }
            }
            Message::Close(_) => break,
            _ => {}
        }
    }

    send_task.abort();

    let went_offline = state.ws_hub.unregister(&user_id, &conn_id);
    if went_offline {
        let now = Utc::now().to_rfc3339();
        let _ = sqlx::query(
            "UPDATE users SET is_online = 0, last_seen = ?, updated_at = ? WHERE id = ?",
        )
        .bind(&now)
        .bind(&now)
        .bind(&user_id)
        .execute(&state.pool)
        .await;

        state.ws_hub.broadcast_all(&json!({
            "event": "user:presence",
            "userId": user_id,
            "isOnline": false,
            "lastSeen": now,
        }));
    }
}

async fn handle_client_event(state: &AppState, user_id: &str, event: ClientWsEvent) {
    match event.r#type.as_str() {
        "typing:start" | "typing:stop" => {
            let Some(chat_id) = event.chat_id else {
                return;
            };
            let is_typing = event.r#type == "typing:start";

            let participants: Vec<String> =
                sqlx::query_scalar("SELECT user_id FROM chat_participants WHERE chat_id = ?")
                    .bind(&chat_id)
                    .fetch_all(&state.pool)
                    .await
                    .unwrap_or_default();

            if !participants.iter().any(|p| p == user_id) {
                return;
            }

            state.ws_hub.set_typing(&chat_id, user_id, is_typing);
            state.ws_hub.send_to_users(
                &participants,
                &json!({
                    "event": "typing:update",
                    "chatId": chat_id,
                    "userId": user_id,
                    "isTyping": is_typing,
                }),
            );
        }
        "presence:heartbeat" => {
            let now = Utc::now().to_rfc3339();
            let _ = sqlx::query(
                "UPDATE users SET is_online = 1, last_seen = ?, updated_at = ? WHERE id = ?",
            )
            .bind(&now)
            .bind(&now)
            .bind(user_id)
            .execute(&state.pool)
            .await;
        }
        _ => {}
    }
}
