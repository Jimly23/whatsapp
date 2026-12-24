pub mod config;
pub mod db;
pub mod error;
pub mod handlers;
pub mod middleware;
pub mod models;
pub mod state;
pub mod ws;

use axum::Router;
use axum::extract::DefaultBodyLimit;
use axum::http::{HeaderValue, Method, header};
use axum::routing::{delete, get, patch, post};
use tower_http::cors::{Any, CorsLayer};
use tower_http::services::ServeDir;
use tower_http::trace::TraceLayer;

use crate::state::AppState;

pub fn build_app(state: AppState) -> Router {
    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods([
            Method::GET,
            Method::POST,
            Method::PATCH,
            Method::PUT,
            Method::DELETE,
            Method::OPTIONS,
        ])
        .allow_headers([header::AUTHORIZATION, header::CONTENT_TYPE, header::ACCEPT])
        .expose_headers([HeaderValue::from_static("content-type")
            .to_str()
            .map(|_| header::CONTENT_TYPE)
            .unwrap_or(header::CONTENT_TYPE)]);

    let upload_dir = state.config.upload_dir.clone();

    Router::new()
        .route("/health", get(handlers::health))
        .route("/ws", get(ws::ws_handler))
        // Auth
        .route("/api/auth/register", post(handlers::auth::register))
        .route("/api/auth/login", post(handlers::auth::login))
        .route("/api/auth/logout", post(handlers::auth::logout))
        .route("/api/auth/me", get(handlers::auth::me))
        // Users
        .route("/api/users", get(handlers::users::list_users))
        .route("/api/users/me", patch(handlers::users::update_me))
        .route(
            "/api/users/me/presence",
            patch(handlers::users::update_presence),
        )
        .route("/api/users/{id}", get(handlers::users::get_user))
        // Chats & Messages
        .route("/api/chats", get(handlers::chats::list_chats))
        .route(
            "/api/chats/private",
            post(handlers::chats::get_or_create_private_chat),
        )
        .route("/api/chats/{chat_id}", get(handlers::chats::get_chat))
        .route(
            "/api/chats/{chat_id}/messages",
            get(handlers::chats::list_messages).post(handlers::chats::send_message),
        )
        .route(
            "/api/chats/{chat_id}/read",
            post(handlers::chats::mark_chat_as_read),
        )
        .route(
            "/api/chats/{chat_id}/typing",
            post(handlers::chats::set_typing_http),
        )
        .route(
            "/api/chats/{chat_id}/messages/{message_id}",
            delete(handlers::chats::delete_message),
        )
        // Statuses
        .route(
            "/api/statuses",
            get(handlers::statuses::list_statuses).post(handlers::statuses::create_status),
        )
        .route(
            "/api/statuses/{status_id}/view",
            post(handlers::statuses::mark_status_viewed),
        )
        .route(
            "/api/statuses/{status_id}",
            delete(handlers::statuses::delete_status),
        )
        // Media upload & static serving
        .route(
            "/api/media/upload",
            post(handlers::media::upload_media).layer(DefaultBodyLimit::max(12 * 1024 * 1024)),
        )
        .nest_service("/uploads", ServeDir::new(upload_dir))
        .layer(cors)
        .layer(TraceLayer::new_for_http())
        .with_state(state)
}
