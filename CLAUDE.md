# CLAUDE.md

@AGENTS.md

## Quick Reminders for Claude Code
- Read `AGENTS.md` in full before making edits.
- Monorepo: `frontend/` (Flutter + Riverpod + PlusJakartaSans) and `backend/` (Rust Axum + SQLite + WebSocket).
- Run `flutter analyze --no-fatal-infos && flutter test` in `frontend/` after Flutter edits.
- Run `cargo fmt --all -- --check && cargo clippy --all-targets -- -D warnings && cargo test` in `backend/` after Rust edits.
- Production backend runs at `https://whatsapp.teraspelajar.com` (via `backend-dist` static musl binary on port `8085`). Never merge `backend-dist` into `main`.
