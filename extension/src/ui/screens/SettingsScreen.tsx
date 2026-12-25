import {
  base64ToBytes,
  extractVaultTextFromZip,
  parseUniversalVaultImport,
} from "@openvault/crypto-core";
import {
  AlertTriangle,
  BookOpen,
  Camera,
  Check,
  CheckCircle2,
  ChevronDown,
  ChevronRight,
  CloudUpload,
  Database,
  Download,
  Eraser,
  ExternalLink,
  Globe,
  History,
  Info,
  Lock,
  LogOut,
  Monitor,
  Moon,
  RefreshCw,
  Settings as SettingsIcon,
  ShieldCheck,
  SlidersHorizontal,
  Sparkles,
  Sun,
  Trash2,
  Upload,
  X,
} from "../components/twotone.js";
import { useEffect, useRef, useState } from "react";
import {
  formatLocalTimestamp,
  getStrings,
  resolveAppLanguage,
  type AppLanguage,
} from "../../shared/i18n.js";
import { compressImageFileToBase64, normalizeAvatarDataUrl } from "../../shared/media.js";
import {
  ACCENT_PRESETS,
  applyAccentPreset,
  applyColorScheme,
  getResolvedSystemScheme,
  readAccentPreset,
  readColorSchemePreference,
  subscribeColorSchemeSync,
  type AccentPresetId,
  type ColorSchemePreference,
} from "../../shared/theme.js";
import type {
  DefaultManagerControlStatus,
  DeviceSessionInfo,
  ExtensionSettings,
  R2BackupItem,
} from "../../shared/types.js";
import { ConfirmDialog } from "../components/ConfirmDialog.js";
import { OpenVaultLogo } from "../components/OpenVaultLogo.js";
import { sendBg } from "../components/bridge.js";

type SettingsTab =
  | "account"
  | "security"
  | "privacy"
  | "autofill"
  | "notifications"
  | "general"
  | "backup"
  | "advanced"
  | "about";

interface SettingsScreenProps {
  email: string;
  accountName?: string | null;
  serverUrl?: string;
  itemCount?: number;
  lastSyncAt: string | null;
  settings: ExtensionSettings;
  pinEnabled: boolean;
  pinRequireMasterOnRestart: boolean;
  pinMaxAttempts: number;
  defaultManagerControl?: DefaultManagerControlStatus;
  onUpdateSettings: (partial: Partial<ExtensionSettings>) => Promise<void>;
  onAvatarUpdated: (settings: ExtensionSettings) => void;
  onPinUpdated: () => Promise<void>;
  onImported: () => Promise<void>;
  onSyncNow?: () => Promise<void>;
  onLock: () => Promise<void>;
  onLogout: (allDevices: boolean) => Promise<void>;
  onReplayTour?: () => void;
  onClose?: () => void;
  onToast: (text: string, tone?: "info" | "success" | "error") => void;
}

function Switch({
  checked,
  onChange,
  label,
  disabled,
}: {
  checked: boolean;
  onChange: (v: boolean) => void;
  label: string;
  disabled?: boolean;
}) {
  return (
    <label className="ov-switch shrink-0" aria-label={label}>
      <input
        type="checkbox"
        role="switch"
        aria-checked={checked}
        checked={checked}
        disabled={disabled}
        onChange={(e) => onChange(e.target.checked)}
      />
      <span className="ov-switch-track" />
    </label>
  );
}

function ToggleRow({
  title,
  description,
  checked,
  onChange,
  disabled,
}: {
  title: string;
  description?: string;
  checked: boolean;
  onChange: (v: boolean) => void;
  disabled?: boolean;
}) {
  return (
    <div className="ov-set-row">
      <div className="ov-set-row-copy">
        <div className="ov-set-row-title">{title}</div>
        {description ? <div className="ov-set-row-desc">{description}</div> : null}
      </div>
      <Switch checked={checked} onChange={onChange} label={title} disabled={disabled} />
    </div>
  );
}

function UnavailableRow({
  title,
  description,
  badge,
}: {
  title: string;
  description: string;
  badge: string;
}) {
  return (
    <div className="ov-set-row" data-unavailable="true">
      <div className="ov-set-row-copy">
        <div className="ov-set-row-title">{title}</div>
        <div className="ov-set-row-desc">{description}</div>
      </div>
      <span className="ov-set-soon">{badge}</span>
    </div>
  );
}

function PaneHead({
  icon,
  tone,
  title,
  subtitle,
}: {
  icon: React.ReactNode;
  tone: string;
  title: string;
  subtitle: string;
}) {
  return (
    <div className="ov-set-pane-head">
      <span className="ov-set-pane-icon" data-tone={tone} aria-hidden="true">
        {icon}
      </span>
      <div className="min-w-0">
        <h2>{title}</h2>
        <p>{subtitle}</p>
      </div>
    </div>
  );
}

function openExternalUrl(url: string) {
  if (typeof chrome !== "undefined" && chrome.tabs?.create) {
    void chrome.tabs.create({ url });
  } else {
    window.open(url, "_blank", "noopener,noreferrer");
  }
}

