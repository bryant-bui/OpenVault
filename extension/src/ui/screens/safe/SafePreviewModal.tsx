import {
  base64ToBytes,
  zeroize,
  type SafeDocumentCategory,
} from "@openvault/crypto-core";
import {
  Download,
  Edit3,
  ExternalLink,
  FileWarning,
  Loader2,
  RotateCcw,
  Star,
  Trash2,
  X,
  ZoomIn,
  ZoomOut,
} from "../../components/twotone.js";
import { useEffect, useRef, useState } from "react";
import { getStrings, type AppLanguage } from "../../../shared/i18n.js";
import type {
  DecryptedSafeItem,
  SafeDownloadBlobResult,
} from "../../../shared/safe-types.js";
import { sendBg } from "../../components/bridge.js";
import { ConfirmDialog } from "../../components/ConfirmDialog.js";

interface SafePreviewModalProps {
  item: DecryptedSafeItem;
  folders?: string[];
  language: AppLanguage;
  onClose: () => void;
  onUpdated: () => Promise<void>;
  onSafeLocked: () => void;
  onToast: (msg: string, kind?: "success" | "error") => void;
}

const CATEGORIES: { value: SafeDocumentCategory; en: string; vi: string }[] = [
  { value: "id_card", en: "ID Card", vi: "CCCD / CMND" },
  { value: "passport", en: "Passport", vi: "Hộ chiếu" },
  { value: "driver_license", en: "Driver's License", vi: "Bằng lái xe" },
  { value: "medical", en: "Medical", vi: "Hồ sơ y tế" },
  { value: "financial", en: "Financial", vi: "Tài chính" },
  { value: "photo", en: "Private Photo", vi: "Ảnh riêng tư" },
  { value: "other", en: "Other", vi: "Khác" },
];

/**
 * M-EX-4: hard preview allowlist. Only PDF (sandboxed iframe), raster
 * images (PNG/JPEG/WebP/GIF via <img>) and exact "text/plain" notes
 * (rendered as escaped React text in a <pre>, never as markup) are
 * previewed inline. SVG and HTML are refused outright (they can carry
 * script when navigated to) and every other MIME type is download-only.
 */
export const PREVIEWABLE_IMAGE_MIMES = new Set([
  "image/png",
  "image/jpeg",
  "image/webp",
  "image/gif",
]);

export function isPreviewableMimeType(mimeType: string): boolean {
  return (
    mimeType === "application/pdf" ||
    mimeType === "text/plain" ||
    PREVIEWABLE_IMAGE_MIMES.has(mimeType)
  );
}

export function resolveEffectiveMimeType(mimeType: string | undefined, fileName: string | undefined): string {
  const raw = (mimeType ?? "").trim().toLowerCase();
  if (raw && raw !== "application/octet-stream") {
    // Refuse SVG/HTML and anything outside the preview allowlist: it can
    // still be downloaded, but never rendered inline.
    return isPreviewableMimeType(raw) ? raw : "application/octet-stream";
  }
  const lowerName = (fileName ?? "").trim().toLowerCase();
  if (lowerName.endsWith(".pdf")) return "application/pdf";
  if (lowerName.endsWith(".png")) return "image/png";
  if (lowerName.endsWith(".jpg") || lowerName.endsWith(".jpeg")) return "image/jpeg";
  if (lowerName.endsWith(".webp")) return "image/webp";
  if (lowerName.endsWith(".gif")) return "image/gif";
  return "application/octet-stream";
}

