# AGENTS.md — Project Guide & Rules for AI Coding Assistants

> **Read this file first** before exploring or modifying code in this repository. It gives you the full architecture, conventions, commands, deployment setup, and guardrails for `Jimly23/whatsapp`.

---

## 1. Project Overview

A real-time WhatsApp Clone **monorepo** consisting of:
- **`frontend/`** — Flutter app (Android, Web, Desktop) using **Riverpod 3** + **Repository Pattern**, supporting both **Rust Backend Mode** (REST + WebSocket) and **offline Demo Mode**.
- **`backend/`** — Rust server using **Axum 0.8 + Tokio + SQLx 0.8 (SQLite) + Argon2 + JWT + WebSocket** with local media upload (`/uploads`).

Firebase has been **completely removed** and replaced by the Rust + SQLite backend.

---

## 2. Repository Structure

```text
whatsapp/
├── AGENTS.md                        # Primary instructions for AI agents (Codex, etc.)
├── CLAUDE.md                        # Entry point for Claude Code (imports/mirrors AGENTS.md)
├── .github/
│   ├── copilot-instructions.md      # Entry point for GitHub Copilot
│   └── workflows/
│       ├── backend-ci.yml           # cargo fmt, clippy, test (on backend/** changes)
│       ├── build-backend.yml        # Builds static musl binary, GitHub Release & updates backend-dist branch
│       └── build-apk.yml            # Builds release APK with API_BASE_URL & publishes GitHub Release
├── .agents/
│   └── environment.json             # Cloud devbox setup (Flutter + Rust + musl-tools)
├── docker-compose.yml               # Optional Docker setup for backend
├── README.md                        # General monorepo documentation
├── frontend/                        # Flutter app
│   ├── pubspec.yaml                 # SDK ^3.14.0, Riverpod 3, PlusJakartaSans font
│   ├── assets/fonts/                # Bundled PlusJakartaSans (400, 500, 600, 700)
│   ├── test/widget_test.dart        # 12 widget & unit tests (Demo Mode)
│   └── lib/
│       ├── main.dart
│       ├── core/
│       │   ├── network/             # api_config.dart, api_client.dart, ws_service.dart
│       │   ├── providers/           # app_providers.dart (switches Rust API vs Demo Mode)
│       │   ├── theme/               # app_theme.dart (PlusJakartaSans + modern WhatsApp palette)
│       │   ├── utils/               # date_formatter.dart
│       │   └── widgets/             # user_avatar.dart
│       └── features/
│           ├── auth/                # Login, register, profile
│           ├── chat/                # ChatListScreen, ChatRoomScreen, Contacts, Forward, PhotoPreview, MessageBubble
│           └── status/              # StatusTab (Pembaruan), AddStatusSheet, CreateText/ImageStatus, StatusViewer
└── backend/                         # Rust server
    ├── Cargo.toml                   # Edition 2024, crate name: whatsapp-backend / whatsapp_backend
    ├── .env.example                 # Environment variable template
    ├── Dockerfile                   # Multi-stage Debian slim container
    ├── migrations/                  # SQLx SQLite migrations (embedded into binary at compile time!)
    ├── tests/api_integration.rs     # End-to-end REST + WebSocket integration tests
    └── src/
        ├── main.rs                  # Server entrypoint
        ├── lib.rs                   # Axum router, CORS, ServeDir(/uploads)
        ├── config.rs                # Env loader (HOST, PORT, DATABASE_URL, JWT_SECRET, UPLOAD_DIR, PUBLIC_BASE_URL)
        ├── error.rs                 # Unified JSON error responses
        ├── state.rs                 # AppState (SqlitePool, WsHub, Config)
        ├── db/mod.rs                # SQLite pool (WAL mode) + embedded sqlx::migrate!
        ├── middleware/mod.rs        # JWT sign/verify & AuthUser extractor
        ├── models/mod.rs            # Serde models (#[serde(rename_all = "camelCase")])
        ├── handlers/                # auth, users, chats, statuses, media
        └── ws/                      # WebSocket upgrade (/ws?token=<JWT>) & WsHub
```

---

## 3. Architecture & Important Conventions

