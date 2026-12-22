import {
  CipherType,
  SecureNoteType,
  VAULT_ITEM_KIND_META,
  VAULT_ITEM_KINDS,
  detectLookalikeDomain,
  estimatePasswordStrength,
  resolveVaultItemKind,
  type CipherPayload,
  type FolderPayload,
  type VaultItemKind,
} from "@openvault/crypto-core";
import {
  AlertTriangle,
  BookOpen,
  ChevronDown,
  ChevronRight,
  ChevronsUpDown,
  CreditCard,
  Check,
  FileText,
  Fingerprint,
  Folder,
  Globe,
  Grid3X3,
  IdCard,
  KeyRound,
  LayoutGrid,
  Lock,
  Package,
  PanelRight,
  Plus,
  RefreshCw,
  Search,
  Settings,
  Shield,
  ShieldAlert,
  ShieldCheck,
  SlidersHorizontal,
  Sparkles,
  Star,
  Trash2,
  UserSquare2,
  X,
} from "./components/twotone.js";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { DEFAULT_SERVER_URL, DEFAULT_SETTINGS } from "../shared/constants.js";
import {
  extractDisplayDomain,
  findMatchingLogins,
  scoreUriMatch,
} from "../shared/domain-match.js";
import { getStrings, resolveAppLanguage, type AppLanguage } from "../shared/i18n.js";
import { normalizeAvatarDataUrl } from "../shared/media.js";
import type {
  DecryptedVault,
  ExtensionSettings,
  VaultStatusResponse,
} from "../shared/types.js";
import { BrandAvatar } from "./components/BrandAvatar.js";
import {
  EXT_TOUR_STORAGE_KEY,
  ExtensionTourOverlay,
  markExtensionTourSeen,
} from "./components/ExtensionTourOverlay.js";
import { OpenVaultLogo, VaultPlusLogo } from "./components/OpenVaultLogo.js";
import { getActiveTab, sendBg } from "./components/bridge.js";
import { Toast, type ToastMessage } from "./components/Toast.js";
import { AuthScreen } from "./screens/AuthScreen.js";
import { DetailPane } from "./screens/DetailPane.js";
import { EditorScreen } from "./screens/EditorScreen.js";
import { GeneratorScreen } from "./screens/GeneratorScreen.js";
import { SettingsScreen } from "./screens/SettingsScreen.js";
import { UnlockScreen } from "./screens/UnlockScreen.js";
import { WatchtowerPanel } from "./screens/WatchtowerPanel.js";
import { VaultPlusPanel } from "./screens/safe/VaultPlusPanel.js";

type FilterKind =
  | "all"
  | "favorites"
  | "login"
  | "totp"
  | "passkey"
  | "weak"
  | "card"
  | "identity"
  | "software"
  | "note"
  | "passport"
  | "idcard"
  | "trash";
type RightPanelMode = "detail" | "editor" | "watchtower" | "vault-plus" | "settings";

