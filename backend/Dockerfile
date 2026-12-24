FROM rust:1.85-slim-bookworm AS builder

WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends pkg-config libssl-dev && rm -rf /var/lib/apt/lists/*

COPY Cargo.toml Cargo.lock* ./
COPY migrations ./migrations
COPY src ./src

RUN cargo build --release

FROM debian:bookworm-slim
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*

COPY --from=builder /app/target/release/whatsapp-backend /usr/local/bin/whatsapp-backend
COPY --from=builder /app/migrations /app/migrations

RUN mkdir -p /app/data /app/uploads

ENV HOST=0.0.0.0
ENV PORT=8080
ENV DATABASE_URL=sqlite:///app/data/whatsapp.db?mode=rwc
ENV UPLOAD_DIR=/app/uploads

EXPOSE 8080
CMD ["whatsapp-backend"]
