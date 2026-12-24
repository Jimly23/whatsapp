use std::time::Duration;

use axum::body::Body;
use axum::http::{Method, Request, StatusCode, header};
use futures_util::{SinkExt, StreamExt};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tokio::net::TcpListener;
use tokio_tungstenite::tungstenite::Message as WsMessage;
use tower::ServiceExt;
use whatsapp_backend::config::Config;
use whatsapp_backend::state::AppState;
use whatsapp_backend::{build_app, db};

async fn test_app() -> (axum::Router, String) {
    let temp_dir = std::env::temp_dir().join(format!("wa_test_{}", uuid::Uuid::new_v4()));
    let upload_dir = temp_dir.to_string_lossy().to_string();
    std::fs::create_dir_all(&upload_dir).expect("create upload dir");

    let config = Config {
        host: "127.0.0.1".to_string(),
        port: 0,
        database_url: "sqlite::memory:".to_string(),
        jwt_secret: "test-jwt-secret-key".to_string(),
        jwt_expires_in_hours: 24,
        upload_dir: upload_dir.clone(),
        public_base_url: None,
    };
    let pool = db::init_pool(&config.database_url)
        .await
        .expect("init memory sqlite");
    let app = build_app(AppState::new(pool, config));
    (app, upload_dir)
}

async fn send_json(
    app: &axum::Router,
    method: Method,
    uri: &str,
    token: Option<&str>,
    body: Option<Value>,
) -> (StatusCode, Value) {
    let mut builder = Request::builder().method(method).uri(uri);
    if let Some(t) = token {
        builder = builder.header(header::AUTHORIZATION, format!("Bearer {t}"));
    }
    let req = if let Some(json_body) = body {
        builder = builder.header(header::CONTENT_TYPE, "application/json");
        builder
            .body(Body::from(json_body.to_string()))
            .expect("build req")
    } else {
        builder.body(Body::empty()).expect("build req")
    };

    let resp = app.clone().oneshot(req).await.expect("oneshot");
    let status = resp.status();
    let bytes = resp.into_body().collect().await.expect("body").to_bytes();
    let val = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
    (status, val)
}

