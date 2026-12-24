# WhatsApp Clone (Monorepo: Flutter + Rust)

Aplikasi chat real-time bergaya WhatsApp dalam struktur **monorepo**:

- **`frontend/`** — Aplikasi Flutter (Android, Web, Desktop) dengan Riverpod & Repository Pattern (mendukung **Rust Backend Mode** dan **Demo Mode** offline).
- **`backend/`** — Server Rust menggunakan **Axum + Tokio + SQLx (SQLite) + Argon2 + JWT + WebSocket** serta upload media lokal.

> Implementasi Firebase (`firebase_core`, `firebase_auth`, `cloud_firestore`, `firestore.rules`) telah diganti penuh dengan backend Rust + SQLite.

## Struktur Direktori

```text
whatsapp/
├── .github/workflows/
│   ├── build-apk.yml          # Build & release Android APK dari frontend/
│   └── backend-ci.yml         # cargo fmt, clippy, test dari backend/
├── .gitignore                 # Rules Flutter + Rust (/backend/target, *.db, .env)
├── docker-compose.yml         # Menjalankan backend Rust via Docker (SQLite volume)
├── README.md                  # Dokumentasi monorepo
├── frontend/                  # Project Flutter
│   ├── android/ ios/ web/ linux/ macos/ windows/
│   ├── assets/
│   ├── lib/
│   │   ├── core/
│   │   │   ├── network/       # ApiConfig, ApiClient, WebSocketService
│   │   │   ├── providers/     # Riverpod providers (Rust API / Demo Mode)
│   │   │   ├── theme/ utils/ widgets/
│   │   └── features/          # auth, chat, status (domain, data, presentation)
│   ├── test/
│   └── pubspec.yaml
└── backend/                   # Project Rust
    ├── Cargo.toml
    ├── .env.example
    ├── Dockerfile
    ├── migrations/            # SQLx SQLite migrations
    ├── uploads/               # File media yang diunggah (di-gitignore)
    ├── tests/                 # Integration tests (REST + WebSocket)
    └── src/
        ├── main.rs            # Entrypoint server
        ├── lib.rs             # Axum router & CORS
        ├── config.rs          # Loader environment variables
        ├── error.rs           # Unified JSON error response
        ├── state.rs           # AppState (SqlitePool, WsHub, Config)
        ├── db/                # Inisialisasi SQLite pool & migrasi otomatis
        ├── middleware/        # JWT creation/verification & AuthUser extractor
        ├── models/            # Struct serde (camelCase untuk Flutter)
        ├── handlers/          # auth, users, chats, statuses, media
        └── ws/                # WebSocket upgrade handler & connection hub
```

## Prasyarat

- **Rust** (stable, `cargo` & `rustc`) — <https://rustup.rs>
- **Flutter SDK** (`^3.14.0` Dart SDK) — <https://docs.flutter.dev/get-started/install>
- *(Opsional)* **Docker & Docker Compose** jika ingin menjalankan backend di container.

## 1. Install & Jalankan Backend (Rust + SQLite)

Tidak perlu install PostgreSQL atau Docker — SQLite akan dibuat dan dimigrasi otomatis saat server pertama kali dijalankan.

```bash
cd backend

# Salin contoh konfigurasi environment (opsional, ada default untuk dev)
cp .env.example .env

# Jalankan server (port default 8080)
cargo run
```

Server akan aktif di `http://0.0.0.0:8080`. Cek status:

```bash
curl http://localhost:8080/health
# {"service":"whatsapp-backend","status":"ok"}
```

*(Opsional via Docker)*:

```bash
# Dari root repo
docker compose up --build
```

### Variabel Environment (`backend/.env`)

| Variable | Default | Keterangan |
| --- | --- | --- |
| `HOST` | `0.0.0.0` | Host bind server |
| `PORT` | `8080` | Port HTTP & WebSocket |
| `DATABASE_URL` | `sqlite://data/whatsapp.db?mode=rwc` | Lokasi file SQLite (auto-create + auto-migrate) |
| `JWT_SECRET` | `dev-only-insecure-secret-change-me` | **Ganti** dengan string acak panjang untuk production |
| `JWT_EXPIRES_IN_HOURS` | `168` | Masa berlaku JWT (7 hari) |
| `UPLOAD_DIR` | `uploads` | Folder penyimpanan file gambar yang diunggah |
| `PUBLIC_BASE_URL` | *(otomatis dari Host header)* | URL publik base untuk link media `/uploads/...` |

