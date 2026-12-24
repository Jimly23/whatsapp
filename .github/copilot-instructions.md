# GitHub Copilot Instructions

Follow all project architecture rules, conventions, and verification steps defined in [`AGENTS.md`](../AGENTS.md).

Key rules:
- `frontend/` is Flutter (Riverpod 3, bundled `PlusJakartaSans` font, supports both Rust API mode via `--dart-define=API_BASE_URL` and offline Demo Mode). Keep Demo Mode working.
- `backend/` is Rust (Axum 0.8 + SQLx SQLite + WebSocket) with `camelCase` JSON models matching Flutter DTOs.
- Always run `flutter analyze --no-fatal-infos && flutter test` (for `frontend/`) and `cargo fmt --all -- --check && cargo clippy --all-targets -- -D warnings && cargo test` (for `backend/`) before finishing.
- Never commit `.env`, `*.db`, or secrets, and never merge the `backend-dist` branch into `main`.
