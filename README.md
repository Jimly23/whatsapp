# WhatsApp Clone — Rust Backend Binary (`backend-dist`)

Branch khusus berisi **hasil build statis** backend Rust (`x86_64-unknown-linux-musl`, stripped, tanpa source code) dari commit `938da46` di branch `main`.

## Quick Deploy di VPS

```bash
git clone --depth 1 -b backend-dist https://github.com/Jimly23/whatsapp.git /opt/whatsapp-backend
cd /opt/whatsapp-backend
sha256sum -c SHA256SUMS
chmod +x whatsapp-backend
cp .env.example .env
```

## Update

```bash
cd /opt/whatsapp-backend
git fetch --depth 1 origin backend-dist && git reset --hard FETCH_HEAD
chmod +x whatsapp-backend
systemctl restart whatsapp-backend
```
