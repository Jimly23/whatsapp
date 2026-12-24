pub mod auth;
pub mod chats;
pub mod media;
pub mod statuses;
pub mod users;

use axum::Json;
use serde_json::{Value, json};

pub async fn health() -> Json<Value> {
    Json(json!({
        "status": "ok",
        "service": "whatsapp-backend"
    }))
}
