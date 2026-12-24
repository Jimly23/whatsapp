use std::collections::HashMap;

use chrono::{Duration, Utc};
use dashmap::DashMap;
use serde_json::Value;
use tokio::sync::mpsc;

pub type WsSender = mpsc::UnboundedSender<String>;

#[derive(Default)]
pub struct WsHub {
    /// user_id -> list of (connection_id, sender)
    connections: DashMap<String, Vec<(String, WsSender)>>,
    /// chat_id -> (user_id -> ISO-8601 timestamp when typing started)
    typing: DashMap<String, HashMap<String, String>>,
}

impl WsHub {
    pub fn new() -> Self {
        Self::default()
    }

    /// Registers a WebSocket connection. Returns `true` if this is the user's first active connection.
    pub fn register(&self, user_id: &str, conn_id: String, tx: WsSender) -> bool {
        let mut entry = self.connections.entry(user_id.to_string()).or_default();
        let was_offline = entry.is_empty();
        entry.push((conn_id, tx));
        was_offline
    }

    /// Removes a WebSocket connection. Returns `true` if the user now has no active connections.
    pub fn unregister(&self, user_id: &str, conn_id: &str) -> bool {
        let mut became_offline = false;
        if let Some(mut entry) = self.connections.get_mut(user_id) {
            entry.retain(|(id, _)| id != conn_id);
            if entry.is_empty() {
                became_offline = true;
            }
        }
        if became_offline {
            self.connections.remove(user_id);
        }
        became_offline
    }

    pub fn send_to_user(&self, user_id: &str, payload: &Value) {
        let text = payload.to_string();
        if let Some(mut entry) = self.connections.get_mut(user_id) {
            entry.retain(|(_, tx)| tx.send(text.clone()).is_ok());
        }
    }

    pub fn send_to_users(&self, user_ids: &[String], payload: &Value) {
        let text = payload.to_string();
        for user_id in user_ids {
            if let Some(mut entry) = self.connections.get_mut(user_id) {
                entry.retain(|(_, tx)| tx.send(text.clone()).is_ok());
            }
        }
    }

    pub fn broadcast_all(&self, payload: &Value) {
        let text = payload.to_string();
        let keys: Vec<String> = self.connections.iter().map(|e| e.key().clone()).collect();
        for user_id in keys {
            if let Some(mut entry) = self.connections.get_mut(&user_id) {
                entry.retain(|(_, tx)| tx.send(text.clone()).is_ok());
            }
        }
    }

    pub fn set_typing(&self, chat_id: &str, user_id: &str, is_typing: bool) {
        if is_typing {
            let mut map = self.typing.entry(chat_id.to_string()).or_default();
            map.insert(user_id.to_string(), Utc::now().to_rfc3339());
        } else if let Some(mut map) = self.typing.get_mut(chat_id) {
            map.remove(user_id);
            if map.is_empty() {
                drop(map);
                self.typing.remove(chat_id);
            }
        }
    }

    pub fn active_typing_for_chat(&self, chat_id: &str) -> HashMap<String, String> {
        let cutoff = Utc::now() - Duration::seconds(8);
        let mut active = HashMap::new();
        if let Some(mut map) = self.typing.get_mut(chat_id) {
            map.retain(|user_id, ts| {
                let keep = chrono::DateTime::parse_from_rfc3339(ts)
                    .map(|dt| dt.with_timezone(&Utc) >= cutoff)
                    .unwrap_or(false);
                if keep {
                    active.insert(user_id.clone(), ts.clone());
                }
                keep
            });
        }
        active
    }
}