export function SafePreviewModal({
  item,
  folders = [],
  language,
  onClose,
  onUpdated,
  onSafeLocked,
  onToast,
}: SafePreviewModalProps) {
  const s = getStrings(language);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [objectUrl, setObjectUrl] = useState<string | null>(null);
  const [textContent, setTextContent] = useState<string | null>(null);
  const [imgLoadError, setImgLoadError] = useState(false);
  const [zoom, setZoom] = useState(1);

  const [editing, setEditing] = useState(false);
  const [title, setTitle] = useState(item.metadata.title);
  const [category, setCategory] = useState<SafeDocumentCategory>(item.category);
  const [folderName, setFolderName] = useState<string>(item.metadata.folderName ?? "");
  const [expiresAt, setExpiresAt] = useState(item.metadata.expiresAt ?? "");
  const [notes, setNotes] = useState(item.metadata.notes ?? "");
  const [saving, setSaving] = useState(false);

  const [confirmExport, setConfirmExport] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);

  const activeUrlRef = useRef<string | null>(null);
  const onCloseRef = useRef(onClose);
  const onSafeLockedRef = useRef(onSafeLocked);

  useEffect(() => {
    onCloseRef.current = onClose;
    onSafeLockedRef.current = onSafeLocked;
  }, [onClose, onSafeLocked]);

  useEffect(() => {
    setTitle(item.metadata.title);
    setCategory(item.category);
    setFolderName(item.metadata.folderName ?? "");
    setExpiresAt(item.metadata.expiresAt ?? "");
    setNotes(item.metadata.notes ?? "");
  }, [
    item.id,
    item.category,
    item.metadata.title,
    item.metadata.folderName,
    item.metadata.expiresAt,
    item.metadata.notes,
  ]);

  const effectiveMime = resolveEffectiveMimeType(item.metadata.mimeType, item.metadata.fileName);

  useEffect(() => {
    let cancelled = false;

    const revokeActive = () => {
      if (activeUrlRef.current) {
        URL.revokeObjectURL(activeUrlRef.current);
        activeUrlRef.current = null;
      }
    };

    window.addEventListener("beforeunload", revokeActive);
    setLoading(true);
    setError(null);
    setObjectUrl(null);
    setTextContent(null);
    setImgLoadError(false);

    void (async () => {
      try {
        // M-EX-3: the background downloads (with the Bearer token) AND
        // decrypts — the popup only receives plaintext bytes, never a token.
        const downloaded = await sendBg<SafeDownloadBlobResult>({
          type: "SAFE_DOWNLOAD_BLOB",
          id: item.id,
          kind: "blob",
        });
        const plain = base64ToBytes(downloaded.dataB64);
        try {
          if (cancelled) {
            zeroize(plain);
            return;
          }

          if (effectiveMime === "text/plain") {
            setTextContent(new TextDecoder("utf-8").decode(plain));
          }
          const blob = new Blob([plain], { type: effectiveMime });
          zeroize(plain);
          const url = URL.createObjectURL(blob);
          activeUrlRef.current = url;
          setObjectUrl(url);
        } catch {
          zeroize(plain);
          throw new Error("Failed to decrypt document");
        }
      } catch (err) {
        if (cancelled) {
          return;
        }
        const msg = err instanceof Error ? err.message : "Failed to decrypt document";
        if (msg.includes("Vault+ đang khóa")) {
          onSafeLockedRef.current();
          onCloseRef.current();
          return;
        }
        setError(msg);
      } finally {
        if (!cancelled) setLoading(false);
      }
    })();

    return () => {
      cancelled = true;
      window.removeEventListener("beforeunload", revokeActive);
      revokeActive();
    };
  }, [item.id, item.metadata.fileKeyB64, effectiveMime]);

  const handleSaveMetadata = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim() || saving) return;
    setSaving(true);
    try {
      await sendBg({
        type: "SAFE_UPDATE_ITEM",
        id: item.id,
        title: title.trim(),
        category,
        folderName: folderName.trim() || null,
        notes: notes.trim() || null,
        expiresAt: expiresAt.trim() || null,
        favorite: item.favorite,
      });
      await onUpdated();
      setEditing(false);
      onToast(s.isVi ? "Đã cập nhật tài liệu." : "Document updated.", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Update failed", "error");
    } finally {
      setSaving(false);
    }
  };

  const handleToggleFavorite = async () => {
    try {
      await sendBg({
        type: "SAFE_UPDATE_ITEM",
        id: item.id,
        title: item.metadata.title,
        category: item.category,
        folderName: item.metadata.folderName ?? null,
        notes: item.metadata.notes ?? null,
        expiresAt: item.metadata.expiresAt ?? null,
        favorite: !item.favorite,
      });
      await onUpdated();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    }
  };

  const handleExportConfirmed = () => {
    setConfirmExport(false);
    if (!objectUrl) return;
    const a = document.createElement("a");
    a.href = objectUrl;
    a.download = item.metadata.fileName || "vault-plus-document";
    document.body.appendChild(a);
    a.click();
    a.remove();
    onToast(s.isVi ? "Đã tải bản giải mã về máy." : "Exported decrypted copy.", "success");
  };

  const handleDeleteConfirmed = async () => {
    setConfirmDelete(false);
    const permanent = Boolean(item.deletedAt);
    try {
      await sendBg({ type: "SAFE_DELETE_ITEM", id: item.id, permanent });
      await onUpdated();
      onToast(
        permanent
          ? s.isVi
            ? "Đã xóa vĩnh viễn khỏi máy chủ."
            : "Permanently deleted."
          : s.isVi
            ? "Đã chuyển vào Thùng rác Vault+."
            : "Moved to Vault+ Trash.",
        "success",
      );
      onClose();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Delete failed", "error");
    }
  };

  const handleRestore = async () => {
    try {
      await sendBg({ type: "SAFE_RESTORE_ITEM", id: item.id });
      await onUpdated();
      onToast(s.isVi ? "Đã khôi phục tài liệu." : "Document restored.", "success");
      onClose();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Restore failed", "error");
    }
  };

  const isPdf = effectiveMime === "application/pdf";
  const isTextNote = effectiveMime === "text/plain";
  // M-EX-4: only PDF (sandboxed iframe), raster images and exact
  // text/plain notes (escaped <pre>) are previewed.
  const isPreviewableImage = PREVIEWABLE_IMAGE_MIMES.has(effectiveMime);

  return (
    <div className="ov-vp-viewer fixed inset-0 z-50 flex items-center justify-center p-3">
      <div className="ov-vp-viewer-card w-full h-full max-w-[680px] flex flex-col overflow-hidden">
        {/* Top bar */}
        <div className="ov-vp-viewer-head px-3.5 py-2.5 flex items-center gap-2 shrink-0">
          <div className="min-w-0 flex-1">
            <div className="text-[14px] font-bold text-[var(--text-primary)] truncate">
              {item.metadata.title}
            </div>
            <div className="text-[11.5px] text-[var(--text-secondary)] truncate">
              {item.metadata.fileName} · {(item.metadata.originalSize / 1024).toFixed(1)} KB
              {item.metadata.folderName ? ` · ${item.metadata.folderName}` : ""}
            </div>
          </div>

          {!isPdf && isPreviewableImage && !imgLoadError && objectUrl ? (
            <>
              <button
                type="button"
                className="ov-icon-btn w-7 h-7"
                onClick={() => setZoom((z) => Math.max(0.5, Number((z - 0.25).toFixed(2))))}
                title="Zoom Out"
              >
                <ZoomOut size={15} />
              </button>
              <button
                type="button"
                className="ov-icon-btn w-7 h-7"
                onClick={() => setZoom((z) => Math.min(3, Number((z + 0.25).toFixed(2))))}
                title="Zoom In"
              >
                <ZoomIn size={15} />
              </button>
            </>
          ) : null}

          {objectUrl && isPdf ? (
            <button
              type="button"
              className="ov-icon-btn w-7 h-7"
              onClick={() => window.open(objectUrl, "_blank", "noopener")}
              title={s.isVi ? "Mở PDF ở tab lớn" : "Open PDF in tab"}
            >
              <ExternalLink size={15} />
            </button>
          ) : null}

          <button
            type="button"
            className="ov-icon-btn w-7 h-7"
            onClick={handleToggleFavorite}
            title={s.favorites}
          >
            <Star
              size={15}
              className={item.favorite ? "fill-[var(--warning)] text-[var(--warning)]" : ""}
            />
          </button>

          <button
            type="button"
            className="ov-icon-btn w-7 h-7"
            onClick={() => setEditing((v) => !v)}
            title={s.edit}
          >
            <Edit3 size={15} />
          </button>

          {objectUrl ? (
            <button
              type="button"
              className="ov-icon-btn w-7 h-7"
              onClick={() => setConfirmExport(true)}
              title={s.isVi ? "Xuất bản sao" : "Export copy"}
            >
              <Download size={15} />
            </button>
          ) : null}

          {item.deletedAt ? (
            <button
              type="button"
              className="ov-icon-btn w-7 h-7 text-[var(--accent)]"
              onClick={handleRestore}
              title={s.restoreFromTrash}
            >
              <RotateCcw size={15} />
            </button>
          ) : null}

          <button
            type="button"
            className="ov-icon-btn w-7 h-7 text-[var(--danger)]"
            onClick={() => setConfirmDelete(true)}
            title={item.deletedAt ? s.deletePermanently : s.moveToTrash}
          >
            <Trash2 size={15} />
          </button>

          <button type="button" className="ov-icon-btn w-7 h-7" onClick={onClose} title={s.close}>
            <X size={16} />
          </button>
        </div>

        {/* Metadata inline editor */}
        {editing ? (
          <form
            onSubmit={handleSaveMetadata}
            className="p-3 bg-[var(--surface-subtle)] border-b border-[var(--border)] flex flex-col gap-2 shrink-0"
          >
            <div className="grid grid-cols-3 gap-2">
              <input
                type="text"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder={s.isVi ? "Tên hiển thị" : "Title"}
                className="ov-input text-[12.5px] py-1.5"
                required
              />
              <select
                value={category}
                onChange={(e) => setCategory(e.target.value as SafeDocumentCategory)}
                className="ov-input text-[12.5px] py-1.5"
              >
                {CATEGORIES.map((cat) => (
                  <option key={cat.value} value={cat.value}>
                    {s.isVi ? cat.vi : cat.en}
                  </option>
                ))}
              </select>
              <select
                value={folderName}
                onChange={(e) => setFolderName(e.target.value)}
                className="ov-input text-[12.5px] py-1.5"
                aria-label={s.folderLabel}
              >
                <option value="">{s.noFolder}</option>
                {Array.from(
                  new Set([
                    ...folders,
                    ...(folderName.trim() ? [folderName.trim()] : []),
                  ]),
                )
                  .sort((a, b) => a.localeCompare(b))
                  .map((fname) => (
                    <option key={fname} value={fname}>
                      {fname}
                    </option>
                  ))}
              </select>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <input
                type="text"
                value={expiresAt}
                onChange={(e) => setExpiresAt(e.target.value)}
                placeholder={s.isVi ? "HSD (YYYY-MM-DD)" : "Expiry (YYYY-MM-DD)"}
                className="ov-input text-[12.5px] py-1.5"
              />
              <input
                type="text"
                value={notes}
                onChange={(e) => setNotes(e.target.value)}
                placeholder={s.notesPlaceholder}
                className="ov-input text-[12.5px] py-1.5"
              />
            </div>
            <div className="flex justify-end gap-1.5">
              <button
                type="button"
                onClick={() => setEditing(false)}
                className="ov-btn-ghost px-2.5 py-1 text-[12px]"
              >
                {s.cancel}
              </button>
              <button
                type="submit"
                disabled={saving}
                className="ov-btn-primary px-3 py-1 text-[12px]"
              >
                {saving ? s.saving : s.save}
              </button>
            </div>
          </form>
        ) : null}

        {/* Decrypted Content Viewport */}
        <div className="ov-vp-viewer-stage flex-1 min-h-0 flex items-center justify-center overflow-auto p-2">
          {loading ? (
            <div className="flex flex-col items-center gap-2 text-[var(--text-secondary)]">
              <Loader2 size={24} className="animate-spin text-[var(--accent)]" />
              <span className="text-[12.5px]">
                {s.isVi ? "Đang mở tài liệu..." : "Opening document..."}
              </span>
            </div>
          ) : error ? (
            <div className="text-[13px] text-[var(--danger)] text-center px-4">{error}</div>
          ) : isTextNote && textContent !== null ? (
            <pre className="ov-vp-note-pre">{textContent}</pre>
          ) : objectUrl && isPdf ? (
            <iframe
              src={objectUrl}
              title={item.metadata.title}
              sandbox=""
              className="w-full h-full border-0 rounded-[8px] bg-white"
            />
          ) : objectUrl && isPreviewableImage && !imgLoadError ? (
            <img
              src={objectUrl}
              alt={item.metadata.title}
              style={{ transform: `scale(${zoom})`, transformOrigin: "center" }}
              className="max-w-full max-h-full object-contain rounded-[6px] transition-transform duration-150"
              onError={() => setImgLoadError(true)}
            />
          ) : objectUrl ? (
            <div className="flex flex-col items-center gap-3 text-center px-4">
              <FileWarning size={32} className="text-[var(--warning)]" />
              <div className="text-[13px] text-[var(--text-secondary)] max-w-[320px]">
                {s.isVi
                  ? "Trình duyệt không hỗ trợ xem trực tiếp định dạng ảnh/tệp này. Bạn có thể xuất bản giải mã để mở trên máy."
                  : "This image or file format cannot be rendered directly in the popup. You can export the decrypted file instead."}
              </div>
              <button
                type="button"
                onClick={() => setConfirmExport(true)}
                className="ov-btn-primary px-4 py-2 text-[12.5px] inline-flex items-center gap-1.5"
              >
                <Download size={14} />
                <span>{s.isVi ? "Xuất bản giải mã" : "Export Decrypted Copy"}</span>
              </button>
            </div>
          ) : null}
        </div>

        {/* Notes / Expiry Footer */}
        {item.metadata.expiresAt || item.metadata.notes ? (
          <div className="px-3.5 py-2 border-t border-[var(--border)] bg-[var(--surface-subtle)] text-[12px] text-[var(--text-secondary)] flex flex-wrap items-center gap-x-4 gap-y-1 shrink-0">
            {item.metadata.expiresAt ? (
              <span className="font-semibold text-[var(--accent)]">
                {s.isVi ? "Hết hạn:" : "Expires:"} {item.metadata.expiresAt}
              </span>
            ) : null}
            {item.metadata.notes ? <span className="truncate">{item.metadata.notes}</span> : null}
          </div>
        ) : null}
      </div>

      <ConfirmDialog
        open={confirmExport}
        title={s.isVi ? "Xuất bản sao không mã hóa?" : "Export Unencrypted Copy?"}
        description={
          s.isVi
            ? "Tệp tải xuống sẽ ở dạng văn bản/ảnh gốc không được mã hóa bởi Vault+. Hãy xóa sau khi sử dụng."
            : "The downloaded copy is unencrypted outside Vault+. Delete it once finished."
        }
        confirmLabel={s.isVi ? "Xuất tệp" : "Export"}
        cancelLabel={s.cancel}
        destructive={false}
        onConfirm={handleExportConfirmed}
        onCancel={() => setConfirmExport(false)}
      />

      <ConfirmDialog
        open={confirmDelete}
        title={item.deletedAt ? s.deletePermTitle : s.moveTrashTitle}
        description={
          item.deletedAt
            ? s.isVi
              ? "Tệp mã hóa trên máy chủ sẽ bị xóa vĩnh viễn."
              : "The encrypted file will be permanently deleted."
            : s.isVi
              ? "Chuyển tài liệu vào Thùng rác Vault+ (tự xóa sau 30 ngày)."
              : "Move document to Vault+ Trash (auto-purged after 30 days)."
        }
        confirmLabel={item.deletedAt ? s.deletePermanently : s.moveToTrash}
        cancelLabel={s.cancel}
        destructive
        onConfirm={() => void handleDeleteConfirmed()}
        onCancel={() => setConfirmDelete(false)}
      />
    </div>
  );
}
