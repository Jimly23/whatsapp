use std::path::Path;

use axum::Json;
use axum::extract::{Multipart, State};
use axum::http::{HeaderMap, StatusCode, header};
use tokio::io::AsyncWriteExt;
use uuid::Uuid;

use crate::error::{AppError, AppResult};
use crate::middleware::AuthUser;
use crate::models::UploadMediaResponse;
use crate::state::AppState;

const ALLOWED_EXTENSIONS: &[&str] = &["jpg", "jpeg", "png", "gif", "webp"];
const MAX_FILE_BYTES: usize = 10 * 1024 * 1024;

pub async fn upload_media(
    State(state): State<AppState>,
    _auth: AuthUser,
    headers: HeaderMap,
    mut multipart: Multipart,
) -> AppResult<(StatusCode, Json<UploadMediaResponse>)> {
    tokio::fs::create_dir_all(&state.config.upload_dir)
        .await
        .map_err(|e| AppError::Internal(format!("failed to create upload dir: {e}")))?;

    let mut saved_filename: Option<String> = None;

    if let Some(field) = multipart
        .next_field()
        .await
        .map_err(|e| AppError::BadRequest(format!("Gagal membaca multipart form: {e}")))?
    {
        let original_name = field.file_name().unwrap_or("upload.jpg").to_string();
        let content_type = field
            .content_type()
            .unwrap_or("application/octet-stream")
            .to_lowercase();

        let ext = Path::new(&original_name)
            .extension()
            .and_then(|e| e.to_str())
            .map(|e| e.to_lowercase())
            .or_else(|| match content_type.as_str() {
                "image/png" => Some("png".to_string()),
                "image/webp" => Some("webp".to_string()),
                "image/gif" => Some("gif".to_string()),
                "image/jpeg" | "image/jpg" => Some("jpg".to_string()),
                _ => None,
            })
            .unwrap_or_default();

        if !ALLOWED_EXTENSIONS.contains(&ext.as_str()) {
            return Err(AppError::BadRequest(
                "Format file tidak didukung. Gunakan JPG, PNG, GIF, atau WebP.".to_string(),
            ));
        }

        let data = field
            .bytes()
            .await
            .map_err(|e| AppError::BadRequest(format!("Gagal membaca isi file: {e}")))?;

        if data.is_empty() {
            return Err(AppError::BadRequest("File kosong.".to_string()));
        }
        if data.len() > MAX_FILE_BYTES {
            return Err(AppError::BadRequest(
                "Ukuran file melebihi batas 10 MB.".to_string(),
            ));
        }

        let filename = format!("{}.{}", Uuid::new_v4(), ext);
        let target_path = Path::new(&state.config.upload_dir).join(&filename);
        let mut file = tokio::fs::File::create(&target_path)
            .await
            .map_err(|e| AppError::Internal(format!("failed to create upload file: {e}")))?;
        file.write_all(&data)
            .await
            .map_err(|e| AppError::Internal(format!("failed to write upload file: {e}")))?;

        saved_filename = Some(filename);
    }

    let filename = saved_filename
        .ok_or_else(|| AppError::BadRequest("Tidak ada file yang diunggah.".to_string()))?;

    let base_url = if let Some(configured) = &state.config.public_base_url {
        configured.clone()
    } else {
        let host = headers
            .get(header::HOST)
            .and_then(|v| v.to_str().ok())
            .unwrap_or("localhost:8080");
        format!("http://{host}")
    };

    let url = format!("{base_url}/uploads/{filename}");

    Ok((
        StatusCode::CREATED,
        Json(UploadMediaResponse { url, filename }),
    ))
}