export function SettingsScreen({
  email,
  accountName,
  serverUrl,
  itemCount,
  lastSyncAt,
  settings,
  pinEnabled,
  pinRequireMasterOnRestart,
  pinMaxAttempts,
  defaultManagerControl,
  onUpdateSettings,
  onAvatarUpdated,
  onPinUpdated,
  onImported,
  onSyncNow,
  onLock,
  onLogout,
  onReplayTour,
  onClose,
  onToast,
}: SettingsScreenProps) {
  const lang: AppLanguage = resolveAppLanguage(settings.language, settings.languageExplicit);
  const s = getStrings(lang);
  const vi = s.isVi;

  const [tab, setTab] = useState<SettingsTab>("general");
  const [schemePref, setSchemePref] = useState<ColorSchemePreference>(() =>
    readColorSchemePreference(),
  );
  const [accentPreset, setAccentPreset] = useState<AccentPresetId>(() => readAccentPreset());
  const [systemScheme] = useState<"light" | "dark">(() => getResolvedSystemScheme());
  const [r2Backups, setR2Backups] = useState<R2BackupItem[]>([]);
  const [backupsLoaded, setBackupsLoaded] = useState(false);
  const [backingUp, setBackingUp] = useState(false);
  const [backingUpEncrypted, setBackingUpEncrypted] = useState(false);
  const [uploadingOvbk, setUploadingOvbk] = useState(false);
  const [restoringBackup, setRestoringBackup] = useState(false);
  const [r2DownloadKey, setR2DownloadKey] = useState<string | null>(null);
  const [r2DownloadPw, setR2DownloadPw] = useState("");
  const [downloadingR2, setDownloadingR2] = useState(false);
  const [importing, setImporting] = useState(false);
  const [confirmLogoutOpen, setConfirmLogoutOpen] = useState(false);
  const [confirmClearCacheOpen, setConfirmClearCacheOpen] = useState(false);
  const [clearingCache, setClearingCache] = useState(false);
  const [showPinSetup, setShowPinSetup] = useState(false);
  const [pinValue, setPinValue] = useState("");
  const [pinConfirm, setPinConfirm] = useState("");
  const [requireMasterOnRestart, setRequireMasterOnRestart] =
    useState(pinRequireMasterOnRestart);
  const [savingPin, setSavingPin] = useState(false);
  const [basicAuthHosts, setBasicAuthHosts] = useState<string[]>([]);
  const [devices, setDevices] = useState<DeviceSessionInfo[] | null>(null);
  const [devicesError, setDevicesError] = useState(false);
  const [revokeTarget, setRevokeTarget] = useState<DeviceSessionInfo | null>(null);
  const [revokeOthersOpen, setRevokeOthersOpen] = useState(false);
  const [deleteBackupTarget, setDeleteBackupTarget] = useState<R2BackupItem | null>(null);
  const [syncingNow, setSyncingNow] = useState(false);
  const [shortcut, setShortcut] = useState<string | null>(null);
  const [langMenuOpen, setLangMenuOpen] = useState(false);
  const [aboutModal, setAboutModal] = useState<{ title: string; lines: string[] } | null>(null);
  const aboutDialogRef = useRef<HTMLDialogElement>(null);
  const r2DownloadDialogRef = useRef<HTMLDialogElement>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const restoreBackupInputRef = useRef<HTMLInputElement>(null);
  const avatarInputRef = useRef<HTMLInputElement>(null);

  const manifestVersion =
    (typeof chrome !== "undefined" && chrome.runtime?.getManifest?.().version) || "0.0.5";
  const avatarDataUrl = normalizeAvatarDataUrl(settings.accountAvatarBase64);
  const displayName = accountName?.trim() || email.split("@")[0] || "OpenVault";
  const accountInitial = (displayName[0] ?? "O").toUpperCase();
  const syncTimeLabel = lastSyncAt
    ? new Date(lastSyncAt).toLocaleTimeString(lang === "vi" ? "vi-VN" : "en-US", {
        hour: "2-digit",
        minute: "2-digit",
        hour12: false,
      })
    : vi
      ? "Chưa đồng bộ"
      : "Not synced yet";
  const serverHost = (() => {
    if (!serverUrl) return null;
    try {
      return new URL(serverUrl).host;
    } catch {
      return serverUrl;
    }
  })();

  useEffect(() => {
    const dlg = aboutDialogRef.current;
    if (!dlg) return;
    if (aboutModal && !dlg.open) dlg.showModal();
    else if (!aboutModal && dlg.open) dlg.close();
  }, [aboutModal]);

  useEffect(() => {
    const dlg = r2DownloadDialogRef.current;
    if (!dlg) return;
    if (r2DownloadKey && !dlg.open) dlg.showModal();
    else if (!r2DownloadKey && dlg.open) dlg.close();
  }, [r2DownloadKey]);

  useEffect(() => subscribeColorSchemeSync((next) => setSchemePref(next)), []);

  const loadBackups = async () => {
    try {
      const list = await sendBg<R2BackupItem[]>({ type: "LIST_R2_BACKUPS" });
      setR2Backups(list.slice(0, 6));
    } catch {
      setR2Backups([]);
    } finally {
      setBackupsLoaded(true);
    }
  };

  const loadDevices = async () => {
    try {
      const list = await sendBg<DeviceSessionInfo[]>({ type: "LIST_DEVICES" });
      setDevices(list);
      setDevicesError(false);
    } catch {
      setDevices(null);
      setDevicesError(true);
    }
  };

  useEffect(() => {
    void loadBackups();
    void loadDevices();
    void (async () => {
      try {
        const list = await sendBg<string[]>({ type: "GET_BASIC_AUTH_HOSTS" });
        setBasicAuthHosts(list);
      } catch {
        setBasicAuthHosts([]);
      }
    })();
    try {
      chrome.commands?.getAll?.((commands) => {
        const open = commands.find((c) => c.name === "_execute_action") ?? commands[0];
        setShortcut(open?.shortcut || null);
      });
    } catch {
      setShortcut(null);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const handleSyncNow = async () => {
    if (!onSyncNow || syncingNow) return;
    setSyncingNow(true);
    try {
      await onSyncNow();
      void loadDevices();
    } finally {
      setSyncingNow(false);
    }
  };

  const handleAvatarUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const b64 = await compressImageFileToBase64(file, 144, 0.8);
      const next = await sendBg<ExtensionSettings>({
        type: "SET_ACCOUNT_AVATAR",
        avatarBase64: b64,
      });
      onAvatarUpdated(next);
      onToast(vi ? "Đã cập nhật & đồng bộ ảnh đại diện" : "Avatar updated & synced", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Could not update avatar", "error");
    } finally {
      if (avatarInputRef.current) avatarInputRef.current.value = "";
    }
  };

  const handleRemoveAvatar = async () => {
    try {
      const next = await sendBg<ExtensionSettings>({
        type: "SET_ACCOUNT_AVATAR",
        avatarBase64: null,
      });
      onAvatarUpdated(next);
      onToast(vi ? "Đã xóa ảnh đại diện" : "Avatar removed", "info");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Could not remove avatar", "error");
    }
  };

  const handleSavePin = async (e: React.FormEvent) => {
    e.preventDefault();
    if (pinValue.length < 6 || !/^\d+$/.test(pinValue)) {
      onToast(vi ? "Mã PIN phải gồm ít nhất 6 chữ số." : "PIN must be at least 6 digits.", "error");
      return;
    }
    if (pinValue !== pinConfirm) {
      onToast(vi ? "Mã PIN xác nhận không khớp." : "PINs do not match.", "error");
      return;
    }
    setSavingPin(true);
    try {
      await sendBg({
        type: "SET_PIN",
        pin: pinValue,
        requireMasterOnRestart,
        maxAttempts: settings.pinMaxAttempts,
      });
      setPinValue("");
      setPinConfirm("");
      setShowPinSetup(false);
      await onPinUpdated();
      onToast(vi ? "Đã bật mở khóa bằng mã PIN" : "PIN unlock enabled", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed to save PIN", "error");
    } finally {
      setSavingPin(false);
    }
  };

  const handleDisablePin = async () => {
    try {
      await sendBg({ type: "DISABLE_PIN" });
      await onPinUpdated();
      onToast(vi ? "Đã tắt mở khóa bằng mã PIN" : "PIN unlock disabled", "info");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed to disable PIN", "error");
    }
  };

  const handleRevokeBasicAuthHost = async (host: string) => {
    try {
      await sendBg({ type: "REVOKE_BASIC_AUTH_HOST", host });
      setBasicAuthHosts((prev) => prev.filter((h) => h !== host));
      onToast(
        vi ? `Đã thu hồi quyền Basic Auth của ${host}.` : `Revoked Basic Auth for ${host}.`,
        "info",
      );
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    }
  };

  const handleThemeChange = (pref: ColorSchemePreference) => {
    setSchemePref(pref);
    applyColorScheme(pref);
  };

  const handleClearCache = async () => {
    setClearingCache(true);
    try {
      await sendBg({ type: "CLEAR_CACHE" });
      onToast(
        vi
          ? "Đã xóa bộ nhớ đệm mã hóa. Kho sẽ tải lại từ máy chủ khi mở."
          : "Encrypted cache cleared. The vault will reload from the server.",
        "success",
      );
      if (onSyncNow) await onSyncNow();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    } finally {
      setClearingCache(false);
    }
  };

  const handleRevokeDevice = async (device: DeviceSessionInfo) => {
    try {
      await sendBg({ type: "REVOKE_DEVICE", sessionId: device.sessionId });
      if (device.isCurrent) {
        onToast(
          vi ? "Đã thu hồi thiết bị này. Đang đăng xuất..." : "This device was revoked. Signing out...",
          "info",
        );
        await onLogout(false);
        return;
      }
      onToast(vi ? "Đã đăng xuất thiết bị đó" : "That device was signed out", "success");
      await loadDevices();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Failed", "error");
    }
  };

  const handleRevokeOthers = async () => {
    const others = (devices ?? []).filter((d) => !d.isCurrent);
    let failed = 0;
    for (const device of others) {
      try {
        await sendBg({ type: "REVOKE_DEVICE", sessionId: device.sessionId });
      } catch {
        failed += 1;
      }
    }
    await loadDevices();
    if (failed > 0) {
      onToast(
        vi ? `Có ${failed} thiết bị chưa thu hồi được` : `${failed} device(s) could not be revoked`,
        "error",
      );
    } else {
      onToast(
        vi ? "Đã đăng xuất khỏi tất cả thiết bị khác" : "Signed out of all other devices",
        "success",
      );
    }
  };

  const handleR2Backup = async () => {
    setBackingUp(true);
    try {
      const res = await sendBg<{ cipherCount: number; bytes: number }>({
        type: "TRIGGER_R2_BACKUP",
      });
      onToast(
        vi ? `Đã sao lưu ${res.cipherCount} mục lên máy chủ` : `Backed up ${res.cipherCount} items`,
        "success",
      );
      await loadBackups();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Backup failed", "error");
    } finally {
      setBackingUp(false);
    }
  };

  const downloadBlob = (blob: Blob, filename: string) => {
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    a.click();
    URL.revokeObjectURL(url);
  };

  const handleExportEncrypted = async () => {
    try {
      const jsonText = await sendBg<string>({ type: "EXPORT_ENCRYPTED_BACKUP" });
      downloadBlob(
        new Blob([jsonText], { type: "application/json" }),
        `openvault-encrypted-backup-${new Date().toISOString().slice(0, 10)}.json`,
      );
      onToast(vi ? "Đã tải bản sao lưu mã hóa JSON" : "Downloaded encrypted JSON backup", "success");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Export failed", "error");
    }
  };

  const handleExportClientEncrypted = async () => {
    setBackingUpEncrypted(true);
    try {
      const res = await sendBg<{
        envelopeB64: string;
        fingerprintHex: string;
        cipherCount: number;
        filename: string;
      }>({ type: "EXPORT_CLIENT_ENCRYPTED_BACKUP" });
      downloadBlob(
        new Blob([base64ToBytes(res.envelopeB64)], { type: "application/octet-stream" }),
        res.filename,
      );
      onToast(
        vi
          ? `Đã tải ${res.filename} — máy chủ không đọc được tệp này.`
          : `Downloaded ${res.filename} — the server cannot read this file.`,
        "success",
      );
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Export failed", "error");
    } finally {
      setBackingUpEncrypted(false);
    }
  };

  const handleUploadOvbkToR2 = async () => {
    setUploadingOvbk(true);
    try {
      const res = await sendBg<{ cipherCount: number }>({ type: "UPLOAD_CLIENT_ENCRYPTED_BACKUP" });
      onToast(
        vi
          ? `Đã tải bản sao lưu mã hóa (${res.cipherCount} mục) lên máy chủ`
          : `Uploaded encrypted backup (${res.cipherCount} items)`,
        "success",
      );
      await loadBackups();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Upload failed", "error");
    } finally {
      setUploadingOvbk(false);
    }
  };

  const handleConfirmR2Download = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!r2DownloadKey || !r2DownloadPw) return;
    setDownloadingR2(true);
    try {
      const res = await sendBg<{ dataB64: string; filename: string; contentType: string }>({
        type: "DOWNLOAD_R2_BACKUP",
        key: r2DownloadKey,
        masterPassword: r2DownloadPw,
      });
      downloadBlob(new Blob([base64ToBytes(res.dataB64)], { type: res.contentType }), res.filename);
      onToast(vi ? `Đã tải ${res.filename}` : `Downloaded ${res.filename}`, "success");
      setR2DownloadKey(null);
      setR2DownloadPw("");
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Download failed", "error");
    } finally {
      setDownloadingR2(false);
    }
  };

  const handleDeleteBackup = async (backup: R2BackupItem) => {
    try {
      await sendBg({ type: "DELETE_R2_BACKUP", key: backup.key });
      onToast(vi ? "Đã xóa bản sao lưu trên máy chủ" : "Server backup deleted", "success");
      await loadBackups();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Delete failed", "error");
    }
  };

  const handleRestoreClientEncryptedFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setRestoringBackup(true);
    try {
      const buf = new Uint8Array(await file.arrayBuffer());
      let binary = "";
      const chunkSize = 0x8000;
      for (let i = 0; i < buf.length; i += chunkSize) {
        binary += String.fromCharCode(...buf.subarray(i, i + chunkSize));
      }
      const res = await sendBg<{ importedFolders: number; importedCiphers: number }>({
        type: "RESTORE_CLIENT_ENCRYPTED_BACKUP",
        envelopeB64: btoa(binary),
      });
      onToast(s.backupRestored(res.importedFolders, res.importedCiphers), "success");
      await onImported();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Restore failed", "error");
    } finally {
      setRestoringBackup(false);
      if (restoreBackupInputRef.current) restoreBackupInputRef.current.value = "";
    }
  };

  const handleImportFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setImporting(true);
    try {
      const IMPORT_MAX_FILE_BYTES = 20 * 1024 * 1024;
      const IMPORT_MAX_TEXT_BYTES = 50 * 1024 * 1024;
      const IMPORT_MAX_ITEMS = 10_000;
      if (file.size > IMPORT_MAX_FILE_BYTES) {
        onToast(vi ? "Tệp nhập vượt quá 20 MB." : "Import file exceeds 20 MB.", "error");
        return;
      }
      let rawText: string;
      if (file.name.toLowerCase().endsWith(".zip")) {
        const bytes = new Uint8Array(await file.arrayBuffer());
        rawText = (await extractVaultTextFromZip(bytes)).text;
      } else {
        rawText = await file.text();
      }
      if (rawText.length > IMPORT_MAX_TEXT_BYTES) {
        onToast(vi ? "Tệp nhập vượt quá 50 MB sau khi giải nén." : "Import exceeds 50 MB.", "error");
        return;
      }
      const preview = parseUniversalVaultImport(rawText);
      const itemCountInFile = preview.exportData.items?.length ?? 0;
      if (itemCountInFile === 0) {
        onToast(vi ? "Không tìm thấy mục nào trong tệp đã chọn." : "No items found in file.", "error");
        return;
      }
      if (itemCountInFile > IMPORT_MAX_ITEMS) {
        onToast(vi ? "Tệp nhập vượt quá 10.000 mục." : "Import exceeds 10,000 items.", "error");
        return;
      }
      const res = await sendBg<{ importedFolders: number; importedCiphers: number }>({
        type: "IMPORT_BITWARDEN_JSON",
        rawJson: rawText,
      });
      onToast(
        vi
          ? `Đã mã hóa & nhập ${res.importedCiphers} mục (${res.importedFolders} thư mục)`
          : `Encrypted & imported ${res.importedCiphers} items (${res.importedFolders} folders)`,
        "success",
      );
      await onImported();
    } catch (err) {
      onToast(err instanceof Error ? err.message : "Invalid import file", "error");
    } finally {
      setImporting(false);
      if (fileInputRef.current) fileInputRef.current.value = "";
    }
  };

  const isControlledByOtherOrPolicy =
    defaultManagerControl === "controlled_by_other_extensions" ||
    defaultManagerControl === "not_controllable";
  const themeLabel =
    schemePref === "system"
      ? vi
        ? "Hệ thống"
        : "System"
      : schemePref === "dark"
        ? vi
          ? "Tối"
          : "Dark"
        : vi
          ? "Sáng"
          : "Light";
  const languageLabel = !settings.languageExplicit
    ? "Chrome"
    : lang === "vi"
      ? "Tiếng Việt"
      : "English";

  const navItem = (
    id: SettingsTab,
    icon: React.ReactNode,
    tone: string,
    label: string,
    meta?: React.ReactNode,
  ) => (
    <button
      key={id}
      type="button"
      data-active={tab === id}
      className="ov-set-nav-item"
      onClick={() => setTab(id)}
    >
      <span className="ov-set-nav-icon" data-tone={tone} aria-hidden="true">
        {icon}
      </span>
      <span className="ov-set-nav-label">{label}</span>
      {meta}
      <ChevronRight size={15} className="ov-set-nav-chevron" aria-hidden="true" />
    </button>
  );

  const avatarButton = (className: string, cameraSize: number) => (
    <button
      type="button"
      onClick={() => avatarInputRef.current?.click()}
      className={className}
      title={s.changeAvatar}
      aria-label={s.changeAvatar}
    >
      {avatarDataUrl ? <img src={avatarDataUrl} alt="" /> : <span>{accountInitial}</span>}
      <span className="ov-set-avatar-camera" aria-hidden="true">
        <Camera size={cameraSize} />
      </span>
    </button>
  );

  return (
    <div className="ov-set">
      <input
        ref={avatarInputRef}
        type="file"
        accept="image/*"
        className="sr-only"
        onChange={(e) => void handleAvatarUpload(e)}
      />

      <header className="ov-set-head">
        <div className="ov-set-head-title">
          <span className="ov-set-head-icon" aria-hidden="true">
            <SettingsIcon size={17} />
          </span>
          <div className="min-w-0">
            <div className="ov-set-head-line">
              <h1>{s.settingsTitle}</h1>
              <span className="ov-set-sync-pill">
                <i aria-hidden="true" />
                {vi ? "Đồng bộ" : "Synced"} · {syncTimeLabel}
              </span>
            </div>
            <p>
              {vi
                ? "Tùy chỉnh tài khoản, bảo mật & tiện ích mở rộng"
                : "Account, security & extension preferences"}
            </p>
          </div>
        </div>
        <div className="ov-set-head-actions">
          <button type="button" className="ov-set-lock-btn" onClick={() => void onLock()}>
            <Lock size={14} aria-hidden="true" />
            <span>{vi ? "Khóa" : "Lock"}</span>
          </button>
          {onClose ? (
            <button
              type="button"
              className="ov-set-close-btn"
              onClick={onClose}
              aria-label={s.close}
            >
              <X size={16} aria-hidden="true" />
            </button>
          ) : null}
        </div>
      </header>

      <div className="ov-set-workspace">
        <aside className="ov-set-left">
          <button
            type="button"
            data-active={tab === "account"}
            className="ov-set-identity"
            onClick={() => setTab("account")}
            aria-label={vi ? "Tài khoản hiện tại" : "Current account"}
          >
            <span className="ov-set-identity-avatar" aria-hidden="true">
              {avatarDataUrl ? <img src={avatarDataUrl} alt="" /> : accountInitial}
            </span>
            <span className="ov-set-identity-copy">
              <strong>{displayName}</strong>
              <small>{email}</small>
            </span>
            <ChevronRight size={16} className="ov-set-nav-chevron" aria-hidden="true" />
          </button>

          <section aria-label={vi ? "Tài khoản và bảo mật" : "Account and security"}>
            <h2 className="ov-set-group-title">
              {vi ? "Tài khoản & Bảo mật" : "Account & Security"}
            </h2>
            <div className="ov-set-nav-card">
              {navItem(
                "security",
                <Lock size={15} />,
                "emerald",
                vi ? "Bảo mật" : "Security",
                <span className="ov-set-nav-meta">
                  {pinEnabled ? (vi ? "PIN & Mật khẩu" : "PIN & Password") : vi ? "Mật khẩu" : "Password"}
                </span>,
              )}
              {navItem(
                "privacy",
                <ShieldCheck size={15} />,
                "teal",
                vi ? "Quyền riêng tư" : "Privacy",
              )}
              <div className="ov-set-nav-item" data-static="true">
                <button
                  type="button"
                  className="ov-set-nav-main"
                  data-active={tab === "autofill"}
                  onClick={() => setTab("autofill")}
                >
                  <span className="ov-set-nav-icon" data-tone="violet" aria-hidden="true">
                    <Sparkles size={15} />
                  </span>
                  <span className="ov-set-nav-label">{vi ? "Tự động điền" : "Autofill"}</span>
                </button>
                <Switch
                  checked={settings.showInlineAutofill}
                  label={vi ? "Bật tự động điền" : "Enable autofill"}
                  onChange={(v) => void onUpdateSettings({ showInlineAutofill: v })}
                />
              </div>
            </div>
          </section>

          <section aria-label={vi ? "Dữ liệu và hệ thống" : "Data and system"}>
            <h2 className="ov-set-group-title">{vi ? "Dữ liệu & Hệ thống" : "Data & System"}</h2>
            <div className="ov-set-nav-card">
              {navItem(
                "notifications",
                <History size={15} />,
                "amber",
                vi ? "Nhắc nhở & Thông báo" : "Reminders & Alerts",
                <span className="ov-set-nav-meta">
                  {settings.showWatchtowerBadge
                    ? vi
                      ? "Đang bật"
                      : "On"
                    : vi
                      ? "Đang tắt"
                      : "Off"}
                </span>,
              )}
              {navItem(
                "general",
                <SlidersHorizontal size={15} />,
                "indigo",
                vi ? "Chung & Giao diện" : "General & Appearance",
                <span className="ov-set-nav-meta">{themeLabel}</span>,
              )}
              {navItem(
                "backup",
                <CloudUpload size={15} />,
                "sky",
                vi ? "Sao lưu & Nhập/Xuất" : "Backup & Import/Export",
              )}
              {navItem(
                "advanced",
                <Database size={15} />,
                "slate",
                vi ? "Nâng cao" : "Advanced",
              )}
              {navItem(
                "about",
                <Info size={15} />,
                "blue",
                vi ? "Giới thiệu" : "About",
                <span className="ov-set-nav-meta ov-set-mono">v{manifestVersion}</span>,
              )}
            </div>
          </section>
        </aside>

        <main className="ov-set-right">
          <div className="ov-set-detail">
            {tab === "account" ? (
              <>
                <section className="ov-set-account-hero">
                  <div className="ov-set-account-hero-top">
                    <div className="ov-set-account-who">
                      {avatarButton("ov-set-account-avatar", 11)}
                      <div className="min-w-0">
                        <strong>{displayName}</strong>
                        <small>{email}</small>
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ov-set-account-sync"
                      disabled={!onSyncNow || syncingNow}
                      onClick={() => void handleSyncNow()}
                    >
                      <i aria-hidden="true" />
                      <span>
                        {syncingNow
                          ? vi
                            ? "Đang đồng bộ..."
                            : "Syncing..."
                          : `${vi ? "Đồng bộ" : "Synced"} ${syncTimeLabel}`}
                      </span>
                      <RefreshCw
                        size={13}
                        className={syncingNow ? "animate-spin" : ""}
                        aria-hidden="true"
                      />
                    </button>
                  </div>
                  <div className="ov-set-account-stats">
                    <div>
                      <strong>{itemCount ?? "—"}</strong>
                      <small>{vi ? "Mục đã lưu" : "Saved items"}</small>
                    </div>
                    <div>
                      <strong>{devices ? devices.length : "—"}</strong>
                      <small>{vi ? "Thiết bị" : "Devices"}</small>
                    </div>
                    <div>
                      <strong className="ov-set-mono">v{manifestVersion}</strong>
                      <small>Extension</small>
                    </div>
                  </div>
                </section>

                <h3 className="ov-set-section-title">{vi ? "Thông tin cơ bản" : "Basic info"}</h3>
                <div className="ov-set-card">
                  <div className="ov-set-row">
                    <span className="ov-set-row-desc">{vi ? "Tên hiển thị" : "Display name"}</span>
                    <span className="ov-set-row-value">{displayName}</span>
                  </div>
                  <div className="ov-set-row">
                    <span className="ov-set-row-desc">Email</span>
                    <span className="ov-set-row-value ov-set-truncate">{email}</span>
                  </div>
                  {serverHost ? (
                    <div className="ov-set-row">
                      <span className="ov-set-row-desc">{vi ? "Máy chủ đồng bộ" : "Sync server"}</span>
                      <span className="ov-set-row-value ov-set-mono ov-set-truncate">{serverHost}</span>
                    </div>
                  ) : null}
                  {avatarDataUrl ? (
                    <div className="ov-set-row">
                      <span className="ov-set-row-desc">{vi ? "Ảnh đại diện" : "Avatar"}</span>
                      <button
                        type="button"
                        className="ov-set-mini-btn"
                        onClick={() => void handleRemoveAvatar()}
                      >
                        <Trash2 size={13} aria-hidden="true" />
                        {vi ? "Xóa ảnh" : "Remove"}
                      </button>
                    </div>
                  ) : null}
                </div>

                <h3 className="ov-set-section-title">
                  {vi ? "Bảo mật & Thiết bị" : "Security & Devices"}
                </h3>
                <div className="ov-set-card">
                  <UnavailableRow
                    title={vi ? "Đổi mật khẩu chính" : "Change master password"}
                    description={
                      vi
                        ? "Đổi trên ứng dụng OpenVault Android để giữ an toàn phiên đăng nhập."
                        : "Change it in the OpenVault Android app to keep sessions safe."
                    }
                    badge={vi ? "Trên Android" : "On Android"}
                  />
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Thiết bị đã đăng nhập" : "Signed-in devices"}
                      </div>
                      <div className="ov-set-row-desc">
                        {devicesError
                          ? vi
                            ? "Không tải được danh sách. Kiểm tra kết nối rồi thử lại."
                            : "Could not load the list. Check connection and retry."
                          : devices === null
                            ? vi
                              ? "Đang tải..."
                              : "Loading..."
                            : vi
                              ? `${devices.length} phiên đang hoạt động`
                              : `${devices.length} active session(s)`}
                      </div>
                    </div>
                    <button type="button" className="ov-set-mini-btn" onClick={() => void loadDevices()}>
                      <RefreshCw size={13} aria-hidden="true" />
                      {vi ? "Tải lại" : "Reload"}
                    </button>
                  </div>
                  {(devices ?? []).map((device) => (
                    <div key={device.sessionId} className="ov-set-row ov-set-device-row">
                      <div className="ov-set-row-copy">
                        <div className="ov-set-row-title ov-set-truncate">
                          {device.deviceLabel || (vi ? "Thiết bị" : "Device")}
                          {device.isCurrent ? (
                            <span className="ov-set-current-badge">
                              {vi ? "Thiết bị này" : "This device"}
                            </span>
                          ) : null}
                        </div>
                        <div className="ov-set-row-desc">
                          {vi ? "Dùng lần cuối" : "Last used"} ·{" "}
                          {formatLocalTimestamp(device.lastUsedAt, lang)}
                        </div>
                      </div>
                      <button
                        type="button"
                        className="ov-set-revoke-btn"
                        onClick={() => setRevokeTarget(device)}
                      >
                        {vi ? "Thu hồi" : "Revoke"}
                      </button>
                    </div>
                  ))}
                  {(devices ?? []).some((d) => !d.isCurrent) ? (
                    <div className="ov-set-row">
                      <div className="ov-set-row-copy">
                        <div className="ov-set-row-title">
                          {vi ? "Đăng xuất khỏi tất cả thiết bị khác" : "Sign out all other devices"}
                        </div>
                        <div className="ov-set-row-desc">
                          {vi
                            ? "Thiết bị này vẫn giữ đăng nhập."
                            : "This device stays signed in."}
                        </div>
                      </div>
                      <button
                        type="button"
                        className="ov-set-revoke-btn"
                        onClick={() => setRevokeOthersOpen(true)}
                      >
                        {vi ? "Đăng xuất" : "Sign out"}
                      </button>
                    </div>
                  ) : null}
                </div>
              </>
            ) : null}

            {tab === "general" ? (
              <>
                <PaneHead
                  icon={<SlidersHorizontal size={17} />}
                  tone="indigo"
                  title={vi ? "Chung & Giao diện" : "General & Appearance"}
                  subtitle={
                    vi
                      ? "Chủ đề hiển thị, ngôn ngữ và tùy chọn trình duyệt"
                      : "Theme, language and browser options"
                  }
                />
                <div className="ov-set-card">
                  <div className="ov-set-row">
                    <span className="ov-set-row-label">
                      <Sparkles size={15} aria-hidden="true" />
                      {vi ? "Chủ đề hiển thị" : "Theme"}
                    </span>
                    <div className="ov-set-segmented" role="group" aria-label={vi ? "Chủ đề" : "Theme"}>
                      {(
                        [
                          { id: "system", label: vi ? "Hệ thống" : "System", icon: <Monitor size={13} /> },
                          { id: "light", label: vi ? "Sáng" : "Light", icon: <Sun size={13} /> },
                          { id: "dark", label: vi ? "Tối" : "Dark", icon: <Moon size={13} /> },
                        ] as const
                      ).map((opt) => (
                        <button
                          key={opt.id}
                          type="button"
                          data-active={schemePref === opt.id}
                          onClick={() => handleThemeChange(opt.id)}
                          title={
                            opt.id === "system"
                              ? `${opt.label} (${systemScheme === "dark" ? (vi ? "Tối" : "Dark") : vi ? "Sáng" : "Light"})`
                              : opt.label
                          }
                        >
                          {opt.icon}
                          <span>{opt.label}</span>
                        </button>
                      ))}
                    </div>
                  </div>

                  <div className="ov-set-row ov-set-row-relative">
                    <span className="ov-set-row-label">
                      <Globe size={15} aria-hidden="true" />
                      {vi ? "Ngôn ngữ" : "Language"}
                    </span>
                    <button
                      type="button"
                      className="ov-set-select-btn"
                      aria-haspopup="listbox"
                      aria-expanded={langMenuOpen}
                      onClick={() => setLangMenuOpen((v) => !v)}
                    >
                      <span>{languageLabel}</span>
                      <ChevronDown
                        size={14}
                        className={langMenuOpen ? "ov-set-chevron-open" : ""}
                        aria-hidden="true"
                      />
                    </button>
                    {langMenuOpen ? (
                      <>
                        <button
                          type="button"
                          className="ov-set-menu-scrim"
                          aria-label={s.close}
                          onClick={() => setLangMenuOpen(false)}
                        />
                        <div className="ov-set-menu" role="listbox" aria-label={vi ? "Ngôn ngữ" : "Language"}>
                          {(
                            [
                              { id: null, label: "Chrome" },
                              { id: "vi", label: "Tiếng Việt" },
                              { id: "en", label: "English" },
                            ] as const
                          ).map((opt) => {
                            const active =
                              opt.id === null
                                ? !settings.languageExplicit
                                : settings.languageExplicit && lang === opt.id;
                            return (
                              <button
                                key={opt.label}
                                type="button"
                                role="option"
                                aria-selected={active}
                                data-active={active}
                                className="ov-set-menu-item"
                                onClick={() => {
                                  setLangMenuOpen(false);
                                  void onUpdateSettings({ language: opt.id });
                                }}
                              >
                                <span>{opt.label}</span>
                                {active ? <Check size={14} aria-hidden="true" /> : null}
                              </button>
                            );
                          })}
                          {["日本語", "한국어", "中文", "Français", "Deutsch", "Español"].map(
                            (label) => (
                              <div key={label} className="ov-set-menu-item" data-disabled="true">
                                <span>{label}</span>
                                <span className="ov-set-soon">{vi ? "Sắp có" : "Soon"}</span>
                              </div>
                            ),
                          )}
                        </div>
                      </>
                    ) : null}
                  </div>

                  <div className="ov-set-row ov-set-row-stack">
                    <span className="ov-set-row-label">{s.accentPaletteTitle}</span>
                    <div className="ov-set-accent-grid">
                      {ACCENT_PRESETS.map((preset) => (
                        <button
                          key={preset.id}
                          type="button"
                          data-active={accentPreset === preset.id}
                          className="ov-set-accent-btn"
                          onClick={() => {
                            applyAccentPreset(preset.id);
                            setAccentPreset(preset.id);
                          }}
                        >
                          <span style={{ backgroundColor: preset.swatchHex }} aria-hidden="true" />
                          <span>{vi ? preset.labelVi : preset.labelEn}</span>
                        </button>
                      ))}
                    </div>
                  </div>

                  <ToggleRow
                    title={vi ? "Trình quản lý mật khẩu mặc định" : "Default password manager"}
                    description={
                      vi
                        ? "Thay thế trình lưu mật khẩu tích hợp của trình duyệt."
                        : "Replace the browser's built-in password saving."
                    }
                    checked={settings.defaultBrowserPasswordManager}
                    onChange={(v) => void onUpdateSettings({ defaultBrowserPasswordManager: v })}
                  />
                  {settings.defaultBrowserPasswordManager && isControlledByOtherOrPolicy ? (
                    <div className="ov-set-alert" data-tone="warning">
                      <AlertTriangle size={14} aria-hidden="true" />
                      <span>
                        {vi
                          ? "Một tiện ích khác hoặc chính sách trình duyệt đang giành quyền kiểm soát cài đặt mật khẩu của Chrome."
                          : "Another extension or browser policy controls Chrome's password setting."}
                      </span>
                    </div>
                  ) : settings.defaultBrowserPasswordManager &&
                    defaultManagerControl === "controlled_by_this_extension" ? (
                    <div className="ov-set-alert" data-tone="success">
                      <CheckCircle2 size={14} aria-hidden="true" />
                      <span>
                        {vi
                          ? "Đang hoạt động — OpenVault đang quản lý trình duyệt mặc định."
                          : "Active — OpenVault controls the browser password manager."}
                      </span>
                    </div>
                  ) : null}

                  <ToggleRow
                    title={vi ? "Hiển thị biểu tượng website" : "Show website icons"}
                    description={
                      vi
                        ? "Tắt mặc định: khi bật, tên miền đã lưu được gửi tới Google để lấy favicon."
                        : "Off by default: when on, saved domains are sent to Google for favicons."
                    }
                    checked={settings.showFavicons}
                    onChange={(v) => void onUpdateSettings({ showFavicons: v })}
                  />

                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Phím tắt mở nhanh tiện ích" : "Quick-open shortcut"}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Mở nhanh cửa sổ OpenVault trên mọi thẻ trình duyệt."
                          : "Open OpenVault from any browser tab."}
                      </div>
                    </div>
                    <div className="ov-set-shortcut">
                      <span className="ov-set-mono">{shortcut ?? "Ctrl+Shift+L"}</span>
                      <button
                        type="button"
                        className="ov-set-mini-btn"
                        onClick={() => openExternalUrl("chrome://extensions/shortcuts")}
                      >
                        {vi ? "Tùy chỉnh" : "Customize"}
                      </button>
                    </div>
                  </div>
                </div>
              </>
            ) : null}

            {tab === "security" ? (
              <>
                <PaneHead
                  icon={<Lock size={17} />}
                  tone="emerald"
                  title={vi ? "Bảo mật" : "Security"}
                  subtitle={
                    vi
                      ? "Mã PIN 6 số, mật khẩu chính & thời gian tự động khóa"
                      : "6-digit PIN, master password & auto-lock"
                  }
                />
                <div className="ov-set-card">
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Mở khóa bằng mã PIN 6 số" : "Unlock with 6-digit PIN"}
                      </div>
                      <div className="ov-set-row-desc">
                        {pinEnabled
                          ? vi
                            ? `Đang bật · tối đa ${pinMaxAttempts} lần thử`
                            : `On · ${pinMaxAttempts} max attempts`
                          : vi
                            ? "Mở khóa nhanh thay mật khẩu chính khi trình duyệt đang mở"
                            : "Quick unlock instead of the master password"}
                      </div>
                    </div>
                    <div className="ov-set-row-actions">
                      <button
                        type="button"
                        className="ov-set-mini-btn"
                        onClick={() => setShowPinSetup((v) => !v)}
                      >
                        {pinEnabled ? (vi ? "Đổi PIN" : "Change") : vi ? "Thiết lập" : "Set PIN"}
                      </button>
                      {pinEnabled ? (
                        <button
                          type="button"
                          className="ov-set-revoke-btn"
                          onClick={() => void handleDisablePin()}
                        >
                          {vi ? "Tắt" : "Off"}
                        </button>
                      ) : null}
                    </div>
                  </div>

                  {showPinSetup ? (
                    <form className="ov-set-pin-form" onSubmit={(e) => void handleSavePin(e)}>
                      <div className="ov-set-pin-grid">
                        <input
                          type="password"
                          inputMode="numeric"
                          autoComplete="new-password"
                          className="ov-input ov-set-mono"
                          placeholder={vi ? "Mã PIN (6 số)" : "PIN (6 digits)"}
                          value={pinValue}
                          onChange={(e) => setPinValue(e.target.value.replace(/\D/g, "").slice(0, 6))}
                          required
                        />
                        <input
                          type="password"
                          inputMode="numeric"
                          autoComplete="new-password"
                          className="ov-input ov-set-mono"
                          placeholder={vi ? "Nhập lại PIN" : "Confirm PIN"}
                          value={pinConfirm}
                          onChange={(e) => setPinConfirm(e.target.value.replace(/\D/g, "").slice(0, 6))}
                          required
                        />
                      </div>
                      <ToggleRow
                        title={vi ? "Yêu cầu mật khẩu chính khi khởi động" : "Require master password on restart"}
                        description={
                          vi
                            ? "Luôn hỏi mật khẩu chính mỗi khi mở lại trình duyệt."
                            : "Always ask for the master password when Chrome restarts."
                        }
                        checked={requireMasterOnRestart}
                        onChange={setRequireMasterOnRestart}
                      />
                      <div className="ov-set-form-actions">
                        <button
                          type="button"
                          className="ov-set-mini-btn"
                          onClick={() => setShowPinSetup(false)}
                        >
                          {s.cancel}
                        </button>
                        <button type="submit" disabled={savingPin} className="ov-btn-primary ov-set-save-btn">
                          {savingPin ? s.saving : s.save}
                        </button>
                      </div>
                    </form>
                  ) : null}

                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <label className="ov-set-row-title" htmlFor="pin-attempts-select">
                        {vi ? "Giới hạn nhập sai PIN" : "PIN attempt limit"}
                      </label>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Tự xóa mã PIN cục bộ khi nhập sai quá số lần."
                          : "Wipes the local PIN after too many failed tries."}
                      </div>
                    </div>
                    <select
                      id="pin-attempts-select"
                      className="ov-select ov-set-select"
                      value={settings.pinMaxAttempts}
                      onChange={(e) => {
                        const nextAttempts = Number(e.target.value);
                        void (async () => {
                          await onUpdateSettings({ pinMaxAttempts: nextAttempts });
                          await onPinUpdated();
                        })();
                      }}
                    >
                      <option value={3}>{vi ? "3 lần" : "3 attempts"}</option>
                      <option value={5}>{vi ? "5 lần" : "5 attempts"}</option>
                    </select>
                  </div>

                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <label className="ov-set-row-title" htmlFor="autolock-select">
                        {vi ? "Tự động khóa sau" : "Auto-lock after"}
                      </label>
                      <div className="ov-set-row-desc">
                        {vi ? "Khóa kho khi không tương tác." : "Lock the vault when idle."}
                      </div>
                    </div>
                    <select
                      id="autolock-select"
                      className="ov-select ov-set-select"
                      value={settings.autoLockMinutes}
                      onChange={(e) =>
                        void onUpdateSettings({ autoLockMinutes: Number(e.target.value) })
                      }
                    >
                      <option value={1}>{vi ? "1 phút" : "1 min"}</option>
                      <option value={5}>{vi ? "5 phút" : "5 min"}</option>
                      <option value={10}>{vi ? "10 phút" : "10 min"}</option>
                      <option value={15}>{vi ? "15 phút" : "15 min"}</option>
                      <option value={30}>{vi ? "30 phút" : "30 min"}</option>
                      <option value={60}>{vi ? "1 giờ" : "1 hour"}</option>
                      <option value={0}>{vi ? "Khi đóng Chrome" : "On Chrome close"}</option>
                    </select>
                  </div>
                </div>
              </>
            ) : null}

            {tab === "privacy" ? (
              <>
                <PaneHead
                  icon={<ShieldCheck size={17} />}
                  tone="teal"
                  title={vi ? "Quyền riêng tư" : "Privacy"}
                  subtitle={
                    vi
                      ? "Bộ nhớ tạm và thông tin nhạy cảm"
                      : "Clipboard and sensitive information"
                  }
                />
                <div className="ov-set-card">
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <label className="ov-set-row-title" htmlFor="clipboard-clear-select">
                        {vi ? "Tự xóa bộ nhớ tạm" : "Clear clipboard"}
                      </label>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Xóa mật khẩu và mã 2FA đã sao chép sau khoảng thời gian chọn."
                          : "Clear copied passwords and 2FA codes after the chosen time."}
                      </div>
                    </div>
                    <select
                      id="clipboard-clear-select"
                      className="ov-select ov-set-select"
                      value={settings.clipboardClearSeconds}
                      onChange={(e) =>
                        void onUpdateSettings({ clipboardClearSeconds: Number(e.target.value) })
                      }
                    >
                      <option value={15}>{vi ? "15 giây" : "15 sec"}</option>
                      <option value={30}>{vi ? "30 giây" : "30 sec"}</option>
                      <option value={60}>{vi ? "60 giây" : "60 sec"}</option>
                      <option value={120}>{vi ? "2 phút" : "2 min"}</option>
                      <option value={0}>{vi ? "Không tự xóa" : "Never"}</option>
                    </select>
                  </div>
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Không lưu lịch sử tìm kiếm" : "Search is never stored"}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Từ khóa tìm kiếm chỉ ở trong cửa sổ đang mở, đóng là mất."
                          : "Search text lives only in the open window."}
                      </div>
                    </div>
                    <span className="ov-set-always">
                      <Check size={13} aria-hidden="true" />
                      {vi ? "Luôn bật" : "Always on"}
                    </span>
                  </div>
                  <UnavailableRow
                    title={vi ? "Chặn chụp màn hình cửa sổ" : "Block window screenshots"}
                    description={
                      vi
                        ? "Chrome không cho tiện ích chặn chụp màn hình."
                        : "Chrome does not let extensions block screenshots."
                    }
                    badge={vi ? "Không hỗ trợ" : "Unsupported"}
                  />
                </div>
              </>
            ) : null}

            {tab === "autofill" ? (
              <>
                <PaneHead
                  icon={<Sparkles size={17} />}
                  tone="violet"
                  title={vi ? "Tự động điền & Passkey" : "Autofill & Passkey"}
                  subtitle={
                    vi
                      ? "Gợi ý đăng nhập, điền mã 2FA và Passkey"
                      : "Login suggestions, 2FA fill and passkeys"
                  }
                />
                <div className="ov-set-card">
                  <ToggleRow
                    title={vi ? "Hiện nút điền trong ô nhập" : "Show fill button in fields"}
                    description={
                      vi
                        ? "Hiện biểu tượng OpenVault ở trường tài khoản."
                        : "Show the OpenVault icon on account fields."
                    }
                    checked={settings.showInlineAutofill}
                    onChange={(v) => void onUpdateSettings({ showInlineAutofill: v })}
                  />
                  <ToggleRow
                    title={vi ? "Hỏi lưu / cập nhật mật khẩu" : "Ask to save / update passwords"}
                    description={
                      vi
                        ? "Tự phát hiện đăng nhập mới hoặc đổi mật khẩu."
                        : "Detect new logins or password changes."
                    }
                    checked={settings.promptSaveCredentials}
                    onChange={(v) => void onUpdateSettings({ promptSaveCredentials: v })}
                  />
                  <ToggleRow
                    title={vi ? "Điền mã 2FA (TOTP)" : "Fill 2FA (TOTP) codes"}
                    description={
                      vi ? "Gợi ý chèn mã 6 số vào ô xác thực." : "Offer to insert the 6-digit code."
                    }
                    checked={settings.autofillTotp}
                    onChange={(v) => void onUpdateSettings({ autofillTotp: v })}
                  />
                  <ToggleRow
                    title={vi ? "Tự sao chép mã 2FA sau khi điền" : "Copy 2FA code after filling"}
                    description={
                      vi ? "Sẵn sàng dán ngay mã TOTP 6 số." : "Ready to paste the TOTP code."
                    }
                    checked={settings.autoCopyTotp}
                    onChange={(v) => void onUpdateSettings({ autoCopyTotp: v })}
                  />
                  <ToggleRow
                    title={vi ? "Điền thẻ thanh toán" : "Fill payment cards"}
                    description={
                      vi ? "Gợi ý điền thẻ đã lưu khi thanh toán." : "Offer saved cards at checkout."
                    }
                    checked={settings.autofillCard}
                    onChange={(v) => void onUpdateSettings({ autofillCard: v })}
                  />
                  <ToggleRow
                    title={vi ? "Điền danh tính" : "Fill identities"}
                    description={
                      vi ? "Gợi ý điền biểu mẫu cá nhân." : "Offer personal details in forms."
                    }
                    checked={settings.autofillIdentity}
                    onChange={(v) => void onUpdateSettings({ autofillIdentity: v })}
                  />
                  <ToggleRow
                    title={vi ? "Lưu Passkey vào kho" : "Save passkeys to vault"}
                    description={
                      vi
                        ? "Khi trang web tạo Passkey, lưu khóa vào OpenVault."
                        : "Store new passkeys in OpenVault."
                    }
                    checked={settings.passkeySaveEnabled}
                    onChange={(v) => void onUpdateSettings({ passkeySaveEnabled: v })}
                  />
                  <ToggleRow
                    title={vi ? "Đăng nhập bằng Passkey" : "Sign in with passkeys"}
                    description={
                      vi
                        ? "Dùng Passkey trong kho để đăng nhập, không cần mật khẩu."
                        : "Use vault passkeys to sign in without a password."
                    }
                    checked={settings.passkeyAuthEnabled}
                    onChange={(v) => void onUpdateSettings({ passkeyAuthEnabled: v })}
                  />
                </div>
              </>
            ) : null}

            {tab === "notifications" ? (
              <>
                <PaneHead
                  icon={<History size={17} />}
                  tone="amber"
                  title={vi ? "Nhắc nhở & Thông báo" : "Reminders & Alerts"}
                  subtitle={
                    vi
                      ? "Cảnh báo Watchtower và nhắc đổi mật khẩu"
                      : "Watchtower alerts and password reminders"
                  }
                />
                <div className="ov-set-card">
                  <ToggleRow
                    title={vi ? "Chấm đỏ cảnh báo Watchtower" : "Watchtower warning dot"}
                    description={
                      vi
                        ? "Hiện chấm đỏ trên biểu tượng Watchtower khi có mật khẩu yếu hoặc trùng."
                        : "Show a red dot on Watchtower when weak or reused passwords exist."
                    }
                    checked={settings.showWatchtowerBadge}
                    onChange={(v) => void onUpdateSettings({ showWatchtowerBadge: v })}
                  />
                  <UnavailableRow
                    title={vi ? "Cảnh báo mật khẩu bị rò rỉ" : "Leak alerts"}
                    description={
                      vi
                        ? "Kiểm tra rò rỉ trong Watchtower khi anh mở hoặc bấm Quét lại. Chưa có thông báo đẩy."
                        : "Leak checks run in Watchtower on open or rescan. No push alerts yet."
                    }
                    badge={vi ? "Sắp có" : "Soon"}
                  />
                  <UnavailableRow
                    title={vi ? "Nhắc đổi mật khẩu định kỳ" : "Periodic password reminders"}
                    description={
                      vi
                        ? "Watchtower đã liệt kê mật khẩu cũ; nhắc theo lịch chưa có."
                        : "Watchtower lists old passwords; scheduled reminders are not available yet."
                    }
                    badge={vi ? "Sắp có" : "Soon"}
                  />
                </div>
              </>
            ) : null}

            {tab === "backup" ? (
              <>
                <PaneHead
                  icon={<CloudUpload size={17} />}
                  tone="sky"
                  title={vi ? "Sao lưu & Nhập/Xuất" : "Backup & Import/Export"}
                  subtitle={
                    vi
                      ? "Đồng bộ, bản sao lưu mã hóa và nhập/xuất dữ liệu"
                      : "Sync, encrypted backups and data import/export"
                  }
                />

                <h3 className="ov-set-section-title">{vi ? "Đồng bộ" : "Sync"}</h3>
                <div className="ov-set-card">
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {serverHost ?? (vi ? "Máy chủ đồng bộ" : "Sync server")}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi ? "Đồng bộ lần cuối" : "Last synced"} · {syncTimeLabel}
                        {itemCount !== undefined
                          ? ` · ${itemCount} ${vi ? "mục" : "items"}`
                          : ""}
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ov-btn-primary ov-set-save-btn"
                      disabled={!onSyncNow || syncingNow}
                      onClick={() => void handleSyncNow()}
                    >
                      <RefreshCw
                        size={13}
                        className={syncingNow ? "animate-spin" : ""}
                        aria-hidden="true"
                      />
                      {syncingNow ? (vi ? "Đang đồng bộ" : "Syncing") : vi ? "Đồng bộ" : "Sync"}
                    </button>
                  </div>
                </div>

                <h3 className="ov-set-section-title">
                  {vi ? "Sao lưu mã hóa" : "Encrypted backup"}
                </h3>
                <div className="ov-set-card">
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Tạo bản sao lưu mã hóa (.ovbk)" : "Create encrypted backup (.ovbk)"}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Tệp mã hóa ngay trên máy này; máy chủ không đọc được."
                          : "Encrypted on this device; the server cannot read it."}
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ov-set-mini-btn"
                      disabled={backingUpEncrypted}
                      onClick={() => void handleExportClientEncrypted()}
                    >
                      <Download size={13} aria-hidden="true" />
                      {backingUpEncrypted ? "..." : vi ? "Tải xuống" : "Download"}
                    </button>
                  </div>
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Tải bản mã hóa lên máy chủ" : "Upload encrypted backup"}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Chỉ gửi tệp đã mã hóa; khôi phục cần khóa của anh."
                          : "Only the encrypted file is uploaded."}
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ov-set-mini-btn"
                      disabled={uploadingOvbk}
                      onClick={() => void handleUploadOvbkToR2()}
                    >
                      <CloudUpload size={13} aria-hidden="true" />
                      {uploadingOvbk ? "..." : vi ? "Tải lên" : "Upload"}
                    </button>
                  </div>
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Sao lưu nhanh lên máy chủ" : "Quick server backup"}
                      </div>
                      <div className="ov-set-row-desc">{s.backupStandardWarning}</div>
                    </div>
                    <button
                      type="button"
                      className="ov-set-mini-btn"
                      disabled={backingUp}
                      onClick={() => void handleR2Backup()}
                    >
                      <CloudUpload size={13} aria-hidden="true" />
                      {backingUp ? "..." : vi ? "Sao lưu" : "Back up"}
                    </button>
                  </div>
                  <input
                    ref={restoreBackupInputRef}
                    type="file"
                    accept=".ovbk,.json,application/octet-stream,application/json"
                    className="sr-only"
                    onChange={(e) => void handleRestoreClientEncryptedFile(e)}
                  />
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Khôi phục từ tệp .ovbk" : "Restore from .ovbk file"}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Nhập lại kho từ bản sao lưu mã hóa của chính tài khoản này."
                          : "Restore this account's vault from its encrypted backup."}
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ov-set-mini-btn"
                      disabled={restoringBackup}
                      onClick={() => restoreBackupInputRef.current?.click()}
                    >
                      <Upload size={13} aria-hidden="true" />
                      {restoringBackup ? "..." : vi ? "Chọn tệp" : "Choose file"}
                    </button>
                  </div>
                </div>

                <h3 className="ov-set-section-title">
                  {vi ? "Bản sao lưu trên máy chủ" : "Backups on server"}
                </h3>
                <div className="ov-set-card">
                  {!backupsLoaded ? (
                    <div className="ov-set-row">
                      <span className="ov-set-row-desc">{vi ? "Đang tải..." : "Loading..."}</span>
                    </div>
                  ) : r2Backups.length === 0 ? (
                    <div className="ov-set-row">
                      <span className="ov-set-row-desc">
                        {vi ? "Chưa có bản sao lưu nào trên máy chủ." : "No backups on the server yet."}
                      </span>
                    </div>
                  ) : (
                    r2Backups.map((backup, index) => (
                      <div key={backup.key} className="ov-set-row ov-set-backup-row">
                        <div className="ov-set-row-copy">
                          <div className="ov-set-row-title ov-set-truncate">
                            {formatLocalTimestamp(backup.uploaded, lang)}
                            {index === 0 ? (
                              <span className="ov-set-current-badge">
                                {vi ? "Mới nhất" : "Latest"}
                              </span>
                            ) : null}
                          </div>
                          <div className="ov-set-row-desc">
                            {backup.mode === "client-encrypted"
                              ? s.backupR2ModeClientEncrypted
                              : s.backupR2ModeLegacySnapshot}
                            {" · "}
                            {backup.cipherCount ? `${backup.cipherCount} ${vi ? "mục" : "items"} · ` : ""}
                            {Math.max(1, Math.round(backup.size / 1024))} KB
                          </div>
                        </div>
                        <div className="ov-set-row-actions">
                          <button
                            type="button"
                            className="ov-set-icon-btn"
                            title={s.backupR2DownloadBtn}
                            aria-label={s.backupR2DownloadBtn}
                            onClick={() => {
                              setR2DownloadPw("");
                              setR2DownloadKey(backup.key);
                            }}
                          >
                            <Download size={14} aria-hidden="true" />
                          </button>
                          <button
                            type="button"
                            className="ov-set-icon-btn"
                            data-danger="true"
                            title={vi ? "Xóa bản sao lưu" : "Delete backup"}
                            aria-label={vi ? "Xóa bản sao lưu" : "Delete backup"}
                            onClick={() => setDeleteBackupTarget(backup)}
                          >
                            <Trash2 size={14} aria-hidden="true" />
                          </button>
                        </div>
                      </div>
                    ))
                  )}
                </div>

                <h3 className="ov-set-section-title">{vi ? "Nhập & Xuất" : "Import & Export"}</h3>
                <div className="ov-set-card">
                  <input
                    ref={fileInputRef}
                    type="file"
                    accept=".json,.csv,.zip,application/json,text/csv,application/zip"
                    className="sr-only"
                    onChange={(e) => void handleImportFile(e)}
                  />
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Nhập từ ứng dụng khác" : "Import from another app"}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Chrome, 1Password, Bitwarden (JSON/CSV/ZIP, tối đa 20 MB)."
                          : "Chrome, 1Password, Bitwarden (JSON/CSV/ZIP, up to 20 MB)."}
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ov-set-mini-btn"
                      disabled={importing}
                      onClick={() => fileInputRef.current?.click()}
                    >
                      <Upload size={13} aria-hidden="true" />
                      {importing ? "..." : vi ? "Nhập" : "Import"}
                    </button>
                  </div>
                  <div className="ov-set-row">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Xuất JSON mã hóa" : "Export encrypted JSON"}
                      </div>
                      <div className="ov-set-row-desc">
                        {vi
                          ? "Bản xuất vẫn mã hóa bằng khóa của anh, không phải CSV thuần."
                          : "The export stays encrypted with your key, never plain CSV."}
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ov-set-mini-btn"
                      onClick={() => void handleExportEncrypted()}
                    >
                      <Download size={13} aria-hidden="true" />
                      {vi ? "Xuất" : "Export"}
                    </button>
                  </div>
                </div>
              </>
            ) : null}

            {tab === "advanced" ? (
              <>
                <PaneHead
                  icon={<Database size={17} />}
                  tone="slate"
                  title={vi ? "Nâng cao" : "Advanced"}
                  subtitle={
                    vi
                      ? "Tên miền, Basic Auth và gợi ý mật khẩu"
                      : "Domains, Basic Auth and password suggestions"
                  }
                />
                <div className="ov-set-card">
                  <ToggleRow
                    title={vi ? "Tự điền trên tên miền phụ" : "Autofill on subdomains"}
                    description={
                      vi
                        ? "Mục lưu cho example.com cũng điền trên login.example.com."
                        : "An item for example.com also fills on login.example.com."
                    }
                    checked={settings.allowSubdomainAutofill}
                    onChange={(v) => void onUpdateSettings({ allowSubdomainAutofill: v })}
                  />
                  <ToggleRow
                    title={vi ? "Tự điền HTTP Basic Auth" : "HTTP Basic Auth autofill"}
                    description={
                      vi
                        ? "Chỉ gửi sau khi anh đồng ý cho từng trang lần đầu."
                        : "Sent only after you approve each site once."
                    }
                    checked={settings.autofillBasicAuth}
                    onChange={(v) => void onUpdateSettings({ autofillBasicAuth: v })}
                  />
                  <div className="ov-set-row ov-set-row-stack">
                    <div className="ov-set-row-copy">
                      <div className="ov-set-row-title">
                        {vi ? "Trang đã cho phép Basic Auth" : "Sites approved for Basic Auth"}
                      </div>
                      <div className="ov-set-row-desc">
                        {basicAuthHosts.length === 0
                          ? vi
                            ? "Chưa có trang nào được cho phép."
                            : "No sites approved yet."
                          : vi
                            ? "Thu hồi để lần sau OpenVault hỏi lại."
                            : "Revoke to be asked again next time."}
                      </div>
                    </div>
                    {basicAuthHosts.map((host) => (
                      <div key={host} className="ov-set-host-row">
                        <span className="ov-set-mono ov-set-truncate">{host}</span>
                        <button
                          type="button"
                          className="ov-set-revoke-btn"
                          onClick={() => void handleRevokeBasicAuthHost(host)}
                        >
                          {vi ? "Thu hồi" : "Revoke"}
                        </button>
                      </div>
                    ))}
                  </div>
                  <ToggleRow
                    title={vi ? "Gợi ý mật khẩu mạnh" : "Suggest strong passwords"}
                    description={
                      vi
                        ? "Đề xuất mật khẩu ngẫu nhiên ở biểu mẫu đăng ký."
                        : "Suggest random passwords on sign-up forms."
                    }
                    checked={settings.autosuggestPassword}
                    onChange={(v) => void onUpdateSettings({ autosuggestPassword: v })}
                  />
                  <ToggleRow
                    title={vi ? "Tự sao chép mật khẩu vừa tạo" : "Copy generated passwords"}
                    description={
                      vi
                        ? "Sao chép ngay khi tạo, tự xóa theo hẹn giờ bộ nhớ tạm."
                        : "Copy on generate, cleared by the clipboard timer."
                    }
                    checked={settings.autoCopyGeneratedPassword}
                    onChange={(v) => void onUpdateSettings({ autoCopyGeneratedPassword: v })}
                  />
                  <UnavailableRow
                    title="SSH Agent"
                    description={
                      vi
                        ? "Extension chưa ký khóa SSH trực tiếp từ kho."
                        : "The extension cannot sign SSH keys from the vault yet."
                    }
                    badge={vi ? "Sắp có" : "Soon"}
                  />
                </div>
              </>
            ) : null}

            {tab === "about" ? (
              <>
                <section className="ov-set-about-hero">
                  <div className="ov-set-about-brand">
                    <span className="ov-set-about-logo" aria-hidden="true">
                      <OpenVaultLogo variant="crest" size={30} />
                    </span>
                    <div className="min-w-0">
                      <strong>OpenVault</strong>
                      <small>
                        {vi ? "OpenVault cho Chrome" : "OpenVault for Chrome"} {manifestVersion}
                      </small>
                    </div>
                  </div>
                  <span className="ov-set-about-version ov-set-mono">v{manifestVersion}</span>
                </section>

                <div className="ov-set-card">
                  <button
                    type="button"
                    className="ov-set-row ov-set-row-btn"
                    onClick={() =>
                      setAboutModal({
                        title: vi ? "Ghi chú phát hành" : "Release notes",
                        lines: [
                          `v${manifestVersion}`,
                          vi
                            ? "• Giao diện Extension vẽ lại theo OpenVault Android"
                            : "• Extension UI redrawn to match OpenVault Android",
                          vi
                            ? "• Watchtower dùng số liệu quét thật, không điểm mẫu"
                            : "• Watchtower uses real scan data only",
                          vi
                            ? "• Logo OpenVault mới và font Be Vietnam Pro"
                            : "• New OpenVault logo and Be Vietnam Pro",
                        ],
                      })
                    }
                  >
                    <span className="ov-set-row-copy">
                      <span className="ov-set-row-title">
                        {vi ? "Phiên bản" : "Version"} {manifestVersion}
                      </span>
                      <span className="ov-set-row-desc">
                        {vi ? "Chỉ anh mở được kho của mình" : "Only you can open your vault"}
                      </span>
                    </span>
                    <span className="ov-set-row-link">{vi ? "Ghi chú phát hành" : "Release notes"}</span>
                  </button>
                  <button
                    type="button"
                    className="ov-set-row ov-set-row-btn"
                    onClick={() => openExternalUrl("https://github.com/bryant-bui/OpenVault")}
                  >
                    <span className="ov-set-row-copy">
                      <span className="ov-set-row-title">
                        {vi ? "Mã nguồn mở trên GitHub" : "Open source on GitHub"}
                      </span>
                      <span className="ov-set-row-desc ov-set-mono">bryant-bui/OpenVault</span>
                    </span>
                    <ExternalLink size={14} className="ov-set-nav-chevron" aria-hidden="true" />
                  </button>
                </div>

                <div className="ov-set-card">
                  <button
                    type="button"
                    className="ov-set-row ov-set-row-btn"
                    onClick={() =>
                      setAboutModal({
                        title: vi ? "Giấy phép MIT" : "MIT License",
                        lines: [
                          vi
                            ? "OpenVault là phần mềm mã nguồn mở miễn phí theo giấy phép MIT. Anh toàn quyền kiểm soát kho, máy chủ và bản sao lưu của mình."
                            : "OpenVault is free, open-source software under the MIT License. You control your vault, server and backups.",
                        ],
                      })
                    }
                  >
                    <span className="ov-set-row-title">{vi ? "Điều khoản & giấy phép MIT" : "Terms & MIT license"}</span>
                    <ChevronRight size={15} className="ov-set-nav-chevron" aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    className="ov-set-row ov-set-row-btn"
                    onClick={() =>
                      setAboutModal({
                        title: vi ? "Riêng tư & an toàn" : "Privacy & security",
                        lines: [
                          vi
                            ? "Mọi mục trong kho được mã hóa ngay trên thiết bị trước khi rời trình duyệt. Mật khẩu chính không bao giờ gửi lên máy chủ."
                            : "Every vault item is encrypted on this device before leaving the browser. Your master password is never sent to the server.",
                        ],
                      })
                    }
                  >
                    <span className="ov-set-row-title">{vi ? "Chính sách bảo mật" : "Privacy policy"}</span>
                    <ChevronRight size={15} className="ov-set-nav-chevron" aria-hidden="true" />
                  </button>
                  {onReplayTour ? (
                    <button type="button" className="ov-set-row ov-set-row-btn" onClick={onReplayTour}>
                      <span className="ov-set-row-title ov-set-row-accent">
                        <BookOpen size={14} aria-hidden="true" /> {s.replayTour}
                      </span>
                      <ChevronRight size={15} className="ov-set-nav-chevron" aria-hidden="true" />
                    </button>
                  ) : null}
                </div>
                <p className="ov-set-copyright">© 2026 OpenVault · MIT</p>
              </>
            ) : null}
          </div>

          <div className="ov-set-bottom">
            <button
              type="button"
              className="ov-set-cache-btn"
              disabled={clearingCache}
              onClick={() => setConfirmClearCacheOpen(true)}
            >
              <Eraser size={15} aria-hidden="true" />
              {clearingCache
                ? vi
                  ? "Đang xóa..."
                  : "Clearing..."
                : vi
                  ? "Xóa bộ nhớ đệm"
                  : "Clear cache"}
            </button>
            <button
              type="button"
              className="ov-set-signout-btn"
              onClick={() => setConfirmLogoutOpen(true)}
            >
              <LogOut size={15} aria-hidden="true" />
              {s.signOut}
            </button>
          </div>
        </main>
      </div>

      <dialog
        ref={aboutDialogRef}
        className="ov-dialog"
        onCancel={(e) => {
          e.preventDefault();
          setAboutModal(null);
        }}
        onClick={(e) => {
          if (e.target === aboutDialogRef.current) setAboutModal(null);
        }}
      >
        {aboutModal ? (
          <div className="p-4 flex flex-col gap-3">
            <div className="text-[15px] font-bold text-[var(--text-primary)]">{aboutModal.title}</div>
            <div className="flex flex-col gap-1.5 text-[12.5px] leading-relaxed text-[var(--text-secondary)]">
              {aboutModal.lines.map((line, i) => (
                <p key={i} className="m-0">
                  {line}
                </p>
              ))}
            </div>
            <div className="flex justify-end pt-1">
              <button
                type="button"
                onClick={() => setAboutModal(null)}
                className="ov-btn-primary px-4 py-1.5 text-[12.5px]"
              >
                {s.done}
              </button>
            </div>
          </div>
        ) : null}
      </dialog>

      <dialog
        ref={r2DownloadDialogRef}
        className="ov-dialog"
        onCancel={(e) => {
          e.preventDefault();
          setR2DownloadKey(null);
          setR2DownloadPw("");
        }}
        onClick={(e) => {
          if (e.target === r2DownloadDialogRef.current) {
            setR2DownloadKey(null);
            setR2DownloadPw("");
          }
        }}
      >
        {r2DownloadKey ? (
          <form onSubmit={(e) => void handleConfirmR2Download(e)} className="p-4 flex flex-col gap-3">
            <div className="text-[15px] font-bold text-[var(--text-primary)]">
              {s.backupR2DownloadBtn}
            </div>
            <p className="m-0 text-[12.5px] leading-relaxed text-[var(--text-secondary)]">
              {s.backupR2DownloadPrompt}
            </p>
            <input
              type="password"
              required
              autoFocus
              autoComplete="current-password"
              value={r2DownloadPw}
              onChange={(e) => setR2DownloadPw(e.target.value)}
              placeholder={vi ? "Mật khẩu chính" : "Master password"}
              className="ov-input"
            />
            <div className="flex justify-end gap-2 pt-1">
              <button
                type="button"
                onClick={() => {
                  setR2DownloadKey(null);
                  setR2DownloadPw("");
                }}
                className="ov-btn-ghost px-3.5 py-1.5 text-[12.5px]"
              >
                {s.cancel}
              </button>
              <button
                type="submit"
                disabled={downloadingR2 || !r2DownloadPw}
                className="ov-btn-primary px-4 py-1.5 text-[12.5px]"
              >
                {downloadingR2 ? "..." : s.backupR2DownloadBtn}
              </button>
            </div>
          </form>
        ) : null}
      </dialog>

      <ConfirmDialog
        open={confirmLogoutOpen}
        title={s.signOutTitle}
        description={s.signOutDesc}
        confirmLabel={s.signOut}
        cancelLabel={s.cancel}
        onConfirm={() => {
          setConfirmLogoutOpen(false);
          void onLogout(false);
        }}
        onCancel={() => setConfirmLogoutOpen(false)}
      />
      <ConfirmDialog
        open={confirmClearCacheOpen}
        title={vi ? "Xóa bộ nhớ đệm?" : "Clear cache?"}
        description={
          vi
            ? "Bản sao mã hóa trên trình duyệt này sẽ bị xóa và tải lại từ máy chủ. Dữ liệu trên máy chủ không mất."
            : "The encrypted copy in this browser will be removed and reloaded from the server. Server data is untouched."
        }
        confirmLabel={vi ? "Xóa bộ nhớ đệm" : "Clear cache"}
        cancelLabel={s.cancel}
        destructive={false}
        onConfirm={() => {
          setConfirmClearCacheOpen(false);
          void handleClearCache();
        }}
        onCancel={() => setConfirmClearCacheOpen(false)}
      />
      <ConfirmDialog
        open={revokeTarget !== null}
        title={
          revokeTarget?.isCurrent
            ? vi
              ? "Thu hồi thiết bị này?"
              : "Revoke this device?"
            : vi
              ? "Đăng xuất thiết bị này?"
              : "Sign out this device?"
        }
        description={
          revokeTarget?.isCurrent
            ? vi
              ? "Extension sẽ đăng xuất ngay. Anh cần đăng nhập lại bằng mật khẩu chính."
              : "The extension will sign out immediately. You will need your master password to sign in again."
            : vi
              ? `"${revokeTarget?.deviceLabel ?? ""}" sẽ bị đăng xuất và phải đăng nhập lại.`
              : `"${revokeTarget?.deviceLabel ?? ""}" will be signed out and must sign in again.`
        }
        confirmLabel={vi ? "Thu hồi" : "Revoke"}
        cancelLabel={s.cancel}
        onConfirm={() => {
          const target = revokeTarget;
          setRevokeTarget(null);
          if (target) void handleRevokeDevice(target);
        }}
        onCancel={() => setRevokeTarget(null)}
      />
      <ConfirmDialog
        open={revokeOthersOpen}
        title={vi ? "Đăng xuất khỏi tất cả thiết bị khác?" : "Sign out all other devices?"}
        description={
          vi
            ? "Mọi điện thoại/máy tính khác sẽ bị đăng xuất. Thiết bị này vẫn giữ đăng nhập."
            : "Every other phone/computer will be signed out. This device stays signed in."
        }
        confirmLabel={vi ? "Đăng xuất tất cả" : "Sign out all"}
        cancelLabel={s.cancel}
        onConfirm={() => {
          setRevokeOthersOpen(false);
          void handleRevokeOthers();
        }}
        onCancel={() => setRevokeOthersOpen(false)}
      />
      <ConfirmDialog
        open={deleteBackupTarget !== null}
        title={vi ? "Xóa bản sao lưu này?" : "Delete this backup?"}
        description={
          vi
            ? "Bản sao lưu trên máy chủ sẽ bị xóa vĩnh viễn, không khôi phục được. Kho hiện tại không bị ảnh hưởng."
            : "This server backup will be permanently deleted. Your current vault is unaffected."
        }
        confirmLabel={vi ? "Xóa vĩnh viễn" : "Delete permanently"}
        cancelLabel={s.cancel}
        onConfirm={() => {
          const target = deleteBackupTarget;
          setDeleteBackupTarget(null);
          if (target) void handleDeleteBackup(target);
        }}
        onCancel={() => setDeleteBackupTarget(null)}
      />
    </div>
  );
}