export function App() {
  const [booting, setBooting] = useState(true);
  const [status, setStatus] = useState<VaultStatusResponse>({
    hasAccount: false,
    unlocked: false,
    email: null,
    accountName: null,
    serverUrl: DEFAULT_SERVER_URL,
    lastSyncAt: null,
    settings: { ...DEFAULT_SETTINGS },
    pendingSave: null,
    pinEnabled: false,
    pinAvailableNow: false,
    pinRequireMasterOnRestart: true,
    pinRemainingAttempts: 5,
    pinMaxAttempts: 5,
    pinLength: 6,
  });

  const lang: AppLanguage = resolveAppLanguage(
    status.settings.language,
    status.settings.languageExplicit,
  );
  const s = useMemo(() => getStrings(lang), [lang]);

  useEffect(() => {
    document.documentElement.lang = lang;
  }, [lang]);

  const filterCategories = useMemo(
    () =>
      [
        { id: "all" as const, label: s.isVi ? "Tất cả mục" : "All items", icon: LayoutGrid, tone: "accent" },
        { id: "favorites" as const, label: s.favorites, icon: Star, tone: "amber" },
        { id: "login" as const, label: s.logins, icon: Fingerprint, tone: "accent" },
        { id: "totp" as const, label: s.totpCodes, icon: ShieldCheck, tone: "emerald" },
        { id: "passkey" as const, label: s.passkeys, icon: Fingerprint, tone: "violet" },
        { id: "card" as const, label: s.isVi ? "Thẻ ngân hàng" : "Bank cards", icon: CreditCard, tone: "indigo" },
        { id: "identity" as const, label: s.identities, icon: UserSquare2, tone: "sky" },
        { id: "software" as const, label: s.categorySoftware, icon: Package, tone: "violet" },
        { id: "note" as const, label: s.isVi ? "Ghi chú mật & Tài liệu" : "Secure notes & documents", icon: FileText, tone: "amber" },
        { id: "passport" as const, label: s.categoryPassport, icon: BookOpen, tone: "emerald" },
        { id: "idcard" as const, label: s.categoryIdCard, icon: IdCard, tone: "sky" },
        { id: "trash" as const, label: s.trash, icon: Trash2, tone: "rose" },
      ],
    [s],
  );
  const primaryFilterCategories = filterCategories.filter((c) =>
    ["all", "login", "card", "note"].includes(c.id),
  );
  const kindIcons: Record<VaultItemKind, typeof LayoutGrid> = {
    login: Fingerprint,
    payment_card: CreditCard,
    bank_account: CreditCard,
    crypto_wallet: Package,
    membership_card: IdCard,
    passport: BookOpen,
    id_card: IdCard,
    driver_license: IdCard,
    medical_record: FileText,
    secure_note: FileText,
    identity: UserSquare2,
    software_license: Package,
    ssh_key: KeyRound,
    api_credential: KeyRound,
    server: Globe,
    wifi: Globe,
  };

  const [ciphers, setCiphers] = useState<CipherPayload[]>([]);
  const [folders, setFolders] = useState<FolderPayload[]>([]);
  const [syncing, setSyncing] = useState(false);

  const [query, setQuery] = useState("");
  const [filterKind, setFilterKind] = useState<FilterKind>("all");
  const [selectedFolderId, setSelectedFolderId] = useState<string | null>(null);
  const [favoritesOpen, setFavoritesOpen] = useState(true);
  const [generatorDrawerOpen, setGeneratorDrawerOpen] = useState(false);
  const [generatorUse, setGeneratorUse] = useState<((password: string) => void) | null>(null);
  const [accountMenuOpen, setAccountMenuOpen] = useState(false);
  const [filterMenuOpen, setFilterMenuOpen] = useState(false);
  const [filterTypesExpanded, setFilterTypesExpanded] = useState(false);
  const [selectedItemKind, setSelectedItemKind] = useState<VaultItemKind | null>(null);
  const [syncFeedback, setSyncFeedback] = useState<"idle" | "syncing" | "done" | "error">("idle");

  const [selectedCipherId, setSelectedCipherId] = useState<string | null>(null);
  const [rightMode, setRightMode] = useState<RightPanelMode>("detail");
  const [editingCipher, setEditingCipher] = useState<CipherPayload | null>(null);
  const [narrowWidth, setNarrowWidth] = useState(() => window.innerWidth < 540);
  const [mobileShowDetail, setMobileShowDetail] = useState(false);
  const [recoveryOpen, setRecoveryOpen] = useState(false);
  const [tourOpen, setTourOpen] = useState(() => {
    try {
      return localStorage.getItem(EXT_TOUR_STORAGE_KEY) !== "1";
    } catch {
      return false;
    }
  });

  const [currentTabId, setCurrentTabId] = useState<number | null>(null);
  const [currentTabUrl, setCurrentTabUrl] = useState<string>("");

  const [toast, setToast] = useState<ToastMessage | null>(null);
  const toastTimerRef = useRef<number | null>(null);
  const searchRef = useRef<HTMLInputElement>(null);

  const syncFeedbackTimerRef = useRef<number | null>(null);

  useEffect(() => {
    const onResize = () => setNarrowWidth(window.innerWidth < 540);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        searchRef.current?.focus();
      } else if (e.key === "Escape" && generatorDrawerOpen) {
        setGeneratorDrawerOpen(false);
      } else if (e.key === "Escape" && filterMenuOpen) {
        setFilterMenuOpen(false);
      } else if (e.key === "Escape" && accountMenuOpen) {
        setAccountMenuOpen(false);
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [generatorDrawerOpen, accountMenuOpen, filterMenuOpen]);

  const showToast = useCallback((text: string, tone: "info" | "success" | "error" = "info") => {
    setToast({ id: Date.now(), text, tone });
    if (toastTimerRef.current !== null) {
      window.clearTimeout(toastTimerRef.current);
    }
    toastTimerRef.current = window.setTimeout(() => {
      setToast(null);
    }, 2600);
  }, []);

  const refreshActiveTab = useCallback(async () => {
    try {
      const tab = await getActiveTab();
      setCurrentTabId(tab?.id ?? null);
      setCurrentTabUrl(tab?.url ?? "");
    } catch {
      setCurrentTabId(null);
      setCurrentTabUrl("");
    }
  }, []);

  const loadVault = useCallback(
    async (forceSync = false, silent = false) => {
      if (!silent) setSyncing(true);
      try {
        const vault = await sendBg<DecryptedVault>({
          type: "GET_VAULT",
          forceSync,
          passive: silent,
        });
        setCiphers(vault.ciphers);
        setFolders(vault.folders);
        setStatus((prev) => ({ ...prev, lastSyncAt: vault.lastSyncAt }));
        return true;
      } catch (err) {
        const msg = err instanceof Error ? err.message : "";
        if (/khóa|locked/i.test(msg)) {
          setCiphers([]);
          setFolders([]);
          setSelectedCipherId(null);
          setRightMode("detail");
          setGeneratorDrawerOpen(false);
          setStatus((prev) => ({ ...prev, unlocked: false }));
          return false;
        }
        if (!silent) {
          showToast(msg || "Could not sync vault", "error");
        }
        return false;
      } finally {
        if (!silent) setSyncing(false);
      }
    },
    [showToast],
  );

  const loadStatus = useCallback(async () => {
    try {
      const next = await sendBg<VaultStatusResponse>({ type: "GET_STATUS" });
      setStatus(next);
      if (next.hasAccount && next.unlocked) {
        await loadVault(false);
      } else {
        setCiphers([]);
        setFolders([]);
        setSelectedCipherId(null);
        setRightMode("detail");
        setGeneratorDrawerOpen(false);
      }
    } catch (err) {
      showToast(err instanceof Error ? err.message : "OpenVault startup error", "error");
    } finally {
      setBooting(false);
    }
  }, [loadVault, showToast]);

  useEffect(() => {
    void refreshActiveTab();
    void loadStatus();
  }, [refreshActiveTab, loadStatus]);

  // Real-time automatic sync while popup or side panel is open (#16)
  useEffect(() => {
    if (!status.hasAccount || !status.unlocked) return;

    const onMessage = (msg: { type?: string }) => {
      if (msg?.type === "OV_VAULT_UPDATED") {
        void loadVault(false, true);
      } else if (msg?.type === "OV_VAULT_LOCKED") {
        setCiphers([]);
        setFolders([]);
        setSelectedCipherId(null);
        setRightMode("detail");
        setGeneratorDrawerOpen(false);
        void loadStatus();
      }
    };
    chrome.runtime.onMessage.addListener(onMessage);

    const intervalId = window.setInterval(() => {
      void loadVault(false, true);
    }, 25_000);

    return () => {
      chrome.runtime.onMessage.removeListener(onMessage);
      window.clearInterval(intervalId);
    };
  }, [status.hasAccount, status.unlocked, loadVault]);

  const matchingLogins = useMemo(
    () =>
      currentTabUrl
        ? findMatchingLogins(ciphers, currentTabUrl, status.settings.allowSubdomainAutofill)
        : [],
    [ciphers, currentTabUrl, status.settings.allowSubdomainAutofill],
  );

  const phishingMatch = useMemo(() => {
    if (!currentTabUrl.startsWith("http")) return null;
    try {
      const host = new URL(currentTabUrl).hostname;
      const savedDomains: string[] = [];
      for (const c of ciphers) {
        if (c.deletedDate || c.type !== CipherType.Login) continue;
        for (const u of c.login?.uris ?? []) {
          const d = extractDisplayDomain(u.uri);
          if (d) savedDomains.push(d);
        }
      }
      return detectLookalikeDomain(host, savedDomains);
    } catch {
      return null;
    }
  }, [ciphers, currentTabUrl]);

  const weakOrReusedIds = useMemo(() => {
    const activeLogins = ciphers.filter((c) => !c.deletedDate && c.type === CipherType.Login);
    const pwCounts = new Map<string, number>();
    for (const c of activeLogins) {
      const pw = c.login?.password ?? "";
      if (pw) pwCounts.set(pw, (pwCounts.get(pw) ?? 0) + 1);
    }
    const flagged = new Set<string>();
    for (const c of activeLogins) {
      if (!c.id) continue;
      const pw = c.login?.password ?? "";
      if (pw && (estimatePasswordStrength(pw).score <= 1 || (pwCounts.get(pw) ?? 0) > 1)) {
        flagged.add(c.id);
      }
    }
    return flagged;
  }, [ciphers]);

  const filteredCiphers = useMemo(() => {
    const q = query.trim().toLowerCase();
    return ciphers
      .filter((c) => {
        if (filterKind === "trash") return Boolean(c.deletedDate);
        if (c.deletedDate) return false;
        if (selectedFolderId !== null && c.folderId !== selectedFolderId) return false;
        if (selectedItemKind !== null && resolveVaultItemKind(c) !== selectedItemKind) return false;

        if (filterKind === "favorites" && !c.favorite) return false;
        if (filterKind === "login" && c.type !== CipherType.Login) return false;
        if (filterKind === "totp" && !c.login?.totp) return false;
        if (filterKind === "passkey" && !(c.login?.fido2Credentials && c.login.fido2Credentials.length > 0))
          return false;
        if (filterKind === "weak" && !(c.id && weakOrReusedIds.has(c.id))) return false;
        if (filterKind === "card" && c.type !== CipherType.Card) return false;
        if (filterKind === "identity" && c.type !== CipherType.Identity) return false;
        if (filterKind === "software") {
          if (c.type !== CipherType.SecureNote || c.secureNote?.type !== SecureNoteType.Software)
            return false;
        }
        if (filterKind === "passport") {
          if (c.type !== CipherType.SecureNote || c.secureNote?.type !== SecureNoteType.Passport)
            return false;
        }
        if (filterKind === "idcard") {
          if (c.type !== CipherType.SecureNote || c.secureNote?.type !== SecureNoteType.IdCard)
            return false;
        }
        if (filterKind === "note") {
          const noteSub = c.secureNote?.type ?? SecureNoteType.Generic;
          if (
            c.type !== CipherType.SecureNote ||
            noteSub === SecureNoteType.Software ||
            noteSub === SecureNoteType.Passport ||
            noteSub === SecureNoteType.IdCard
          ) {
            return false;
          }
        }

        if (!q) return true;
        const haystack = [
          c.name,
          c.login?.username ?? "",
          ...(c.login?.uris?.map((u) => u.uri ?? "") ?? []),
          c.card?.brand ?? "",
          c.identity?.firstName ?? "",
          c.identity?.lastName ?? "",
          c.identity?.email ?? "",
          c.identity?.phone ?? "",
          c.notes ?? "",
        ]
          .join(" ")
          .toLowerCase();
        return haystack.includes(q);
      })
      .sort((a, b) => a.name.localeCompare(b.name));
  }, [ciphers, filterKind, selectedFolderId, selectedItemKind, query, weakOrReusedIds]);

  useEffect(() => {
    if (rightMode !== "detail") return;
    if (selectedCipherId && filteredCiphers.some((c) => c.id === selectedCipherId)) return;
    const preferred =
      (!query && filterKind === "all" && matchingLogins[0]?.id) ||
      filteredCiphers.find((c) => c.favorite)?.id ||
      filteredCiphers[0]?.id ||
      null;
    setSelectedCipherId(preferred);
  }, [filteredCiphers, matchingLogins, query, filterKind, selectedCipherId, rightMode]);

  const handleCopyText = useCallback(
    async (text: string, label: string) => {
      try {
        await navigator.clipboard.writeText(text);
        showToast(label, "success");
        void sendBg({ type: "SCHEDULE_CLIPBOARD_CLEAR", expectedText: text }).catch(() => undefined);
        void sendBg({ type: "TOUCH_ACTIVITY" }).catch(() => undefined);
      } catch {
        showToast(s.isVi ? "Không thể ghi vào bộ nhớ tạm" : "Clipboard access denied", "error");
      }
    },
    [showToast, s.isVi],
  );

  const handleAutofill = useCallback(
    async (cipherId: string) => {
      if (currentTabId === null) {
        showToast(s.isVi ? "Không tìm thấy tab đang mở" : "No active tab found", "error");
        return;
      }
      try {
        const res = await sendBg<{ filled: boolean }>({
          type: "AUTOFILL_IN_TAB",
          tabId: currentTabId,
          cipherId,
        });
        if (res.filled) {
          showToast(s.isVi ? "Đã tự động điền vào trang web" : "Autofilled on current page", "success");
          window.close();
        } else {
          showToast(
            s.isVi ? "Không tìm thấy ô nhập mật khẩu trên trang này" : "No fillable login inputs found on this page",
            "error",
          );
        }
      } catch (err) {
        showToast(err instanceof Error ? err.message : "Autofill failed", "error");
      }
    },
    [currentTabId, showToast, s.isVi],
  );

  const handleSaveCipher = useCallback(
    async (cipher: CipherPayload) => {
      const saved = await sendBg<CipherPayload>({ type: "SAVE_CIPHER", cipher });
      await loadVault(false);
      setEditingCipher(null);
      setSelectedCipherId(saved.id ?? null);
      setRightMode("detail");
      showToast(
        s.isVi ? "Đã mã hóa và đồng bộ tự động!" : "Encrypted & synced automatically!",
        "success",
      );
    },
    [loadVault, showToast, s.isVi],
  );

  const handleToggleFavorite = useCallback(
    async (cipher: CipherPayload) => {
      await sendBg({
        type: "SAVE_CIPHER",
        cipher: { ...cipher, favorite: !cipher.favorite },
      });
      await loadVault(false);
    },
    [loadVault],
  );

  const handleDeleteCipher = useCallback(
    async (id: string, permanent: boolean) => {
      await sendBg({ type: "DELETE_CIPHER", id, permanent });
      setSelectedCipherId(null);
      setMobileShowDetail(false);
      await loadVault(false);
      showToast(
        permanent
          ? s.isVi
            ? "Đã xóa vĩnh viễn"
            : "Permanently deleted"
          : s.isVi
            ? "Đã chuyển vào Thùng rác"
            : "Moved to Trash",
        "info",
      );
    },
    [loadVault, showToast, s.isVi],
  );

  const handleRestoreCipher = useCallback(
    async (id: string) => {
      await sendBg({ type: "RESTORE_CIPHER", id });
      await loadVault(false);
      showToast(s.isVi ? "Đã khôi phục mục từ Thùng rác" : "Restored from Trash", "success");
    },
    [loadVault, showToast, s.isVi],
  );

  const handleLock = useCallback(async () => {
    await sendBg({ type: "LOCK" });
    await loadStatus();
  }, [loadStatus]);

  const handleLogout = useCallback(
    async (allDevices: boolean) => {
      await sendBg({ type: "LOGOUT", allDevices });
      await loadStatus();
      showToast(s.isVi ? "Đã đăng xuất khỏi OpenVault" : "Signed out of OpenVault", "info");
    },
    [loadStatus, showToast, s.isVi],
  );

  const handleUpdateSettings = useCallback(
    async (partial: Partial<ExtensionSettings>) => {
      const next = await sendBg<ExtensionSettings>({ type: "UPDATE_SETTINGS", settings: partial });
      setStatus((prev) => ({ ...prev, settings: next }));
      showToast(next.language === "vi" ? "Đã lưu cài đặt" : "Settings saved", "success");
    },
    [showToast],
  );

  const handleAcceptPendingSave = useCallback(async () => {
    await sendBg({ type: "SAVE_PENDING_CREDENTIAL" });
    setStatus((prev) => ({ ...prev, pendingSave: null }));
    await loadVault(false);
    showToast(s.isVi ? "Đã lưu tài khoản mới vào OpenVault!" : "Saved new login to OpenVault!", "success");
  }, [loadVault, showToast, s.isVi]);

  const handleDismissPendingSave = useCallback(async () => {
    await sendBg({ type: "DISMISS_PENDING_SAVE" });
    setStatus((prev) => ({ ...prev, pendingSave: null }));
  }, []);

  if (booting) {
    return (
      <div className="flex-1 flex items-center justify-center text-[13px] text-[var(--text-secondary)]">
        {s.loadingApp}
      </div>
    );
  }

  if (!status.hasAccount) {
    return (
      <div className="flex-1 flex flex-col bg-[var(--bg)] overflow-hidden">
        <AuthScreen
          initialServerUrl={status.serverUrl}
          language={lang}
          languageExplicit={status.settings.languageExplicit}
          onSelectLanguage={(next) => handleUpdateSettings({ language: next })}
          onAuthenticated={loadStatus}
          onToast={showToast}
        />
        <Toast toast={toast} language={lang} onDismiss={() => setToast(null)} />
      </div>
    );
  }

  // Keep the beloved atmospheric 3 + 3 auto-unlock PIN UnlockScreen + rotating keyhole animation!
  if (!status.unlocked) {
    if (recoveryOpen) {
      return (
        <div className="flex-1 flex flex-col bg-[var(--bg)] overflow-hidden">
          <AuthScreen
            initialServerUrl={status.serverUrl}
            initialMode="recovery"
            initialEmail={status.email ?? ""}
            language={lang}
            onAuthenticated={async () => { setRecoveryOpen(false); await loadStatus(); }}
            onBackToUnlock={() => setRecoveryOpen(false)}
            onToast={showToast}
          />
          <Toast toast={toast} language={lang} onDismiss={() => setToast(null)} />
        </div>
      );
    }
    return (
      <div className="flex-1 flex flex-col bg-[var(--bg)] overflow-hidden">
        <UnlockScreen
          email={status.email ?? ""}
          accountName={status.accountName}
          onRecover={() => setRecoveryOpen(true)}
          accountAvatarBase64={status.settings.accountAvatarBase64}
          language={lang}
          pinEnabled={status.pinEnabled}
          pinAvailableNow={status.pinAvailableNow}
          pinRemainingAttempts={status.pinRemainingAttempts}
          pinLength={status.pinLength}
          onUnlocked={loadStatus}
          onLoggedOut={loadStatus}
        />
        {tourOpen ? (
        <ExtensionTourOverlay language={lang} onFinish={() => setTourOpen(false)} />
      ) : null}

      <Toast toast={toast} language={lang} onDismiss={() => setToast(null)} />
      </div>
    );
  }

  const selectedCipher = selectedCipherId
    ? ciphers.find((c) => c.id === selectedCipherId) ?? null
    : null;

  const selectedFolder = selectedCipher?.folderId
    ? folders.find((f) => f.id === selectedCipher.folderId) ?? null
    : null;

  const isCurrentSiteMatch = Boolean(
    selectedCipher?.login?.uris?.some((u) => scoreUriMatch(currentTabUrl, u.uri).score > 0),
  );

  const canAutofillSelected = Boolean(
    !phishingMatch &&
      (isCurrentSiteMatch ||
        (currentTabUrl.startsWith("http") &&
          (selectedCipher?.type === CipherType.Login ||
            selectedCipher?.type === CipherType.Card ||
            selectedCipher?.type === CipherType.Identity))),
  );

  const currentFilterLabel = selectedFolderId
    ? folders.find((f) => f.id === selectedFolderId)?.name ?? s.folders
    : selectedItemKind
      ? s.isVi
        ? VAULT_ITEM_KIND_META[selectedItemKind].labelVi
        : VAULT_ITEM_KIND_META[selectedItemKind].labelEn
      : filterKind === "weak"
      ? s.weakOrReused
      : filterCategories.find((c) => c.id === filterKind)?.label ?? s.allItems;

  const suggestedIds = new Set(matchingLogins.map((m) => m.id));
  const favoriteItems =
    !query && filterKind === "all" && selectedFolderId === null && selectedItemKind === null
      ? filteredCiphers.filter((c) => c.favorite && !suggestedIds.has(c.id ?? ""))
      : [];
  const otherItems =
    !query && filterKind === "all" && selectedFolderId === null && selectedItemKind === null
      ? filteredCiphers.filter((c) => !c.favorite && !suggestedIds.has(c.id ?? ""))
      : filteredCiphers;

  const selectItem = (cipher: CipherPayload) => {
    setSelectedCipherId(cipher.id ?? null);
    setRightMode("detail");
    setMobileShowDetail(true);
  };

  const renderListRow = (item: CipherPayload) => {
    const isSelected = rightMode === "detail" && item.id === selectedCipherId;
    const subtitle =
      item.type === CipherType.Login
        ? item.login?.username || extractDisplayDomain(item.login?.uris?.[0]?.uri) || "Login"
        : item.type === CipherType.Card
          ? item.card?.number
            ? `•••• ${item.card.number.slice(-4)}`
            : item.card?.brand || s.creditCards
          : item.type === CipherType.SecureNote
            ? (() => {
                const resolved = resolveVaultItemKind(item);
                const meta = VAULT_ITEM_KIND_META[resolved];
                return s.isVi ? meta.labelVi : meta.labelEn;
              })()
            : item.identity?.email ||
              item.identity?.phone ||
              [item.identity?.firstName, item.identity?.lastName].filter(Boolean).join(" ") ||
              s.identities;

    return (
      <button
        key={item.id ?? item.name}
        type="button"
        data-selected={isSelected}
        onClick={() => selectItem(item)}
        className="ov-list-row"
      >
        <div className="relative shrink-0">
          <BrandAvatar
            name={item.name}
            type={item.type}
            secureNoteType={item.secureNote?.type}
            uri={item.login?.uris?.[0]?.uri}
            fields={item.fields}
            showFavicon={status.settings.showFavicons}
            size="md"
            inverted={isSelected}
          />
          {item.favorite ? (
            <span className="absolute -bottom-0.5 -right-0.5 w-3.5 h-3.5 rounded-full bg-[var(--surface)] flex items-center justify-center">
              <Star size={10} className="fill-[var(--warning)] text-[var(--warning)]" />
            </span>
          ) : null}
        </div>
        <div className="min-w-0 flex-1">
          <div className="text-[14px] font-semibold truncate leading-tight">{item.name}</div>
          <div className="ov-row-sub text-[12px] text-[var(--text-secondary)] truncate mt-0.5 leading-tight">
            {subtitle}
          </div>
        </div>
        {item.login?.totp ? (
          <span
            className="text-[10.5px] font-bold px-1.5 py-0.5 rounded-md shrink-0"
            style={{ background: "var(--surface)", color: "var(--accent)" }}
          >
            2FA
          </span>
        ) : null}
      </button>
    );
  };

  const isOverlayPanel =
    rightMode === "editor" ||
    rightMode === "watchtower" ||
    rightMode === "vault-plus" ||
    rightMode === "settings";
  const fullWidthPanel =
    rightMode === "editor" ||
    rightMode === "watchtower" ||
    rightMode === "vault-plus" ||
    rightMode === "settings";
  const showLeftPane =
    !fullWidthPanel && (!narrowWidth || (!mobileShowDetail && !isOverlayPanel));
  const showRightPane = !narrowWidth || mobileShowDetail || isOverlayPanel;
  const accountLabel = status.accountName?.trim() || status.email?.split("@")[0] || "Account";
  const accountInitials =
    accountLabel
      .split(/[^\p{L}\p{N}]+/u)
      .filter(Boolean)
      .slice(0, 2)
      .map((part) => part[0]!.toUpperCase())
      .join("") || "OV";
  const accountAvatarUrl = normalizeAvatarDataUrl(status.settings.accountAvatarBase64);
  const syncStatusLabel =
    syncFeedback === "syncing" || syncing
      ? s.isVi ? "Đang đồng bộ..." : "Syncing..."
      : syncFeedback === "done"
        ? s.isVi ? "Đã đồng bộ" : "Synced"
        : syncFeedback === "error"
          ? s.isVi ? "Đồng bộ chưa thành công" : "Sync failed"
          : s.autoSyncActive;
  const handleSyncNow = async () => {
    if (syncFeedback === "syncing") return;
    if (syncFeedbackTimerRef.current !== null) window.clearTimeout(syncFeedbackTimerRef.current);
    setSyncFeedback("syncing");
    const ok = await loadVault(true);
    setSyncFeedback(ok ? "done" : "error");
    syncFeedbackTimerRef.current = window.setTimeout(() => {
      setSyncFeedback("idle");
      if (ok) setAccountMenuOpen(false);
    }, 1400);
  };
  const activeCiphers = ciphers.filter((c) => !c.deletedDate);
  const categoryCount = (id: FilterKind): number => {
    switch (id) {
      case "all": return activeCiphers.length;
      case "favorites": return activeCiphers.filter((c) => c.favorite).length;
      case "login": return activeCiphers.filter((c) => c.type === CipherType.Login).length;
      case "totp": return activeCiphers.filter((c) => c.login?.totp).length;
      case "passkey": return activeCiphers.filter((c) => (c.login?.fido2Credentials?.length ?? 0) > 0).length;
      case "weak": return weakOrReusedIds.size;
      case "card": return activeCiphers.filter((c) => c.type === CipherType.Card).length;
      case "identity": return activeCiphers.filter((c) => c.type === CipherType.Identity).length;
      case "trash": return ciphers.filter((c) => c.deletedDate).length;
      case "software": return activeCiphers.filter((c) => c.type === CipherType.SecureNote && c.secureNote?.type === SecureNoteType.Software).length;
      case "passport": return activeCiphers.filter((c) => c.type === CipherType.SecureNote && c.secureNote?.type === SecureNoteType.Passport).length;
      case "idcard": return activeCiphers.filter((c) => c.type === CipherType.SecureNote && c.secureNote?.type === SecureNoteType.IdCard).length;
      case "note": return activeCiphers.filter((c) => c.type === CipherType.SecureNote && ![SecureNoteType.Software, SecureNoteType.Passport, SecureNoteType.IdCard].includes(c.secureNote?.type ?? SecureNoteType.Generic)).length;
    }
  };
  const quickChips: { id: FilterKind; label: string }[] = [
    { id: "all", label: s.allItems },
    { id: "favorites", label: "★" },
    { id: "totp", label: "2FA" },
  ];
  const filterIsCustom =
    selectedFolderId !== null ||
    selectedItemKind !== null ||
    !quickChips.some((c) => c.id === filterKind);
  const closeFilterMenu = () => setFilterMenuOpen(false);
  const applyTypeFilter = (id: FilterKind) => {
    setFilterKind(id);
    setSelectedFolderId(null);
    setSelectedItemKind(null);
    setRightMode("detail");
    closeFilterMenu();
  };
  const applyKindFilter = (kind: VaultItemKind) => {
    setFilterKind("all");
    setSelectedFolderId(null);
    setSelectedItemKind(kind);
    setRightMode("detail");
    closeFilterMenu();
  };
  const folderTone = (name: string): string => {
    const tones = ["indigo", "emerald", "violet", "amber", "rose", "sky"];
    let hash = 0;
    for (const ch of name) hash = (hash * 31 + ch.codePointAt(0)!) >>> 0;
    return tones[hash % tones.length] ?? "indigo";
  };
  const renderFilterRow = (
    key: string,
    label: string,
    Icon: typeof LayoutGrid,
    tone: string,
    count: number | null,
    active: boolean,
    onClick: () => void,
  ) => (
    <button
      key={key}
      type="button"
      role="menuitem"
      data-active={active}
      className="ov-filter-menu-item"
      onClick={onClick}
    >
      <span className="ov-filter-menu-icon" data-tone={tone} aria-hidden="true">
        <Icon size={16} />
      </span>
      <span className="truncate flex-1">{label}</span>
      {count !== null ? <span className="ov-menu-count">{count}</span> : null}
    </button>
  );

  return (
    <div className="ov-vault-shell flex-1 flex min-h-0 relative" data-editor={rightMode === "editor"} data-watchtower={rightMode === "watchtower"} data-settings={rightMode === "settings"} data-vaultplus={rightMode === "vault-plus"}>
      {accountMenuOpen || filterMenuOpen ? (
        <button
          type="button"
          className="ov-account-scrim"
          aria-label={
            filterMenuOpen
              ? s.isVi ? "Đóng bộ lọc" : "Close filter"
              : s.isVi ? "Đóng menu tài khoản" : "Close account menu"
          }
          onClick={() => {
            setAccountMenuOpen(false);
            setFilterMenuOpen(false);
          }}
        />
      ) : null}

      <div className="ov-vault-leftcol">
        <aside className="ov-vault-toolbar" aria-label={s.isVi ? "Thanh công cụ chính" : "Main toolbar"}>
          <button
            type="button"
            className="ov-account-btn"
            data-open={accountMenuOpen}
            aria-haspopup="menu"
            aria-expanded={accountMenuOpen}
            title={accountMenuOpen ? (s.isVi ? "Đóng menu tài khoản" : "Close account menu") : (s.isVi ? "Menu tài khoản" : "Account menu")}
            onClick={() => { setFilterMenuOpen(false); setAccountMenuOpen((open) => !open); }}
          >
            {accountAvatarUrl ? (
              <img src={accountAvatarUrl} alt="" className="ov-account-avatar" />
            ) : (
              <span className="ov-account-initials" aria-hidden="true">{accountInitials}</span>
            )}
            <span className="sr-only">{accountLabel}</span>
          </button>
          <span className="ov-toolbar-divider" aria-hidden="true" />
          <nav className="ov-toolbar-nav" aria-label="OpenVault">
            <button type="button" data-active={rightMode === "detail" || rightMode === "editor"} onClick={() => { setAccountMenuOpen(false); setRightMode("detail"); setMobileShowDetail(false); }} title={s.isVi ? "Kho mật khẩu" : "Vault"} aria-label={s.isVi ? "Kho mật khẩu" : "Vault"}>
              <Folder size={19} />
              {rightMode === "detail" || rightMode === "editor" ? <span className="ov-nav-underline" /> : null}
            </button>
            <button type="button" data-active={rightMode === "watchtower"} onClick={() => { setAccountMenuOpen(false); setRightMode("watchtower"); }} title={s.watchtowerTitle} aria-label={s.watchtowerTitle}>
              <ShieldAlert size={19} />
              {weakOrReusedIds.size > 0 && status.settings.showWatchtowerBadge ? <span className="ov-nav-dot" /> : null}
              {rightMode === "watchtower" ? <span className="ov-nav-underline" /> : null}
            </button>
            <button type="button" data-active={rightMode === "vault-plus"} onClick={() => { setAccountMenuOpen(false); setRightMode("vault-plus"); }} title={s.vaultPlus} aria-label={s.vaultPlus}>
              <VaultPlusLogo size={20} />
              {rightMode === "vault-plus" ? <span className="ov-nav-underline" /> : null}
            </button>
            <button type="button" data-active={generatorDrawerOpen} onClick={() => { setAccountMenuOpen(false); setGeneratorUse(null); setGeneratorDrawerOpen(true); }} title={s.passwordGenerator} aria-label={s.passwordGenerator}>
              <KeyRound size={19} />
              {generatorDrawerOpen ? <span className="ov-nav-underline" /> : null}
            </button>
            <button type="button" data-active={rightMode === "settings"} onClick={() => { setAccountMenuOpen(false); setRightMode("settings"); }} title={s.settingsTitle} aria-label={s.settingsTitle}>
              <Settings size={19} />
              {rightMode === "settings" ? <span className="ov-nav-underline" /> : null}
            </button>
          </nav>
        </aside>

        {accountMenuOpen ? (
          <div className="ov-account-menu" role="menu" aria-label={s.isVi ? "Menu tài khoản" : "Account menu"}>
            <div className="ov-account-menu-head">
              {accountAvatarUrl ? (
                <img src={accountAvatarUrl} alt="" className="ov-account-menu-avatar" />
              ) : (
                <span className="ov-account-menu-initials" aria-hidden="true">{accountInitials}</span>
              )}
              <span className="ov-account-menu-copy">
                <strong title={status.email ?? accountLabel}>{status.email ?? accountLabel}</strong>
                <span data-state={syncFeedback}>
                  <i aria-hidden="true" />
                  {syncStatusLabel}
                </span>
              </span>
            </div>

            <button type="button" role="menuitem" className="ov-account-menu-item" disabled={syncFeedback === "syncing"} onClick={() => void handleSyncNow()}>
              <span className="ov-menu-icon">
                {syncFeedback === "done" ? <Check size={15} /> : <RefreshCw size={15} className={syncFeedback === "syncing" || syncing ? "animate-spin" : ""} />}
              </span>
              <span>{syncFeedback === "done" ? (s.isVi ? "Đã đồng bộ" : "Synced") : syncFeedback === "syncing" ? (s.isVi ? "Đang đồng bộ..." : "Syncing...") : s.syncNow}</span>
            </button>
            <button type="button" role="menuitem" className="ov-account-menu-item" onClick={() => { setAccountMenuOpen(false); setGeneratorUse(null); setGeneratorDrawerOpen(true); }}>
              <span className="ov-menu-icon"><KeyRound size={15} /></span>
              <span>{s.passwordGenerator}</span>
            </button>
            <button type="button" role="menuitem" className="ov-account-menu-item" onClick={() => { setAccountMenuOpen(false); setRightMode("watchtower"); }}>
              <span className="ov-menu-icon"><ShieldAlert size={15} /></span>
              <span className="flex-1">{s.watchtower}</span>
              {weakOrReusedIds.size > 0 ? <span className="ov-menu-badge">{s.isVi ? `${weakOrReusedIds.size} cảnh báo` : `${weakOrReusedIds.size} alerts`}</span> : null}
            </button>
            <button type="button" role="menuitem" className="ov-account-menu-item" onClick={() => { setAccountMenuOpen(false); setRightMode("vault-plus"); }}>
              <span className="ov-menu-icon"><VaultPlusLogo size={15} /></span>
              <span>{s.vaultPlus}</span>
            </button>
            <button type="button" role="menuitem" className="ov-account-menu-item" onClick={() => { setAccountMenuOpen(false); setRightMode("settings"); }}>
              <span className="ov-menu-icon"><Settings size={15} /></span>
              <span>{s.settingsAndImport}</span>
            </button>
            <div className="ov-account-menu-lock">
              <button type="button" role="menuitem" className="ov-account-menu-item" data-danger="true" onClick={() => { setAccountMenuOpen(false); void handleLock(); }}>
                <span className="ov-menu-icon"><Lock size={15} /></span>
                <span>{s.lockVault}</span>
              </button>
            </div>
          </div>
        ) : null}

        {showLeftPane ? (
          <section className="ov-vault-listpane flex flex-col min-h-0" aria-label={s.isVi ? "Danh sách tài khoản" : "Account list"}>
            <div className="ov-list-search-row">
              <label className="ov-list-search">
                <Search size={15} />
                <input
                  ref={searchRef}
                  type="search"
                  value={query}
                  onChange={(e) => {
                    setQuery(e.target.value);
                    if (rightMode !== "detail") setRightMode("detail");
                  }}
                  placeholder={s.searchPlaceholder}
                  aria-label={s.searchPlaceholder}
                />
                {query ? (
                  <button type="button" onClick={() => setQuery("")} aria-label={s.clearSearch}><X size={13} /></button>
                ) : null}
              </label>
              <button
                type="button"
                className="ov-list-add"
                title={s.newItem}
                aria-label={s.newItem}
                onClick={() => { setEditingCipher(null); setRightMode("editor"); }}
              >
                <Plus size={17} strokeWidth={2.4} />
              </button>
              <button
                type="button"
                className="ov-list-sidepanel"
                title={s.openSidePanel}
                aria-label={s.openSidePanel}
                onClick={() => {
                  const sidePanel = (chrome as unknown as { sidePanel?: { open?: (opts: { tabId?: number }) => Promise<void> } }).sidePanel;
                  if (sidePanel?.open && currentTabId != null) void sidePanel.open({ tabId: currentTabId }).catch(() => undefined);
                }}
              >
                <PanelRight size={16} />
              </button>
            </div>
            <div className="ov-filter-row shrink-0 flex items-center gap-1.5">
              {quickChips.map((chip) => (
                <button
                  key={chip.id}
                  type="button"
                  data-active={
                    filterKind === chip.id && selectedFolderId === null && selectedItemKind === null
                  }
                  className="ov-filter-chip"
                  title={chip.id === "favorites" ? s.favorites : chip.label}
                  aria-label={chip.id === "favorites" ? s.favorites : chip.label}
                  onClick={() => {
                    setFilterKind(chip.id);
                    setSelectedFolderId(null);
                    setSelectedItemKind(null);
                    setRightMode("detail");
                    setFilterMenuOpen(false);
                  }}
                >
                  {chip.label}
                </button>
              ))}
              <span className="flex-1" />
              <button
                type="button"
                className="ov-filter-tune"
                data-open={filterMenuOpen}
                data-filtered={filterIsCustom}
                aria-haspopup="menu"
                aria-expanded={filterMenuOpen}
                title={
                  filterMenuOpen
                    ? s.isVi ? "Đóng bộ lọc danh mục" : "Close category filter"
                    : filterIsCustom
                      ? currentFilterLabel
                      : s.isVi ? "Lọc theo loại / thư mục" : "Filter by type / folder"
                }
                aria-label={s.isVi ? "Lọc theo loại / thư mục" : "Filter by type / folder"}
                onClick={() => {
                  setAccountMenuOpen(false);
                  setFilterMenuOpen((open) => !open);
                }}
              >
                <SlidersHorizontal size={15} />
              </button>
            </div>

            {filterMenuOpen ? (
              <div
                className="ov-filter-menu"
                role="menu"
                aria-label={s.isVi ? "Chọn danh mục và thư mục" : "Choose category and folder"}
              >
                <div className="ov-menu-label">{s.isVi ? "Loại mục" : "Item type"}</div>
                {primaryFilterCategories.map((cat) =>
                  renderFilterRow(
                    cat.id,
                    cat.label,
                    cat.icon,
                    cat.tone,
                    categoryCount(cat.id),
                    filterKind === cat.id && selectedFolderId === null && selectedItemKind === null,
                    () => applyTypeFilter(cat.id),
                  ),
                )}
                <button
                  type="button"
                  role="menuitem"
                  aria-expanded={filterTypesExpanded}
                  data-active={selectedItemKind !== null}
                  className="ov-filter-menu-item"
                  onClick={() => setFilterTypesExpanded((v) => !v)}
                >
                  <span className="ov-filter-menu-icon" data-tone="violet" aria-hidden="true">
                    <Grid3X3 size={16} />
                  </span>
                  <span className="truncate flex-1">
                    {s.isVi
                      ? `Tất cả loại mục (${VAULT_ITEM_KINDS.length})`
                      : `All item types (${VAULT_ITEM_KINDS.length})`}
                  </span>
                  <span className="ov-filter-menu-chevron" data-expanded={filterTypesExpanded} aria-hidden="true">
                    <ChevronRight size={15} />
                  </span>
                </button>
                {filterTypesExpanded ? (
                  <div className="ov-filter-menu-kinds">
                    {VAULT_ITEM_KINDS.map((kind) => {
                      const meta = VAULT_ITEM_KIND_META[kind];
                      const tone =
                        meta.group === "financial"
                          ? "indigo"
                          : meta.group === "developer"
                            ? "violet"
                            : meta.group === "login"
                              ? "accent"
                              : "emerald";
                      return renderFilterRow(
                        kind,
                        s.isVi ? meta.labelVi : meta.labelEn,
                        kindIcons[kind],
                        tone,
                        activeCiphers.filter((c) => resolveVaultItemKind(c) === kind).length,
                        selectedItemKind === kind,
                        () => applyKindFilter(kind),
                      );
                    })}
                    {filterCategories
                      .filter((c) => c.id === "passkey" || c.id === "trash")
                      .map((cat) =>
                        renderFilterRow(
                          cat.id,
                          cat.label,
                          cat.icon,
                          cat.tone,
                          categoryCount(cat.id),
                          filterKind === cat.id && selectedFolderId === null && selectedItemKind === null,
                          () => applyTypeFilter(cat.id),
                        ),
                      )}
                  </div>
                ) : null}

                {folders.length > 0 ? (
                  <>
                    <hr className="ov-filter-menu-sep" />
                    <div className="ov-menu-label">{s.folders}</div>
                    {folders.map((folder) =>
                      renderFilterRow(
                        folder.id ?? folder.name,
                        folder.name,
                        Folder,
                        folderTone(folder.name),
                        activeCiphers.filter((c) => c.folderId === folder.id).length,
                        selectedFolderId === folder.id,
                        () => {
                          setFilterKind("all");
                          setSelectedItemKind(null);
                          setSelectedFolderId(folder.id ?? null);
                          setRightMode("detail");
                          closeFilterMenu();
                        },
                      ),
                    )}
                  </>
                ) : null}
              </div>
            ) : null}

            <div className="ov-vault-list flex-1 overflow-y-auto ov-scroll">
              <div className="flex flex-col gap-1.5">
              {status.pendingSave ? (
                <div className="p-2.5 rounded-[10px] border-0 bg-[var(--accent-soft)]">
                  <div className="flex items-center gap-1.5 text-[12.5px] font-bold text-[var(--accent)]">
                    <Sparkles size={14} />
                    <span>
                      {status.pendingSave.existingCipherId ? s.pendingUpdateTitle : s.pendingSaveTitle}
                    </span>
                  </div>
                  <div className="text-[12px] text-[var(--text-secondary)] truncate mt-0.5 mb-2">
                    {status.pendingSave.existingCipherName
                      ? `${status.pendingSave.existingCipherName} (${status.pendingSave.username || extractDisplayDomain(status.pendingSave.url)})`
                      : status.pendingSave.username || extractDisplayDomain(status.pendingSave.url)}
                  </div>
                  <div className="flex gap-1.5 justify-end">
                    <button
                      type="button"
                      onClick={() => {
                        void handleDismissPendingSave();
                      }}
                      className="ov-btn-ghost px-2.5 py-1 text-[12px]"
                    >
                      {s.dismiss}
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        void handleAcceptPendingSave();
                      }}
                      className="ov-btn-primary px-3 py-1 text-[12px]"
                    >
                      {s.save}
                    </button>
                  </div>
                </div>
              ) : null}

              {!query && filterKind === "all" && selectedFolderId === null && selectedItemKind === null && matchingLogins.length > 0 ? (
                <div>
                  <div className="px-2 py-1 text-[11px] font-semibold text-[var(--accent)] flex items-center justify-between">
                    <span className="truncate">
                      {s.suggestedFor} · {extractDisplayDomain(currentTabUrl)}
                    </span>
                    <span>{matchingLogins.length}</span>
                  </div>
                  <div className="flex flex-col gap-0.5">
                    {matchingLogins.map((m) => {
                      const full = ciphers.find((c) => c.id === m.id);
                      return full ? renderListRow(full) : null;
                    })}
                  </div>
                </div>
              ) : null}

              {favoriteItems.length > 0 ? (
                <div>
                  <button
                    type="button"
                    onClick={() => setFavoritesOpen((v) => !v)}
                    className="w-full px-2 py-1 flex items-center justify-between text-[11px] font-semibold text-[var(--text-secondary)] bg-transparent border-0 cursor-pointer"
                  >
                    <span className="inline-flex items-center gap-1.5">
                      <Star size={11} className="fill-[var(--warning)] text-[var(--warning)]" />
                      <span>{s.favorites}</span>
                    </span>
                    {favoritesOpen ? <ChevronDown size={12} /> : <ChevronRight size={12} />}
                  </button>
                  {favoritesOpen ? (
                    <div className="flex flex-col gap-0.5 mt-0.5">{favoriteItems.map(renderListRow)}</div>
                  ) : null}
                </div>
              ) : null}

              {otherItems.length > 0 ? (
                <div>
                  {favoriteItems.length > 0 || matchingLogins.length > 0 ? (
                    <div className="px-2 py-1 text-[11px] font-semibold text-[var(--text-muted)]">
                      {query ? s.results : s.allItems}
                    </div>
                  ) : null}
                  <div className="flex flex-col gap-0.5">{otherItems.map(renderListRow)}</div>
                </div>
              ) : null}

              {filteredCiphers.length === 0 ? (
                <div className="flex-1 flex flex-col items-center justify-center text-center px-3 py-10">
                  <div className="w-10 h-10 rounded-[10px] bg-[var(--surface-subtle)] flex items-center justify-center text-[var(--text-muted)] mb-2.5">
                    <KeyRound size={18} />
                  </div>
                  <div className="text-[13px] font-semibold text-[var(--text-primary)]">
                    {query ? s.noMatchingItems : s.emptyVaultTitle}
                  </div>
                  <p className="text-[11.5px] text-[var(--text-secondary)] mt-1 mb-3">
                    {query ? s.tryOtherKeyword : s.emptyVaultHint}
                  </p>
                  {!query && filterKind !== "trash" ? (
                    <button
                      type="button"
                      onClick={() => {
                        setEditingCipher(null);
                        setRightMode("editor");
                      }}
                      className="ov-btn-primary px-3 py-1.5 text-[12px]"
                    >
                      {s.addAccount}
                    </button>
                  ) : null}
                </div>
              ) : null}
              </div>
            </div>
          </section>
        ) : null}
      </div>

      <div className="ov-vault-rightcol">
        {phishingMatch ? (
          <div className="ov-phishing-banner" role="alert">
            <AlertTriangle size={16} className="shrink-0" />
            <span className="truncate">{s.antiPhishingAlert(phishingMatch.savedDomain)}</span>
          </div>
        ) : null}

        {/* Right Live Detail / Tool Pane */}
        {showRightPane ? (
          <main className="ov-vault-main flex-1 flex flex-col min-w-0 min-h-0">
            {rightMode === "editor" ? (
              <EditorScreen
                initialCipher={editingCipher}
                folders={folders}
                currentTabUrl={currentTabUrl}
                language={lang}
                showFavicons={status.settings.showFavicons}
                autoCopyGeneratedPassword={status.settings.autoCopyGeneratedPassword}
                onCancel={() => {
                  setEditingCipher(null);
                  setRightMode("detail");
                }}
                onSave={handleSaveCipher}
                onCopyText={handleCopyText}
                onOpenGenerator={(onUse) => {
                  setGeneratorUse(() => onUse);
                  setGeneratorDrawerOpen(true);
                }}
              />
            ) : rightMode === "watchtower" ? (
              <WatchtowerPanel
                ciphers={ciphers}
                language={lang}
                showFavicons={status.settings.showFavicons}
                onOpenItem={(cipher) => {
                  setSelectedCipherId(cipher.id ?? null);
                  setRightMode("detail");
                  setMobileShowDetail(true);
                }}
                onEditItem={(cipher) => {
                  setEditingCipher(cipher);
                  setRightMode("editor");
                }}
                onOpenGenerator={() => {
                  setGeneratorUse(null);
                  setGeneratorDrawerOpen(true);
                }}
                onClose={() => setRightMode("detail")}
              />
            ) : rightMode === "vault-plus" ? (
              <VaultPlusPanel
                language={lang}
                onClose={() => setRightMode("detail")}
                onLock={handleLock}
                onToast={showToast}
              />
            ) : rightMode === "settings" ? (
              <SettingsScreen
                email={status.email ?? ""}
                accountName={status.accountName}
                serverUrl={status.serverUrl}
                itemCount={activeCiphers.length}
                onSyncNow={async () => {
                  await handleSyncNow();
                }}
                lastSyncAt={status.lastSyncAt}
                settings={status.settings}
                pinEnabled={status.pinEnabled}
                pinRequireMasterOnRestart={status.pinRequireMasterOnRestart}
                pinMaxAttempts={status.pinMaxAttempts}
                defaultManagerControl={status.defaultManagerControl}
                onUpdateSettings={handleUpdateSettings}
                onAvatarUpdated={(nextSettings) =>
                  setStatus((prev) => ({ ...prev, settings: nextSettings }))
                }
                onPinUpdated={loadStatus}
                onImported={async () => {
                  await loadVault(true);
                  setRightMode("detail");
                }}
                onLock={handleLock}
                onLogout={handleLogout}
                onReplayTour={() => {
                  markExtensionTourSeen(false);
                  setTourOpen(true);
                }}
                onClose={() => setRightMode("detail")}
                onToast={showToast}
              />
            ) : selectedCipher ? (
              <DetailPane
                cipher={selectedCipher}
                accountEmail={status.email ?? ""}
                accountAvatarBase64={status.settings.accountAvatarBase64}
                language={lang}
                folder={selectedFolder}
                showFavicons={status.settings.showFavicons}
                canAutofill={canAutofillSelected}
                isCurrentSiteMatch={isCurrentSiteMatch}
                showBackButton={narrowWidth}
                onBack={() => setMobileShowDetail(false)}
                onEdit={(cipher) => {
                  setEditingCipher(cipher);
                  setRightMode("editor");
                }}
                onToggleFavorite={handleToggleFavorite}
                onAutofill={handleAutofill}
                onDelete={handleDeleteCipher}
                onRestore={handleRestoreCipher}
                onCopyText={handleCopyText}
              />
            ) : (
              <div className="flex-1 flex flex-col items-center justify-center text-center p-6 bg-[var(--bg)]">
                <div className="mb-3 rounded-[15px]">
                  <OpenVaultLogo variant="crest" size={56} />
                </div>
                <h2 className="text-[15px] font-bold m-0 text-[var(--text-primary)]">
                  {s.welcomeTitle}
                </h2>
                <p className="text-[12.5px] text-[var(--text-secondary)] max-w-[260px] mt-1 mb-4">
                  {s.welcomeSubtitle}
                </p>
                <div className="flex gap-2">
                  <button
                    type="button"
                    onClick={() => {
                      setEditingCipher(null);
                      setRightMode("editor");
                    }}
                    className="ov-btn-primary px-3.5 py-2 inline-flex items-center gap-1.5"
                  >
                    <Plus size={14} />
                    <span>{s.newItem}</span>
                  </button>
                  <button
                    type="button"
                    onClick={() => setRightMode("settings")}
                    className="ov-btn-ghost px-3.5 py-2"
                  >
                    {s.importBtn}
                  </button>
                </div>
              </div>
            )}
          </main>
        ) : null}

      </div>

      {/* Right Slide-Over Password Generator Drawer */}
        {generatorDrawerOpen ? (
          <div
            className="ov-gen-backdrop"
            onClick={(e) => {
              if (e.target === e.currentTarget) setGeneratorDrawerOpen(false);
            }}
          >
            <div className="ov-gen-drawer" role="dialog" aria-modal="true" aria-label={s.passwordGenerator}>
              <GeneratorScreen
                language={lang}
                autoCopyOnGenerate={status.settings.autoCopyGeneratedPassword}
                onCopyText={handleCopyText}
                onUsePassword={generatorUse ?? undefined}
                onClose={() => { setGeneratorDrawerOpen(false); setGeneratorUse(null); }}
              />
            </div>
          </div>
        ) : null}

      {tourOpen ? (
        <ExtensionTourOverlay language={lang} onFinish={() => setTourOpen(false)} />
      ) : null}

      <Toast toast={toast} language={lang} onDismiss={() => setToast(null)} />
    </div>
  );
}

