from io import BytesIO
from pathlib import Path
import uuid

from fastapi import HTTPException, UploadFile, status
from PIL import Image, ImageOps, UnidentifiedImageError

from app.core.config import get_settings

ALLOWED_MIME_TYPES = {"image/jpeg", "image/jpg", "image/png", "image/webp"}


class LocalProfileImageStorage:
    """Validates, compresses, stores, and safely cleans up user profile images."""

    def _base_dir(self) -> Path:
        base = Path(get_settings().PROFILE_MEDIA_DIR)
        base.mkdir(parents=True, exist_ok=True)
        return base

    async def save_profile_image(self, user_id: str, file: UploadFile) -> str:
        settings = get_settings()
        content_type = (file.content_type or "").lower().strip()
        if content_type not in ALLOWED_MIME_TYPES:
            raise HTTPException(
                status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
                detail="Unsupported image format. Allowed formats: JPEG, PNG, WebP.",
            )

        raw = await file.read(settings.MAX_PROFILE_IMAGE_BYTES + 1)
        if not raw:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Uploaded image file is empty.",
            )
        if len(raw) > settings.MAX_PROFILE_IMAGE_BYTES:
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail="Image exceeds maximum allowed size (5 MB).",
            )

        try:
            img = Image.open(BytesIO(raw))
            img = ImageOps.exif_transpose(img)
            img = img.convert("RGB")
            img.thumbnail((512, 512), Image.Resampling.LANCZOS)
            out_buf = BytesIO()
            img.save(out_buf, format="JPEG", quality=85, optimize=True)
            processed_bytes = out_buf.getvalue()
        except (UnidentifiedImageError, OSError) as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid or corrupted image file: {exc}",
            )

        filename = f"{user_id}_{uuid.uuid4().hex[:12]}.jpg"
        target_path = self._base_dir() / filename
        target_path.write_bytes(processed_bytes)
        return f"/api/v1/users/profile-image/{filename}"

    def resolve_safe_path(self, filename: str) -> Path:
        if "/" in filename or "\\" in filename or ".." in filename:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid filename")
        path = (self._base_dir() / filename).resolve()
        if path.parent != self._base_dir().resolve() or not path.exists():
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Profile image not found")
        return path

    def delete_by_url(self, image_url: str | None) -> None:
        if not image_url:
            return
        filename = image_url.rsplit("/", 1)[-1]
        if "/" in filename or "\\" in filename or ".." in filename:
            return
        path = self._base_dir() / filename
        if path.exists() and path.is_file():
            try:
                path.unlink()
            except OSError:
                pass


profile_image_storage = LocalProfileImageStorage()