#[tokio::test]
async fn full_rest_api_flow() {
    let (app, upload_dir) = test_app().await;

    // Health check
    let (status, body) = send_json(&app, Method::GET, "/health", None, None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["status"], "ok");

    // Register Alice & Bob
    let (status, alice_auth) = send_json(
        &app,
        Method::POST,
        "/api/auth/register",
        None,
        Some(json!({
            "phoneNumber": "+6281234567890",
            "password": "password123",
            "displayName": "Alice"
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    let alice_token = alice_auth["token"].as_str().unwrap().to_string();
    let alice_uid = alice_auth["user"]["uid"].as_str().unwrap().to_string();
    assert_eq!(alice_auth["user"]["phoneNumber"], "+6281234567890");

    // Duplicate phoneNumber -> 409
    let (status, _) = send_json(
        &app,
        Method::POST,
        "/api/auth/register",
        None,
        Some(json!({
            "phoneNumber": "+62 812-3456-7890",
            "password": "password123",
            "displayName": "Alice 2"
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CONFLICT);

    // Wrong password -> 401
    let (status, _) = send_json(
        &app,
        Method::POST,
        "/api/auth/login",
        None,
        Some(json!({
            "phoneNumber": "+6281234567890",
            "password": "wrongpassword"
        })),
    )
    .await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);

    let (status, bob_auth) = send_json(
        &app,
        Method::POST,
        "/api/auth/register",
        None,
        Some(json!({
            "phoneNumber": "081298765432",
            "password": "password123",
            "displayName": "Bob"
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    let bob_token = bob_auth["token"].as_str().unwrap().to_string();
    let bob_uid = bob_auth["user"]["uid"].as_str().unwrap().to_string();

    // Update Alice profile including avatarUrl
    let (status, updated) = send_json(
        &app,
        Method::PATCH,
        "/api/users/me",
        Some(&alice_token),
        Some(json!({
            "displayName": "Alice Wonderland",
            "about": "Online!",
            "avatarUrl": "http://localhost:8080/uploads/alice.png"
        })),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(updated["displayName"], "Alice Wonderland");
    assert_eq!(
        updated["avatarUrl"],
        "http://localhost:8080/uploads/alice.png"
    );

    // List users excludes self
    let (status, users) =
        send_json(&app, Method::GET, "/api/users", Some(&alice_token), None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(users.as_array().unwrap().len(), 1);
    assert_eq!(users[0]["uid"], bob_uid);

    // Create private chat (same id from either side)
    let (status, chat_a) = send_json(
        &app,
        Method::POST,
        "/api/chats/private",
        Some(&alice_token),
        Some(json!({ "otherUserId": bob_uid })),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    let chat_id = chat_a["id"].as_str().unwrap().to_string();

    let (status, chat_b) = send_json(
        &app,
        Method::POST,
        "/api/chats/private",
        Some(&bob_token),
        Some(json!({ "otherUserId": alice_uid })),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(chat_b["id"], chat_id);

    // Alice sends a message
    let (status, msg1) = send_json(
        &app,
        Method::POST,
        &format!("/api/chats/{chat_id}/messages"),
        Some(&alice_token),
        Some(json!({ "text": "Halo Bob!", "type": "text" })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    let msg1_id = msg1["id"].as_str().unwrap().to_string();

    // Bob replies to msg1
    let (status, msg2) = send_json(
        &app,
        Method::POST,
        &format!("/api/chats/{chat_id}/messages"),
        Some(&bob_token),
        Some(json!({
            "text": "Halo juga Alice!",
            "type": "text",
            "replyTo": {
                "messageId": msg1_id,
                "senderId": alice_uid,
                "senderName": "Alice Wonderland",
                "text": "Halo Bob!",
                "type": "text"
            }
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    assert_eq!(msg2["replyTo"]["messageId"], msg1_id);

    // Bob marks chat as read -> msg1 becomes read
    let (status, _) = send_json(
        &app,
        Method::POST,
        &format!("/api/chats/{chat_id}/read"),
        Some(&bob_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);

    let (status, messages) = send_json(
        &app,
        Method::GET,
        &format!("/api/chats/{chat_id}/messages"),
        Some(&alice_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    let msgs = messages.as_array().unwrap();
    assert_eq!(msgs.len(), 2);
    let read_msg = msgs.iter().find(|m| m["id"] == msg1_id).unwrap();
    assert_eq!(read_msg["status"], "read");

    // Delete for everyone by non-sender -> 403
    let (status, _) = send_json(
        &app,
        Method::DELETE,
        &format!("/api/chats/{chat_id}/messages/{msg1_id}?scope=everyone"),
        Some(&bob_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::FORBIDDEN);

    // Delete for everyone by sender -> 200
    let (status, _) = send_json(
        &app,
        Method::DELETE,
        &format!("/api/chats/{chat_id}/messages/{msg1_id}?scope=everyone"),
        Some(&alice_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);

    // Delete for me
    let msg2_id = msg2["id"].as_str().unwrap();
    let (status, _) = send_json(
        &app,
        Method::DELETE,
        &format!("/api/chats/{chat_id}/messages/{msg2_id}?scope=me"),
        Some(&alice_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);

    // Upload media multipart
    let boundary = "----testboundary";
    let png_bytes: &[u8] = &[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44,
        0x52,
    ];
    let mut mp_body = Vec::new();
    mp_body.extend_from_slice(
        format!(
            "--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"pic.png\"\r\nContent-Type: image/png\r\n\r\n"
        )
        .as_bytes(),
    );
    mp_body.extend_from_slice(png_bytes);
    mp_body.extend_from_slice(format!("\r\n--{boundary}--\r\n").as_bytes());

    let upload_req = Request::builder()
        .method(Method::POST)
        .uri("/api/media/upload")
        .header(header::AUTHORIZATION, format!("Bearer {alice_token}"))
        .header(
            header::CONTENT_TYPE,
            format!("multipart/form-data; boundary={boundary}"),
        )
        .header(header::HOST, "localhost:8080")
        .body(Body::from(mp_body))
        .unwrap();
    let upload_resp = app.clone().oneshot(upload_req).await.unwrap();
    assert_eq!(upload_resp.status(), StatusCode::CREATED);
    let upload_json: Value =
        serde_json::from_slice(&upload_resp.into_body().collect().await.unwrap().to_bytes())
            .unwrap();
    assert!(
        upload_json["url"]
            .as_str()
            .unwrap()
            .starts_with("http://localhost:8080/uploads/")
    );

    // Status flow
    let (status, created_status) = send_json(
        &app,
        Method::POST,
        "/api/statuses",
        Some(&alice_token),
        Some(json!({
            "type": "text",
            "text": "Halo semua!",
            "backgroundColor": 0xFF07_5E54_i64
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    let status_id = created_status["id"].as_str().unwrap().to_string();

    let (status, _) = send_json(
        &app,
        Method::POST,
        &format!("/api/statuses/{status_id}/view"),
        Some(&bob_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);

    let (status, statuses) =
        send_json(&app, Method::GET, "/api/statuses", Some(&bob_token), None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(statuses.as_array().unwrap().len(), 1);
    assert_eq!(statuses[0]["viewedBy"][0], bob_uid);

    // Bob cannot delete Alice's status
    let (status, _) = send_json(
        &app,
        Method::DELETE,
        &format!("/api/statuses/{status_id}"),
        Some(&bob_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::FORBIDDEN);

    // Alice deletes her status
    let (status, _) = send_json(
        &app,
        Method::DELETE,
        &format!("/api/statuses/{status_id}"),
        Some(&alice_token),
        None,
    )
    .await;
    assert_eq!(status, StatusCode::OK);

    let _ = std::fs::remove_dir_all(upload_dir);
}

#[tokio::test]
async fn websocket_realtime_chat_and_typing() {
    let (app, upload_dir) = test_app().await;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        axum::serve(listener, app).await.unwrap();
    });

    // Helper HTTP via raw reqwest? We don't need reqwest; we can just reuse the server with simple Tcp or build_app directly.
    // Even simpler: use a second in-memory? No, we want to hit the exact same server instance via tiny raw HTTP helper.
    async fn post_raw(
        addr: std::net::SocketAddr,
        path: &str,
        token: Option<&str>,
        body: &Value,
    ) -> Value {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        let mut stream = tokio::net::TcpStream::connect(addr).await.unwrap();
        let body_str = body.to_string();
        let auth_header = token
            .map(|t| format!("Authorization: Bearer {t}\r\n"))
            .unwrap_or_default();
        let req = format!(
            "POST {path} HTTP/1.1\r\nHost: {addr}\r\nContent-Type: application/json\r\n{auth_header}Content-Length: {}\r\nConnection: close\r\n\r\n{body_str}",
            body_str.len()
        );
        stream.write_all(req.as_bytes()).await.unwrap();
        let mut resp = Vec::new();
        stream.read_to_end(&mut resp).await.unwrap();
        let resp_str = String::from_utf8_lossy(&resp);
        let json_part = resp_str.split("\r\n\r\n").nth(1).unwrap_or("");
        serde_json::from_str(json_part).expect("valid json response")
    }

    let alice = post_raw(
        addr,
        "/api/auth/register",
        None,
        &json!({ "phoneNumber": "+628111111111", "password": "password123", "displayName": "WS Alice" }),
    )
    .await;
    let bob = post_raw(
        addr,
        "/api/auth/register",
        None,
        &json!({ "phoneNumber": "+628222222222", "password": "password123", "displayName": "WS Bob" }),
    )
    .await;

    let alice_token = alice["token"].as_str().unwrap();
    let bob_token = bob["token"].as_str().unwrap();
    let bob_uid = bob["user"]["uid"].as_str().unwrap();

    let chat = post_raw(
        addr,
        "/api/chats/private",
        Some(alice_token),
        &json!({ "otherUserId": bob_uid }),
    )
    .await;
    let chat_id = chat["id"].as_str().unwrap().to_string();

    // Connect both WS clients
    let (mut ws_alice, _) =
        tokio_tungstenite::connect_async(format!("ws://{addr}/ws?token={alice_token}"))
            .await
            .expect("alice ws connect");
    let (mut ws_bob, _) =
        tokio_tungstenite::connect_async(format!("ws://{addr}/ws?token={bob_token}"))
            .await
            .expect("bob ws connect");

    // Alice sends typing:start via WS
    ws_alice
        .send(WsMessage::Text(
            json!({ "type": "typing:start", "chatId": chat_id })
                .to_string()
                .into(),
        ))
        .await
        .unwrap();

    // Bob should receive typing:update
    let mut got_typing = false;
    let mut got_message = false;

    let deadline = tokio::time::Instant::now() + Duration::from_secs(3);
    while tokio::time::Instant::now() < deadline && !got_typing {
        if let Ok(Some(Ok(WsMessage::Text(txt)))) =
            tokio::time::timeout(Duration::from_secs(1), ws_bob.next()).await
        {
            let ev: Value = serde_json::from_str(&txt).unwrap();
            if ev["event"] == "typing:update" && ev["isTyping"] == true {
                got_typing = true;
            }
        }
    }
    assert!(got_typing, "Bob did not receive typing:update");

    // Alice sends a message via REST
    let sent = post_raw(
        addr,
        &format!("/api/chats/{chat_id}/messages"),
        Some(alice_token),
        &json!({ "text": "Pesan real-time!", "type": "text" }),
    )
    .await;
    assert_eq!(sent["text"], "Pesan real-time!");

    // Bob should receive message:new
    let deadline = tokio::time::Instant::now() + Duration::from_secs(3);
    while tokio::time::Instant::now() < deadline && !got_message {
        if let Ok(Some(Ok(WsMessage::Text(txt)))) =
            tokio::time::timeout(Duration::from_secs(1), ws_bob.next()).await
        {
            let ev: Value = serde_json::from_str(&txt).unwrap();
            if ev["event"] == "message:new" && ev["message"]["text"] == "Pesan real-time!" {
                got_message = true;
            }
        }
    }
    assert!(got_message, "Bob did not receive message:new");

    let _ = ws_alice.close(None).await;
    let _ = ws_bob.close(None).await;
    server.abort();
    let _ = std::fs::remove_dir_all(upload_dir);
}