## 2. Install & Jalankan Frontend (Flutter)

```bash
cd frontend
flutter pub get
```

### Mode Terhubung ke Backend Rust (Real-time Chat)

Sertakan `--dart-define=API_BASE_URL=...` sesuai target device:

- **Chrome / Web / Desktop / iOS Simulator**:
  ```bash
  flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080
  ```
- **Android Emulator** (`10.0.2.2` mengarah ke `localhost` komputer host):
  ```bash
  flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
  ```
- **HP Android Fisik (1 jaringan Wi-Fi)**:
  Ganti dengan IP LAN komputer yang menjalankan backend Rust:
  ```bash
  flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8080
  ```

### Build Android APK

```bash
cd frontend
flutter build apk --release --dart-define=API_BASE_URL=http://192.168.1.10:8080
```

### Mode Demo Offline (Tanpa Backend)

Jika dijalankan **tanpa** `--dart-define=API_BASE_URL=...`, aplikasi otomatis berjalan dalam **Demo Mode** (in-memory) untuk preview UI & pengujian cepat:

```bash
cd frontend
flutter run -d chrome
```

## 3. Mencoba Chatting Real-Time (2 Akun)

1. Jalankan backend: `cd backend && cargo run`.
2. Buka 2 jendela browser / device:
   - Jendela 1: `cd frontend && flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080`
   - Jendela 2: buka tab/incognito baru ke URL yang sama (atau jalankan di Android emulator dengan `http://10.0.2.2:8080`).
3. Daftar **Akun A** (mis. `alice@example.com`) di Jendela 1 dan **Akun B** (mis. `bob@example.com`) di Jendela 2.
4. Klik ikon **Chat baru**, pilih kontak lawan, lalu mulai berkirim pesan teks, gambar, balasan (*reply*), teruskan (*forward*), hapus pesan, indikator mengetik (*typing indicator*), status online/offline, dan Status 24 jam secara real-time!

## 4. Ringkasan API & WebSocket

### REST API
- `GET /health` — Health check
- `POST /api/auth/register` — Daftar akun (`email`, `password`, `displayName`)
- `POST /api/auth/login` — Login & dapatkan JWT
- `POST /api/auth/logout` — Logout & set `isOnline = false`
- `GET /api/auth/me` — Profil user aktif
- `GET /api/users` — Daftar kontak selain user aktif
- `GET /api/users/:id` — Detail user
- `PATCH /api/users/me` — Update `displayName`, `about`, `avatarUrl`
- `PATCH /api/users/me/presence` — Update `isOnline`
- `GET /api/chats` — Daftar chat user aktif
- `POST /api/chats/private` — Get or create chat privat (`otherUserId`)
- `GET /api/chats/:chat_id` — Detail satu chat
- `GET /api/chats/:chat_id/messages` — Riwayat pesan (support `?limit=&before=`)
- `POST /api/chats/:chat_id/messages` — Kirim pesan teks/gambar, reply, atau forward
- `POST /api/chats/:chat_id/read` — Tandai chat sudah dibaca
- `POST /api/chats/:chat_id/typing` — Update typing indicator (fallback HTTP)
- `DELETE /api/chats/:chat_id/messages/:message_id?scope=me|everyone` — Hapus pesan
- `GET /api/statuses` — Daftar status aktif (24 jam)
- `POST /api/statuses` — Buat status teks atau gambar
- `POST /api/statuses/:status_id/view` — Tandai status sudah dilihat
- `DELETE /api/statuses/:status_id` — Hapus status milik sendiri
- `POST /api/media/upload` — Upload gambar (`multipart/form-data`, max 10 MB) -> `{ url, filename }`

### WebSocket (`/ws?token=<JWT>`)
- **Client → Server**: `typing:start`, `typing:stop`, `presence:heartbeat`
- **Server → Client**: `message:new`, `message:deleted`, `message:read`, `chat:updated`, `typing:update`, `user:presence`, `status:new`, `status:viewed`, `status:deleted`

## 5. Menjalankan Pengujian & Linter

```bash
# Backend Rust
cd backend
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test

# Frontend Flutter
cd ../frontend
flutter analyze --no-fatal-infos
flutter test
```
