use std::sync::Arc;

use sqlx::SqlitePool;

use crate::config::Config;
use crate::ws::hub::WsHub;

#[derive(Clone)]
pub struct AppState {
    pub pool: SqlitePool,
    pub config: Arc<Config>,
    pub ws_hub: Arc<WsHub>,
}

impl AppState {
    pub fn new(pool: SqlitePool, config: Config) -> Self {
        Self {
            pool,
            config: Arc::new(config),
            ws_hub: Arc::new(WsHub::new()),
        }
    }
}