### Frontend (`frontend/`)
- **Typography & Theme**: Uses bundled **`PlusJakartaSans`** (`assets/fonts/PlusJakartaSans-*.ttf`) and modern WhatsApp light/dark styling in `lib/core/theme/app_theme.dart`.
- **UI Structure**:
  - `ChatListScreen`: White AppBar (`WhatsApp` green brand title), pill search bar, filter chips (`Semua`, `Belum dibaca`, `Online`), and 2-tab `NavigationBar` (`Chat`, `Pembaruan`).
  - `StatusTab` (`Pembaruan`): Horizontal `Tambah status` + status preview cards with green/grey rings, followed by status lists and dual FABs (`Icons.edit` for text status, `Icons.add_a_photo_outlined` for `showAddStatusSheet`).
  - `AddStatusSheet`: Modal bottom sheet (`Tambah status`) with `Teks`, `Galeri`, `Kamera`, `Suara` quick actions and grid.
  - `ChatRoomScreen`: White AppBar, soft wallpaper gradient, rounded bubbles (`#FFFFFF` incoming, `#D9FDD3` outgoing), swipe-to-reply, forward, delete (`me` / `everyone`), typing indicator, and floating pill input bar.
- **API Configuration (`lib/core/network/api_config.dart`)**:
  - `API_BASE_URL` is injected at compile time via `--dart-define=API_BASE_URL=...`.
  - When empty, the app runs in **offline Demo Mode** (`isBackendConfiguredProvider`). **Always keep Demo Mode working** because `widget_test.dart` runs against it.
  - WebSocket URL is automatically derived from `API_BASE_URL` (`https://` -> `wss://.../ws?token=...`).

### Backend (`backend/`)
- **JSON Contract**: All API models use `camelCase` (`uid`, `displayName`, `avatarUrl`, `isOnline`, `lastSeen`, `otherUserId`, etc.) to match Flutter models. Keep `backend/src/models/mod.rs` and Flutter domain/data models synchronized.
- **Embedded Migrations**: `sqlx::migrate!("./migrations")` embeds SQL migrations directly into the compiled binary, so production deployment only needs the single `whatsapp-backend` executable.
- **Media Upload**: `POST /api/media/upload` saves images to `UPLOAD_DIR` and builds URLs using `PUBLIC_BASE_URL` if set (or `http://<Host>` fallback). Always set `PUBLIC_BASE_URL=https://...` behind an HTTPS reverse proxy.

---

## 4. Development & Verification Commands

### Backend (`cd backend`)
```bash
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test
```

### Frontend (`cd frontend`)
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

---

## 5. Production Deployment & CI/CD

- **Live VPS Domain**: `https://whatsapp.teraspelajar.com`
  - **Nginx** terminates TLS (Certbot) and proxies to `127.0.0.1:8085` (with WebSocket `Upgrade` / `Connection "upgrade"` headers and `client_max_body_size 12M`).
  - **systemd service**: `/etc/systemd/system/whatsapp-backend.service` runs `/opt/whatsapp-backend/whatsapp-backend` as `www-data` using `/opt/whatsapp-backend/.env`.
- **Static Binary Distribution (`backend-dist` branch)**:
  - **Orphan branch** containing ONLY the stripped static Linux `x86_64-unknown-linux-musl` binary (~5 MB), `.env.example`, `whatsapp-backend.service`, `SHA256SUMS`, and `README.md`.
  - **DO NOT merge `backend-dist` into `main`**.
  - `.github/workflows/build-backend.yml` automatically rebuilds the static binary, creates a GitHub Release (`backend-v0.1.<run_number>`, `--latest=false`), and updates `backend-dist` on every push to `main` touching `backend/**`.
- **Android APK Release**:
  - `.github/workflows/build-apk.yml` automatically runs `flutter test`, builds `app-release.apk` with `--dart-define=API_BASE_URL=https://whatsapp.teraspelajar.com`, and publishes a GitHub Release (`v1.0.<run_number>`) on every push to `main` touching `frontend/**`.

---

## 6. Guardrails for AI Agents

1. **Never commit secrets or runtime data**: `.env`, `*.db`, `*.sqlite`, `backend/data/`, `backend/uploads/*`, or `JWT_SECRET` values.
2. **Never merge `backend-dist` into `main`**.
3. **Preserve Demo Mode & existing tests**: Any UI or model change in `frontend/` must pass `flutter analyze --no-fatal-infos` and `flutter test`.
4. **Preserve API compatibility**: Any change to REST routes, JSON fields, or WebSocket events in `backend/` must be reflected in `frontend/` (and vice versa) and pass `cargo test`.
5. **Be aware of auto-release triggers**: Pushing changes in `frontend/**` or `backend/**` to `main` triggers GitHub Actions release builds (`build-apk.yml` / `build-backend.yml`).
