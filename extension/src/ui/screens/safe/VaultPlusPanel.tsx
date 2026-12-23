import {
  SAFE_COOLDOWN_AFTER_FAILS,
  SAFE_MAX_FILE_BYTES,
  SAFE_MAX_TOTAL_FAILS,
  SAFE_PIN_LENGTH,
  base64ToBytes,
  bytesToBase64,
  encryptSafeFileBinary,
  sha256HexBytes,
  zeroize,
  type SafeDocumentCategory,
} from "@openvault/crypto-core";
import {
  AlertTriangle,
  ArrowLeft,
  ArrowRight,
  Check,
  ChevronRight,
  Copy,
  Database,
  Download,
  Edit3,
  Eye,
  EyeOff,
  FileText,
  Folder,
  FolderInput,
  FolderPlus,
  History,
  Image as ImageIcon,
  Info,
  KeyRound,
  LayoutGrid,
  LayoutList,
  Loader2,
  Lock,
  MoreVertical,
  Plus,
  RefreshCw,
  RotateCcw,
  Search,
  Settings,
  ShieldAlert,
  ShieldCheck,
  Star,
  StickyNote,
  Trash2,
  Upload,
  X,
} from "../../components/twotone.js";
import { Fragment, useCallback, useEffect, useId, useMemo, useRef, useState } from "react";
import { LOCAL_KEYS } from "../../../shared/constants.js";
import { formatLocalTimestamp, getStrings, type AppLanguage } from "../../../shared/i18n.js";
import {
  createSafeRasterPreviewUrl,
  isSafeRasterImageMimeType,
} from "../../../shared/media.js";
import type {
  DecryptedSafeItem,
  SafeDownloadBlobResult,
  SafePrepareUploadResult,
  SafeStatusResponse,
} from "../../../shared/safe-types.js";
import { sendBg } from "../../components/bridge.js";
import { ConfirmDialog } from "../../components/ConfirmDialog.js";
import { VaultPlusLogo } from "../../components/OpenVaultLogo.js";
import { SafePreviewModal } from "./SafePreviewModal.js";

interface VaultPlusPanelProps {
  language: AppLanguage;
  onClose: () => void;
  onLock?: () => void;
  onToast: (msg: string, kind?: "success" | "error") => void;
}

type FilterTab = "all" | "favorites" | SafeDocumentCategory | "trash";
type SafeSortMode = "NAME_ASC" | "NAME_DESC" | "DATE_DESC" | "DATE_ASC" | "SIZE_DESC";
type SafeViewMode = "list" | "grid";
type AddMode = "pdf" | "image" | "note" | "folder";
interface AddFileEntry {
  id: string;
  file: File;
  previewUrl: string | null;
}
const SAFE_QUOTA_BYTES = 10 * 1024 * 1024 * 1024;

const DOC_CATEGORIES: { id: SafeDocumentCategory; en: string; vi: string }[] = [
  { id: "id_card", en: "ID Card", vi: "CCCD" },
  { id: "passport", en: "Passport", vi: "Hộ chiếu" },
  { id: "driver_license", en: "Driver's License", vi: "Bằng lái" },
  { id: "medical", en: "Medical", vi: "Y tế" },
  { id: "financial", en: "Financial", vi: "Tài chính" },
  { id: "photo", en: "Photos", vi: "Ảnh" },
  { id: "other", en: "Other", vi: "Khác" },
];

async function generateImageThumbnail(file: File): Promise<Uint8Array | null> {
  if (!isSafeRasterImageMimeType(file.type)) return null;
  let bitmap: ImageBitmap | null = null;
  try {
    bitmap = await createImageBitmap(file);
    const maxDim = 240;
    const scale = Math.min(1, maxDim / Math.max(bitmap.width, bitmap.height, 1));
    const w = Math.max(1, Math.round(bitmap.width * scale));
    const h = Math.max(1, Math.round(bitmap.height * scale));
    const canvas = document.createElement("canvas");
    canvas.width = w;
    canvas.height = h;
    const ctx = canvas.getContext("2d");
    if (!ctx) return null;
    ctx.fillStyle = "#ffffff";
    ctx.fillRect(0, 0, w, h);
    ctx.drawImage(bitmap, 0, 0, w, h);
    const blob = await new Promise<Blob | null>((r) => canvas.toBlob(r, "image/jpeg", 0.76));
    if (!blob) return null;
    return new Uint8Array(await blob.arrayBuffer());
  } catch {
    return null;
  } finally {
    bitmap?.close();
  }
}

function formatSize(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  const kb = bytes / 1024;
  if (kb < 1024) return `${kb.toFixed(1)} KB`;
  const mb = kb / 1024;
  if (mb < 1024) return `${mb.toFixed(mb >= 100 ? 0 : 1)} MB`;
  return `${(mb / 1024).toFixed(2)} GB`;
}

function formatSafeDate(value: string | undefined, language: AppLanguage): string {
  if (!value) return "";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "";
  return date.toLocaleDateString(language === "vi" ? "vi-VN" : "en-US", {
    day: "numeric",
    month: "short",
  });
}

/**
 * Isolated 1-second timer so parent VaultPlusPanel (and open SafePreviewModal!) never re-render every second.
 */
function SafeCountdownBadge({
  expiresAtMs,
  onExpired,
}: {
  expiresAtMs: number | null;
  onExpired: () => void;
}) {
  const [remSec, setRemSec] = useState(() =>
    expiresAtMs ? Math.max(0, Math.ceil((expiresAtMs - Date.now()) / 1000)) : 0,
  );
  const onExpiredRef = useRef(onExpired);
  onExpiredRef.current = onExpired;

  useEffect(() => {
    if (!expiresAtMs) {
      setRemSec(0);
      return;
    }
    const tick = () => {
      const next = Math.max(0, Math.ceil((expiresAtMs - Date.now()) / 1000));
      setRemSec(next);
      if (next <= 0) {
        onExpiredRef.current();
      }
    };
    tick();
    const id = window.setInterval(tick, 1000);
    return () => window.clearInterval(id);
  }, [expiresAtMs]);

  if (!expiresAtMs) return null;
  return (
    <span className="font-mono-code tabular-nums">
      {Math.floor(remSec / 60)}:{String(remSec % 60).padStart(2, "0")}
    </span>
  );
}

/**
 * Isolated 1-second cooldown countdown timer when locked for 15 minutes.
 */
function SafeCooldownTimer({
  lockedUntilMs,
  onExpired,
}: {
  lockedUntilMs: number;
  onExpired: () => void;
}) {
  const [remSec, setRemSec] = useState(() =>
    Math.max(0, Math.ceil((lockedUntilMs - Date.now()) / 1000)),
  );
  const onExpiredRef = useRef(onExpired);
  onExpiredRef.current = onExpired;

  useEffect(() => {
    const tick = () => {
      const next = Math.max(0, Math.ceil((lockedUntilMs - Date.now()) / 1000));
      setRemSec(next);
      if (next <= 0) {
        onExpiredRef.current();
      }
    };
    tick();
    const id = window.setInterval(tick, 1000);
    return () => window.clearInterval(id);
  }, [lockedUntilMs]);

  return (
    <div className="font-mono-code text-[28px] font-bold text-[var(--warning)] tabular-nums">
      {String(Math.floor(remSec / 60)).padStart(2, "0")}:{String(remSec % 60).padStart(2, "0")}
    </div>
  );
}

