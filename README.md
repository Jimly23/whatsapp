# WhatsApp Clone (Monorepo)

Monorepo dengan 2 proyek:

- **`frontend/`** — Aplikasi Flutter (Android, Web, Desktop)
- **`backend/`** — Server Rust (`axum` + `sqlx` SQLite + WebSocket + JWT/Argon2)

## Struktur Direktori

```text
whatsapp/
├── .github/workflows/
│   ├── build-apk.yml     # CI build & release APK dari frontend/
│   └── backend-ci.yml    # CI cargo fmt, clippy, test dari backend/
├── docker-compose.yml    # Menjalankan backend Rust via Docker
├── frontend/             # Aplikasi Flutter
└── backend/              # API & WebSocket server Rust (SQLite)
```

*(Dokumentasi instalasi dan menjalankan aplikasi lengkap akan diperbarui setelah implementasi backend & integrasi frontend selesai.)*