export function VaultPlusPanel({ language, onClose, onLock, onToast }: VaultPlusPanelProps) {
  const s = getStrings(language);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [status, setStatus] = useState<SafeStatusResponse>({
    initialized: false,
    unlocked: false,
    autoLockMinutes: 3,
    unlockedExpiresAtMs: null,
    failedAttempts: 0,
    lockedUntilMs: null,
    recoveryRequired: false,
    usedBytes: 0,
    itemCount: 0,
    maxFileBytes: SAFE_MAX_FILE_BYTES,
    hasRecoveryConfig: false,
    credentialType: null,
    hasMasterWrapper: false,
    hasPinWrapper: false,
    needsMasterMigration: false,
  });
  const [items, setItems] = useState<DecryptedSafeItem[]>([]);
  const [customFolders, setCustomFolders] = useState<string[]>([]);
  const [recoverySheetKey, setRecoverySheetKey] = useState<string | null>(null);
  const [recoveryConfirmed, setRecoveryConfirmed] = useState(false);

  // Setup state
  const [setupPin, setSetupPin] = useState("");
  const [setupConfirm, setSetupConfirm] = useState("");
  const [setupMasterPw, setSetupMasterPw] = useState("");
  const [migrationMasterPw, setMigrationMasterPw] = useState("");
  const [migrationBusy, setMigrationBusy] = useState(false);
  const [migrationErr, setMigrationErr] = useState<string | null>(null);
  const [setupBusy, setSetupBusy] = useState(false);
  const [setupErr, setSetupErr] = useState<string | null>(null);

  // Unlock state
  const [pin, setPin] = useState("");
  const [pinFocused, setPinFocused] = useState(false);
  const [unlockBusy, setUnlockBusy] = useState(false);
  const [unlockErr, setUnlockErr] = useState<string | null>(null);
  const [shakeKey, setShakeKey] = useState(0);
  // Unlock kind comes from server metadata, never from this platform:
  // a passphrase-created safe must not get a fake PIN/master tab, and
  // an unknown legacy safe offers both real kinds.
  const [unlockMode, setUnlockMode] = useState<"pin" | "passphrase" | "recovery">("pin");
  const [passphrase, setPassphrase] = useState("");
  const [showMasterPw, setShowMasterPw] = useState(false);
  const pinInputRef = useRef<HTMLInputElement>(null);
  const pinInputId = useId();

  // Recovery / Wipe modal states
  const [recoverKeyInput, setRecoverKeyInput] = useState("");
  const [recoverMasterPw, setRecoverMasterPw] = useState("");
  const [recoverNewPin, setRecoverNewPin] = useState("");
  const [recoverConfirmPin, setRecoverConfirmPin] = useState("");
  const [recoverRotate, setRecoverRotate] = useState(false);
  const [recoverBusy, setRecoverBusy] = useState(false);
  const [recoverErr, setRecoverErr] = useState<string | null>(null);

  const [showWipeModal, setShowWipeModal] = useState(false);
  const [wipeMasterPw, setWipeMasterPw] = useState("");
  const [wipeBusy, setWipeBusy] = useState(false);
  const [wipeErr, setWipeErr] = useState<string | null>(null);

  // Unlocked workspace states
  const [filterTab, setFilterTab] = useState<FilterTab>("all");
  const [activeFolder, setActiveFolder] = useState<string | null>(null);
  const [searchQuery, setSearchQuery] = useState("");
  const [viewMode, setViewMode] = useState<SafeViewMode>("list");
  const [sortMode, setSortMode] = useState<SafeSortMode>("DATE_DESC");

  const [showSettings, setShowSettings] = useState(false);
  const [changeCurPin, setChangeCurPin] = useState("");
  const [changeNewPin, setChangeNewPin] = useState("");
  const [changeConfPin, setChangeConfPin] = useState("");
  const [changeMasterPw, setChangeMasterPw] = useState("");
  const [changeBusy, setChangeBusy] = useState(false);
  const [showChangePinModal, setShowChangePinModal] = useState(false);
  const [showRecoveryKeyModal, setShowRecoveryKeyModal] = useState(false);
  const [regenCurPin, setRegenCurPin] = useState("");
  const [regenMasterPw, setRegenMasterPw] = useState("");
  const [regenBusy, setRegenBusy] = useState(false);
  const [regenErr, setRegenErr] = useState<string | null>(null);
  const [wipeTyped, setWipeTyped] = useState("");

  // Folder modals
  const [showCreateFolder, setShowCreateFolder] = useState(false);
  const [newFolderName, setNewFolderName] = useState("");
  const [renamingFolder, setRenamingFolder] = useState<string | null>(null);
  const [renameFolderInput, setRenameFolderInput] = useState("");
  const [deletingFolder, setDeletingFolder] = useState<string | null>(null);
  const [folderBusy, setFolderBusy] = useState(false);
  const [openFolderMenu, setOpenFolderMenu] = useState<string | null>(null);

  // Item context menu & action sheets
  const [openItemMenuId, setOpenItemMenuId] = useState<string | null>(null);
  const [editingItem, setEditingItem] = useState<DecryptedSafeItem | null>(null);
  const [editTitle, setEditTitle] = useState("");
  const [editCategory, setEditCategory] = useState<SafeDocumentCategory>("id_card");
  const [editFolderName, setEditFolderName] = useState("");
  const [editExpiresAt, setEditExpiresAt] = useState("");
  const [editNotes, setEditNotes] = useState("");
  const [editBusy, setEditBusy] = useState(false);

  const [movingItem, setMovingItem] = useState<DecryptedSafeItem | null>(null);
  const [moveInlineNewFolder, setMoveInlineNewFolder] = useState("");
  const [notesModalItem, setNotesModalItem] = useState<DecryptedSafeItem | null>(null);
  const [notesDraft, setNotesDraft] = useState("");
  const [detailsModalItem, setDetailsModalItem] = useState<DecryptedSafeItem | null>(null);
  const [deletingItem, setDeletingItem] = useState<DecryptedSafeItem | null>(null);

  // Add-to-Vault+ page state. Drafts live in memory only and are cleared
  // (object URLs revoked, text dropped) on cancel, success, lock, unmount.
  const fileInputRef = useRef<HTMLInputElement>(null);
  const cameraInputRef = useRef<HTMLInputElement>(null);
  const [showAdd, setShowAdd] = useState(false);
  const [addMode, setAddMode] = useState<AddMode>("pdf");
  const [addMulti, setAddMulti] = useState(false);
  const [addFiles, setAddFiles] = useState<AddFileEntry[]>([]);
  const addFilesRef = useRef<AddFileEntry[]>([]);
  addFilesRef.current = addFiles;
  const addDraftGenerationRef = useRef(0);
  const [noteText, setNoteText] = useState("");
  const [uploadTitle, setUploadTitle] = useState("");
  const [uploadCategory, setUploadCategory] = useState<SafeDocumentCategory>("id_card");
  const [uploadFolder, setUploadFolder] = useState("");
  const [uploadInlineFolder, setUploadInlineFolder] = useState("");
  const [showUploadInlineFolder, setShowUploadInlineFolder] = useState(false);
  const [uploadExpires, setUploadExpires] = useState("");
  const [uploadNotes, setUploadNotes] = useState("");
  const [uploadFavourite, setUploadFavourite] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [uploadStage, setUploadStage] = useState<string | null>(null);
  const [uploadStep, setUploadStep] = useState(0);
  const [addError, setAddError] = useState<string | null>(null);
  const [dragOver, setDragOver] = useState(false);
  const dragDepthRef = useRef(0);
  const maxFileBytes = status.maxFileBytes || SAFE_MAX_FILE_BYTES;

  // Thumbnails & Preview
  const [thumbUrls, setThumbUrls] = useState<Record<string, string>>({});
  const thumbUrlsRef = useRef<Record<string, string>>({});
  const [previewItemId, setPreviewItemId] = useState<string | null>(null);

  // Load persisted View & Sort preferences
  useEffect(() => {
    void chrome.storage?.local
      ?.get(LOCAL_KEYS.SAFE_UI_PREFS)
      .then((res) => {
        const prefs = res?.[LOCAL_KEYS.SAFE_UI_PREFS] as
          | { viewMode?: SafeViewMode; sortMode?: SafeSortMode }
          | undefined;
        if (prefs?.viewMode === "list" || prefs?.viewMode === "grid") {
          setViewMode(prefs.viewMode);
        }
        if (prefs?.sortMode) {
          setSortMode(prefs.sortMode);
        }
      })
      .catch(() => undefined);
  }, []);

  const persistUiPrefs = useCallback((nextView: SafeViewMode, nextSort: SafeSortMode) => {
    void chrome.storage?.local
      ?.set({ [LOCAL_KEYS.SAFE_UI_PREFS]: { viewMode: nextView, sortMode: nextSort } })
      .catch(() => undefined);
  }, []);

  const revokeAllThumbs = useCallback(() => {
    for (const url of Object.values(thumbUrlsRef.current)) {
      URL.revokeObjectURL(url);
    }
    thumbUrlsRef.current = {};
    setThumbUrls({});
  }, []);

  const loadFolders = useCallback(async () => {
    try {
      const list = await sendBg<string[]>({ type: "SAFE_LIST_FOLDERS" });
      setCustomFolders(Array.isArray(list) ? list : []);
    } catch {
      // Ignore transient error
    }
  }, []);

  const loadItems = useCallback(async () => {
    const [list] = await Promise.all([
      sendBg<DecryptedSafeItem[]>({ type: "SAFE_LIST_ITEMS" }),
      loadFolders(),
    ]);
    setItems(list);
  }, [loadFolders]);

  const loadStatus = useCallback(
    async (forceSync = true) => {
      try {
        setLoadError(null);
        const st = await sendBg<SafeStatusResponse>({ type: "SAFE_GET_STATUS", forceSync });
        setStatus(st);
        if (st.unlocked) {
          await loadItems();
        } else {
          setItems([]);
          setPreviewItemId(null);
          revokeAllThumbs();
        }
      } catch (err) {
        const msg = err instanceof Error ? err.message : "Failed to load Vault+";
        setLoadError(msg);
        onToast(msg, "error");
      } finally {
        setLoading(false);
      }
    },
    [loadItems, onToast, revokeAllThumbs],
  );

  useEffect(() => {
    void loadStatus(true);
    return () => revokeAllThumbs();
  }, [loadStatus, revokeAllThumbs]);

  // Close menus on outside click
  useEffect(() => {
    if (!openItemMenuId && !openFolderMenu) return;
    const onDown = () => {
      setOpenItemMenuId(null);
      setOpenFolderMenu(null);
    };
    window.addEventListener("pointerdown", onDown);
    return () => window.removeEventListener("pointerdown", onDown);
  }, [openItemMenuId, openFolderMenu]);

  // Load decrypted thumbnails in-memory
  useEffect(() => {
    if (!status.unlocked || items.length === 0) return;
    const toLoad = items.filter(
      (i) => i.hasThumbnail && i.metadata.thumbKeyB64 && !thumbUrlsRef.current[i.id],
    );
    if (toLoad.length === 0) return;

    let cancelled = false;
    void (async () => {
      try {
        // M-EX-3: thumbnails are downloaded AND decrypted by the background —
        // the popup only receives plaintext bytes, never an access token.
        for (const item of toLoad) {
          if (cancelled || !item.metadata.thumbKeyB64) break;
          try {
            const downloaded = await sendBg<SafeDownloadBlobResult>({
              type: "SAFE_DOWNLOAD_BLOB",
              id: item.id,
              kind: "thumbnail",
            });
            const plain = base64ToBytes(downloaded.dataB64);
            const url = URL.createObjectURL(new Blob([plain], { type: "image/jpeg" }));
            zeroize(plain);
            if (!cancelled) {
              thumbUrlsRef.current[item.id] = url;
              setThumbUrls((prev) => ({ ...prev, [item.id]: url }));
            } else {
              URL.revokeObjectURL(url);
            }
          } catch {
            // Fallback to category icon
          }
        }
      } catch {
        // Ignore transient lock/network error
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [items, status.unlocked]);

  useEffect(() => {
    if (status.initialized && !status.unlocked && status.recoveryRequired) {
      setUnlockMode("recovery");
    }
  }, [status.initialized, status.unlocked, status.recoveryRequired]);

  const handleClosePreview = useCallback(() => setPreviewItemId(null), []);
  const handleSafeLockedFromModal = useCallback(() => {
    void loadStatus(false);
  }, [loadStatus]);

  const handleSetupSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!/^\d{6}$/.test(setupPin)) {
      setSetupErr(s.isVi ? "Mã PIN phải gồm đúng 6 chữ số." : "PIN must be 6 numeric digits.");
      return;
    }
    if (setupPin !== setupConfirm) {
      setSetupErr(s.isVi ? "Hai mã PIN không khớp." : "PINs do not match.");
      return;
    }
    if (setupMasterPw.length < 8) {
      setSetupErr(s.isVi ? "Nhập mật khẩu chính để bật mở Vault+ trên Android." : "Enter your master password to enable Vault+ on Android.");
      return;
    }
    setSetupBusy(true);
    setSetupErr(null);
    try {
      const res = await sendBg<{ recoveryKey: string; status: SafeStatusResponse }>({
        type: "SAFE_SETUP",
        pin: setupPin,
        masterPassword: setupMasterPw,
      });
      setSetupPin("");
      setSetupConfirm("");
      setSetupMasterPw("");
      setStatus(res.status);
      setRecoveryConfirmed(false);
      setRecoverySheetKey(res.recoveryKey);
    } catch (err) {
      setSetupErr(err instanceof Error ? err.message : "Setup failed");
    } finally {
      setSetupBusy(false);
    }
  };

  const handleAddMasterWrapper = async (e: React.FormEvent) => {
    e.preventDefault();
    if (migrationBusy || migrationMasterPw.length < 8) return;
    setMigrationBusy(true);
    setMigrationErr(null);
    try {
      const nextStatus = await sendBg<SafeStatusResponse>({
        type: "SAFE_ADD_MASTER_WRAPPER",
        masterPassword: migrationMasterPw,
      });
      setMigrationMasterPw("");
      setStatus(nextStatus);
      onToast(
        s.isVi
          ? "Đã bật mở Vault+ bằng mật khẩu chính trên Android!"
          : "Master-password unlock enabled for Android!",
        "success",
      );
    } catch (err) {
      setMigrationErr(err instanceof Error ? err.message : "Failed");
    } finally {
      setMigrationBusy(false);
    }
  };

  const handleRemovePin = async () => {
    const masterPassword = window.prompt(
      s.isVi
        ? "Nhập mật khẩu chính để xóa mã PIN Vault+ trên Extension:"
        : "Enter your master password to remove the Vault+ PIN:",
    );
    if (!masterPassword) return;
    try {
      const nextStatus = await sendBg<SafeStatusResponse>({
        type: "SAFE_REMOVE_PIN",
        masterPassword,
      });
      setStatus(nextStatus);
      onToast(s.isVi ? "Đã xóa mã PIN Vault+." : "Vault+ PIN removed.", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    }
  };

  const submitUnlockPin = useCallback(
    async (candidate: string) => {
      if (unlockBusy || !/^\d{6}$/.test(candidate)) return;
      setUnlockBusy(true);
      setUnlockErr(null);
      try {
        const nextStatus = await sendBg<SafeStatusResponse>({
          type: "SAFE_UNLOCK_CREDENTIAL",
          secret: candidate,
          credentialType: "pin",
        });
        setPin("");
        setStatus(nextStatus);
        await loadItems();
      } catch (err) {
        setPin("");
        setShakeKey((k) => k + 1);
        setUnlockErr(err instanceof Error ? err.message : "Incorrect PIN");
        await loadStatus(false);
        window.requestAnimationFrame(() => pinInputRef.current?.focus());
      } finally {
        setUnlockBusy(false);
      }
    },
    [loadItems, loadStatus, unlockBusy],
  );

  const submitUnlockPassphrase = async (e: React.FormEvent) => {
    e.preventDefault();
    if (unlockBusy || passphrase.length < 8) return;
    setUnlockBusy(true);
    setUnlockErr(null);
    try {
      const nextStatus = await sendBg<SafeStatusResponse>({
        type: "SAFE_UNLOCK_CREDENTIAL",
        secret: passphrase,
        credentialType: "passphrase",
      });
      setPassphrase("");
      setStatus(nextStatus);
      await loadItems();
    } catch (err) {
      setPassphrase("");
      setShakeKey((k) => k + 1);
      setUnlockErr(err instanceof Error ? err.message : "Incorrect master password");
      await loadStatus(false);
    } finally {
      setUnlockBusy(false);
    }
  };

  const handleRecoverSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!/^\d{6}$/.test(recoverNewPin) || recoverNewPin !== recoverConfirmPin) {
      setRecoverErr(
        s.isVi ? "Mã PIN mới phải là 6 chữ số và khớp nhau." : "New 6-digit PINs must match.",
      );
      return;
    }
    if (!recoverMasterPw) {
      setRecoverErr(
        s.isVi ? "Vui lòng nhập mật khẩu chính để xác thực." : "Enter your master password to confirm.",
      );
      return;
    }
    setRecoverBusy(true);
    setRecoverErr(null);
    try {
      const res = await sendBg<{ recoveryKey: string | null; status: SafeStatusResponse }>({
        type: "SAFE_RECOVER",
        recoveryKey: recoverKeyInput,
        newPin: recoverNewPin,
        rotateRecoveryKey: recoverRotate,
        masterPassword: recoverMasterPw,
      });
      setUnlockMode("pin");
      setRecoverKeyInput("");
      setRecoverMasterPw("");
      setRecoverNewPin("");
      setRecoverConfirmPin("");
      setStatus(res.status);
      if (res.recoveryKey) {
        setRecoveryConfirmed(false);
        setRecoverySheetKey(res.recoveryKey);
      } else {
        onToast(s.isVi ? "Đã khôi phục và mở khóa Vault+!" : "Vault+ recovered!", "success");
      }
      await loadItems();
    } catch (err) {
      setRecoverErr(err instanceof Error ? err.message : "Recovery failed");
    } finally {
      setRecoverBusy(false);
    }
  };

  const handleWipeSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!wipeMasterPw || wipeBusy || wipeTyped.trim() !== "XOA VAULT+") return;
    setWipeBusy(true);
    setWipeErr(null);
    try {
      await sendBg({ type: "SAFE_RESET", masterPassword: wipeMasterPw });
      setShowWipeModal(false);
      setWipeMasterPw("");
      setWipeTyped("");
      setShowSettings(false);
      setActiveFolder(null);
      revokeAllThumbs();
      setItems([]);
      setCustomFolders([]);
      await loadStatus(true);
      onToast(s.isVi ? "Đã xóa toàn bộ dữ liệu Vault+." : "Vault+ data wiped.", "success");
    } catch (err) {
      setWipeErr(err instanceof Error ? err.message : "Reset failed");
    } finally {
      setWipeBusy(false);
    }
  };

  // Derive all folders (merged local custom folders + folderName from active decrypted items)
  const { allFolders, folderCounts } = useMemo(() => {
    const counts = new Map<string, number>();
    const canonical = new Map<string, string>();
    for (const f of customFolders) {
      const clean = f.trim();
      if (!clean) continue;
      if (!canonical.has(clean.toLowerCase())) {
        canonical.set(clean.toLowerCase(), clean);
      }
    }
    for (const item of items) {
      if (item.deletedAt) continue;
      const fn = item.metadata.folderName?.trim();
      if (!fn) continue;
      const key = fn.toLowerCase();
      if (!canonical.has(key)) canonical.set(key, fn);
      counts.set(key, (counts.get(key) ?? 0) + 1);
    }
    const sorted = Array.from(canonical.values()).sort((a, b) => a.localeCompare(b));
    return { allFolders: sorted, folderCounts: counts };
  }, [customFolders, items]);

  const clearAddDraft = useCallback(() => {
    addDraftGenerationRef.current += 1;
    for (const entry of addFilesRef.current) {
      if (entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
    }
    addFilesRef.current = [];
    setAddFiles([]);
    setNoteText("");
    setUploadTitle("");
    setUploadNotes("");
    setUploadExpires("");
    setUploadInlineFolder("");
    setShowUploadInlineFolder(false);
    setUploadFavourite(false);
    setAddError(null);
    setUploadStage(null);
    setUploadStep(0);
    setAddMulti(false);
    setAddMode("pdf");
    setShowAdd(false);
  }, []);

  // RAM-only draft: revoke previews and drop text when the panel unmounts
  // or Vault+ locks underneath an open add page.
  useEffect(() => {
    return () => {
      addDraftGenerationRef.current += 1;
      for (const entry of addFilesRef.current) {
        if (entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
      }
      addFilesRef.current = [];
    };
  }, []);

  useEffect(() => {
    if (showAdd && !status.unlocked && !uploading) clearAddDraft();
  }, [showAdd, status.unlocked, uploading, clearAddDraft]);

  const openAdd = useCallback(
    (mode: AddMode = "pdf") => {
      addDraftGenerationRef.current += 1;
      for (const entry of addFilesRef.current) {
        if (entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
      }
      addFilesRef.current = [];
      setAddFiles([]);
      setNoteText("");
      setUploadTitle("");
      setUploadNotes("");
      setUploadExpires("");
      setUploadInlineFolder("");
      setShowUploadInlineFolder(false);
      setUploadFavourite(false);
      setAddError(null);
      setUploadStage(null);
      setUploadStep(0);
      setAddMulti(false);
      setAddMode(mode);
      setUploadCategory(mode === "image" ? "photo" : mode === "note" ? "other" : "id_card");
      setUploadFolder(activeFolder ?? "");
      setShowSettings(false);
      setShowAdd(true);
    },
    [activeFolder],
  );

  const switchAddMode = (mode: AddMode) => {
    if (uploading || mode === addMode) return;
    addDraftGenerationRef.current += 1;
    for (const entry of addFiles) {
      if (entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
    }
    setAddFiles([]);
    setNoteText("");
    setUploadTitle("");
    setAddError(null);
    setAddMode(mode);
    if (mode === "image") setUploadCategory("photo");
    if (mode === "note") setUploadCategory("other");
    if (mode === "pdf") setUploadCategory("id_card");
  };

  const setAddMultiMode = (multi: boolean) => {
    if (uploading) return;
    addDraftGenerationRef.current += 1;
    setAddMulti(multi);
    if (!multi && addFiles.length > 1) {
      for (const entry of addFiles.slice(1)) {
        if (entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
      }
      setAddFiles(addFiles.slice(0, 1));
    }
  };

  const removeAddFile = (id: string) => {
    if (uploading) return;
    addDraftGenerationRef.current += 1;
    const target = addFiles.find((entry) => entry.id === id);
    if (target?.previewUrl) URL.revokeObjectURL(target.previewUrl);
    setAddFiles(addFiles.filter((entry) => entry.id !== id));
  };

  const acceptAddFiles = async (incoming: File[]) => {
    if (uploading || incoming.length === 0) return;
    const generation = ++addDraftGenerationRef.current;
    const inferMode = (file: File): AddMode | null =>
      file.type === "application/pdf"
        ? "pdf"
        : file.type.startsWith("image/") && file.type !== "image/svg+xml"
          ? "image"
          : null;
    let mode = addMode;
    if (!showAdd) {
      const inferred = incoming[0] ? inferMode(incoming[0]) : null;
      if (!inferred) {
        onToast(
          s.isVi ? "Chỉ hỗ trợ tệp PDF hoặc ảnh." : "Only PDF or image files are supported.",
          "error",
        );
        return;
      }
      mode = inferred;
    }
    if (mode === "note" || mode === "folder") {
      setAddError(
        s.isVi
          ? "Chuyển sang Tài liệu PDF hoặc Ảnh giấy tờ để thêm tệp."
          : "Switch to PDF document or ID photo to add files.",
      );
      return;
    }
    const multi = showAdd ? addMulti : incoming.length > 1;
    const errors: string[] = [];
    const valid: AddFileEntry[] = [];
    for (const file of incoming) {
      const typeOk =
        mode === "pdf"
          ? file.type === "application/pdf"
          : file.type.startsWith("image/") && file.type !== "image/svg+xml";
      if (!typeOk) {
        errors.push(
          s.isVi
            ? `${file.name}: định dạng không khớp loại đã chọn.`
            : `${file.name}: format does not match the selected type.`,
        );
        continue;
      }
      if (file.size === 0 || file.size > maxFileBytes) {
        errors.push(
          s.isVi
            ? `${file.name}: vượt quá giới hạn ${formatSize(maxFileBytes)}/tệp.`
            : `${file.name}: exceeds the ${formatSize(maxFileBytes)} per-file limit.`,
        );
        continue;
      }
      const entry: AddFileEntry = {
        id: `${file.name}-${file.size}-${file.lastModified}-${valid.length}-${Date.now()}`,
        file,
        previewUrl: null,
      };
      valid.push(entry);
    }
    // Decode/re-encode previews before they enter state. The original file
    // bytes are never assigned to an <img> (CodeQL js/xss-through-dom).
    await Promise.all(
      valid.map(async (entry) => {
        entry.previewUrl = await createSafeRasterPreviewUrl(entry.file);
      }),
    );
    if (generation !== addDraftGenerationRef.current) {
      for (const entry of valid) {
        if (entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
      }
      return;
    }
    if (valid.length > 0) {
      if (!showAdd) {
        setAddMode(mode);
        setAddMulti(multi);
        setUploadCategory(mode === "image" ? "photo" : "id_card");
        setUploadFolder(activeFolder ?? "");
        setUploadTitle(multi ? "" : valid[0]!.file.name.replace(/\.[^.]+$/, ""));
        setNoteText("");
        setUploadNotes("");
        setUploadExpires("");
        setUploadFavourite(false);
        setShowUploadInlineFolder(false);
        setUploadInlineFolder("");
        setAddFiles(multi ? valid : valid.slice(0, 1));
        if (!multi) {
          for (const extra of valid.slice(1)) {
            if (extra.previewUrl) URL.revokeObjectURL(extra.previewUrl);
          }
        }
        setShowSettings(false);
        setShowAdd(true);
      } else if (multi) {
        setAddFiles([...addFiles, ...valid]);
      } else {
        for (const entry of addFiles) {
          if (entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
        }
        setAddFiles(valid.slice(0, 1));
        for (const extra of valid.slice(1)) {
          if (extra.previewUrl) URL.revokeObjectURL(extra.previewUrl);
        }
        setUploadTitle(valid[0]!.file.name.replace(/\.[^.]+$/, ""));
      }
    }
    setAddError(errors.length > 0 ? errors.join(" ") : null);
  };

  const handleAddSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (uploading) return;
    setAddError(null);

    if (addMode === "folder") {
      const clean = uploadTitle.trim();
      if (!clean) {
        setAddError(s.isVi ? "Nhập tên thư mục." : "Enter a folder name.");
        return;
      }
      if (allFolders.some((f) => f.toLowerCase() === clean.toLowerCase())) {
        setAddError(
          s.isVi ? `Thư mục "${clean}" đã có.` : `Folder "${clean}" already exists.`,
        );
        return;
      }
      setUploading(true);
      try {
        const updated = await sendBg<string[]>({ type: "SAFE_CREATE_FOLDER", name: clean });
        setCustomFolders(updated);
        clearAddDraft();
        setActiveFolder(clean);
        setFilterTab("all");
        onToast(s.isVi ? `Đã tạo thư mục "${clean}".` : `Created folder "${clean}".`, "success");
      } catch (err) {
        setAddError(err instanceof Error ? err.message : "Failed");
      } finally {
        setUploading(false);
      }
      return;
    }

    interface AddEntry {
      key: string;
      file: File | null;
      bytes: Uint8Array | null;
      fileName: string;
      mimeType: string;
      title: string;
      size: number;
    }
    const entries: AddEntry[] = [];
    if (addMode === "note") {
      const title = uploadTitle.trim();
      if (!title) {
        setAddError(s.isVi ? "Nhập tiêu đề ghi chú." : "Enter a note title.");
        return;
      }
      if (!noteText.trim()) {
        setAddError(s.isVi ? "Nhập nội dung ghi chú." : "Enter the note content.");
        return;
      }
      const bytes = new TextEncoder().encode(noteText);
      if (bytes.byteLength > maxFileBytes) {
        zeroize(bytes);
        setAddError(
          s.isVi
            ? `Ghi chú vượt quá giới hạn ${formatSize(maxFileBytes)}.`
            : `Note exceeds the ${formatSize(maxFileBytes)} limit.`,
        );
        return;
      }
      entries.push({
        key: "note",
        file: null,
        bytes,
        fileName: `${title.replace(/[\\/:*?"<>|]/g, "-")}.txt`,
        mimeType: "text/plain",
        title,
        size: bytes.byteLength,
      });
    } else {
      if (addFiles.length === 0) {
        setAddError(s.isVi ? "Chọn ít nhất một tệp." : "Choose at least one file.");
        return;
      }
      if (!addMulti && !uploadTitle.trim()) {
        setAddError(s.isVi ? "Nhập tên tài liệu." : "Enter a document name.");
        return;
      }
      for (const entry of addFiles) {
        const base = entry.file.name.replace(/\.[^.]+$/, "");
        entries.push({
          key: entry.id,
          file: entry.file,
          bytes: null,
          fileName: entry.file.name,
          mimeType: entry.file.type || "application/octet-stream",
          title: addMulti
            ? uploadTitle.trim()
              ? `${uploadTitle.trim()} - ${base}`
              : base
            : uploadTitle.trim() || base,
          size: entry.file.size,
        });
      }
    }

    if (uploadExpires.trim() && !/^\d{4}-\d{2}-\d{2}$/.test(uploadExpires.trim())) {
      setAddError(
        s.isVi ? "Ngày hết hạn theo dạng YYYY-MM-DD." : "Expiry must be YYYY-MM-DD.",
      );
      for (const entry of entries) if (entry.bytes) zeroize(entry.bytes);
      return;
    }
    const pendingBytes = entries.reduce((sum, entry) => sum + entry.size, 0);
    if (status.usedBytes + pendingBytes > SAFE_QUOTA_BYTES) {
      setAddError(
        s.isVi
          ? `Vượt quá dung lượng Vault+ 10 GB (đang dùng ${formatSize(status.usedBytes)}, thêm ${formatSize(pendingBytes)}).`
          : `Exceeds the 10 GB Vault+ quota (using ${formatSize(status.usedBytes)}, adding ${formatSize(pendingBytes)}).`,
      );
      for (const entry of entries) if (entry.bytes) zeroize(entry.bytes);
      return;
    }

    setUploading(true);
    const succeededKeys: string[] = [];
    const failures: string[] = [];
    let uploadedBytes = 0;
    try {
      let targetFolder = uploadFolder.trim();
      if (showUploadInlineFolder && uploadInlineFolder.trim()) {
        const wanted = uploadInlineFolder.trim();
        const existing = allFolders.find((f) => f.toLowerCase() === wanted.toLowerCase());
        if (existing) {
          targetFolder = existing;
        } else {
          const updated = await sendBg<string[]>({ type: "SAFE_CREATE_FOLDER", name: wanted });
          setCustomFolders(updated);
          targetFolder = wanted;
        }
      }

      for (const entry of entries) {
        let prep: SafePrepareUploadResult | null = null;
        let rawBytes: Uint8Array | null = null;
        try {
          if (entry.size > maxFileBytes) {
            throw new Error(
              s.isVi
                ? `vượt quá giới hạn ${formatSize(maxFileBytes)}/tệp`
                : `exceeds the ${formatSize(maxFileBytes)} per-file limit`,
            );
          }
          if (status.usedBytes + uploadedBytes + entry.size > SAFE_QUOTA_BYTES) {
            throw new Error(s.isVi ? "vượt quá dung lượng 10 GB" : "exceeds the 10 GB quota");
          }
          setUploadStep(1);
          setUploadStage(
            s.isVi ? `Đang chuẩn bị ${entry.fileName}...` : `Preparing ${entry.fileName}...`,
          );
          rawBytes = entry.bytes ?? new Uint8Array(await entry.file!.arrayBuffer());
          const sha256 = await sha256HexBytes(rawBytes);
          const thumbPlain = entry.file ? await generateImageThumbnail(entry.file) : null;
          prep = await sendBg<SafePrepareUploadResult>({
            type: "SAFE_PREPARE_UPLOAD",
            title: entry.title,
            fileName: entry.fileName,
            mimeType: entry.mimeType,
            category: uploadCategory,
            folderName: targetFolder || null,
            notes: uploadNotes.trim() || null,
            expiresAt: uploadExpires.trim() || null,
            originalSize: rawBytes.byteLength,
            originalSha256: sha256,
            hasThumb: Boolean(thumbPlain),
            favorite: uploadFavourite,
          });
          setUploadStep(2);
          setUploadStage(
            s.isVi ? `Đang mã hóa ${entry.fileName}...` : `Encrypting ${entry.fileName}...`,
          );
          const fileKey = base64ToBytes(prep.fileKeyB64);
          let ovsfBlob: Uint8Array;
          try {
            ovsfBlob = await encryptSafeFileBinary(rawBytes, fileKey, prep.itemId, "blob");
          } finally {
            zeroize(fileKey);
          }
          setUploadStep(3);
          setUploadStage(
            s.isVi ? `Đang đồng bộ ${entry.fileName}...` : `Syncing ${entry.fileName}...`,
          );
          try {
            // The background performs the upload with the Bearer token —
            // the UI never sees the token, it only hands over encrypted bytes.
            await sendBg({
              type: "SAFE_UPLOAD_BLOB",
              itemId: prep.itemId,
              kind: "blob",
              dataB64: bytesToBase64(ovsfBlob),
            });
          } finally {
            zeroize(ovsfBlob);
          }
          // Thumbnail is optional: its failure never rolls back the document.
          if (thumbPlain && prep.thumbKeyB64) {
            try {
              const tKey = base64ToBytes(prep.thumbKeyB64);
              try {
                const ovsfThumb = await encryptSafeFileBinary(
                  thumbPlain,
                  tKey,
                  prep.itemId,
                  "thumb",
                );
                try {
                  await sendBg({
                    type: "SAFE_UPLOAD_BLOB",
                    itemId: prep.itemId,
                    kind: "thumbnail",
                    dataB64: bytesToBase64(ovsfThumb),
                  });
                } finally {
                  zeroize(ovsfThumb);
                }
              } finally {
                zeroize(tKey);
              }
            } catch {
              // Optional thumbnail only.
            }
          }
          if (thumbPlain) zeroize(thumbPlain);
          succeededKeys.push(entry.key);
          uploadedBytes += entry.size;
        } catch (err) {
          if (prep) {
            // Roll back the prepared item so no orphan metadata/blob remains.
            await sendBg({
              type: "SAFE_DELETE_ITEM",
              id: prep.itemId,
              permanent: true,
            }).catch(() => undefined);
          }
          failures.push(
            `${entry.fileName}: ${err instanceof Error ? err.message : "Upload failed"}`,
          );
        } finally {
          if (rawBytes) zeroize(rawBytes);
        }
      }

      if (succeededKeys.length > 0) {
        const done = new Set(succeededKeys);
        for (const entry of addFilesRef.current) {
          if (done.has(entry.id) && entry.previewUrl) URL.revokeObjectURL(entry.previewUrl);
        }
        setAddFiles(addFilesRef.current.filter((entry) => !done.has(entry.id)));
        if (done.has("note")) setNoteText("");
        await loadStatus(true);
      }
      if (failures.length === 0) {
        clearAddDraft();
        onToast(
          s.isVi
            ? entries.length > 1
              ? `Đã mã hóa và lưu ${entries.length} mục vào Vault+!`
              : "Đã mã hóa và lưu vào Vault+!"
            : entries.length > 1
              ? `Encrypted & saved ${entries.length} items to Vault+!`
              : "Encrypted & saved to Vault+!",
          "success",
        );
      } else {
        const partial =
          succeededKeys.length > 0
            ? s.isVi
              ? `Đã lưu ${succeededKeys.length}/${entries.length} mục. Phần còn lại vẫn ở hàng đợi: `
              : `Saved ${succeededKeys.length}/${entries.length} items. The rest stay in the queue: `
            : "";
        setAddError(partial + failures.join(" "));
        onToast(
          succeededKeys.length > 0
            ? s.isVi
              ? `Đã lưu ${succeededKeys.length}/${entries.length} mục, còn lỗi cần xử lý.`
              : `Saved ${succeededKeys.length}/${entries.length} items; some failed.`
            : s.isVi
              ? "Chưa lưu được, hàng đợi vẫn được giữ."
              : "Nothing saved; the queue is kept.",
          "error",
        );
      }
    } catch (err) {
      for (const entry of entries) if (entry.bytes) zeroize(entry.bytes);
      setAddError(err instanceof Error ? err.message : "Upload failed");
    } finally {
      setUploading(false);
      setUploadStage(null);
      setUploadStep(0);
    }
  };

  const handleChangePin = async (e: React.FormEvent) => {
    e.preventDefault();
    const currentKind = status.hasPinWrapper
      ? "pin"
      : status.credentialType ?? (/^\d{6}$/.test(changeCurPin) ? "pin" : "passphrase");
    const currentOk =
      currentKind === "pin" ? /^\d{6}$/.test(changeCurPin) : changeCurPin.length >= 8;
    if (!currentOk || !/^\d{6}$/.test(changeNewPin) || changeNewPin !== changeConfPin) {
      onToast(
        s.isVi
          ? "Nhập đúng thông tin hiện tại và PIN mới 6 số khớp nhau."
          : "Enter your current credential and matching new 6-digit PINs.",
        "error",
      );
      return;
    }
    if (!changeMasterPw) {
      onToast(s.isVi ? "Vui lòng nhập mật khẩu chính để xác thực." : "Enter your master password to confirm.", "error");
      return;
    }
    setChangeBusy(true);
    try {
      await sendBg({
        type: "SAFE_CHANGE_PIN",
        currentPin: changeCurPin,
        newPin: changeNewPin,
        currentSecret: changeCurPin,
        currentCredentialType: currentKind,
        newSecret: changeNewPin,
        newCredentialType: "pin",
        masterPassword: changeMasterPw,
      });
      void loadStatus(false);
      setChangeCurPin("");
      setChangeNewPin("");
      setChangeConfPin("");
      setChangeMasterPw("");
      setShowChangePinModal(false);
      onToast(s.isVi ? "Đã đổi mã PIN Vault+!" : "Vault+ PIN updated!", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    } finally {
      setChangeBusy(false);
    }
  };

  const handleRegenerateRecoveryKey = async (e: React.FormEvent) => {
    e.preventDefault();
    if (regenBusy) return;
    if (!regenMasterPw) {
      setRegenErr(s.isVi ? "Nhập mật khẩu chính để xác thực." : "Enter your master password to confirm.");
      return;
    }
    setRegenBusy(true);
    setRegenErr(null);
    try {
      const res = await sendBg<{ updated: boolean; recoveryKey: string | null }>({
        type: "SAFE_REGENERATE_RECOVERY_KEY",
        masterPassword: regenMasterPw,
      });
      setRegenCurPin("");
      setRegenMasterPw("");
      setShowRecoveryKeyModal(false);
      if (res.recoveryKey) {
        setRecoveryConfirmed(false);
        setRecoverySheetKey(res.recoveryKey);
      }
      void loadStatus(false);
    } catch (err) {
      setRegenErr(err instanceof Error ? err.message : s.isVi ? "Không tạo được khóa mới." : "Could not create a new key.");
    } finally {
      setRegenBusy(false);
    }
  };

  const handleCreateFolderSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    const clean = newFolderName.trim();
    if (!clean || folderBusy) return;
    setFolderBusy(true);
    try {
      const updated = await sendBg<string[]>({ type: "SAFE_CREATE_FOLDER", name: clean });
      setCustomFolders(updated);
      setNewFolderName("");
      setShowCreateFolder(false);
      onToast(s.isVi ? `Đã tạo thư mục "${clean}".` : `Created folder "${clean}".`, "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    } finally {
      setFolderBusy(false);
    }
  };

  const handleRenameFolderSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!renamingFolder || !renameFolderInput.trim() || folderBusy) return;
    const oldName = renamingFolder;
    const newName = renameFolderInput.trim();
    setFolderBusy(true);
    try {
      const res = await sendBg<{ folders: string[]; updatedCount: number }>({
        type: "SAFE_RENAME_FOLDER",
        oldName,
        newName,
      });
      setCustomFolders(res.folders);
      if (activeFolder?.toLowerCase() === oldName.toLowerCase()) {
        setActiveFolder(newName);
      }
      setRenamingFolder(null);
      await loadItems();
      onToast(s.isVi ? `Đã đổi tên thành "${newName}".` : `Renamed to "${newName}".`, "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Rename failed", "error");
    } finally {
      setFolderBusy(false);
    }
  };

  const handleConfirmDeleteFolder = async () => {
    if (!deletingFolder || folderBusy) return;
    const target = deletingFolder;
    setFolderBusy(true);
    try {
      const res = await sendBg<{ folders: string[]; updatedCount: number }>({
        type: "SAFE_DELETE_FOLDER",
        name: target,
      });
      setCustomFolders(res.folders);
      if (activeFolder?.toLowerCase() === target.toLowerCase()) {
        setActiveFolder(null);
      }
      setDeletingFolder(null);
      await loadItems();
      onToast(
        s.isVi
          ? `Đã xóa thư mục "${target}". Các tệp đã được đưa về gốc.`
          : `Deleted "${target}". Items moved to root.`,
        "success",
      );
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Delete failed", "error");
    } finally {
      setFolderBusy(false);
    }
  };

  // Item Quick Actions
  const handleToggleFavorite = async (item: DecryptedSafeItem) => {
    setOpenItemMenuId(null);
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
      await loadItems();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    }
  };

  const openEditModal = (item: DecryptedSafeItem) => {
    setOpenItemMenuId(null);
    setEditingItem(item);
    setEditTitle(item.metadata.title);
    setEditCategory(item.category);
    setEditFolderName(item.metadata.folderName ?? "");
    setEditExpiresAt(item.metadata.expiresAt ?? "");
    setEditNotes(item.metadata.notes ?? "");
  };

  const handleSaveEditModal = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingItem || !editTitle.trim() || editBusy) return;
    setEditBusy(true);
    try {
      await sendBg({
        type: "SAFE_UPDATE_ITEM",
        id: editingItem.id,
        title: editTitle.trim(),
        category: editCategory,
        folderName: editFolderName.trim() || null,
        notes: editNotes.trim() || null,
        expiresAt: editExpiresAt.trim() || null,
        favorite: editingItem.favorite,
      });
      setEditingItem(null);
      await loadItems();
      onToast(s.isVi ? "Đã cập nhật tài liệu." : "Document updated.", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    } finally {
      setEditBusy(false);
    }
  };

  const handleMoveToFolder = async (item: DecryptedSafeItem, targetFolder: string | null) => {
    setEditBusy(true);
    try {
      const clean = targetFolder?.trim() || null;
      await sendBg({
        type: "SAFE_UPDATE_ITEM",
        id: item.id,
        title: item.metadata.title,
        category: item.category,
        folderName: clean,
        notes: item.metadata.notes ?? null,
        expiresAt: item.metadata.expiresAt ?? null,
        favorite: item.favorite,
      });
      setMovingItem(null);
      setMoveInlineNewFolder("");
      await loadItems();
      onToast(
        clean
          ? s.isVi
            ? `Đã chuyển vào "${clean}".`
            : `Moved to "${clean}".`
          : s.isVi
            ? "Đã đưa về thư mục gốc."
            : "Moved to root.",
        "success",
      );
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Move failed", "error");
    } finally {
      setEditBusy(false);
    }
  };

  const handleSaveQuickNotes = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!notesModalItem || editBusy) return;
    setEditBusy(true);
    try {
      await sendBg({
        type: "SAFE_UPDATE_ITEM",
        id: notesModalItem.id,
        title: notesModalItem.metadata.title,
        category: notesModalItem.category,
        folderName: notesModalItem.metadata.folderName ?? null,
        notes: notesDraft.trim() || null,
        expiresAt: notesModalItem.metadata.expiresAt ?? null,
        favorite: notesModalItem.favorite,
      });
      setNotesModalItem(null);
      await loadItems();
      onToast(s.isVi ? "Đã lưu ghi chú." : "Notes saved.", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Save failed", "error");
    } finally {
      setEditBusy(false);
    }
  };

  const handleConfirmDeleteItem = async () => {
    if (!deletingItem) return;
    const item = deletingItem;
    setDeletingItem(null);
    const permanent = Boolean(item.deletedAt);
    try {
      await sendBg({ type: "SAFE_DELETE_ITEM", id: item.id, permanent });
      await loadStatus(true);
      onToast(
        permanent
          ? s.isVi
            ? "Đã xóa vĩnh viễn khỏi R2."
            : "Permanently deleted."
          : s.isVi
            ? "Đã chuyển vào Thùng rác."
            : "Moved to Trash.",
        "success",
      );
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Delete failed", "error");
    }
  };

  const handleRestoreItem = async (item: DecryptedSafeItem) => {
    setOpenItemMenuId(null);
    try {
      await sendBg({ type: "SAFE_RESTORE_ITEM", id: item.id });
      await loadStatus(true);
      onToast(s.isVi ? "Đã khôi phục tài liệu." : "Document restored.", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Restore failed", "error");
    }
  };

  // Filter & Sort visible folders + items
  const q = searchQuery.trim().toLowerCase();
  const visibleFolders = useMemo(() => {
    if (activeFolder !== null || filterTab !== "all") return [];
    const list = q
      ? allFolders.filter((f) => f.toLowerCase().includes(q))
      : allFolders;
    return sortMode === "NAME_DESC" ? [...list].reverse() : list;
  }, [activeFolder, filterTab, allFolders, q, sortMode]);

  const filteredItems = useMemo(() => {
    const base = items.filter((item) => {
      if (filterTab === "trash") return Boolean(item.deletedAt);
      if (item.deletedAt) return false;

      if (activeFolder !== null) {
        if ((item.metadata.folderName ?? "").trim().toLowerCase() !== activeFolder.toLowerCase()) {
          return false;
        }
      } else if (!q && filterTab === "all") {
        // At root All Items without active search, items inside folders live in their folders (mirrors Android)
        if (item.metadata.folderName?.trim()) return false;
      }

      if (filterTab === "favorites" && !item.favorite) return false;
      if (filterTab !== "all" && filterTab !== "favorites" && item.category !== filterTab) {
        return false;
      }

      if (!q) return true;
      const hay = [
        item.metadata.title,
        item.metadata.fileName,
        item.metadata.notes ?? "",
        item.metadata.folderName ?? "",
      ]
        .join(" ")
        .toLowerCase();
      return hay.includes(q);
    });

    return [...base].sort((a, b) => {
      switch (sortMode) {
        case "NAME_ASC":
          return a.metadata.title.localeCompare(b.metadata.title);
        case "NAME_DESC":
          return b.metadata.title.localeCompare(a.metadata.title);
        case "DATE_ASC":
          return (a.createdAt ?? "").localeCompare(b.createdAt ?? "");
        case "SIZE_DESC":
          return b.metadata.originalSize - a.metadata.originalSize;
        case "DATE_DESC":
        default:
          return (b.updatedAt ?? b.createdAt ?? "").localeCompare(a.updatedAt ?? a.createdAt ?? "");
      }
    });
  }, [items, filterTab, activeFolder, q, sortMode]);

  const previewItem = useMemo(
    () => (previewItemId ? items.find((i) => i.id === previewItemId) ?? null : null),
    [items, previewItemId],
  );

  const quotaPercent = Math.min(100, Math.max(0, (status.usedBytes / SAFE_QUOTA_BYTES) * 100));
  const favoriteCount = items.filter((item) => item.favorite && !item.deletedAt).length;
  const trashCount = items.filter((item) => item.deletedAt).length;
  const activeItemCount = items.filter((item) => !item.deletedAt).length;
  const remainingBytes = Math.max(0, SAFE_QUOTA_BYTES - status.usedBytes);
  const isCoolingDown = Boolean(status.lockedUntilMs && status.lockedUntilMs > Date.now());
  const pinAvailable =
    status.hasPinWrapper || status.credentialType === "pin" || !status.credentialType;
  const masterAvailable =
    status.hasMasterWrapper ||
    status.credentialType === "passphrase" ||
    !status.credentialType;
  const effectiveUnlockMode =
    unlockMode === "recovery"
      ? "recovery"
      : unlockMode === "pin" && pinAvailable
        ? "pin"
        : unlockMode === "passphrase" && masterAvailable
          ? "passphrase"
          : pinAvailable
            ? "pin"
            : "passphrase";
  const credentialLabel =
    status.hasMasterWrapper && status.hasPinWrapper
      ? s.isVi
        ? "PIN hoặc mật khẩu chính"
        : "PIN or master password"
      : status.hasPinWrapper || status.credentialType === "pin"
        ? s.isVi
          ? "Mã PIN 6 số"
          : "6-digit PIN"
        : status.hasMasterWrapper
          ? s.isVi
            ? "Mật khẩu chính"
            : "Master password"
          : status.credentialType === "passphrase"
            ? s.isVi
              ? "Mật khẩu Vault+ cũ"
              : "Legacy Vault+ passphrase"
            : s.isVi
              ? "PIN hoặc mật khẩu chính"
              : "PIN or master password";
  const addPendingBytes =
    addMode === "note"
      ? new TextEncoder().encode(noteText).byteLength
      : addFiles.reduce((sum, entry) => sum + entry.file.size, 0);
  const addProjectedBytes = status.usedBytes + addPendingBytes;
  const addProjectedPercent = Math.min(
    100,
    Math.max(0, (addProjectedBytes / SAFE_QUOTA_BYTES) * 100),
  );
  const addModes: {
    id: AddMode;
    icon: typeof FileText;
    tone: string;
    vi: string;
    en: string;
    viSub: string;
    enSub: string;
  }[] = [
    { id: "pdf", icon: FileText, tone: "pdf", vi: "Tài liệu PDF", en: "PDF document", viSub: "Hợp đồng, sao kê, hồ sơ", enSub: "Contracts, statements, records" },
    { id: "image", icon: ImageIcon, tone: "image", vi: "Ảnh giấy tờ", en: "ID photo", viSub: "CCCD, hộ chiếu, bằng lái", enSub: "ID card, passport, licence" },
    { id: "note", icon: StickyNote, tone: "note", vi: "Ghi chú nhanh", en: "Quick note", viSub: "Mã khôi phục, ghi chú mật", enSub: "Recovery codes, private notes" },
    { id: "folder", icon: FolderPlus, tone: "folder", vi: "Thư mục mới", en: "New folder", viSub: "Phân loại tài liệu riêng", enSub: "Organise documents separately" },
  ];

  if (loading) {
    return (
      <div className="ov-vp-loading flex-1 flex items-center justify-center">
        <Loader2 size={24} className="animate-spin text-[var(--accent)]" />
      </div>
    );
  }

  return (
    <div
      className="ov-vp-shell flex-1 flex flex-col min-h-0 relative"
      onDragEnter={(e) => {
        if (!status.unlocked || !e.dataTransfer?.types?.includes("Files")) return;
        e.preventDefault();
        dragDepthRef.current += 1;
        setDragOver(true);
      }}
      onDragOver={(e) => {
        if (!status.unlocked || !e.dataTransfer?.types?.includes("Files")) return;
        e.preventDefault();
      }}
      onDragLeave={(e) => {
        if (!status.unlocked || dragDepthRef.current === 0) return;
        e.preventDefault();
        dragDepthRef.current = Math.max(0, dragDepthRef.current - 1);
        if (dragDepthRef.current === 0) setDragOver(false);
      }}
      onDrop={(e) => {
        if (!status.unlocked) return;
        dragDepthRef.current = 0;
        setDragOver(false);
        const files = Array.from(e.dataTransfer?.files ?? []);
        if (files.length === 0) return;
        e.preventDefault();
        void acceptAddFiles(files);
      }}
    >
      {/* Header */}
      <div className="ov-vp-header px-4 py-3 flex items-center justify-between gap-2 shrink-0">
        {status.unlocked && showAdd ? (
          <div className="flex items-center gap-2 min-w-0">
            <button
              type="button"
              onClick={clearAddDraft}
              disabled={uploading}
              className="ov-icon-btn w-7 h-7 shrink-0"
              title={s.back}
              aria-label={s.back}
            >
              <ArrowLeft size={16} />
            </button>
            <div className="min-w-0">
              <div className="flex items-center gap-1.5 min-w-0">
                <span className="text-[14px] font-bold text-[var(--text-primary)] leading-tight whitespace-nowrap">
                  {s.isVi ? "Thêm vào Vault+" : "Add to Vault+"}
                </span>
                <span className="ov-vpa-ram-pill">
                  {s.isVi ? "Chỉ trong bộ nhớ" : "In memory only"}
                </span>
              </div>
              <div className="text-[11.5px] text-[var(--text-secondary)] truncate mt-0.5">
                {s.isVi
                  ? "Mã hóa trên thiết bị này trước khi đồng bộ"
                  : "Encrypted on this device before sync"}
              </div>
            </div>
          </div>
        ) : status.unlocked && showSettings ? (
          <div className="flex items-center gap-2 min-w-0">
            <button
              type="button"
              onClick={() => setShowSettings(false)}
              className="ov-icon-btn w-7 h-7 shrink-0"
              title={s.isVi ? "Quay lại Vault+" : "Back to Vault+"}
              aria-label={s.isVi ? "Quay lại Vault+" : "Back to Vault+"}
            >
              <ArrowLeft size={16} />
            </button>
            <div className="min-w-0">
              <div className="flex items-center gap-1.5">
                <span className="text-[14.5px] font-bold text-[var(--text-primary)] leading-tight truncate">
                  {s.isVi ? "Cài đặt Vault+" : "Vault+ Settings"}
                </span>
                <span className="ov-vps-countdown">
                  <i />
                  <SafeCountdownBadge
                    expiresAtMs={status.unlockedExpiresAtMs}
                    onExpired={handleSafeLockedFromModal}
                  />
                </span>
              </div>
              <div className="text-[11.5px] text-[var(--text-secondary)] truncate mt-0.5">
                {s.isVi ? "Tùy chọn bảo mật & mật khẩu" : "Security & password options"}
              </div>
            </div>
          </div>
        ) : status.unlocked && activeFolder ? (
          <div className="flex items-center gap-2 min-w-0">
            <button
              type="button"
              onClick={() => setActiveFolder(null)}
              className="ov-icon-btn w-7 h-7 shrink-0"
              title={s.back}
              aria-label={s.back}
            >
              <ArrowLeft size={16} />
            </button>
            <div className="w-8 h-8 rounded-[9px] ov-icon-chip flex items-center justify-center shrink-0">
              <Folder size={17}  />
            </div>
            <div className="min-w-0">
              <div className="text-[14.5px] font-bold text-[var(--text-primary)] truncate leading-tight">
                {activeFolder}
              </div>
              <div className="text-[11.5px] text-[var(--text-secondary)] truncate flex items-center gap-1 mt-0.5">
                <span>
                  {folderCounts.get(activeFolder.toLowerCase()) ?? 0}{" "}
                  {s.isVi ? "tài liệu" : "files"}
                </span>
                <span className="inline-flex items-center px-1.5 py-0.5 rounded-[5px] bg-[var(--surface-subtle)] border-0/60 text-[10.5px] font-medium text-[var(--text-secondary)]">
                  <SafeCountdownBadge
                    expiresAtMs={status.unlockedExpiresAtMs}
                    onExpired={handleSafeLockedFromModal}
                  />
                </span>
              </div>
            </div>
          </div>
        ) : (
          <div className="flex items-center gap-2.5 min-w-0">
            <div className={`w-9 h-9 rounded-xl flex items-center justify-center shrink-0 ${status.unlocked ? "bg-[var(--accent-soft)] text-[var(--accent)]" : "ov-vpu-head-chip"}`}>
              <VaultPlusLogo size={20} />
            </div>
            <div className="min-w-0">
              <div className="flex items-center gap-1.5">
                <span className="text-[14.5px] font-bold text-[var(--text-primary)] leading-tight">{s.vaultPlus}</span>
                {!status.unlocked && status.initialized ? (
                  <span className="ov-vpu-locked-pill"><i />{s.isVi ? "Đang khóa" : "Locked"}</span>
                ) : null}
              </div>
              <div className="text-[11.5px] text-[var(--text-secondary)] truncate flex items-center gap-1 mt-0.5">
                {status.unlocked ? (
                  <>
                    <span>{s.isVi ? "Két mã hóa Zero-Knowledge" : "Zero-knowledge encrypted safe"}</span>
                    <span className="inline-flex items-center px-1.5 py-0.5 rounded-[5px] bg-[var(--surface-subtle)] border-0/60 text-[10.5px] font-medium text-[var(--text-secondary)]">
                      <SafeCountdownBadge
                        expiresAtMs={status.unlockedExpiresAtMs}
                        onExpired={handleSafeLockedFromModal}
                      />
                    </span>
                  </>
                ) : (
                  s.isVi ? "Két riêng tư Zero-Knowledge" : "Zero-knowledge private safe"
                )}
              </div>
            </div>
          </div>
        )}

        <div className="flex items-center gap-1 shrink-0">
          {status.unlocked && showAdd ? (
            <>
              <button
                type="button"
                className="ov-btn-ghost ov-vpa-cancel"
                onClick={clearAddDraft}
                disabled={uploading}
              >
                {s.isVi ? "Hủy" : "Cancel"}
              </button>
              <button
                type="submit"
                form="ov-vpa-form"
                className="ov-btn-primary ov-vpa-save"
                disabled={uploading}
              >
                {uploading ? (
                  <Loader2 size={14} className="animate-spin" />
                ) : addMode === "folder" ? (
                  <FolderPlus size={14} />
                ) : (
                  <Lock size={14} />
                )}
                <span>
                  {addMode === "folder"
                    ? s.isVi
                      ? "Tạo thư mục"
                      : "Create folder"
                    : addMulti && addFiles.length > 1
                      ? s.isVi
                        ? `Mã hóa & Lưu (${addFiles.length} tệp)`
                        : `Encrypt & save (${addFiles.length} files)`
                      : s.isVi
                        ? "Mã hóa & Lưu"
                        : "Encrypt & save"}
                </span>
              </button>
            </>
          ) : status.unlocked ? (
            <>
              <input
                ref={fileInputRef}
                type="file"
                accept={addMode === "image" ? "image/*" : "application/pdf"}
                multiple={addMulti}
                className="hidden"
                onChange={(e) => {
                  void acceptAddFiles(Array.from(e.target.files ?? []));
                  e.target.value = "";
                }}
              />
              {!showSettings ? (
              <button
                type="button"
                onClick={() => openAdd()}
                className="ov-btn-primary px-2.5 py-1.5 text-[12px] inline-flex items-center gap-1 mr-0.5 shrink-0"
                title={s.vaultPlusAddDoc}
              >
                <Plus size={13.5} />
                <span>{s.isVi ? "Thêm" : "Upload"}</span>
              </button>
              ) : null}
              <button
                type="button"
                className={showSettings ? "ov-vps-lock-btn" : "ov-vpm-lock-btn"}
                onClick={() => {
                  void sendBg({ type: "SAFE_LOCK" }).then(() => loadStatus(false));
                }}
                title={s.lockNow}
                aria-label={s.lockNow}
              >
                <Lock size={14} />
                <span>{s.isVi ? "Khóa" : "Lock"}</span>
              </button>
              <button
                type="button"
                data-active={showSettings}
                className={showSettings ? "ov-vps-settings-chip" : "ov-icon-btn w-7 h-7"}
                onClick={() => setShowSettings((v) => !v)}
                title={s.settingsTitle}
                aria-label={s.settingsTitle}
                aria-current={showSettings ? "page" : undefined}
              >
                <Settings size={14} />
              </button>
            </>
          ) : null}
          {!status.unlocked && status.initialized ? (
            <button type="button" className="ov-vpu-normal-vault" onClick={onClose}>
              <ArrowLeft size={14} />
              <span>{s.isVi ? "Kho thường" : "Main vault"}</span>
            </button>
          ) : (
            <button
              type="button"
              className="ov-icon-btn w-7 h-7"
              onClick={() => (showSettings ? setShowSettings(false) : onClose())}
              title={showSettings ? (s.isVi ? "Đóng Cài đặt Vault+" : "Close Vault+ Settings") : s.close}
              aria-label={showSettings ? (s.isVi ? "Đóng Cài đặt Vault+" : "Close Vault+ Settings") : s.close}
            >
              <X size={16} />
            </button>
          )}
        </div>
      </div>

      {status.unlocked && dragOver && !showAdd ? (
        <div className="absolute inset-3 top-[64px] z-40 rounded-[14px] border-2 border-dashed border-[var(--accent)] bg-[var(--surface)]/95 flex flex-col items-center justify-center gap-2 pointer-events-none">
          <div className="w-11 h-11 rounded-[12px] bg-[var(--accent-soft)] text-[var(--accent)] flex items-center justify-center">
            <Upload size={20} />
          </div>
          <div className="text-[13px] font-semibold text-[var(--text-primary)] px-4 text-center">
            {activeFolder
              ? s.isVi
                ? `Thả tệp để mã hóa vào "${activeFolder}"`
                : `Drop file to encrypt into "${activeFolder}"`
              : s.isVi
                ? `Thả PDF hoặc ảnh, tối đa ${formatSize(maxFileBytes)}/tệp`
                : `Drop PDF or image (≤ ${formatSize(maxFileBytes)} each) to encrypt`}
          </div>
        </div>
      ) : null}

      {/* Body */}
      <div className="ov-vp-body flex-1 overflow-y-auto ov-scroll p-4">
        {showAdd && status.unlocked ? (
          <form id="ov-vpa-form" onSubmit={handleAddSubmit} className="ov-vpa" aria-label={s.isVi ? "Thêm vào Vault+" : "Add to Vault+"}>
            <input
              ref={cameraInputRef}
              type="file"
              accept="image/*"
              capture="environment"
              className="hidden"
              onChange={(e) => {
                void acceptAddFiles(Array.from(e.target.files ?? []));
                e.target.value = "";
              }}
            />
            <div className="ov-vpa-grid">
              <aside className="ov-vpa-left">
                <section className="ov-vpa-types" aria-label={s.isVi ? "Loại mục mới" : "New item type"}>
                  <span className="ov-vpa-types-label">
                    {s.isVi ? "Loại mục mới" : "New item type"}
                  </span>
                  {addModes.map((mode) => {
                    const ModeIcon = mode.icon;
                    return (
                      <button
                        key={mode.id}
                        type="button"
                        data-active={addMode === mode.id}
                        onClick={() => switchAddMode(mode.id)}
                        disabled={uploading}
                      >
                        <span className="ov-vpa-type-icon" data-tone={mode.tone}>
                          <ModeIcon size={17} />
                        </span>
                        <span className="ov-vpa-type-copy">
                          <strong>{s.isVi ? mode.vi : mode.en}</strong>
                          <small>{s.isVi ? mode.viSub : mode.enSub}</small>
                        </span>
                        {addMode === mode.id ? <Check size={15} className="ov-vpa-type-check" /> : null}
                      </button>
                    );
                  })}
                </section>

                <section className="ov-vpa-quota" aria-label={s.isVi ? "Dung lượng Vault+" : "Vault+ storage"}>
                  <div className="ov-vpa-quota-top">
                    <span className="ov-vpa-quota-badge">Vault+ · 10 GB</span>
                    <ShieldCheck size={16} />
                  </div>
                  <div className="ov-vpa-quota-size">
                    <strong>{formatSize(status.usedBytes)}</strong>
                    <span>/ 10 GB</span>
                    <em>
                      {addProjectedPercent < 1 && addProjectedBytes > 0
                        ? "<1%"
                        : `${Math.round(addProjectedPercent)}%`}
                    </em>
                  </div>
                  <div
                    className="ov-vpa-quota-bar"
                    role="progressbar"
                    aria-valuemin={0}
                    aria-valuemax={100}
                    aria-valuenow={Math.round(addProjectedPercent)}
                  >
                    <i style={{ width: `${quotaPercent}%` }} />
                    <b
                      style={{
                        width: `${Math.max(0, addProjectedPercent - quotaPercent)}%`,
                      }}
                    />
                  </div>
                  <p className="ov-vpa-quota-hint">
                    {addPendingBytes > 0
                      ? s.isVi
                        ? `Thêm +${formatSize(addPendingBytes)} → ${formatSize(addProjectedBytes)} · còn trống ${formatSize(Math.max(0, SAFE_QUOTA_BYTES - addProjectedBytes))}`
                        : `Adding +${formatSize(addPendingBytes)} → ${formatSize(addProjectedBytes)} · ${formatSize(Math.max(0, SAFE_QUOTA_BYTES - addProjectedBytes))} left`
                      : s.isVi
                        ? `Còn trống ${formatSize(remainingBytes)}`
                        : `${formatSize(remainingBytes)} left`}
                    {" · "}
                    {s.isVi
                      ? `tối đa ${formatSize(maxFileBytes)}/tệp`
                      : `max ${formatSize(maxFileBytes)}/file`}
                  </p>
                  <div className="ov-vpa-quota-chips">
                    <span>
                      <Lock size={13} />
                      {s.isVi ? "Chỉ trong bộ nhớ" : "In memory only"}
                    </span>
                    <span>
                      <ShieldCheck size={13} />
                      {s.isVi ? "Mã hóa trên thiết bị" : "On-device encryption"}
                    </span>
                  </div>
                </section>
              </aside>

              <main className="ov-vpa-right">
                <div className={`ov-vpa-meta ${addMode === "folder" ? "ov-vpa-meta-single" : ""}`}>
                  <label className="ov-vpa-field">
                    <span>
                      {addMode === "folder"
                        ? s.isVi
                          ? "Tên thư mục"
                          : "Folder name"
                        : addMode === "note"
                          ? s.isVi
                            ? "Tiêu đề ghi chú"
                            : "Note title"
                          : addMulti
                            ? s.isVi
                              ? "Tiền tố nhóm (tùy chọn)"
                              : "Group prefix (optional)"
                            : s.isVi
                              ? "Tên tài liệu"
                              : "Document name"}
                    </span>
                    <input
                      type="text"
                      value={uploadTitle}
                      onChange={(e) => setUploadTitle(e.target.value)}
                      placeholder={
                        addMode === "folder"
                          ? s.isVi
                            ? "Ví dụ: Giấy tờ cá nhân"
                            : "e.g. Personal documents"
                          : s.isVi
                            ? "Tên hiển thị trong Vault+"
                            : "Name shown in Vault+"
                      }
                      className="ov-input"
                      disabled={uploading}
                    />
                  </label>
                  {addMode !== "folder" ? (
                    <div className="ov-vpa-field">
                      <span>{s.isVi ? "Thư mục Vault+" : "Vault+ folder"}</span>
                      {showUploadInlineFolder ? (
                        <div className="ov-vpa-inline-folder">
                          <input
                            type="text"
                            value={uploadInlineFolder}
                            onChange={(e) => setUploadInlineFolder(e.target.value)}
                            placeholder={s.isVi ? "Tên thư mục mới" : "New folder name"}
                            className="ov-input"
                            autoFocus
                            disabled={uploading}
                          />
                          <button
                            type="button"
                            className="ov-icon-btn ov-vpa-mini-btn"
                            onClick={() => setShowUploadInlineFolder(false)}
                            title={s.cancel}
                            aria-label={s.cancel}
                          >
                            <X size={13} />
                          </button>
                        </div>
                      ) : (
                        <div className="ov-vpa-inline-folder">
                          <select
                            value={uploadFolder}
                            onChange={(e) => setUploadFolder(e.target.value)}
                            className="ov-input"
                            aria-label={s.folderLabel}
                            disabled={uploading}
                          >
                            <option value="">{s.noFolder}</option>
                            {allFolders.map((fn) => (
                              <option key={fn} value={fn}>
                                {fn}
                              </option>
                            ))}
                          </select>
                          <button
                            type="button"
                            className="ov-icon-btn ov-vpa-mini-btn"
                            onClick={() => setShowUploadInlineFolder(true)}
                            title={s.isVi ? "Tạo thư mục mới" : "New folder"}
                            aria-label={s.isVi ? "Tạo thư mục mới" : "New folder"}
                          >
                            <FolderPlus size={14} />
                          </button>
                        </div>
                      )}
                    </div>
                  ) : null}
                </div>

                {addMode !== "folder" ? (
                  <div className="ov-vpa-pills">
                    <span className="ov-vpa-pills-label">{s.isVi ? "Nhãn:" : "Category:"}</span>
                    <div className="ov-vpa-pills-row ov-scroll">
                      {DOC_CATEGORIES.map((cat) => (
                        <button
                          key={cat.id}
                          type="button"
                          data-active={uploadCategory === cat.id}
                          onClick={() => setUploadCategory(cat.id)}
                          disabled={uploading}
                        >
                          {s.isVi ? cat.vi : cat.en}
                        </button>
                      ))}
                      <button
                        type="button"
                        className="ov-vpa-fav"
                      data-active={uploadFavourite}
                      onClick={() => setUploadFavourite((v) => !v)}
                      disabled={uploading}
                      aria-pressed={uploadFavourite}
                    >
                      <Star
                        size={13}
                        className={uploadFavourite ? "fill-[var(--warning)] text-[var(--warning)]" : ""}
                      />
                        <span>{s.isVi ? "Yêu thích" : "Favourite"}</span>
                      </button>
                    </div>
                  </div>
                ) : null}

                {addError ? (
                  <div className="ov-vpa-error" role="alert">
                    <AlertTriangle size={15} />
                    <span>{addError}</span>
                  </div>
                ) : null}

                {addMode === "pdf" || addMode === "image" ? (
                  <>
                    <div
                      className="ov-vpa-drop"
                      data-drag={dragOver}
                      onClick={() => {
                        if (!uploading) fileInputRef.current?.click();
                      }}
                    >
                      <span className="ov-vpa-drop-icon">
                        <ShieldCheck size={18} />
                      </span>
                      <div className="ov-vpa-drop-copy">
                        <strong>
                          {s.isVi ? "Kéo thả tệp hoặc chọn từ máy" : "Drag & drop or choose from device"}
                        </strong>
                        <small>
                          {addMode === "pdf" ? "PDF" : s.isVi ? "Ảnh (JPEG, PNG, WebP...)" : "Images (JPEG, PNG, WebP...)"}
                          {" · "}
                          {s.isVi
                            ? `tối đa ${formatSize(maxFileBytes)}/tệp · mã hóa trước khi đồng bộ`
                            : `max ${formatSize(maxFileBytes)}/file · encrypted before sync`}
                        </small>
                      </div>
                      <div className="ov-vpa-drop-actions" onClick={(e) => e.stopPropagation()}>
                        <div className="ov-vpa-toggle" role="group" aria-label={s.isVi ? "Số tệp" : "File count"}>
                          <button
                            type="button"
                            data-active={!addMulti}
                            onClick={() => setAddMultiMode(false)}
                            disabled={uploading}
                          >
                            {s.isVi ? "1 tệp" : "1 file"}
                          </button>
                          <button
                            type="button"
                            data-active={addMulti}
                            onClick={() => setAddMultiMode(true)}
                            disabled={uploading}
                          >
                            {s.isVi ? "Nhiều tệp" : "Multiple"}
                          </button>
                        </div>
                        {addMode === "image" ? (
                          <button
                            type="button"
                            className="ov-vpa-browse"
                            onClick={() => cameraInputRef.current?.click()}
                            disabled={uploading}
                          >
                            <ImageIcon size={13} />
                            <span>{s.isVi ? "Chụp ảnh" : "Take photo"}</span>
                          </button>
                        ) : null}
                        <button
                          type="button"
                          className="ov-vpa-browse"
                          onClick={() => fileInputRef.current?.click()}
                          disabled={uploading}
                        >
                          {s.isVi ? "Duyệt" : "Browse"}
                        </button>
                      </div>
                    </div>

                    <div className="ov-vpa-pipeline" aria-label={s.isVi ? "Quy trình mã hóa" : "Encryption steps"}>
                      {[
                        s.isVi ? "1. Chỉ trong bộ nhớ" : "1. In memory only",
                        s.isVi ? "2. Mã hóa trên thiết bị" : "2. Encrypt on device",
                        s.isVi ? "3. Đồng bộ Vault+" : "3. Sync to Vault+",
                      ].map((label, idx) => (
                        <Fragment key={label}>
                          {idx > 0 ? <ArrowRight size={12} className="ov-vpa-pipe-arrow" /> : null}
                          <span data-state={idx + 1 < uploadStep ? "done" : idx + 1 === uploadStep ? "active" : "idle"}>
                            {idx + 1 < uploadStep ? (
                              <Check size={11} />
                            ) : (
                              <Lock size={11} />
                            )}
                            {label}
                          </span>
                        </Fragment>
                      ))}
                      {uploadStage ? <em>{uploadStage}</em> : null}
                    </div>

                    {addMulti ? (
                      <section className="ov-vpa-queue" aria-label={s.isVi ? "Hàng đợi mã hóa" : "Encryption queue"}>
                        <div className="ov-vpa-queue-head">
                          <strong>{s.isVi ? "Hàng đợi mã hóa" : "Encryption queue"}</strong>
                          <span>
                            {addFiles.length} {s.isVi ? "tệp" : "files"} · {formatSize(addPendingBytes)}
                          </span>
                          <small>
                            {s.isVi ? "Dùng chung thư mục & nhãn" : "Shared folder & category"}
                          </small>
                        </div>
                        {addFiles.length === 0 ? (
                          <div className="ov-vpa-empty">
                            <Upload size={22} />
                            <p>
                              {s.isVi
                                ? "Chưa có tệp nào. Kéo thả nhiều tệp vào đây hoặc bấm Duyệt."
                                : "No files yet. Drop several files here or tap Browse."}
                            </p>
                          </div>
                        ) : (
                          <div className="ov-vpa-queue-list ov-scroll">
                            {addFiles.map((entry) => (
                              <div key={entry.id} className="ov-vpa-queue-row">
                                {entry.previewUrl ? (
                                  <img src={entry.previewUrl} alt="" />
                                ) : (
                                  <span className="ov-vpa-queue-mark">
                                    <FileText size={16} />
                                  </span>
                                )}
                                <div className="ov-vpa-queue-copy">
                                  <strong>{entry.file.name}</strong>
                                  <small>
                                    {formatSize(entry.file.size)} · {entry.file.type}
                                  </small>
                                </div>
                                <span className="ov-vpa-ready">
                                  {uploading
                                    ? s.isVi
                                      ? "Đang xử lý"
                                      : "Working"
                                    : s.isVi
                                      ? "Sẵn sàng"
                                      : "Ready"}
                                </span>
                                <button
                                  type="button"
                                  className="ov-icon-btn ov-vpa-mini-btn"
                                  onClick={() => removeAddFile(entry.id)}
                                  disabled={uploading}
                                  title={s.delete}
                                  aria-label={s.delete}
                                >
                                  <X size={13} />
                                </button>
                              </div>
                            ))}
                          </div>
                        )}
                      </section>
                    ) : addFiles.length === 1 ? (
                      <section className="ov-vpa-single" aria-label={s.isVi ? "Xem trước tệp" : "File preview"}>
                        <div className="ov-vpa-single-thumb">
                          {addFiles[0]!.previewUrl ? (
                            <img src={addFiles[0]!.previewUrl} alt="" />
                          ) : (
                            <span className="ov-vpa-pdf-mark">
                              <FileText size={34} />
                              <b>PDF</b>
                            </span>
                          )}
                          <span className="ov-vpa-thumb-lock">
                            <Lock size={11} />
                          </span>
                        </div>
                        <div className="ov-vpa-single-copy">
                          <div className="ov-vpa-single-title">
                            <strong>{addFiles[0]!.file.name}</strong>
                            <span className="ov-vpa-ready">
                              <i />
                              {uploading
                                ? s.isVi
                                  ? "Đang xử lý"
                                  : "Working"
                                : s.isVi
                                  ? "Sẵn sàng"
                                  : "Ready"}
                            </span>
                          </div>
                          <p>
                            {formatSize(addFiles[0]!.file.size)} · {addFiles[0]!.file.type}
                          </p>
                          <dl>
                            <div>
                              <dt>{s.isVi ? "Nhãn" : "Category"}</dt>
                              <dd>
                                {(() => {
                                  const cat = DOC_CATEGORIES.find((c) => c.id === uploadCategory);
                                  return cat ? (s.isVi ? cat.vi : cat.en) : uploadCategory;
                                })()}
                              </dd>
                            </div>
                            <div>
                              <dt>{s.folderLabel}</dt>
                              <dd>
                                {(showUploadInlineFolder
                                  ? uploadInlineFolder.trim()
                                  : uploadFolder.trim()) || s.noFolder}
                              </dd>
                            </div>
                          </dl>
                          <button
                            type="button"
                            className="ov-vpa-remove-single"
                            onClick={() => removeAddFile(addFiles[0]!.id)}
                            disabled={uploading}
                          >
                            <X size={12} />
                            <span>{s.isVi ? "Bỏ tệp này" : "Remove this file"}</span>
                          </button>
                        </div>
                      </section>
                    ) : (
                      <section className="ov-vpa-empty ov-vpa-empty-tall">
                        <Upload size={24} />
                        <p>
                          {addMode === "pdf"
                            ? s.isVi
                              ? `Kéo thả 1 tệp PDF (tối đa ${formatSize(maxFileBytes)}) vào đây.`
                              : `Drop one PDF file (max ${formatSize(maxFileBytes)}) here.`
                            : s.isVi
                              ? `Kéo thả 1 ảnh giấy tờ (tối đa ${formatSize(maxFileBytes)}) hoặc chụp ảnh.`
                              : `Drop one ID photo (max ${formatSize(maxFileBytes)}) or take a photo.`}
                        </p>
                      </section>
                    )}
                  </>
                ) : addMode === "note" ? (
                  <div className="ov-vpa-note">
                    <div className="ov-vpa-note-head">
                      <span>{s.isVi ? "Nội dung ghi chú" : "Note content"}</span>
                      <small>
                        {formatSize(addPendingBytes)} ·{" "}
                        {s.isVi ? "lưu dạng văn bản đã mã hóa" : "saved as encrypted text"}
                      </small>
                    </div>
                    <textarea
                      value={noteText}
                      onChange={(e) => setNoteText(e.target.value)}
                      placeholder={
                        s.isVi
                          ? "Nhập mã khôi phục hoặc ghi chú mật..."
                          : "Enter recovery codes or a private note..."
                      }
                      className="ov-input ov-vpa-note-text"
                      disabled={uploading}
                      autoFocus
                    />
                  </div>
                ) : (
                  <div className="ov-vpa-folder-panel">
                    <span className="ov-vpa-folder-big">
                      <Folder size={26} />
                    </span>
                    <h3>{s.isVi ? "Tạo thư mục Vault+ mới" : "Create a new Vault+ folder"}</h3>
                    <p>
                      {s.isVi
                        ? "Phân loại tài liệu nhạy cảm theo nhóm riêng. Thư mục trống vẫn được đồng bộ."
                        : "Group sensitive documents separately. Empty folders sync too."}
                    </p>
                    {allFolders.length > 0 ? (
                      <div className="ov-vpa-existing-folders">
                        <span>{s.isVi ? "Đã có:" : "Existing:"}</span>
                        {allFolders.map((fn) => (
                          <em key={fn}>{fn}</em>
                        ))}
                      </div>
                    ) : null}
                  </div>
                )}

                {addMode !== "folder" ? (
                  <div className="ov-vpa-bottom">
                    <label className="ov-vpa-field">
                      <span>{s.isVi ? "Ngày hết hạn (tùy chọn)" : "Expiry date (optional)"}</span>
                      <input
                        type="text"
                        value={uploadExpires}
                        onChange={(e) => setUploadExpires(e.target.value)}
                        placeholder="YYYY-MM-DD"
                        className="ov-input"
                        disabled={uploading}
                      />
                    </label>
                    <label className="ov-vpa-field">
                      <span>
                        {addMode === "note"
                          ? s.isVi
                            ? "Ghi chú kèm (tùy chọn)"
                            : "Attached note (optional)"
                          : s.notesLabel}
                      </span>
                      <input
                        type="text"
                        value={uploadNotes}
                        onChange={(e) => setUploadNotes(e.target.value)}
                        placeholder={s.notesPlaceholder}
                        className="ov-input"
                        disabled={uploading}
                      />
                    </label>
                  </div>
                ) : null}
              </main>
            </div>
          </form>
        ) : loadError ? (

          <div className="ov-vp-state-card max-w-[400px] mx-auto flex flex-col gap-3">
            <div className="ov-card p-4 flex flex-col gap-2.5">
              <div className="flex items-center gap-2 text-[var(--danger)] font-bold text-[14px]">
                <AlertTriangle size={18} />
                <span>{s.vaultPlusLoadErrorTitle}</span>
              </div>
              <p className="text-[12.5px] text-[var(--text-secondary)] m-0 leading-relaxed">
                {loadError}
              </p>
              <div className="flex flex-wrap gap-2 mt-1">
                <button
                  type="button"
                  className="ov-btn-ghost px-3 py-2 text-[12.5px] inline-flex items-center gap-1.5"
                  onClick={() => void loadStatus(true)}
                >
                  <RefreshCw size={13.5} />
                  <span>{s.vaultPlusRetry}</span>
                </button>
                {onLock ? (
                  <button
                    type="button"
                    className="ov-btn-primary px-3 py-2 text-[12.5px] inline-flex items-center gap-1.5"
                    onClick={onLock}
                  >
                    <Lock size={13.5} />
                    <span>{s.vaultPlusReunlockCta}</span>
                  </button>
                ) : null}
              </div>
            </div>
          </div>
        ) : recoverySheetKey ? (
          <div className="ov-vp-state-card ov-vp-recovery-sheet max-w-[420px] mx-auto flex flex-col gap-3">
            <div className="flex items-center gap-2 text-[var(--warning)] font-bold text-[15px]">
              <AlertTriangle size={18} />
              <span>{s.vaultPlusRecoveryTitle}</span>
            </div>
            <p className="text-[12.5px] text-[var(--text-secondary)] m-0 leading-relaxed">
              {s.vaultPlusRecoveryDesc}
            </p>
            <div className="p-3 rounded-[10px] border-0 bg-[var(--accent-soft)] font-mono-code text-[13px] font-bold text-[var(--text-primary)] break-all select-all">
              {recoverySheetKey}
            </div>
            <div className="flex gap-2">
              <button
                type="button"
                className="ov-btn-ghost flex-1 py-2 inline-flex items-center justify-center gap-1.5 text-[12.5px]"
                onClick={() => {
                  void navigator.clipboard.writeText(recoverySheetKey);
                  void sendBg({
                    type: "SCHEDULE_CLIPBOARD_CLEAR",
                    expectedText: recoverySheetKey,
                  }).catch(() => undefined);
                  onToast(s.isVi ? "Đã sao chép Recovery Key." : "Copied Recovery Key.", "success");
                }}
              >
                <Copy size={14} />
                <span>{s.copy}</span>
              </button>
              <button
                type="button"
                className="ov-btn-ghost flex-1 py-2 inline-flex items-center justify-center gap-1.5 text-[12.5px]"
                onClick={() => {
                  const blob = new Blob(
                    [
                      `OPENVAULT VAULT+ EMERGENCY RECOVERY KIT\n=========================================\nRecovery Key:\n${recoverySheetKey}\n\nKeep this offline in a safe place.\n`,
                    ],
                    { type: "text/plain;charset=utf-8" },
                  );
                  const url = URL.createObjectURL(blob);
                  const a = document.createElement("a");
                  a.href = url;
                  a.download = "OpenVault-VaultPlus-RecoveryKey.txt";
                  document.body.appendChild(a);
                  a.click();
                  a.remove();
                  URL.revokeObjectURL(url);
                  setRecoveryConfirmed(true);
                }}
              >
                <Download size={14} />
                <span>{s.vaultPlusSaveKit}</span>
              </button>
            </div>
            <label className="flex items-center gap-2 text-[12.5px] text-[var(--text-primary)] cursor-pointer select-none">
              <input
                type="checkbox"
                checked={recoveryConfirmed}
                onChange={(e) => setRecoveryConfirmed(e.target.checked)}
              />
              <span>{s.vaultPlusRecoverySavedCheck}</span>
            </label>
            <button
              type="button"
              disabled={!recoveryConfirmed}
              className="ov-btn-primary py-2.5 text-[13px]"
              onClick={() => {
                setRecoverySheetKey(null);
                void loadItems();
              }}
            >
              <Check size={14} className="inline mr-1" />
              {s.vaultPlus}
            </button>
          </div>
        ) : !status.initialized ? (
          <form onSubmit={handleSetupSubmit} className="ov-vp-state-card ov-vp-setup max-w-[400px] mx-auto flex flex-col gap-3">
            <div className="ov-card p-3.5 flex flex-col gap-2">
              <div className="text-[14px] font-bold text-[var(--text-primary)]">
                {s.vaultPlusSetupTitle}
              </div>
              <p className="text-[12.5px] text-[var(--text-secondary)] m-0 leading-relaxed">
                {s.vaultPlusSetupDesc}
              </p>
            </div>
            <div className="ov-card p-3.5 flex flex-col gap-2.5">
              <label className="text-[12px] font-semibold text-[var(--text-secondary)]">
                {s.vaultPlusCreatePin}
                <input
                  type="password"
                  inputMode="numeric"
                  maxLength={6}
                  value={setupPin}
                  onChange={(e) => {
                    setSetupPin(e.target.value.replace(/\D/g, "").slice(0, 6));
                    setSetupErr(null);
                  }}
                  placeholder="••••••"
                  className="ov-input mt-1 font-mono-code tracking-[0.25em] text-center"
                />
              </label>
              <label className="text-[12px] font-semibold text-[var(--text-secondary)]">
                {s.vaultPlusConfirmPin}
                <input
                  type="password"
                  inputMode="numeric"
                  maxLength={6}
                  value={setupConfirm}
                  onChange={(e) => {
                    setSetupConfirm(e.target.value.replace(/\D/g, "").slice(0, 6));
                    setSetupErr(null);
                  }}
                  placeholder="••••••"
                  className="ov-input mt-1 font-mono-code tracking-[0.25em] text-center"
                />
              </label>
              <label className="text-[12px] font-semibold text-[var(--text-secondary)]">
                {s.isVi ? "Mật khẩu chính (để mở trên Android)" : "Master password (for Android unlock)"}
                <input
                  type="password"
                  value={setupMasterPw}
                  onChange={(e) => {
                    setSetupMasterPw(e.target.value);
                    setSetupErr(null);
                  }}
                  placeholder={s.isVi ? "Nhập mật khẩu chính..." : "Enter master password..."}
                  autoComplete="current-password"
                  className="ov-input mt-1"
                />
              </label>
              {setupErr ? <div className="text-[12px] text-[var(--danger)]">{setupErr}</div> : null}
              <button
                type="submit"
                disabled={setupBusy || setupPin.length !== 6 || setupConfirm.length !== 6 || setupMasterPw.length < 8}
                className="ov-btn-primary py-2.5 text-[13px] mt-1"
              >
                {setupBusy ? <Loader2 size={14} className="animate-spin inline mr-1.5" /> : null}
                {s.vaultPlusSetupTitle}
              </button>
            </div>
          </form>
        ) : !status.unlocked ? (
          <div className="ov-vpu-stage">
            <aside className="ov-vpu-hero">
              <div className="ov-vpu-hero-top">
                <span className="ov-vpu-hero-brand">
                  <span className="ov-vpu-hero-logo"><VaultPlusLogo size={24} /></span>
                  <strong>Vault+</strong>
                </span>
                <span className="ov-vpu-hero-pill">
                  {s.isVi ? `Tự khóa ${status.autoLockMinutes} phút` : `Auto-lock ${status.autoLockMinutes} min`}
                </span>
              </div>
              <div className="ov-vpu-hero-copy">
                <span className="ov-vpu-hero-lock">
                  {status.recoveryRequired ? <ShieldAlert size={26} /> : <Lock size={26} />}
                </span>
                <h2>{status.recoveryRequired ? s.vaultPlusRecoveryRequiredTitle : s.isVi ? "Két Vault+ đang được khóa" : "Vault+ safe is locked"}</h2>
                <p>
                  {status.recoveryRequired
                    ? s.vaultPlusRecoveryRequiredDesc
                    : s.isVi
                      ? `Tài liệu chỉ được giải mã trên thiết bị này, giữ mở khi chuyển tab và tự khóa sau ${status.autoLockMinutes} phút.`
                      : `Documents decrypt only on this device, stay unlocked across tabs, and auto-lock after ${status.autoLockMinutes} minutes.`}
                </p>
              </div>
              <div className="ov-vpu-hero-foot">
                <button type="button" onClick={() => { setPin(""); setUnlockErr(null); setUnlockMode("recovery"); }}>
                  {s.isVi ? "Khôi phục bằng khóa bảo mật" : "Recover with recovery key"}
                </button>
              </div>
            </aside>

            <section className="ov-vpu-panel" aria-label={s.isVi ? "Xác thực mở khóa Vault+" : "Vault+ unlock"}>
              {effectiveUnlockMode !== "recovery" ? (
                <div className="ov-vpu-segmented" role="tablist" aria-label={s.isVi ? "Chọn phương thức mở khóa" : "Unlock method"}>
                  <button type="button" role="tab" aria-selected={effectiveUnlockMode === "pin"} data-active={effectiveUnlockMode === "pin"} disabled={status.recoveryRequired || !pinAvailable} onClick={() => setUnlockMode("pin")}>
                    <Lock size={15} /><span>{s.isVi ? "Mã PIN 6 số" : "6-digit PIN"}</span>
                  </button>
                  <button type="button" role="tab" aria-selected={effectiveUnlockMode === "passphrase"} data-active={effectiveUnlockMode === "passphrase"} disabled={status.recoveryRequired || !masterAvailable} onClick={() => setUnlockMode("passphrase")}>
                    <KeyRound size={15} /><span>{s.isVi ? "Mật khẩu chính" : "Master password"}</span>
                  </button>
                </div>
              ) : null}

              {effectiveUnlockMode === "recovery" ? (
                <form className="ov-vpu-form" onSubmit={handleRecoverSubmit}>
                  <div className="ov-vpu-heading">
                    <h2>{s.isVi ? "Khôi phục bằng khóa" : "Recover with key"}</h2>
                    <p>{s.isVi ? "Nhập khóa khôi phục, mật khẩu chính để xác thực và đặt mã PIN mới." : "Enter your recovery key, master password to confirm, and a new PIN."}</p>
                  </div>
                  <textarea
                    value={recoverKeyInput}
                    onChange={(e) => { setRecoverKeyInput(e.target.value); setRecoverErr(null); }}
                    placeholder="OVRK-XXXX-XXXX-XXXX-XXXX"
                    aria-label={s.isVi ? "Khóa khôi phục Vault+" : "Vault+ recovery key"}
                    className="ov-vpu-recovery-key font-mono-code"
                    rows={2}
                    autoFocus
                    required
                  />
                  <label className="ov-vpu-field">
                    <KeyRound size={17} />
                    <input type={showMasterPw ? "text" : "password"} value={recoverMasterPw} onChange={(e) => { setRecoverMasterPw(e.target.value); setRecoverErr(null); }} placeholder={s.isVi ? "Mật khẩu chính để xác thực" : "Master password to confirm"} autoComplete="current-password" required />
                    <button type="button" onClick={() => setShowMasterPw((v) => !v)} aria-label={showMasterPw ? (s.isVi ? "Ẩn mật khẩu" : "Hide password") : (s.isVi ? "Hiện mật khẩu" : "Show password")}>{showMasterPw ? <EyeOff size={17} /> : <Eye size={17} />}</button>
                  </label>
                  <div className="ov-vpu-pin-pair">
                    <input type="password" inputMode="numeric" maxLength={6} value={recoverNewPin} onChange={(e) => setRecoverNewPin(e.target.value.replace(/\D/g, "").slice(0, 6))} placeholder={s.isVi ? "PIN mới (6 số)" : "New PIN (6 digits)"} aria-label={s.isVi ? "Mã PIN mới" : "New PIN"} required />
                    <input type="password" inputMode="numeric" maxLength={6} value={recoverConfirmPin} onChange={(e) => setRecoverConfirmPin(e.target.value.replace(/\D/g, "").slice(0, 6))} placeholder={s.vaultPlusConfirmPin} aria-label={s.vaultPlusConfirmPin} required />
                  </div>
                  <label className="ov-vpu-check">
                    <input type="checkbox" checked={recoverRotate} onChange={(e) => setRecoverRotate(e.target.checked)} />
                    <span>{s.isVi ? "Tạo khóa khôi phục mới sau khi khôi phục" : "Create a new recovery key after recovery"}</span>
                  </label>
                  {recoverErr ? <div className="ov-vpu-error" role="alert">{recoverErr}</div> : null}
                  <button type="submit" disabled={recoverBusy} className="ov-vpu-primary">
                    <span>{recoverBusy ? (s.isVi ? "Đang xác minh..." : "Verifying...") : s.isVi ? "Xác minh & mở khóa" : "Verify & unlock"}</span><ArrowRight size={17} />
                  </button>
                  <div className="ov-vpu-links">
                    {!status.recoveryRequired ? <button type="button" onClick={() => setUnlockMode(status.credentialType === "passphrase" ? "passphrase" : "pin")}>{s.isVi ? "Quay lại mở khóa" : "Back to unlock"}</button> : null}
                    <button type="button" data-danger="true" onClick={() => { setWipeMasterPw(recoverMasterPw); setShowWipeModal(true); }}>{s.isVi ? "Xóa két" : "Reset safe"}</button>
                  </div>
                </form>
              ) : effectiveUnlockMode === "passphrase" && !isCoolingDown ? (
                <form className="ov-vpu-form" onSubmit={submitUnlockPassphrase}>
                  <div className="ov-vpu-heading">
                    <h2>{status.hasMasterWrapper
                      ? s.isVi ? "Nhập mật khẩu chính" : "Enter master password"
                      : s.isVi ? "Nhập mật khẩu Vault+ cũ" : "Enter old Vault+ passphrase"}</h2>
                    <p>{status.hasMasterWrapper
                      ? s.isVi
                        ? "Mở Vault+ bằng mật khẩu chính của tài khoản."
                        : "Unlock Vault+ with your account master password."
                      : s.isVi
                        ? "Mở bằng mật khẩu Vault+ cũ, rồi bật mật khẩu chính cho Android."
                        : "Unlock with the old Vault+ passphrase, then enable master password for Android."}</p>
                  </div>
                  {status.failedAttempts > 0 ? (
                    <div className="ov-vpu-attempts">
                      {s.isVi
                        ? `Còn ${SAFE_COOLDOWN_AFTER_FAILS - (status.failedAttempts % SAFE_COOLDOWN_AFTER_FAILS)} lần thử trước khi tạm khóa 15 phút · Tổng sai ${status.failedAttempts}/${SAFE_MAX_TOTAL_FAILS}`
                        : `${SAFE_COOLDOWN_AFTER_FAILS - (status.failedAttempts % SAFE_COOLDOWN_AFTER_FAILS)} tries before a 15-minute wait · Total ${status.failedAttempts}/${SAFE_MAX_TOTAL_FAILS}`}
                    </div>
                  ) : null}
                  <label className="ov-vpu-field">
                    <KeyRound size={17} />
                    <input type={showMasterPw ? "text" : "password"} value={passphrase} onChange={(e) => { setPassphrase(e.target.value); setUnlockErr(null); }} placeholder={status.hasMasterWrapper ? (s.isVi ? "Nhập mật khẩu chính..." : "Enter master password...") : (s.isVi ? "Nhập mật khẩu Vault+ cũ..." : "Enter old Vault+ passphrase...")} autoComplete="current-password" autoFocus disabled={unlockBusy} />
                    <button type="button" onClick={() => setShowMasterPw((v) => !v)} aria-label={showMasterPw ? (s.isVi ? "Ẩn mật khẩu" : "Hide password") : (s.isVi ? "Hiện mật khẩu" : "Show password")}>{showMasterPw ? <EyeOff size={17} /> : <Eye size={17} />}</button>
                  </label>
                  {unlockBusy ? (
                    <div className="ov-vpu-status"><Loader2 size={14} className="animate-spin" /><span>{s.unlocking}</span></div>
                  ) : unlockErr ? <div className="ov-vpu-error" role="alert">{unlockErr}</div> : null}
                  <button type="submit" disabled={unlockBusy || passphrase.length < 8} className="ov-vpu-primary">
                    <span>{s.isVi ? "Mở khóa Vault+" : "Unlock Vault+"}</span><ArrowRight size={17} />
                  </button>
                  <div className="ov-vpu-note"><ShieldCheck size={16} /><span>{s.isVi ? "Giải mã ngay trên thiết bị này" : "Decryption stays on this device"}</span></div>
                  <div className="ov-vpu-links">
                    <button type="button" onClick={() => setUnlockMode("recovery")}>{s.isVi ? "Khôi phục bằng khóa" : "Recover with key"}</button>
                    <button type="button" data-danger="true" onClick={() => setShowWipeModal(true)}>{s.isVi ? "Xóa két" : "Reset safe"}</button>
                  </div>
                </form>
              ) : isCoolingDown && status.lockedUntilMs ? (
                <div className="ov-vpu-form ov-vpu-cooldown">
                  <div className="ov-vpu-heading">
                    <h2>{s.vaultPlusCooldownTitle}</h2>
                    <p>{s.isVi ? `Đã sai ${status.failedAttempts}/${SAFE_MAX_TOTAL_FAILS} lần. Chờ hết thời gian hoặc khôi phục bằng khóa.` : `Failed ${status.failedAttempts}/${SAFE_MAX_TOTAL_FAILS}. Wait or recover with your key.`}</p>
                  </div>
                  <SafeCooldownTimer lockedUntilMs={status.lockedUntilMs} onExpired={() => void loadStatus(true)} />
                  <button type="button" className="ov-vpu-primary" onClick={() => setUnlockMode("recovery")}>
                    <span>{s.isVi ? "Khôi phục bằng khóa" : "Recover with key"}</span><ArrowRight size={17} />
                  </button>
                </div>
              ) : (
                <div className="ov-vpu-form">
                  <div className="ov-vpu-heading">
                    <h2>{s.isVi ? "Nhập mã PIN (6)" : "Enter PIN (6)"}</h2>
                    <p>{s.isVi ? "Nhập 6 chữ số PIN riêng của Vault+ để mở khóa." : "Enter your 6-digit Vault+ PIN to unlock."}</p>
                  </div>
                  {status.failedAttempts > 0 ? (
                    <div className="ov-vpu-attempts">
                      {s.isVi
                        ? `Còn ${SAFE_COOLDOWN_AFTER_FAILS - (status.failedAttempts % SAFE_COOLDOWN_AFTER_FAILS)} lần thử trước khi tạm khóa 15 phút · Tổng sai ${status.failedAttempts}/${SAFE_MAX_TOTAL_FAILS}`
                        : `${SAFE_COOLDOWN_AFTER_FAILS - (status.failedAttempts % SAFE_COOLDOWN_AFTER_FAILS)} tries before a 15-minute wait · Total ${status.failedAttempts}/${SAFE_MAX_TOTAL_FAILS}`}
                    </div>
                  ) : null}
                  <div className="ov-pin-wrapper ov-vpu-pin" onClick={() => pinInputRef.current?.focus()}>
                    <input
                      ref={pinInputRef}
                      id={pinInputId}
                      type="password"
                      inputMode="numeric"
                      autoComplete="off"
                      maxLength={SAFE_PIN_LENGTH}
                      value={pin}
                      disabled={unlockBusy}
                      autoFocus
                      aria-label={s.isVi ? "Mã PIN Vault+ 6 số" : "6-digit Vault+ PIN"}
                      onFocus={() => setPinFocused(true)}
                      onBlur={() => setPinFocused(false)}
                      onChange={(e) => {
                        const clean = e.target.value.replace(/\D/g, "").slice(0, SAFE_PIN_LENGTH);
                        setPin(clean);
                        setUnlockErr(null);
                        if (clean.length === SAFE_PIN_LENGTH) void submitUnlockPin(clean);
                      }}
                      className="ov-pin-native-input"
                    />
                    <div key={shakeKey} className={`ov-pin-slots ${shakeKey > 0 && unlockErr ? "ov-pin-shake" : ""}`} aria-hidden="true">
                      {Array.from({ length: SAFE_PIN_LENGTH }).map((_, idx) => {
                        const isFilled = idx < pin.length;
                        const isActive = pinFocused && !unlockBusy && idx === Math.min(pin.length, SAFE_PIN_LENGTH - 1);
                        return (
                          <Fragment key={idx}>
                            <div className="ov-pin-slot" data-active={isActive} data-filled={isFilled} data-error={Boolean(unlockErr)} data-loading={unlockBusy}>
                              {isFilled ? <span className="ov-pin-dot" /> : isActive ? <span className="ov-pin-caret" /> : null}
                            </div>
                            {idx === 2 ? <div className="ov-pin-gap" /> : null}
                          </Fragment>
                        );
                      })}
                    </div>
                  </div>
                  {unlockBusy ? (
                    <div className="ov-vpu-status"><Loader2 size={14} className="animate-spin" /><span>{s.unlocking}</span></div>
                  ) : unlockErr ? <div className="ov-vpu-error" role="alert">{unlockErr}</div> : null}
                  <button type="button" disabled={unlockBusy || pin.length !== SAFE_PIN_LENGTH} className="ov-vpu-primary" onClick={() => void submitUnlockPin(pin)}>
                    <span>{s.isVi ? "Mở khóa Vault+" : "Unlock Vault+"}</span><ArrowRight size={17} />
                  </button>
                  <div className="ov-vpu-note"><ShieldCheck size={16} /><span>{s.isVi ? "Giải mã ngay trên thiết bị này" : "Decryption stays on this device"}</span></div>
                  <div className="ov-vpu-links">
                    <button type="button" onClick={() => setUnlockMode("recovery")}>{s.isVi ? "Quên PIN?" : "Forgot PIN?"}</button>
                    <button type="button" data-danger="true" onClick={() => setShowWipeModal(true)}>{s.isVi ? "Xóa két" : "Reset safe"}</button>
                  </div>
                </div>
              )}
            </section>
          </div>
        ) : (
          /* Unlocked Vault+ Workspace — Stitch layout, Android system, real data only */
          <div className="ov-vpm-workspace">
            {showSettings ? (
              <>
                <aside className="ov-vpm-left ov-vps-left" aria-label={s.isVi ? "Cài đặt Vault+" : "Vault+ Settings"}>
                  <section className="ov-vpm-hero" aria-label={s.isVi ? "Dung lượng Vault+" : "Vault+ storage"}>
                    <div className="ov-vpm-hero-top">
                      <span className="ov-vpm-hero-badge">
                        {s.isVi ? "Mã hóa trên thiết bị" : "Encrypted on device"}
                      </span>
                      <ShieldCheck size={16} />
                    </div>
                    <div className="ov-vpm-hero-size">
                      <strong>{formatSize(status.usedBytes)}</strong>
                      <span>/ 10 GB</span>
                      <em>{quotaPercent < 1 && status.usedBytes > 0 ? "<1%" : `${Math.round(quotaPercent)}%`}</em>
                    </div>
                    <p className="ov-vpm-hero-counts">
                      {activeItemCount} {s.isVi ? "tài liệu" : "documents"} · {allFolders.length}{" "}
                      {s.isVi ? "thư mục" : "folders"} · ★ {favoriteCount}
                    </p>
                    <div
                      className="ov-vpm-progress"
                      role="progressbar"
                      aria-valuemin={0}
                      aria-valuemax={100}
                      aria-valuenow={Math.round(quotaPercent)}
                    >
                      <i style={{ width: `${Math.max(quotaPercent, status.usedBytes ? 1.5 : 0)}%` }} />
                    </div>
                    <div className="ov-vps-hero-foot">
                      <span>
                        {s.isVi ? "Còn trống" : "Free"} {formatSize(remainingBytes)}
                      </span>
                      <span>{s.isVi ? `Tối đa ${formatSize(maxFileBytes)}/tệp` : `Max ${formatSize(maxFileBytes)}/file`}</span>
                    </div>
                    <div className="ov-vpm-hero-meta">
                      <span>
                        <Lock size={14} />
                        <span>
                          <small>{s.isVi ? "Mở khóa" : "Unlock"}</small>
                          <strong>{credentialLabel}</strong>
                        </span>
                      </span>
                      <span>
                        <KeyRound size={14} />
                        <span>
                          <small>{s.isVi ? "Khóa khôi phục" : "Recovery key"}</small>
                          <strong>
                            {status.hasRecoveryConfig
                              ? s.isVi ? "Đã thiết lập" : "Set up"
                              : s.isVi ? "Chưa thiết lập" : "Not set up"}
                          </strong>
                        </span>
                      </span>
                    </div>
                  </section>

                  <section className="ov-vps-card" aria-label={s.isVi ? "Xác thực và mật khẩu" : "Authentication and password"}>
                    <span className="ov-vps-card-label">
                      {s.isVi ? "Xác thực & Mật khẩu" : "Authentication & Password"}
                    </span>
                    {status.needsMasterMigration ? (
                      <form onSubmit={handleAddMasterWrapper} className="flex flex-col gap-2 p-1">
                        <strong className="text-[13px] text-[var(--text-primary)]">
                          {s.isVi ? "Bật mở bằng mật khẩu chính cho Android" : "Enable master-password unlock for Android"}
                        </strong>
                        <small className="text-[12px] text-[var(--text-secondary)]">
                          {s.isVi
                            ? "Android không dùng PIN. Nhập mật khẩu chính để Android mở Vault+ bằng mật khẩu chính hoặc vân tay; PIN trên Extension vẫn giữ nguyên."
                            : "Android never uses a PIN. Enter your master password so Android can unlock with master password or fingerprint; your Extension PIN stays."}
                        </small>
                        <input
                          type="password"
                          value={migrationMasterPw}
                          onChange={(e) => { setMigrationMasterPw(e.target.value); setMigrationErr(null); }}
                          placeholder={s.isVi ? "Mật khẩu chính..." : "Master password..."}
                          autoComplete="current-password"
                          className="ov-input text-[12.5px]"
                          required
                        />
                        {migrationErr ? <div className="text-[12px] text-[var(--danger)]">{migrationErr}</div> : null}
                        <button type="submit" disabled={migrationBusy || migrationMasterPw.length < 8} className="ov-btn-primary py-2 text-[12.5px]">
                          {migrationBusy ? <Loader2 size={13} className="animate-spin inline mr-1" /> : null}
                          {s.isVi ? "Bật mật khẩu chính" : "Enable master password"}
                        </button>
                      </form>
                    ) : null}
                    <button type="button" className="ov-vps-row-btn" onClick={() => setShowChangePinModal(true)}>
                      <span className="ov-vps-row-icon" data-tone="amber"><KeyRound size={16} /></span>
                      <span className="ov-vps-row-copy">
                        <strong>{status.hasPinWrapper || status.credentialType === "pin" ? (s.isVi ? "Đổi mã PIN" : "Change PIN") : s.isVi ? "Đặt mã PIN cho Extension" : "Set a PIN for the Extension"}</strong>
                        <small>{s.isVi ? "PIN chỉ dùng trên Extension; cần thông tin hiện tại và mật khẩu chính" : "PIN is Extension-only; needs current credential and master password"}</small>
                      </span>
                      <ChevronRight size={16} />
                    </button>
                    {status.hasPinWrapper && status.hasMasterWrapper ? (
                      <button type="button" className="ov-vps-row-btn" onClick={() => void handleRemovePin()}>
                        <span className="ov-vps-row-icon" data-tone="danger"><Lock size={16} /></span>
                        <span className="ov-vps-row-copy">
                          <strong>{s.isVi ? "Xóa mã PIN" : "Remove PIN"}</strong>
                          <small>{s.isVi ? "Chỉ mở bằng mật khẩu chính" : "Unlock with master password only"}</small>
                        </span>
                        <ChevronRight size={16} />
                      </button>
                    ) : null}
                    <button type="button" className="ov-vps-row-btn" onClick={() => { setRegenErr(null); setShowRecoveryKeyModal(true); }}>
                      <span className="ov-vps-row-icon" data-tone="green"><KeyRound size={16} /></span>
                      <span className="ov-vps-row-copy">
                        <strong>{s.isVi ? "Khóa khôi phục" : "Recovery key"}</strong>
                        <small>
                          {status.hasRecoveryConfig
                            ? s.isVi ? "Tạo khóa mới, khóa cũ sẽ hết hiệu lực" : "Create a new key; the old one stops working"
                            : s.isVi ? "Chưa thiết lập, tạo khóa đầu tiên" : "Not set up yet; create the first key"}
                        </small>
                      </span>
                      <ChevronRight size={16} />
                    </button>
                    <button
                      type="button"
                      className="ov-vps-row-btn"
                      onClick={() => {
                        setShowSettings(false);
                        setUnlockMode("recovery");
                        void sendBg({ type: "SAFE_LOCK" }).then(() => loadStatus(false));
                      }}
                    >
                      <span className="ov-vps-row-icon" data-tone="accent"><RotateCcw size={16} /></span>
                      <span className="ov-vps-row-copy">
                        <strong>{s.isVi ? "Khôi phục bằng khóa" : "Recover with key"}</strong>
                        <small>{s.isVi ? "Khóa két lại rồi nhập khóa khôi phục" : "Locks the safe, then enter your recovery key"}</small>
                      </span>
                      <ChevronRight size={16} />
                    </button>
                  </section>

                  <button type="button" className="ov-vps-danger" onClick={() => { setWipeTyped(""); setWipeErr(null); setShowWipeModal(true); }}>
                    <span className="ov-vps-row-icon" data-tone="danger"><AlertTriangle size={16} /></span>
                    <span className="ov-vps-row-copy">
                      <strong>{s.isVi ? "Xóa vĩnh viễn Vault+" : "Permanently delete Vault+"}</strong>
                      <small>{s.isVi ? "Xóa toàn bộ tệp, thư mục & khóa" : "Deletes all files, folders & keys"}</small>
                    </span>
                    <ChevronRight size={16} />
                  </button>
                </aside>

                <main className="ov-vpm-right ov-vps-right">
                  <section className="ov-vps-card ov-vps-security" aria-label={s.isVi ? "Bảo mật và tự động khóa" : "Security and auto-lock"}>
                    <div className="ov-vps-security-head">
                      <span className="ov-vps-card-label">
                        {s.isVi ? "Bảo mật & Tự động khóa" : "Security & Auto-lock"}
                      </span>
                      <span className="ov-vps-saved">
                        <Check size={14} />
                        {s.isVi ? "Đã lưu tự động" : "Saved automatically"}
                      </span>
                    </div>
                    <div className="ov-vps-rows">
                      <div className="ov-vps-row">
                        <span className="ov-vps-row-icon" data-tone="accent"><Lock size={17} /></span>
                        <span className="ov-vps-row-copy">
                          <strong>{s.isVi ? "Phương thức mở khóa" : "Unlock method"}</strong>
                          <small>
                            {s.isVi
                              ? "Mật khẩu chính chỉ xác thực khi khôi phục, đổi thông tin mở khóa hoặc xóa két"
                              : "Master password only confirms recovery, credential change, or reset"}
                          </small>
                        </span>
                        <span className="ov-vps-pill">{credentialLabel}</span>
                      </div>
                      <div className="ov-vps-row">
                        <span className="ov-vps-row-icon" data-tone="accent"><History size={17} /></span>
                        <span className="ov-vps-row-copy">
                          <strong>{s.isVi ? "Tự động khóa sau" : "Auto-lock after"}</strong>
                          <small>{s.isVi ? "Giữ mở khi chuyển tab, khóa khi hết hẹn giờ" : "Stays unlocked across tabs until the timer ends"}</small>
                        </span>
                        <select
                          className="ov-select ov-vps-select"
                          value={status.autoLockMinutes}
                          aria-label={s.isVi ? "Thời gian tự động khóa" : "Auto-lock time"}
                          onChange={(e) => {
                            const m = Number(e.target.value);
                            void sendBg({ type: "SAFE_UPDATE_SETTINGS", autoLockMinutes: m })
                              .then(() => loadStatus(false))
                              .catch((err) =>
                                onToast(err instanceof Error ? err.message : s.isVi ? "Không lưu được." : "Could not save.", "error"),
                              );
                          }}
                        >
                          {[1, 3, 5, 10].map((m) => (
                            <option key={m} value={m}>
                              {m} {s.isVi ? "phút" : "min"}
                            </option>
                          ))}
                        </select>
                      </div>
                      <div className="ov-vps-row">
                        <span className="ov-vps-row-icon" data-tone="accent"><Lock size={17} /></span>
                        <span className="ov-vps-row-copy">
                          <strong>{s.isVi ? "Khóa khi đóng popup" : "Lock when popup closes"}</strong>
                          <small>
                            {s.isVi
                              ? "Không khóa ngay, để anh chuyển tab không phải nhập lại PIN"
                              : "Does not lock right away, so tab switches need no PIN again"}
                          </small>
                        </span>
                        <span className="ov-vps-pill" data-off="true">{s.isVi ? "Tắt" : "Off"}</span>
                      </div>
                      <div className="ov-vps-row">
                        <span className="ov-vps-row-icon" data-tone="amber"><ShieldAlert size={17} /></span>
                        <span className="ov-vps-row-copy">
                          <strong>{s.isVi ? "Tạm khóa khi nhập sai" : "Cooldown after wrong PIN"}</strong>
                          <small>
                            {s.isVi
                              ? `Sai ${SAFE_COOLDOWN_AFTER_FAILS} lần chờ 15 phút, sai ${SAFE_MAX_TOTAL_FAILS} lần phải khôi phục bằng khóa`
                              : `${SAFE_COOLDOWN_AFTER_FAILS} wrong tries wait 15 minutes; ${SAFE_MAX_TOTAL_FAILS} require recovery key`}
                          </small>
                        </span>
                        <span className="ov-vps-pill" data-on="true">{s.isVi ? "Luôn bật" : "Always on"}</span>
                      </div>
                      <div className="ov-vps-row">
                        <span className="ov-vps-row-icon" data-tone="green"><Database size={17} /></span>
                        <span className="ov-vps-row-copy">
                          <strong>{s.isVi ? "Xóa bộ nhớ đệm khi khóa" : "Clear memory on lock"}</strong>
                          <small>
                            {s.isVi
                              ? "Khóa két là xóa khóa giải mã khỏi bộ nhớ ngay"
                              : "Locking removes the decryption key from memory right away"}
                          </small>
                        </span>
                        <span className="ov-vps-pill" data-on="true">{s.isVi ? "Luôn bật" : "Always on"}</span>
                      </div>
                    </div>
                  </section>
                  <footer className="ov-vps-footer">
                    <span>
                      {s.isVi
                        ? "Vault+ · Giải mã ngay trên thiết bị này"
                        : "Vault+ · Decryption stays on this device"}
                    </span>
                    <button type="button" onClick={() => setShowSettings(false)}>
                      {s.isVi ? "Quay lại két" : "Back to safe"}
                    </button>
                  </footer>
                </main>
              </>
            ) : (
              <>
            <aside className="ov-vpm-left" aria-label={s.vaultPlus}>
              <section className="ov-vpm-hero" aria-label={s.isVi ? "Dung lượng Vault+" : "Vault+ storage"}>
                <div className="ov-vpm-hero-top">
                  <span className="ov-vpm-hero-badge">
                    {s.isVi ? "Mã hóa trên thiết bị" : "Encrypted on device"}
                  </span>
                  <button
                    type="button"
                    className="ov-vpm-hero-sync"
                    onClick={() => void loadStatus(true)}
                    title={s.syncNow}
                    aria-label={s.syncNow}
                  >
                    <RefreshCw size={15} />
                  </button>
                </div>
                <div className="ov-vpm-hero-size">
                  <strong>{formatSize(status.usedBytes)}</strong>
                  <span>/ 10 GB</span>
                  <em>{quotaPercent < 1 && status.usedBytes > 0 ? "<1%" : `${Math.round(quotaPercent)}%`}</em>
                </div>
                <div
                  className="ov-vpm-progress"
                  role="progressbar"
                  aria-valuemin={0}
                  aria-valuemax={100}
                  aria-valuenow={Math.round(quotaPercent)}
                >
                  <i style={{ width: `${Math.max(quotaPercent, status.usedBytes ? 1.5 : 0)}%` }} />
                </div>
                <p className="ov-vpm-hero-counts">
                  {activeItemCount} {s.isVi ? "tài liệu" : "documents"} · {allFolders.length}{" "}
                  {s.isVi ? "thư mục" : "folders"} · ★ {favoriteCount} · {s.isVi ? "còn" : "left"}{" "}
                  {(remainingBytes / (1024 * 1024 * 1024)).toFixed(1)} GB
                </p>
                <div className="ov-vpm-hero-meta">
                  <span>
                    <History size={14} />
                    <span>
                      <small>{s.isVi ? "Tự động khóa" : "Auto-lock"}</small>
                      <strong>
                        {s.isVi ? `Sau ${status.autoLockMinutes} phút` : `After ${status.autoLockMinutes} min`}
                      </strong>
                    </span>
                  </span>
                  <span>
                    <KeyRound size={14} />
                    <span>
                      <small>{s.isVi ? "Khóa khôi phục" : "Recovery key"}</small>
                      <strong>
                        {status.hasRecoveryConfig
                          ? s.isVi ? "Đã thiết lập" : "Set up"
                          : s.isVi ? "Chưa thiết lập" : "Not set up"}
                      </strong>
                    </span>
                  </span>
                </div>
              </section>

              <section className="ov-vpm-folders" aria-label={s.folders}>
                <div className="ov-vpm-section-head">
                  <span>{s.isVi ? "Thư mục Vault+" : "Vault+ folders"}</span>
                  <button
                    type="button"
                    onClick={() => { setNewFolderName(""); setShowCreateFolder(true); }}
                    title={s.isVi ? "Tạo thư mục mới" : "New folder"}
                    aria-label={s.isVi ? "Tạo thư mục mới" : "New folder"}
                  >
                    <FolderPlus size={16} />
                  </button>
                </div>
                <div className="ov-vpm-folder-list ov-scroll">
                  <button
                    type="button"
                    data-active={activeFolder === null && filterTab !== "trash"}
                    onClick={() => { setActiveFolder(null); setFilterTab("all"); }}
                  >
                    <span className="ov-vpm-folder-icon" data-tone="accent"><Database size={17} /></span>
                    <span>{s.isVi ? "Tất cả tài liệu" : "All documents"}</span>
                    <em>{activeItemCount}</em>
                  </button>
                  {allFolders.map((folderName, index) => (
                    <button
                      key={folderName}
                      type="button"
                      data-active={activeFolder === folderName}
                      onClick={() => { setActiveFolder(folderName); setFilterTab("all"); }}
                    >
                      <span className="ov-vpm-folder-icon" data-tone={index % 3}><Folder size={17} /></span>
                      <span>{folderName}</span>
                      <em>{folderCounts.get(folderName.toLowerCase()) ?? 0}</em>
                    </button>
                  ))}
                  <button
                    type="button"
                    data-active={filterTab === "trash"}
                    onClick={() => { setActiveFolder(null); setFilterTab("trash"); }}
                  >
                    <span className="ov-vpm-folder-icon" data-tone="danger"><Trash2 size={17} /></span>
                    <span>{s.trash}</span>
                    <em>{trashCount}</em>
                  </button>
                </div>
              </section>

              <section className="ov-vpm-quick" aria-label={s.isVi ? "Thao tác nhanh" : "Quick actions"}>
                <div className="ov-vpm-section-head"><span>{s.isVi ? "Thao tác nhanh" : "Quick actions"}</span></div>
                <div className="ov-vpm-quick-grid">
                  <button type="button" onClick={() => openAdd()}>
                    <Upload size={16} />
                    <span>{s.isVi ? "Tải tệp / Ảnh" : "Upload file / photo"}</span>
                    <small>PDF/JPG/PNG · ≤ {Math.round((status.maxFileBytes || SAFE_MAX_FILE_BYTES) / (1024 * 1024))} MB</small>
                  </button>
                  <button type="button" onClick={() => openAdd("folder")}>
                    <FolderPlus size={16} />
                    <span>{s.isVi ? "Thư mục mới" : "New folder"}</span>
                    <small>{s.isVi ? "Phân loại tài liệu" : "Organize documents"}</small>
                  </button>
                </div>
              </section>
            </aside>

            <main className="ov-vpm-right">
            {/* Search, Sort & List/Grid View Toolbar */}
            <div className="ov-vp-toolbar ov-vpm-toolbar flex items-center gap-1.5">
              <div className="relative flex-1 min-w-0">
                <Search
                  size={13.5}
                  className="absolute left-2.5 top-1/2 -translate-y-1/2 text-[var(--text-muted)] pointer-events-none"
                />
                <input
                  type="search"
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  placeholder={s.isVi ? "Tìm CCCD, hộ chiếu, tệp..." : "Search ID, passport, files..."}
                  className="ov-search-input h-[32px] py-1 text-[12.5px]"
                />
              </div>

              <select
                value={sortMode}
                onChange={(e) => {
                  const nextSort = e.target.value as SafeSortMode;
                  setSortMode(nextSort);
                  persistUiPrefs(viewMode, nextSort);
                }}
                className="ov-select ov-select-compact"
                aria-label={s.isVi ? "Sắp xếp" : "Sort"}
              >
                <option value="DATE_DESC">{s.isVi ? "Mới nhất" : "Newest"}</option>
                <option value="DATE_ASC">{s.isVi ? "Cũ nhất" : "Oldest"}</option>
                <option value="NAME_ASC">{s.isVi ? "Tên A→Z" : "Name A→Z"}</option>
                <option value="NAME_DESC">{s.isVi ? "Tên Z→A" : "Name Z→A"}</option>
                <option value="SIZE_DESC">{s.isVi ? "Dung lượng" : "Largest"}</option>
              </select>

              <div className="inline-flex items-center h-[32px] rounded-[9px] p-0.5 bg-[var(--surface-subtle)] border-0 shrink-0">
                <button
                  type="button"
                  onClick={() => {
                    setViewMode("list");
                    persistUiPrefs("list", sortMode);
                  }}
                  className={`p-1.5 rounded-[6px] border-0 cursor-pointer transition-colors ${
                    viewMode === "list"
                      ? "bg-[var(--surface)] text-[var(--accent)]"
                      : "bg-transparent text-[var(--text-secondary)]"
                  }`}
                  title={s.isVi ? "Danh sách" : "List"}
                  aria-label={s.isVi ? "Danh sách" : "List"}
                >
                  <LayoutList size={14} />
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setViewMode("grid");
                    persistUiPrefs("grid", sortMode);
                  }}
                  className={`p-1.5 rounded-[6px] border-0 cursor-pointer transition-colors ${
                    viewMode === "grid"
                      ? "bg-[var(--surface)] text-[var(--accent)]"
                      : "bg-transparent text-[var(--text-secondary)]"
                  }`}
                  title={s.isVi ? "Ô xếp" : "Grid"}
                  aria-label={s.isVi ? "Ô xếp" : "Grid"}
                >
                  <LayoutGrid size={14} />
                </button>
              </div>
            </div>

            {/* Single-Line Borderless Filter Chip Strip (shown when at root) */}
            {!activeFolder ? (
              <div className="ov-vp-chips ov-vpm-chips ov-chip-strip">
                {(
                  [
                    { id: "all", label: s.allItems },
                    { id: "favorites", label: s.favorites },
                  ] as { id: FilterTab; label: string }[]
                ).map((tab) => (
                  <button
                    key={tab.id}
                    type="button"
                    onClick={() => setFilterTab(tab.id)}
                    className={`border-0 cursor-pointer whitespace-nowrap shrink-0 px-2.5 py-1 rounded-[7px] text-[12px] transition-colors ${
                      filterTab === tab.id
                        ? "bg-[var(--accent)] text-white font-semibold"
                        : "bg-transparent text-[var(--text-secondary)] font-medium hover:bg-[var(--surface-subtle)] hover:text-[var(--text-primary)]"
                    }`}
                  >
                    {tab.label}
                  </button>
                ))}
                <div className="w-px h-3.5 bg-[var(--border)] mx-0.5 shrink-0" aria-hidden="true" />
                {DOC_CATEGORIES.map((c) => (
                  <button
                    key={c.id}
                    type="button"
                    onClick={() => setFilterTab(c.id)}
                    className={`border-0 cursor-pointer whitespace-nowrap shrink-0 px-2.5 py-1 rounded-[7px] text-[12px] transition-colors ${
                      filterTab === c.id
                        ? "bg-[var(--accent)] text-white font-semibold"
                        : "bg-transparent text-[var(--text-secondary)] font-medium hover:bg-[var(--surface-subtle)] hover:text-[var(--text-primary)]"
                    }`}
                  >
                    {s.isVi ? c.vi : c.en}
                  </button>
                ))}
                <div className="w-px h-3.5 bg-[var(--border)] mx-0.5 shrink-0" aria-hidden="true" />
                <button
                  type="button"
                  onClick={() => setFilterTab("trash")}
                  className={`border-0 cursor-pointer whitespace-nowrap shrink-0 px-2.5 py-1 rounded-[7px] text-[12px] transition-colors ${
                    filterTab === "trash"
                      ? "bg-[var(--danger-soft)] text-[var(--danger)] font-semibold"
                      : "bg-transparent text-[var(--text-secondary)] font-medium hover:bg-[var(--danger-soft)]/60 hover:text-[var(--danger)]"
                  }`}
                >
                  {s.trash}
                </button>
              </div>
            ) : null}

            {/* Golden Folders Section (compact 2-column grid in both list & grid modes) */}
            {visibleFolders.length > 0 ? (
              <div className="ov-vpm-folder-cards flex flex-col gap-1.5">
                <div className="text-[11px] font-bold uppercase tracking-wider text-[var(--text-muted)] px-0.5">
                  {s.folders} ({visibleFolders.length})
                </div>
                <div className={viewMode === "grid" ? "grid grid-cols-2 gap-2" : "ov-vpm-folder-rows"}>
                  {visibleFolders.map((folderName) => {
                    const count = folderCounts.get(folderName.toLowerCase()) ?? 0;
                    const menuOpen = openFolderMenu === folderName;
                    return (
                      <div
                        key={folderName}
                        className={`ov-vpm-folder-card rounded-[10px] border-0 bg-[var(--surface-subtle)]/70 hover:bg-[var(--surface-hover)] hover:border-[var(--accent-border)] px-2.5 py-2 flex items-center justify-between gap-1.5 transition-colors relative ${
                          menuOpen ? "z-20" : ""
                        }`}
                      >
                        <button
                          type="button"
                          onClick={() => setActiveFolder(folderName)}
                          className="flex items-center gap-2 min-w-0 flex-1 text-left bg-transparent border-0 p-0 cursor-pointer"
                        >
                          <div className="w-8 h-8 rounded-[8px] ov-icon-chip flex items-center justify-center shrink-0">
                            <Folder size={16}  />
                          </div>
                          <div className="min-w-0 flex-1">
                            <div className="text-[12.5px] font-semibold text-[var(--text-primary)] truncate">
                              {folderName}
                            </div>
                            <div className="text-[11px] text-[var(--text-secondary)]">
                              {count} {s.isVi ? "mục" : count === 1 ? "item" : "items"}
                            </div>
                          </div>
                        </button>
                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            setOpenItemMenuId(null);
                            setOpenFolderMenu(menuOpen ? null : folderName);
                          }}
                          className="ov-icon-btn w-6 h-6 shrink-0"
                          aria-label={s.itemOptions}
                        >
                          <MoreVertical size={13.5} />
                        </button>

                        {menuOpen ? (
                          <div
                            onPointerDown={(e) => e.stopPropagation()}
                            className="absolute right-2 top-10 z-30 min-w-[152px] rounded-[10px] border-0 bg-[var(--surface)] p-1"
                          >
                            <button
                              type="button"
                              onClick={() => {
                                setOpenFolderMenu(null);
                                setActiveFolder(folderName);
                              }}
                              className="ov-popover-item"
                            >
                              <Folder size={14} />
                              <span>{s.isVi ? "Mở thư mục" : "Open"}</span>
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                setOpenFolderMenu(null);
                                setRenamingFolder(folderName);
                                setRenameFolderInput(folderName);
                              }}
                              className="ov-popover-item"
                            >
                              <Edit3 size={14} />
                              <span>{s.isVi ? "Đổi tên" : "Rename"}</span>
                            </button>
                            <button
                              type="button"
                              data-danger="true"
                              onClick={() => {
                                setOpenFolderMenu(null);
                                setDeletingFolder(folderName);
                              }}
                              className="ov-popover-item"
                            >
                              <Trash2 size={14} />
                              <span>{s.delete}</span>
                            </button>
                          </div>
                        ) : null}
                      </div>
                    );
                  })}
                </div>
              </div>
            ) : null}

            {/* Items List (Single Grouped Card) or Grid Gallery */}
            {filteredItems.length === 0 && visibleFolders.length === 0 ? (
              <div className="py-10 text-center text-[var(--text-secondary)] text-[12.5px]">
                <div className="font-semibold text-[var(--text-primary)] mb-1">
                  {q ? s.noMatchingItems : s.vaultPlusEmptyTitle}
                </div>
                <div>{q ? s.tryOtherKeyword : s.vaultPlusEmptyHint}</div>
              </div>
            ) : filteredItems.length > 0 ? (
              <div className="flex flex-col gap-1.5">
                <div className="text-[11px] font-bold uppercase tracking-wider text-[var(--text-muted)] px-0.5">
                  {filterTab === "trash"
                    ? s.trash
                    : s.isVi
                      ? "Tài liệu"
                      : "Documents"}{" "}
                  ({filteredItems.length})
                </div>
                {(() => {
                  const isGrid = viewMode === "grid";
                  const renderSafeItem = (item: DecryptedSafeItem) => {
                    const thumb = thumbUrls[item.id];
                    const isPdf = item.metadata.mimeType === "application/pdf";
                    const catLabel =
                      DOC_CATEGORIES.find((c) => c.id === item.category)?.[s.isVi ? "vi" : "en"] ??
                      item.category;
                    const menuOpen = openItemMenuId === item.id;

                    return (
                      <div
                        key={item.id}
                        className={`${
                          isGrid
                            ? "ov-card relative hover:border-[var(--accent-border)] transition-colors p-2.5 flex flex-col gap-2"
                            : "relative px-3 py-2.5 flex items-center gap-3 first:rounded-t-[10px] last:rounded-b-[10px] hover:bg-[var(--surface-subtle)]/75 transition-colors"
                        } ${menuOpen ? "z-20" : ""}`}
                      >
                        <button
                          type="button"
                          onClick={() => setPreviewItemId(item.id)}
                          className={`bg-transparent border-0 p-0 text-left cursor-pointer ${
                            isGrid
                              ? "flex flex-col gap-2 w-full"
                              : "flex items-center gap-3 min-w-0 flex-1"
                          }`}
                        >
                          <div
                            className={`ov-vpm-thumb rounded-[8px] border-0/60 bg-[var(--accent-soft)] text-[var(--accent)] flex items-center justify-center shrink-0 overflow-hidden ${
                              isGrid ? "w-full h-24" : "w-11 h-11"
                            }`}
                          >
                            <span className="ov-vpm-ext" data-pdf={isPdf}>
                              {isPdf ? "PDF" : (item.metadata.fileName?.split(".").pop() || "IMG").slice(0, 4).toUpperCase()}
                            </span>
                            {thumb ? (
                              <img src={thumb} alt="" className="w-full h-full object-cover" />
                            ) : isPdf ? (
                              <FileText size={isGrid ? 28 : 18} />
                            ) : (
                              <ImageIcon size={isGrid ? 28 : 18} />
                            )}
                          </div>
                          <div className="min-w-0 flex-1 w-full">
                            <div className={`flex items-center gap-1.5 ${isGrid ? "pr-6" : ""}`}>
                              <span className="text-[13.5px] font-semibold text-[var(--text-primary)] truncate">
                                {item.metadata.title}
                              </span>
                              {item.favorite ? (
                                <Star
                                  size={12}
                                  className="fill-[var(--warning)] text-[var(--warning)] shrink-0"
                                />
                              ) : null}
                            </div>
                            <div className="ov-vpm-item-meta">
                              <span>
                                {formatSize(item.metadata.originalSize)}
                                {formatSafeDate(item.updatedAt ?? item.createdAt, language)
                                  ? ` · ${formatSafeDate(item.updatedAt ?? item.createdAt, language)}`
                                  : ""}
                                {item.metadata.folderName && activeFolder === null
                                  ? ` · ${item.metadata.folderName}`
                                  : ""}
                              </span>
                              <em data-category={item.category}>{catLabel}</em>
                            </div>
                          </div>
                        </button>

                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            setOpenFolderMenu(null);
                            setOpenItemMenuId(menuOpen ? null : item.id);
                          }}
                          className={`ov-icon-btn ov-vpm-more w-7 h-7 shrink-0 ${
                            isGrid ? "absolute bottom-2 right-1.5" : ""
                          }`}
                          aria-label={s.itemOptions}
                        >
                          <MoreVertical size={15} />
                        </button>

                        {menuOpen ? (
                          <div
                            onPointerDown={(e) => e.stopPropagation()}
                            className="absolute right-2 top-11 z-30 min-w-[186px] rounded-[10px] border-0 bg-[var(--surface)] p-1"
                          >
                            <button
                              type="button"
                              onClick={() => {
                                setOpenItemMenuId(null);
                                setPreviewItemId(item.id);
                              }}
                              className="ov-popover-item"
                            >
                              <Eye size={14} />
                              <span>{s.isVi ? "Xem tài liệu" : "Preview"}</span>
                            </button>
                            {!item.deletedAt ? (
                              <>
                                <button
                                  type="button"
                                  onClick={() => void handleToggleFavorite(item)}
                                  className="ov-popover-item"
                                >
                                  <Star
                                    size={14}
                                    className={
                                      item.favorite
                                        ? "fill-[var(--warning)] text-[var(--warning)]"
                                        : ""
                                    }
                                  />
                                  <span>
                                    {item.favorite ? s.removeFavorite : s.addFavorite}
                                  </span>
                                </button>
                                <button
                                  type="button"
                                  onClick={() => openEditModal(item)}
                                  className="ov-popover-item"
                                >
                                  <Edit3 size={14} />
                                  <span>{s.edit}</span>
                                </button>
                                <button
                                  type="button"
                                  onClick={() => {
                                    setOpenItemMenuId(null);
                                    setMoveInlineNewFolder("");
                                    setMovingItem(item);
                                  }}
                                  className="ov-popover-item"
                                >
                                  <FolderInput size={14} />
                                  <span>{s.isVi ? "Chuyển vào thư mục" : "Move to Folder"}</span>
                                </button>
                                <button
                                  type="button"
                                  onClick={() => {
                                    setOpenItemMenuId(null);
                                    setNotesModalItem(item);
                                    setNotesDraft(item.metadata.notes ?? "");
                                  }}
                                  className="ov-popover-item"
                                >
                                  <StickyNote size={14} />
                                  <span>{s.isVi ? "Ghi chú nhanh" : "Quick Notes"}</span>
                                </button>
                              </>
                            ) : (
                              <button
                                type="button"
                                onClick={() => void handleRestoreItem(item)}
                                className="ov-popover-item"
                              >
                                <RotateCcw size={14} />
                                <span>{s.restoreFromTrash}</span>
                              </button>
                            )}
                            <button
                              type="button"
                              onClick={() => {
                                setOpenItemMenuId(null);
                                setDetailsModalItem(item);
                              }}
                              className="ov-popover-item"
                            >
                              <Info size={14} />
                              <span>{s.isVi ? "Chi tiết tệp" : "Details"}</span>
                            </button>
                            <hr className="my-1 border-0 border-t border-[var(--border)]" />
                            <button
                              type="button"
                              data-danger="true"
                              onClick={() => {
                                setOpenItemMenuId(null);
                                setDeletingItem(item);
                              }}
                              className="ov-popover-item"
                            >
                              <Trash2 size={14} />
                              <span>{item.deletedAt ? s.deletePermanently : s.moveToTrash}</span>
                            </button>
                          </div>
                        ) : null}
                      </div>
                    );
                  };

                  return isGrid ? (
                    <div className="grid grid-cols-2 gap-2.5">{filteredItems.map(renderSafeItem)}</div>
                  ) : (
                    <div className="rounded-[11px] border-0 bg-[var(--surface)] divide-y divide-[var(--border)]/70">
                      {filteredItems.map(renderSafeItem)}
                    </div>
                  );
                })()}
              </div>
            ) : null}
            </main>
              </>
            )}
          </div>
        )}
      </div>

      {/* Create Folder Modal */}
      {showCreateFolder ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <form
            onSubmit={handleCreateFolderSubmit}
            className="w-full max-w-[340px] bg-[var(--surface)] border-0 rounded-[14px] p-4 flex flex-col gap-3"
          >
            <div className="text-[14.5px] font-bold text-[var(--text-primary)]">
              {s.isVi ? "Tạo Thư Mục Mới" : "Create New Folder"}
            </div>
            <input
              type="text"
              value={newFolderName}
              onChange={(e) => setNewFolderName(e.target.value)}
              placeholder={s.isVi ? "Ví dụ: Giấy tờ xe, Hộ chiếu..." : "e.g. Passports, Tax..."}
              className="ov-input text-[13px]"
              autoFocus
              required
            />
            <div className="flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setShowCreateFolder(false)}
                className="ov-btn-ghost px-3 py-1.5 text-[12px]"
              >
                {s.cancel}
              </button>
              <button
                type="submit"
                disabled={folderBusy || !newFolderName.trim()}
                className="ov-btn-primary px-3.5 py-1.5 text-[12px]"
              >
                {s.save}
              </button>
            </div>
          </form>
        </div>
      ) : null}

      {/* Rename Folder Modal */}
      {renamingFolder ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <form
            onSubmit={handleRenameFolderSubmit}
            className="w-full max-w-[340px] bg-[var(--surface)] border-0 rounded-[14px] p-4 flex flex-col gap-3"
          >
            <div className="text-[14.5px] font-bold text-[var(--text-primary)]">
              {s.isVi ? "Đổi Tên Thư Mục" : "Rename Folder"}
            </div>
            <input
              type="text"
              value={renameFolderInput}
              onChange={(e) => setRenameFolderInput(e.target.value)}
              className="ov-input text-[13px]"
              autoFocus
              required
            />
            <div className="flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setRenamingFolder(null)}
                className="ov-btn-ghost px-3 py-1.5 text-[12px]"
              >
                {s.cancel}
              </button>
              <button
                type="submit"
                disabled={folderBusy || !renameFolderInput.trim()}
                className="ov-btn-primary px-3.5 py-1.5 text-[12px]"
              >
                {folderBusy ? <Loader2 size={12} className="animate-spin inline mr-1" /> : null}
                {s.save}
              </button>
            </div>
          </form>
        </div>
      ) : null}

      {/* Delete Folder Confirmation */}
      <ConfirmDialog
        open={deletingFolder !== null}
        title={s.isVi ? "Xóa Thư Mục?" : "Delete Folder?"}
        description={
          s.isVi
            ? `Thư mục "${deletingFolder ?? ""}" sẽ bị xóa. Các tài liệu bên trong vẫn an toàn và sẽ được chuyển về mục gốc.`
            : `Folder "${deletingFolder ?? ""}" will be removed. All items inside will move safely back to root.`
        }
        confirmLabel={s.delete}
        cancelLabel={s.cancel}
        onConfirm={() => void handleConfirmDeleteFolder()}
        onCancel={() => setDeletingFolder(null)}
      />

      {/* Edit Metadata Modal */}
      {editingItem ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <form
            onSubmit={handleSaveEditModal}
            className="w-full max-w-[380px] bg-[var(--surface)] border-0 rounded-[14px] p-4 flex flex-col gap-2.5"
          >
            <div className="text-[14.5px] font-bold text-[var(--text-primary)]">
              {s.isVi ? "Chỉnh Sửa Tài Liệu" : "Edit Document"}
            </div>
            <input
              type="text"
              value={editTitle}
              onChange={(e) => setEditTitle(e.target.value)}
              placeholder={s.isVi ? "Tên hiển thị" : "Title"}
              className="ov-input text-[12.5px]"
              required
            />
            <div className="grid grid-cols-2 gap-2">
              <select
                value={editCategory}
                onChange={(e) => setEditCategory(e.target.value as SafeDocumentCategory)}
                className="ov-input text-[12.5px]"
              >
                {DOC_CATEGORIES.map((c) => (
                  <option key={c.id} value={c.id}>
                    {s.isVi ? c.vi : c.en}
                  </option>
                ))}
              </select>
              <select
                value={editFolderName}
                onChange={(e) => setEditFolderName(e.target.value)}
                className="ov-input text-[12.5px]"
              >
                <option value="">{s.noFolder}</option>
                {allFolders.map((fn) => (
                  <option key={fn} value={fn}>
                    {fn}
                  </option>
                ))}
              </select>
            </div>
            <input
              type="text"
              value={editExpiresAt}
              onChange={(e) => setEditExpiresAt(e.target.value)}
              placeholder={s.isVi ? "HSD (YYYY-MM-DD)" : "Expiry (YYYY-MM-DD)"}
              className="ov-input text-[12.5px]"
            />
            <textarea
              rows={2}
              value={editNotes}
              onChange={(e) => setEditNotes(e.target.value)}
              placeholder={s.notesPlaceholder}
              className="ov-input text-[12.5px] resize-y"
            />
            <div className="flex justify-end gap-2 mt-1">
              <button
                type="button"
                onClick={() => setEditingItem(null)}
                className="ov-btn-ghost px-3 py-1.5 text-[12px]"
              >
                {s.cancel}
              </button>
              <button
                type="submit"
                disabled={editBusy}
                className="ov-btn-primary px-3.5 py-1.5 text-[12px]"
              >
                {editBusy ? <Loader2 size={12} className="animate-spin inline mr-1" /> : null}
                {s.save}
              </button>
            </div>
          </form>
        </div>
      ) : null}

      {/* Move to Folder Modal */}
      {movingItem ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <div className="w-full max-w-[350px] bg-[var(--surface)] border-0 rounded-[14px] p-4 flex flex-col gap-2.5">
            <div className="text-[14.5px] font-bold text-[var(--text-primary)] truncate">
              {s.isVi ? `Di chuyển: ${movingItem.metadata.title}` : `Move: ${movingItem.metadata.title}`}
            </div>
            <div className="flex flex-col gap-1 max-h-[200px] overflow-y-auto ov-scroll">
              <button
                type="button"
                disabled={editBusy}
                onClick={() => void handleMoveToFolder(movingItem, null)}
                className={`ov-popover-item ${!movingItem.metadata.folderName ? "bg-[var(--accent-soft)] text-[var(--accent)]" : ""}`}
              >
                <VaultPlusLogo size={14} />
                <span>{s.noFolder}</span>
              </button>
              {allFolders.map((fn) => {
                const current =
                  movingItem.metadata.folderName?.trim().toLowerCase() === fn.toLowerCase();
                return (
                  <button
                    key={fn}
                    type="button"
                    disabled={editBusy}
                    onClick={() => void handleMoveToFolder(movingItem, fn)}
                    className={`ov-popover-item ${current ? "bg-[var(--accent-soft)] text-[var(--accent)]" : ""}`}
                  >
                    <Folder size={14}  />
                    <span className="truncate flex-1">{fn}</span>
                    {current ? <Check size={14} /> : null}
                  </button>
                );
              })}
            </div>
            <div className="flex gap-1.5 pt-2 border-t border-[var(--border)]">
              <input
                type="text"
                value={moveInlineNewFolder}
                onChange={(e) => setMoveInlineNewFolder(e.target.value)}
                placeholder={s.isVi ? "Hoặc tạo thư mục mới..." : "Or new folder..."}
                className="ov-input text-[12.5px] py-1.5 flex-1"
              />
              <button
                type="button"
                disabled={editBusy || !moveInlineNewFolder.trim()}
                onClick={() => void handleMoveToFolder(movingItem, moveInlineNewFolder)}
                className="ov-btn-primary px-3 py-1.5 text-[12px]"
              >
                <Plus size={14} />
              </button>
            </div>
            <div className="flex justify-end">
              <button
                type="button"
                onClick={() => setMovingItem(null)}
                className="ov-btn-ghost px-3 py-1.5 text-[12px]"
              >
                {s.cancel}
              </button>
            </div>
          </div>
        </div>
      ) : null}

      {/* Quick Notes Modal */}
      {notesModalItem ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <form
            onSubmit={handleSaveQuickNotes}
            className="w-full max-w-[360px] bg-[var(--surface)] border-0 rounded-[14px] p-4 flex flex-col gap-2.5"
          >
            <div className="text-[14.5px] font-bold text-[var(--text-primary)] truncate">
              {notesModalItem.metadata.title} · {s.notesLabel}
            </div>
            <textarea
              rows={4}
              value={notesDraft}
              onChange={(e) => setNotesDraft(e.target.value)}
              placeholder={s.notesPlaceholder}
              className="ov-input text-[13px] resize-y"
              autoFocus
            />
            <div className="flex items-center justify-between gap-2">
              {notesDraft.trim() ? (
                <button
                  type="button"
                  onClick={() => {
                    void navigator.clipboard.writeText(notesDraft);
                    void sendBg({
                      type: "SCHEDULE_CLIPBOARD_CLEAR",
                      expectedText: notesDraft,
                    }).catch(() => undefined);
                    onToast(s.isVi ? "Đã sao chép ghi chú." : "Notes copied.", "success");
                  }}
                  className="ov-btn-ghost px-2.5 py-1.5 text-[12px] inline-flex items-center gap-1"
                >
                  <Copy size={12} />
                  <span>{s.copy}</span>
                </button>
              ) : (
                <span />
              )}
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => setNotesModalItem(null)}
                  className="ov-btn-ghost px-3 py-1.5 text-[12px]"
                >
                  {s.cancel}
                </button>
                <button
                  type="submit"
                  disabled={editBusy}
                  className="ov-btn-primary px-3.5 py-1.5 text-[12px]"
                >
                  {s.save}
                </button>
              </div>
            </div>
          </form>
        </div>
      ) : null}

      {/* Item File Details Modal */}
      {detailsModalItem ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <div className="w-full max-w-[380px] bg-[var(--surface)] border-0 rounded-[14px] p-4 flex flex-col gap-2.5">
            <div className="flex items-center justify-between">
              <div className="text-[14.5px] font-bold text-[var(--text-primary)] truncate">
                {s.isVi ? "Chi Tiết Tài Liệu" : "File Details"}
              </div>
              <button
                type="button"
                onClick={() => setDetailsModalItem(null)}
                className="ov-icon-btn w-7 h-7"
              >
                <X size={15} />
              </button>
            </div>
            <div className="rounded-[10px] bg-[var(--surface-subtle)] p-3 flex flex-col gap-1.5 text-[12px]">
              <div className="flex justify-between gap-2">
                <span className="text-[var(--text-muted)]">{s.isVi ? "Tiêu đề" : "Title"}</span>
                <span className="font-semibold text-right truncate">{detailsModalItem.metadata.title}</span>
              </div>
              <div className="flex justify-between gap-2">
                <span className="text-[var(--text-muted)]">{s.isVi ? "Tên tệp" : "File Name"}</span>
                <span className="font-mono-code text-right truncate">{detailsModalItem.metadata.fileName}</span>
              </div>
              <div className="flex justify-between gap-2">
                <span className="text-[var(--text-muted)]">MIME</span>
                <span className="font-mono-code">{detailsModalItem.metadata.mimeType}</span>
              </div>
              <div className="flex justify-between gap-2">
                <span className="text-[var(--text-muted)]">{s.isVi ? "Dung lượng gốc" : "Original Size"}</span>
                <span>{formatSize(detailsModalItem.metadata.originalSize)}</span>
              </div>
              <div className="flex justify-between gap-2">
                <span className="text-[var(--text-muted)]">{s.isVi ? "Dung lượng mã hóa" : "Encrypted Size"}</span>
                <span>{formatSize(detailsModalItem.blobSizeBytes)}</span>
              </div>
              <div className="flex justify-between gap-2">
                <span className="text-[var(--text-muted)]">{s.folderLabel}</span>
                <span>{detailsModalItem.metadata.folderName || s.noFolder}</span>
              </div>
              {detailsModalItem.createdAt ? (
                <div className="flex justify-between gap-2">
                  <span className="text-[var(--text-muted)]">{s.added}</span>
                  <span>{formatLocalTimestamp(detailsModalItem.createdAt, language)}</span>
                </div>
              ) : null}
              <div className="pt-1 border-t border-[var(--border)]">
                <div className="text-[11px] text-[var(--text-muted)] mb-0.5">SHA-256</div>
                <div className="font-mono-code text-[11px] break-all text-[var(--text-secondary)] select-all">
                  {detailsModalItem.metadata.originalSha256}
                </div>
              </div>
            </div>
            <div className="flex justify-end">
              <button
                type="button"
                onClick={() => setDetailsModalItem(null)}
                className="ov-btn-ghost px-3.5 py-1.5 text-[12px]"
              >
                {s.close}
              </button>
            </div>
          </div>
        </div>
      ) : null}

      {/* Delete / Move to Trash Confirmation */}
      <ConfirmDialog
        open={deletingItem !== null}
        title={deletingItem?.deletedAt ? s.deletePermTitle : s.moveTrashTitle}
        description={
          deletingItem?.deletedAt
            ? s.isVi
              ? `"${deletingItem.metadata.title}" sẽ bị xóa vĩnh viễn khỏi máy chủ.`
              : `"${deletingItem.metadata.title}" will be permanently deleted from R2.`
            : s.isVi
              ? `Chuyển "${deletingItem?.metadata.title ?? ""}" vào Thùng rác Vault+.`
              : `Move "${deletingItem?.metadata.title ?? ""}" to Vault+ Trash.`
        }
        confirmLabel={deletingItem?.deletedAt ? s.deletePermanently : s.moveToTrash}
        cancelLabel={s.cancel}
        onConfirm={() => void handleConfirmDeleteItem()}
        onCancel={() => setDeletingItem(null)}
      />

      {/* Change Vault+ PIN Modal */}
      {showChangePinModal ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <form
            onSubmit={handleChangePin}
            className="ov-vps-modal"
            aria-label={status.hasPinWrapper || status.credentialType === "pin" ? (s.isVi ? "Đổi mã PIN Vault+" : "Change Vault+ PIN") : s.isVi ? "Đặt mã PIN Vault+" : "Set Vault+ PIN"}
          >
            <div className="ov-vps-modal-head">
              <span className="ov-vps-row-icon" data-tone="amber"><KeyRound size={16} /></span>
              <strong>{status.hasPinWrapper || status.credentialType === "pin" ? (s.isVi ? "Đổi mã PIN Vault+" : "Change Vault+ PIN") : s.isVi ? "Đặt mã PIN Vault+" : "Set Vault+ PIN"}</strong>
              <button type="button" className="ov-icon-btn w-7 h-7" onClick={() => setShowChangePinModal(false)} aria-label={s.close}>
                <X size={15} />
              </button>
            </div>
            <input
              type="password"
              inputMode={status.hasPinWrapper || status.credentialType === "pin" ? "numeric" : undefined}
              maxLength={status.hasPinWrapper || status.credentialType === "pin" ? 6 : undefined}
              value={changeCurPin}
              onChange={(e) =>
                setChangeCurPin(
                  status.hasPinWrapper || status.credentialType === "pin"
                    ? e.target.value.replace(/\D/g, "").slice(0, 6)
                    : e.target.value,
                )
              }
              placeholder={
                status.hasPinWrapper || status.credentialType === "pin"
                  ? s.isVi
                    ? "Mã PIN hiện tại"
                    : "Current PIN"
                  : s.isVi
                    ? "Mật khẩu hiện tại"
                    : "Current password"
              }
              className="ov-input text-[12.5px]"
              autoFocus
              required
            />
            <input
              type="password"
              inputMode="numeric"
              maxLength={6}
              value={changeNewPin}
              onChange={(e) => setChangeNewPin(e.target.value.replace(/\D/g, "").slice(0, 6))}
              placeholder={s.isVi ? "Mã PIN 6 số mới" : "New 6-digit PIN"}
              className="ov-input text-[12.5px]"
              required
            />
            <input
              type="password"
              inputMode="numeric"
              maxLength={6}
              value={changeConfPin}
              onChange={(e) => setChangeConfPin(e.target.value.replace(/\D/g, "").slice(0, 6))}
              placeholder={s.isVi ? "Nhập lại PIN mới" : "Repeat new PIN"}
              className="ov-input text-[12.5px]"
              required
            />
            <input
              type="password"
              value={changeMasterPw}
              onChange={(e) => setChangeMasterPw(e.target.value)}
              placeholder={s.isVi ? "Mật khẩu chính để xác thực" : "Master password to confirm"}
              className="ov-input text-[12.5px]"
              required
            />
            <button type="submit" disabled={changeBusy} className="ov-btn-primary py-2 text-[12.5px]">
              {changeBusy ? <Loader2 size={13} className="animate-spin inline mr-1" /> : null}
              {s.isVi ? "Cập nhật mã PIN" : "Update PIN"}
            </button>
          </form>
        </div>
      ) : null}

      {/* Regenerate Vault+ Recovery Key Modal */}
      {showRecoveryKeyModal ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <form
            onSubmit={handleRegenerateRecoveryKey}
            className="ov-vps-modal"
            aria-label={s.isVi ? "Khóa khôi phục Vault+" : "Vault+ recovery key"}
          >
            <div className="ov-vps-modal-head">
              <span className="ov-vps-row-icon" data-tone="green"><KeyRound size={16} /></span>
              <strong>{s.isVi ? "Khóa khôi phục Vault+" : "Vault+ recovery key"}</strong>
              <button type="button" className="ov-icon-btn w-7 h-7" onClick={() => setShowRecoveryKeyModal(false)} aria-label={s.close}>
                <X size={15} />
              </button>
            </div>
            <p className="ov-vps-modal-note">
              {status.hasRecoveryConfig
                ? s.isVi
                  ? "Khóa hiện tại không xem lại được. Tạo khóa mới thì khóa cũ hết hiệu lực ngay khi máy chủ chấp nhận, và khóa mới chỉ hiện một lần để anh lưu lại."
                  : "The current key cannot be shown again. A new key replaces it as soon as the server accepts it, and is shown once for you to save."
                : s.isVi
                  ? "Vault+ chưa có khóa khôi phục. Tạo khóa để mở két khi quên thông tin mở khóa; khóa chỉ hiện một lần để anh lưu lại."
                  : "Vault+ has no recovery key yet. Create one to recover if you forget your credential; it is shown once for you to save."}
            </p>
            <input
              type="password"
              value={regenMasterPw}
              onChange={(e) => { setRegenMasterPw(e.target.value); setRegenErr(null); }}
              placeholder={s.isVi ? "Mật khẩu chính để xác thực" : "Master password to confirm"}
              className="ov-input text-[12.5px]"
              required
            />
            {regenErr ? <div className="text-[12px] text-[var(--danger)]">{regenErr}</div> : null}
            <button type="submit" disabled={regenBusy} className="ov-btn-primary py-2 text-[12.5px]">
              {regenBusy ? <Loader2 size={13} className="animate-spin inline mr-1" /> : null}
              {status.hasRecoveryConfig
                ? s.isVi ? "Tạo khóa khôi phục mới" : "Create new recovery key"
                : s.isVi ? "Tạo khóa khôi phục" : "Create recovery key"}
            </button>
          </form>
        </div>
      ) : null}

      {/* Nuclear Wipe Modal */}
      {showWipeModal ? (
        <div className="ov-vp-modal fixed inset-0 z-50 flex items-center justify-center p-4">
          <form
            onSubmit={handleWipeSubmit}
            className="w-full max-w-[360px] bg-[var(--surface)] border-0 rounded-[14px] p-4 flex flex-col gap-2.5"
          >
            <div className="text-[14.5px] font-bold text-[var(--danger)]">{s.vaultPlusWipeCta}</div>
            <p className="text-[12px] text-[var(--text-secondary)] m-0">
              {s.isVi
                ? status.unlocked
                  ? `Hành động này xóa vĩnh viễn ${activeItemCount} tài liệu, ${allFolders.length} thư mục và khóa của Vault+. Không thể hoàn tác. Nhập mật khẩu chính và gõ XOA VAULT+ để xác nhận.`
                  : "Hành động này xóa vĩnh viễn toàn bộ tài liệu, thư mục và khóa của Vault+. Không thể hoàn tác. Nhập mật khẩu chính và gõ XOA VAULT+ để xác nhận."
                : status.unlocked
                  ? `This permanently deletes ${activeItemCount} documents, ${allFolders.length} folders and the Vault+ keys. It cannot be undone. Enter your master password and type XOA VAULT+ to confirm.`
                  : "This permanently deletes all Vault+ documents, folders and keys. It cannot be undone. Enter your master password and type XOA VAULT+ to confirm."}
            </p>
            <input
              type="text"
              value={wipeTyped}
              onChange={(e) => { setWipeTyped(e.target.value); setWipeErr(null); }}
              placeholder={s.isVi ? "Nhập XOA VAULT+ để xác nhận" : "Type XOA VAULT+ to confirm"}
              className="ov-input text-[12.5px]"
              autoComplete="off"
              required
            />
            <input
              type="password"
              value={wipeMasterPw}
              onChange={(e) => {
                setWipeMasterPw(e.target.value);
                setWipeErr(null);
              }}
              placeholder={s.enterMasterPrompt}
              className="ov-input text-[12.5px]"
              required
            />
            {wipeErr ? <div className="text-[12px] text-[var(--danger)]">{wipeErr}</div> : null}
            <div className="flex justify-end gap-2 mt-1">
              <button
                type="button"
                onClick={() => setShowWipeModal(false)}
                className="ov-btn-ghost px-3 py-1.5 text-[12px]"
              >
                {s.cancel}
              </button>
              <button
                type="submit"
                disabled={wipeBusy || wipeTyped.trim() !== "XOA VAULT+"}
                className="px-3 py-1.5 rounded-[8px] bg-[var(--danger)] text-white font-semibold text-[12px] border-0 cursor-pointer disabled:opacity-45 disabled:cursor-not-allowed"
              >
                {wipeBusy ? <Loader2 size={12} className="animate-spin inline mr-1" /> : null}
                {s.deletePermanently}
              </button>
            </div>
          </form>
        </div>
      ) : null}

      {previewItem ? (
        <SafePreviewModal
          item={previewItem}
          folders={allFolders}
          language={language}
          onClose={handleClosePreview}
          onUpdated={loadItems}
          onSafeLocked={handleSafeLockedFromModal}
          onToast={onToast}
        />
      ) : null}
    </div>
  );
}

