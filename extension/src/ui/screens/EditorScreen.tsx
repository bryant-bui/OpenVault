import {
  CipherType,
  FieldType,
  SecureNoteType,
  VAULT_ITEM_KINDS,
  VAULT_ITEM_KIND_META,
  generatePassword,
  resolveVaultItemKind,
  withVaultItemKind,
  type CipherField,
  type CipherPayload,
  type Fido2Credential,
  type FolderPayload,
  type VaultItemKind,
} from "@openvault/crypto-core";
import {
  BookOpen,
  Camera,
  Check,
  ChevronDown,
  ClipboardPaste,
  Code2,
  CreditCard,
  Database,
  Eraser,
  Eye,
  EyeOff,
  FileText,
  Fingerprint,
  Folder,
  Globe,
  Grid3X3,
  IdCard,
  KeyRound,
  ExternalLink,
  Monitor,
  Package,
  Plus,
  RotateCcw,
  ShieldCheck,
  Sparkles,
  Star,
  StickyNote,
  Trash2,
  UserSquare2,
} from "../components/twotone.js";
import { useId, useRef, useState } from "react";
import {
  extractDisplayDomain,
} from "../../shared/domain-match.js";
import { getBrowserLanguage, getStrings, type AppLanguage } from "../../shared/i18n.js";
import {
  OV_CUSTOM_ICON_FIELD,
  compressImageFileToBase64,
  getRawCustomIconBase64,
  getVisibleCustomFields,
} from "../../shared/media.js";
import {
  RECOVERY_CODES_DEFAULT_SLOTS,
  RECOVERY_CODES_MAX_SLOTS,
  RECOVERY_CODE_MAX_LEN,
  applyRecoveryCodesPaste,
  countFilledRecoveryCodes,
  isRecoveryCodesField,
  parseRecoveryCodesToSlots,
  serializeRecoveryCodesSlots,
} from "../../shared/recovery-codes.js";
import { BrandAvatar } from "../components/BrandAvatar.js";
import { TotpRing } from "../components/TotpRing.js";

interface EditorScreenProps {
  initialCipher: CipherPayload | null;
  initialNoteType?: number;
  folders: FolderPayload[];
  currentTabUrl: string;
  language?: AppLanguage;
  showFavicons?: boolean;
  autoCopyGeneratedPassword?: boolean;
  onCancel: () => void;
  onSave: (cipher: CipherPayload) => Promise<void>;
  onCopyText: (text: string, label: string) => Promise<void>;
  onOpenGenerator?: (onUse: (password: string) => void) => void;
}

interface EditableCustomField {
  id: number;
  name: string;
  value: string;
  type: FieldType;
}

type EditorTemplateId = VaultItemKind | "totp";

interface TemplateFieldDef {
  nameVi: string;
  nameEn: string;
  type: FieldType;
  mono?: boolean;
  placeholderVi?: string;
  placeholderEn?: string;
}

const TEMPLATE_FIELDS: Partial<Record<EditorTemplateId, TemplateFieldDef[]>> = {
  bank_account: [
    { nameVi: "Tên ngân hàng", nameEn: "Bank name", type: FieldType.Text },
    { nameVi: "Số tài khoản", nameEn: "Account number", type: FieldType.Hidden, mono: true },
    { nameVi: "Chủ tài khoản", nameEn: "Account holder", type: FieldType.Text },
    { nameVi: "Mã SWIFT / BIC", nameEn: "SWIFT / BIC", type: FieldType.Text, mono: true },
    { nameVi: "Chi nhánh", nameEn: "Branch", type: FieldType.Text },
  ],
  crypto_wallet: [
    { nameVi: "Mạng / Chuỗi", nameEn: "Network / Chain", type: FieldType.Text },
    { nameVi: "Địa chỉ ví", nameEn: "Wallet address", type: FieldType.Text, mono: true },
    { nameVi: "Cụm từ khôi phục", nameEn: "Recovery phrase", type: FieldType.Hidden, mono: true },
    { nameVi: "Khóa riêng", nameEn: "Private key", type: FieldType.Hidden, mono: true },
  ],
  membership_card: [
    { nameVi: "Tổ chức / Hãng", nameEn: "Organization", type: FieldType.Text },
    { nameVi: "Mã thẻ thành viên", nameEn: "Membership number", type: FieldType.Hidden, mono: true },
    { nameVi: "Hạng thẻ", nameEn: "Tier", type: FieldType.Text },
    { nameVi: "Ngày hết hạn", nameEn: "Expiry date", type: FieldType.Text },
  ],
  passport: [
    { nameVi: "Họ và tên", nameEn: "Full name", type: FieldType.Text },
    { nameVi: "Số hộ chiếu", nameEn: "Passport number", type: FieldType.Hidden, mono: true },
    { nameVi: "Quốc gia cấp", nameEn: "Issuing country", type: FieldType.Text },
    { nameVi: "Quốc tịch", nameEn: "Nationality", type: FieldType.Text },
    { nameVi: "Ngày sinh", nameEn: "Date of birth", type: FieldType.Text },
    { nameVi: "Ngày cấp", nameEn: "Issue date", type: FieldType.Text },
    { nameVi: "Ngày hết hạn", nameEn: "Expiry date", type: FieldType.Text },
  ],
  id_card: [
    { nameVi: "Họ và tên", nameEn: "Full name", type: FieldType.Text },
    { nameVi: "Số CCCD / CMND", nameEn: "ID number", type: FieldType.Hidden, mono: true },
    { nameVi: "Ngày sinh", nameEn: "Date of birth", type: FieldType.Text },
    { nameVi: "Nơi cấp", nameEn: "Issuing authority", type: FieldType.Text },
    { nameVi: "Ngày cấp", nameEn: "Issue date", type: FieldType.Text },
    { nameVi: "Ngày hết hạn", nameEn: "Expiry date", type: FieldType.Text },
  ],
  driver_license: [
    { nameVi: "Họ và tên", nameEn: "Full name", type: FieldType.Text },
    { nameVi: "Số GPLX", nameEn: "License number", type: FieldType.Hidden, mono: true },
    { nameVi: "Hạng bằng", nameEn: "License class", type: FieldType.Text },
    { nameVi: "Ngày cấp", nameEn: "Issue date", type: FieldType.Text },
    { nameVi: "Ngày hết hạn", nameEn: "Expiry date", type: FieldType.Text },
  ],
  medical_record: [
    { nameVi: "Số BHYT / Bảo hiểm", nameEn: "Insurance number", type: FieldType.Hidden, mono: true },
    { nameVi: "Nhóm máu", nameEn: "Blood type", type: FieldType.Text },
    { nameVi: "Dị ứng", nameEn: "Allergies", type: FieldType.Text },
    { nameVi: "Liên hệ khẩn cấp", nameEn: "Emergency contact", type: FieldType.Text },
  ],
  secure_note: [
    { nameVi: "Tiêu đề phụ", nameEn: "Subtitle", type: FieldType.Text },
  ],
  software_license: [
    { nameVi: "Khóa bản quyền", nameEn: "License key", type: FieldType.Hidden, mono: true },
    { nameVi: "Phiên bản", nameEn: "Version", type: FieldType.Text },
    { nameVi: "Nhà phát hành", nameEn: "Publisher", type: FieldType.Text },
    { nameVi: "Email đăng ký", nameEn: "Registered email", type: FieldType.Text },
    { nameVi: "Website", nameEn: "Website", type: FieldType.Text },
  ],
  ssh_key: [
    { nameVi: "Khóa công khai", nameEn: "Public key", type: FieldType.Text, mono: true },
    { nameVi: "Khóa riêng", nameEn: "Private key", type: FieldType.Hidden, mono: true },
    { nameVi: "Mật khẩu khóa", nameEn: "Passphrase", type: FieldType.Hidden, mono: true },
    { nameVi: "Máy chủ", nameEn: "Host", type: FieldType.Text, mono: true },
  ],
  api_credential: [
    { nameVi: "API Key / Client ID", nameEn: "API key / Client ID", type: FieldType.Hidden, mono: true },
    { nameVi: "API Secret", nameEn: "API secret", type: FieldType.Hidden, mono: true },
    { nameVi: "Endpoint", nameEn: "Endpoint", type: FieldType.Text, mono: true },
  ],
  server: [
    { nameVi: "Host / IP", nameEn: "Host / IP", type: FieldType.Text, mono: true },
    { nameVi: "Cổng", nameEn: "Port", type: FieldType.Text, mono: true },
    { nameVi: "Tên đăng nhập", nameEn: "Username", type: FieldType.Text },
    { nameVi: "Mật khẩu", nameEn: "Password", type: FieldType.Hidden, mono: true },
  ],
  wifi: [
    { nameVi: "Tên mạng (SSID)", nameEn: "Network name (SSID)", type: FieldType.Text },
    { nameVi: "Mật khẩu Wi-Fi", nameEn: "Wi-Fi password", type: FieldType.Hidden, mono: true },
    { nameVi: "Kiểu bảo mật", nameEn: "Security type", type: FieldType.Text, placeholderVi: "WPA3", placeholderEn: "WPA3" },
  ],
};

function templateFieldName(def: TemplateFieldDef, isVi: boolean): string {
  return isVi ? def.nameVi : def.nameEn;
}

function getTemplateFieldsForKind(
  kind: EditorTemplateId,
  isVi: boolean,
): Array<{ name: string; type: FieldType }> {
  return (TEMPLATE_FIELDS[kind] ?? []).map((def) => ({
    name: templateFieldName(def, isVi),
    type: def.type,
  }));
}

function passwordStrength(password: string, isVi: boolean): { label: string; level: number } {
  if (!password) return { label: isVi ? "Chưa nhập" : "Empty", level: 0 };
  let pool = 0;
  if (/[a-z]/.test(password)) pool += 26;
  if (/[A-Z]/.test(password)) pool += 26;
  if (/\d/.test(password)) pool += 10;
  if (/[^A-Za-z0-9]/.test(password)) pool += 32;
  const bits = password.length * Math.log2(Math.max(pool, 2));
  if (bits >= 90) return { label: isVi ? "Xuất sắc" : "Excellent", level: 4 };
  if (bits >= 64) return { label: isVi ? "Mạnh" : "Strong", level: 3 };
  if (bits >= 40) return { label: isVi ? "Trung bình" : "Fair", level: 2 };
  return { label: isVi ? "Yếu" : "Weak", level: 1 };
}

interface RecoveryCodeEditorProps {
  field: EditableCustomField;
  s: ReturnType<typeof getStrings>;
  onChangeValue: (nextValue: string) => void;
  onChangeName: (nextName: string) => void;
  onDelete: () => void;
}

function RecoveryCodeGridEditor({
  field,
  s,
  onChangeValue,
  onChangeName,
  onDelete,
}: RecoveryCodeEditorProps) {
  const [minSlotCount, setMinSlotCount] = useState(RECOVERY_CODES_DEFAULT_SLOTS);
  const slots = parseRecoveryCodesToSlots(field.value, minSlotCount);
  const filledCount = countFilledRecoveryCodes(slots);
  const inputRefs = useRef<Array<HTMLInputElement | null>>([]);

  const commitSlots = (nextSlots: string[], focusIndex?: number) => {
    const nextMin = Math.min(RECOVERY_CODES_MAX_SLOTS, Math.max(minSlotCount, nextSlots.length));
    if (nextMin !== minSlotCount) setMinSlotCount(nextMin);
    onChangeValue(serializeRecoveryCodesSlots(nextSlots));
    if (typeof focusIndex === "number" && focusIndex >= 0 && focusIndex < RECOVERY_CODES_MAX_SLOTS) {
      window.requestAnimationFrame(() => {
        inputRefs.current[focusIndex]?.focus();
      });
    }
  };

  const handleSlotChange = (idx: number, raw: string) => {
    // Handle multi-line / tab / comma / multi-code paste via input event
    if (
      raw.length > RECOVERY_CODE_MAX_LEN ||
      /[\r\n\t,;|]|\s{2,}/.test(raw)
    ) {
      const { slots: next, nextFocusIndex } = applyRecoveryCodesPaste(slots, idx, raw, false);
      commitSlots(next, nextFocusIndex);
      return;
    }
    const clean = raw
      .replace(/[^A-Za-z0-9\s-]/g, "")
      .replace(/\s+/g, " ")
      .slice(0, RECOVERY_CODE_MAX_LEN);
    const next = [...slots];
    next[idx] = clean;
    commitSlots(next);
  };

  const handlePasteFromClipboard = async () => {
    try {
      const text = await navigator.clipboard.readText();
      if (!text.trim()) return;
      const { slots: next, nextFocusIndex } = applyRecoveryCodesPaste(slots, 0, text, true);
      commitSlots(next, nextFocusIndex);
    } catch {
      inputRefs.current[0]?.focus();
    }
  };

  const handleAddTwoSlots = () => {
    const expanded = Math.min(RECOVERY_CODES_MAX_SLOTS, slots.length + 2);
    setMinSlotCount(expanded);
    window.requestAnimationFrame(() => {
      inputRefs.current[slots.length]?.focus();
    });
  };

  return (
    <div className="p-3 rounded-[10px] bg-[var(--surface-subtle)] border-0 flex flex-col gap-2.5">
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2 min-w-0 flex-1">
          <Grid3X3 size={15} className="shrink-0" style={{ color: "var(--field-label)" }} />
          <input
            type="text"
            className="flex-1 min-w-0 bg-transparent border-0 border-b border-[var(--border)] px-1 py-0.5 text-[13px] font-bold outline-none text-[var(--field-label)]"
            placeholder={s.recoveryCodesTitle}
            value={field.name}
            onChange={(e) => onChangeName(e.target.value)}
          />
          <span className="px-2 py-0.5 rounded-full text-[11px] font-bold bg-[var(--accent-soft)] text-[var(--accent)] shrink-0 tabular-nums">
            {filledCount}/{slots.length}
          </span>
        </div>

        <div className="flex items-center gap-1 shrink-0">
          <button
            type="button"
            onClick={() => {
              void handlePasteFromClipboard();
            }}
            className="ov-btn-ghost px-2 py-1 text-[11.5px] inline-flex items-center gap-1"
            title={s.pasteAll}
          >
            <ClipboardPaste size={12} />
            <span>{s.pasteAll}</span>
          </button>
          {filledCount > 0 ? (
            <button
              type="button"
              onClick={() => {
                setMinSlotCount(RECOVERY_CODES_DEFAULT_SLOTS);
                onChangeValue("");
              }}
              className="ov-icon-btn w-7 h-7 hover:text-[var(--danger)]"
              title={s.clearAll}
              aria-label={s.clearAll}
            >
              <Eraser size={13} />
            </button>
          ) : null}
          <button
            type="button"
            onClick={onDelete}
            className="ov-icon-btn w-7 h-7 hover:text-[var(--danger)]"
            aria-label={s.delete}
          >
            <Trash2 size={14} />
          </button>
        </div>
      </div>

      <div className="grid grid-cols-2 gap-1.5">
        {slots.map((code, idx) => (
          <div
            key={idx}
            className="relative flex flex-col rounded-[8px] border-0 bg-[var(--surface)] px-2 pt-1 pb-1.5 focus-within:border-[var(--accent)] focus-within:ring-2 focus-within:ring-[var(--accent-soft)]"
          >
            <span className="text-[9.5px] font-semibold text-[var(--text-muted)] leading-none tabular-nums">
              {String(idx + 1).padStart(2, "0")}
            </span>
            <input
              ref={(el) => {
                inputRefs.current[idx] = el;
              }}
              type="text"
              autoComplete="off"
              autoCorrect="off"
              autoCapitalize="none"
              spellCheck={false}
              maxLength={RECOVERY_CODE_MAX_LEN}
              aria-label={`${s.recoveryCodesTitle} #${idx + 1}`}
              placeholder="123456"
              value={code}
              onChange={(e) => handleSlotChange(idx, e.target.value)}
              onPaste={(e) => {
                const pasted = e.clipboardData.getData("text");
                if (!pasted) return;
                e.preventDefault();
                const { slots: next, nextFocusIndex } = applyRecoveryCodesPaste(
                  slots,
                  idx,
                  pasted,
                  false,
                );
                commitSlots(next, nextFocusIndex);
              }}
              onKeyDown={(e) => {
                if (e.key === "Enter") {
                  e.preventDefault();
                  if (idx + 1 < slots.length) {
                    inputRefs.current[idx + 1]?.focus();
                  } else if (slots.length < RECOVERY_CODES_MAX_SLOTS) {
                    handleAddTwoSlots();
                  }
                } else if (e.key === "Backspace" && !code && idx > 0) {
                  e.preventDefault();
                  inputRefs.current[idx - 1]?.focus();
                }
              }}
              className="w-full bg-transparent border-0 outline-none font-mono-code text-[13.5px] font-bold tracking-[0.04em] text-[var(--text-primary)] placeholder:text-[var(--text-muted)]/40 mt-0.5 p-0"
            />
          </div>
        ))}
      </div>

      {slots.length < RECOVERY_CODES_MAX_SLOTS ? (
        <button
          type="button"
          onClick={handleAddTwoSlots}
          className="ov-btn-ghost py-1.5 px-3 text-[12px] inline-flex items-center justify-center gap-1.5 self-start"
        >
          <Plus size={13} />
          <span>{s.isVi ? "Thêm 2 ô mã" : "Add 2 slots"}</span>
        </button>
      ) : null}
    </div>
  );
}

export function EditorScreen({
  initialCipher,
  initialNoteType = SecureNoteType.Generic,
  folders,
  currentTabUrl,
  language = getBrowserLanguage(),
  showFavicons = true,
  autoCopyGeneratedPassword = false,
  onCancel,
  onSave,
  onCopyText,
  onOpenGenerator,
}: EditorScreenProps) {
  const s = getStrings(language);
  const isEditing = Boolean(initialCipher?.id);
  const [type, setType] = useState<CipherType>(initialCipher?.type ?? CipherType.Login);
  const [noteType, setNoteType] = useState<SecureNoteType>(
    (initialCipher?.secureNote?.type as SecureNoteType | undefined) ??
      (initialNoteType as SecureNoteType),
  );
  const [ovKind, setOvKind] = useState<VaultItemKind>(() =>
    initialCipher
      ? resolveVaultItemKind(initialCipher)
      : initialNoteType === SecureNoteType.Software
        ? "software_license"
        : initialNoteType === SecureNoteType.Passport
          ? "passport"
          : initialNoteType === SecureNoteType.IdCard
            ? "id_card"
            : "login",
  );
  const [templateId, setTemplateId] = useState<EditorTemplateId>(() =>
    initialCipher
      ? resolveVaultItemKind(initialCipher)
      : initialNoteType === SecureNoteType.Software
        ? "software_license"
        : initialNoteType === SecureNoteType.Passport
          ? "passport"
          : initialNoteType === SecureNoteType.IdCard
            ? "id_card"
            : "login",
  );
  const [name, setName] = useState(
    initialCipher?.name ?? (currentTabUrl ? extractDisplayDomain(currentTabUrl) : ""),
  );
  const [folderId, setFolderId] = useState<string>(initialCipher?.folderId ?? "");
  const [favorite, setFavorite] = useState<boolean>(initialCipher?.favorite ?? false);

  // Custom E2EE item icon (_ov_icon raw base64 WebP synced with Android!)
  const [customIconBase64, setCustomIconBase64] = useState<string | null>(() =>
    getRawCustomIconBase64(initialCipher?.fields),
  );
  const iconFileRef = useRef<HTMLInputElement>(null);

  // Login fields
  const [username, setUsername] = useState(initialCipher?.login?.username ?? "");
  const [password, setPassword] = useState(initialCipher?.login?.password ?? "");
  const [showPassword, setShowPassword] = useState(false);
  const [totp, setTotp] = useState(initialCipher?.login?.totp ?? "");
  const [uris, setUris] = useState<string[]>(() => {
    const existing = initialCipher?.login?.uris?.map((u) => u.uri ?? "").filter(Boolean) ?? [];
    if (existing.length > 0) return existing;
    if (!isEditing && currentTabUrl && /^https?:\/\//i.test(currentTabUrl)) {
      try {
        return [new URL(currentTabUrl).origin];
      } catch {
        return [""];
      }
    }
    return [""];
  });

  // Editable Passkey list
  const [passkeys, setPasskeys] = useState<Fido2Credential[]>(
    () => initialCipher?.login?.fido2Credentials ?? [],
  );

  // Deep Editable Custom Fields (pre-seeded for structured Note categories if creating new)
  const nextFieldIdRef = useRef(1);
  const [customFields, setCustomFields] = useState<EditableCustomField[]>(() => {
    const existing = getVisibleCustomFields(initialCipher?.fields)
      .filter((f) => f.name !== "_ov_pin")
      .map((f) => ({
      id: nextFieldIdRef.current++,
      name: f.name ?? "",
      value: f.value ?? "",
      type: f.type,
    }));
    if (existing.length > 0 || isEditing) return existing;
    const initialKind: EditorTemplateId =
      initialNoteType === SecureNoteType.Software
        ? "software_license"
        : initialNoteType === SecureNoteType.Passport
          ? "passport"
          : initialNoteType === SecureNoteType.IdCard
            ? "id_card"
            : "login";
    return getTemplateFieldsForKind(initialKind, s.isVi).map((tpl) => ({
      id: nextFieldIdRef.current++,
      name: tpl.name,
      value: "",
      type: tpl.type,
    }));
  });
  const addMorePopoverId = useId();
  const addMorePopoverRef = useRef<HTMLDivElement>(null);

  // Card fields
  const [cardholderName, setCardholderName] = useState(initialCipher?.card?.cardholderName ?? "");
  const [brand, setBrand] = useState(initialCipher?.card?.brand ?? "");
  const [cardNumber, setCardNumber] = useState(initialCipher?.card?.number ?? "");
  const [expMonth, setExpMonth] = useState(initialCipher?.card?.expMonth ?? "");
  const [expYear, setExpYear] = useState(initialCipher?.card?.expYear ?? "");
  const [cardCode, setCardCode] = useState(initialCipher?.card?.code ?? "");
  const [cardPin, setCardPin] = useState(
    () => initialCipher?.fields?.find((f) => f.name === "_ov_pin")?.value ?? "",
  );

  // Identity fields
  const [firstName, setFirstName] = useState(initialCipher?.identity?.firstName ?? "");
  const [middleName, setMiddleName] = useState(initialCipher?.identity?.middleName ?? "");
  const [lastName, setLastName] = useState(initialCipher?.identity?.lastName ?? "");
  const [idEmail, setIdEmail] = useState(initialCipher?.identity?.email ?? "");
  const [phone, setPhone] = useState(initialCipher?.identity?.phone ?? "");
  const [company, setCompany] = useState(initialCipher?.identity?.company ?? "");
  const [address1, setAddress1] = useState(initialCipher?.identity?.address1 ?? "");
  const [address2, setAddress2] = useState(initialCipher?.identity?.address2 ?? "");
  const [city, setCity] = useState(initialCipher?.identity?.city ?? "");
  const [stateRegion, setStateRegion] = useState(initialCipher?.identity?.state ?? "");
  const [postalCode, setPostalCode] = useState(initialCipher?.identity?.postalCode ?? "");
  const [country, setCountry] = useState(initialCipher?.identity?.country ?? "");

  // Notes
  const [notes, setNotes] = useState(initialCipher?.notes ?? "");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const selectTemplate = (next: EditorTemplateId) => {
    if (isEditing) return;
    setTemplateId(next);
    if (next === "totp") {
      setOvKind("login");
      setType(CipherType.Login);
    } else {
      const meta = VAULT_ITEM_KIND_META[next];
      setOvKind(next);
      setType(meta.baseType);
      if (meta.baseType === CipherType.SecureNote) {
        setNoteType(meta.secureNoteType ?? SecureNoteType.Generic);
      }
    }
    // Swap untouched template rows; never drop values the user typed.
    setCustomFields((prev) => {
      const recovery = prev.filter((f) => isRecoveryCodesField(f.name));
      const filled = prev.filter(
        (f) => !isRecoveryCodesField(f.name) && f.value.trim().length > 0,
      );
      const templateNames = new Set(
        getTemplateFieldsForKind(next, s.isVi).map((tpl) => tpl.name),
      );
      const kept = filled.filter((f) => !templateNames.has(f.name));
      const seeded = getTemplateFieldsForKind(next, s.isVi).map((tpl) => {
        const existingField = prev.find((f) => f.name === tpl.name);
        return {
          id: existingField?.id ?? nextFieldIdRef.current++,
          name: tpl.name,
          value: existingField?.value ?? "",
          type: tpl.type,
        };
      });
      return [...seeded, ...kept, ...recovery];
    });
  };

  const handleGenerateInline = () => {
    if (onOpenGenerator) {
      onOpenGenerator((generated) => {
        setPassword(generated);
        setShowPassword(true);
      });
      return;
    }
    const generated = generatePassword({
      length: 20,
      lowercase: true,
      uppercase: true,
      digits: true,
      symbols: true,
    });
    setPassword(generated);
    setShowPassword(true);
    if (autoCopyGeneratedPassword) {
      void onCopyText(
        generated,
        s.isVi ? "Đã tạo & sao chép mật khẩu mạnh" : "Generated & copied strong password",
      );
    }
  };

  const handleIconPick = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const b64 = await compressImageFileToBase64(file, 96, 0.82);
      setCustomIconBase64(b64);
      setError(null);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not process image");
    } finally {
      if (iconFileRef.current) iconFileRef.current.value = "";
    }
  };

  const addCustomField = (defaultLabel: string, fieldType: FieldType, prefillValue = "") => {
    addMorePopoverRef.current?.hidePopover?.();
    setCustomFields((prev) => [
      ...prev,
      {
        id: nextFieldIdRef.current++,
        name: defaultLabel,
        value: prefillValue,
        type: fieldType,
      },
    ]);
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!name.trim()) {
      setError(s.isVi ? "Vui lòng nhập tên mục." : "Please enter an item title.");
      return;
    }
    if (templateId === "totp" && !totp.trim()) {
      setError(s.isVi ? "Vui lòng nhập khóa 2FA." : "Please enter the 2FA secret.");
      return;
    }

    setError(null);
    setSaving(true);
    try {
      const builtFields: CipherField[] = customFields
        .filter((f) => f.name.trim() || f.value.trim())
        .map((f) => ({
          name: f.name.trim() || "Field",
          value: f.value,
          type: f.type,
          linkedId: null,
        }));

      for (const metaName of ["_ov_card_theme", "_ov_card_brand_color", "_ov_allow_subdomain"]) {
        const metaField = initialCipher?.fields?.find((f) => f.name === metaName);
        if (metaField) builtFields.push({ ...metaField });
      }
      if (type === CipherType.Card && cardPin.trim()) {
        builtFields.push({
          name: "_ov_pin",
          value: cardPin.trim(),
          type: FieldType.Hidden,
          linkedId: null,
        });
      }
      if (customIconBase64) {
        builtFields.push({
          name: OV_CUSTOM_ICON_FIELD,
          value: customIconBase64,
          type: FieldType.Hidden,
          linkedId: null,
        });
      }

      const payload: CipherPayload = {
        id: initialCipher?.id,
        type,
        name: name.trim(),
        folderId: folderId || null,
        favorite,
        notes: notes.trim() || null,
        login:
          type === CipherType.Login
            ? {
                username: username.trim() || null,
                password: password || null,
                totp: totp.trim() || null,
                uris: uris
                  .map((u) => u.trim())
                  .filter(Boolean)
                  .map((u) => ({ uri: u, match: null })),
                fido2Credentials: passkeys.length > 0 ? passkeys : null,
              }
            : null,
        secureNote: type === CipherType.SecureNote ? { type: noteType } : null,
        card:
          type === CipherType.Card
            ? {
                cardholderName: cardholderName.trim() || null,
                brand: brand.trim() || null,
                number: cardNumber.trim() || null,
                expMonth: expMonth.trim() || null,
                expYear: expYear.trim() || null,
                code: cardCode.trim() || null,
              }
            : null,
        identity:
          type === CipherType.Identity
            ? {
                ...(initialCipher?.identity ?? {}),
                firstName: firstName.trim() || null,
                middleName: middleName.trim() || null,
                lastName: lastName.trim() || null,
                email: idEmail.trim() || null,
                phone: phone.trim() || null,
                company: company.trim() || null,
                address1: address1.trim() || null,
                address2: address2.trim() || null,
                city: city.trim() || null,
                state: stateRegion.trim() || null,
                postalCode: postalCode.trim() || null,
                country: country.trim() || null,
              }
            : null,
        fields: builtFields.length > 0 ? builtFields : null,
      };
      await onSave(withVaultItemKind(payload, ovKind));
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to save item.");
    } finally {
      setSaving(false);
    }
  };

  const previewIconDataUrl = customIconBase64
    ? `data:image/webp;base64,${customIconBase64}`
    : null;
  const vi = s.isVi;
  const typeGroups: Array<{
    title: string;
    items: Array<{
      id: EditorTemplateId;
      label: string;
      sub?: string;
      tone: string;
      Icon: typeof Globe;
    }>;
  }> = [
    {
      title: vi ? "Tài khoản & Bảo mật" : "Accounts & Security",
      items: [
        { id: "login", label: vi ? "Đăng nhập" : "Login", sub: vi ? "Mật khẩu, 2FA, Passkey, Recovery" : "Password, 2FA, Passkey, Recovery", tone: "accent", Icon: Globe },
        { id: "totp", label: vi ? "Mã 2FA / TOTP" : "2FA / TOTP", sub: vi ? "Khóa bí mật otpauth://" : "otpauth:// secret", tone: "emerald", Icon: Grid3X3 },
      ],
    },
    {
      title: vi ? "Tài chính & Thành viên" : "Finance & Membership",
      items: [
        { id: "payment_card", label: vi ? "Thẻ thanh toán" : "Payment card", tone: "indigo", Icon: CreditCard },
        { id: "bank_account", label: vi ? "Tài khoản ngân hàng" : "Bank account", tone: "emerald", Icon: Database },
        { id: "crypto_wallet", label: vi ? "Ví điện tử" : "Crypto wallet", tone: "amber", Icon: Package },
        { id: "membership_card", label: vi ? "Thẻ thành viên" : "Membership card", tone: "violet", Icon: Star },
      ],
    },
    {
      title: vi ? "Giấy tờ & Hồ sơ" : "Documents & Profiles",
      items: [
        { id: "passport", label: vi ? "Hộ chiếu" : "Passport", tone: "teal", Icon: BookOpen },
        { id: "id_card", label: "ID Card / CCCD", tone: "sky", Icon: IdCard },
        { id: "driver_license", label: vi ? "Bằng lái xe" : "Driver's license", tone: "amber", Icon: Monitor },
        { id: "medical_record", label: vi ? "Hồ sơ y tế" : "Medical record", tone: "rose", Icon: ShieldCheck },
        { id: "secure_note", label: vi ? "Ghi chú" : "Secure note", tone: "amber", Icon: FileText },
        { id: "identity", label: vi ? "Danh tính" : "Identity", tone: "indigo", Icon: UserSquare2 },
      ],
    },
    {
      title: vi ? "Kỹ thuật & Mạng" : "Technical & Network",
      items: [
        { id: "software_license", label: vi ? "Mã phần mềm" : "Software license", tone: "slate", Icon: Package },
        { id: "ssh_key", label: "SSH Key", tone: "amber", Icon: KeyRound },
        { id: "api_credential", label: "API Credential", tone: "sky", Icon: Code2 },
        { id: "server", label: vi ? "Máy chủ (Server)" : "Server", tone: "teal", Icon: Database },
        { id: "wifi", label: vi ? "Mạng Wi-Fi" : "Wi-Fi network", tone: "emerald", Icon: Globe },
      ],
    },
  ];
  const activeType = typeGroups.flatMap((g) => g.items).find((i) => i.id === templateId);
  const ActiveIcon = activeType?.Icon ?? Globe;
  const currentHost = currentTabUrl ? extractDisplayDomain(currentTabUrl) : "";
  const strength = passwordStrength(password, vi);
  const templateDefs = TEMPLATE_FIELDS[templateId] ?? [];
  const templateNames = new Set(templateDefs.map((d) => templateFieldName(d, vi)));
  const recoveryField =
    customFields.find((f) => isRecoveryCodesField(f.name)) ??
    ({ id: -1, name: s.recoveryCodesTitle, value: "", type: FieldType.Hidden } as EditableCustomField);
  const extraFields = customFields.filter(
    (f) => !isRecoveryCodesField(f.name) && !templateNames.has(f.name),
  );
  const updateField = (id: number, patch: Partial<EditableCustomField>) =>
    setCustomFields((prev) => prev.map((f) => (f.id === id ? { ...f, ...patch } : f)));
  const upsertRecovery = (patch: Partial<EditableCustomField>) => {
    if (recoveryField.id === -1) {
      if (!patch.value?.trim()) return;
      setCustomFields((prev) => [
        ...prev,
        {
          id: nextFieldIdRef.current++,
          name: patch.name ?? s.recoveryCodesTitle,
          value: patch.value ?? "",
          type: FieldType.Hidden,
        },
      ]);
    } else {
      updateField(recoveryField.id, patch);
    }
  };
  const fillFromTab = () => {
    if (!currentTabUrl) return;
    try {
      const url = new URL(currentTabUrl);
      setName(extractDisplayDomain(currentTabUrl));
      if (type === CipherType.Login) setUris([url.origin]);
    } catch {
      /* ignore invalid tab url */
    }
  };
  const pasteTotp = async () => {
    try {
      const text = await navigator.clipboard.readText();
      if (text.trim()) setTotp(text.trim());
    } catch {
      setError(vi ? "Chrome chưa cho dán. Bấm vào ô 2FA rồi nhấn Ctrl+V." : "Clipboard blocked. Focus the 2FA field and press Ctrl+V.");
    }
  };

  return (
    <form onSubmit={handleSubmit} className="ov-editor ov-add-editor flex-1 flex flex-col min-h-0">
      <header className="ov-add-head">
        <span className="ov-add-head-icon" aria-hidden="true"><Plus size={19} /></span>
        <div className="ov-add-head-copy">
          <div className="ov-add-head-title">
            <h1>{isEditing ? s.editItemTitle : s.newItemTitle}</h1>
            <span className="ov-add-type-badge">{activeType?.label}</span>
          </div>
          <p>{vi ? "Đầy đủ trường chuẩn OpenVault Android" : "Full OpenVault Android fields"}</p>
        </div>
        <div className="ov-add-head-actions">
          <button type="button" className="ov-add-cancel" onClick={onCancel}>{s.cancel}</button>
          <button type="submit" className="ov-add-save" disabled={saving}>
            <Check size={15} />
            <span>{saving ? s.saving : vi ? "Lưu mục" : "Save item"}</span>
          </button>
        </div>
      </header>

      <div className="ov-add-workspace">
        <div className="ov-add-leftcol">
          <section className="ov-add-types ov-scroll" aria-label={vi ? "Chọn loại mục muốn tạo" : "Choose item type"}>
            <div className="ov-add-types-head">
              <span>{vi ? "Loại mục lưu trữ" : "Item type"}</span>
              <span className="ov-add-count-badge">17 {vi ? "mẫu" : "templates"}</span>
            </div>
            <div role="tablist" aria-label={vi ? "Mẫu mục mới" : "New item templates"}>
              {typeGroups.map((group) => (
                <div key={group.title} className="ov-add-type-group">
                  <span className="ov-add-group-title">{group.title}</span>
                  {group.items.map((item) => {
                    const Icon = item.Icon;
                    const active = templateId === item.id;
                    return (
                      <button
                        key={item.id}
                        type="button"
                        role="tab"
                        aria-selected={active}
                        data-active={active}
                        disabled={isEditing}
                        className="ov-add-type-btn"
                        onClick={() => selectTemplate(item.id)}
                      >
                        <span className="ov-add-type-icon" data-tone={item.tone} aria-hidden="true">
                          <Icon size={16} />
                        </span>
                        <span className="ov-add-type-copy">
                          <strong>{item.label}</strong>
                          {item.sub ? <small>{item.sub}</small> : null}
                        </span>
                      </button>
                    );
                  })}
                </div>
              ))}
            </div>
          </section>

          {currentHost ? (
            <section className="ov-add-tab-banner" aria-label={vi ? "Điền nhanh từ tab trình duyệt" : "Fill from browser tab"}>
              <span className="ov-add-tab-icon" aria-hidden="true"><Globe size={15} /></span>
              <span className="ov-add-tab-copy">
                <strong title={currentTabUrl}>{currentHost}</strong>
                <small>{vi ? "Tab đang mở trên trình duyệt" : "Current browser tab"}</small>
              </span>
              <button type="button" className="ov-add-tab-fill" onClick={fillFromTab}>
                {vi ? "Điền nhanh" : "Fill"}
              </button>
            </section>
          ) : null}
        </div>

        <main className="ov-add-form ov-scroll">
          <section className="ov-add-card ov-add-identity" aria-label={vi ? "Nhận diện và thư mục" : "Identity and folder"}>
            <div className="ov-add-identity-bar">
              <label className="ov-add-folder">
                <Folder size={15} aria-hidden="true" />
                <select
                  aria-label={s.folderLabel}
                  value={folderId}
                  onChange={(e) => setFolderId(e.target.value)}
                >
                  <option value="">{s.noFolder}</option>
                  {folders.map((f) => (
                    <option key={f.id} value={f.id}>{f.name}</option>
                  ))}
                </select>
              </label>
              <button
                type="button"
                className="ov-add-fav"
                data-active={favorite}
                aria-pressed={favorite}
                onClick={() => setFavorite((v) => !v)}
              >
                <Star size={14} />
                <span>{s.favoriteLabel}</span>
              </button>
            </div>
            <div className="ov-add-name-row">
              <div className="ov-add-avatar-wrap">
                <input
                  ref={iconFileRef}
                  type="file"
                  accept="image/*"
                  className="sr-only"
                  onChange={(e) => { void handleIconPick(e); }}
                />
                <button
                  type="button"
                  className="ov-add-avatar-btn"
                  title={s.changeIcon}
                  onClick={() => iconFileRef.current?.click()}
                >
                  {previewIconDataUrl || (showFavicons && uris[0]) ? (
                    <BrandAvatar
                      name={name || "O"}
                      type={type}
                      secureNoteType={noteType}
                      uri={uris[0]}
                      customIconDataUrl={previewIconDataUrl}
                      showFavicon={showFavicons}
                      size="lg"
                    />
                  ) : (
                    <span className="ov-add-avatar-fallback" aria-hidden="true"><ActiveIcon size={22} /></span>
                  )}
                  <span className="ov-add-avatar-cam" aria-hidden="true"><Camera size={11} /></span>
                </button>
                {customIconBase64 ? (
                  <button type="button" className="ov-add-avatar-reset" onClick={() => setCustomIconBase64(null)}>
                    <RotateCcw size={10} /><span>{s.resetIcon}</span>
                  </button>
                ) : null}
              </div>
              <label className="ov-add-name-field">
                <span>{vi ? "Tên mục" : "Item name"} <b>*</b></span>
                <input
                  type="text"
                  value={name}
                  placeholder={vi ? "VD: GitHub, Vietcombank..." : "e.g. GitHub, bank..."}
                  onChange={(e) => setName(e.target.value)}
                  required
                  autoFocus
                />
              </label>
            </div>
          </section>

          {templateId === "login" ? (
            <section className="ov-add-card ov-add-fields" aria-label={vi ? "Thông tin đăng nhập" : "Login details"}>
              <div className="ov-add-field-row">
                <span className="ov-add-field-icon" data-tone="sky" aria-hidden="true"><UserSquare2 size={17} /></span>
                <label className="ov-add-field">
                  <span>{s.usernameLabel}</span>
                  <input type="text" value={username} placeholder="user@example.com" autoComplete="off" onChange={(e) => setUsername(e.target.value)} />
                </label>
              </div>
              <div className="ov-add-field-row">
                <span className="ov-add-field-icon" data-tone="emerald" aria-hidden="true"><ShieldCheck size={17} /></span>
                <div className="ov-add-field">
                  <span className="ov-add-field-label-row">
                    <span>{s.passwordLabel}{password ? <> · <b data-level={strength.level}>{strength.label}</b></> : null}</span>
                    <button type="button" className="ov-add-gen-link" onClick={handleGenerateInline}>
                      <Sparkles size={13} /><span>{s.generateStrong}</span>
                    </button>
                  </span>
                  <span className="ov-add-password-wrap">
                    <input
                      type={showPassword ? "text" : "password"}
                      className="font-mono-code"
                      value={password}
                      placeholder={s.passwordPlaceholder}
                      autoComplete="new-password"
                      onChange={(e) => setPassword(e.target.value)}
                    />
                    <button
                      type="button"
                      className="ov-add-eye"
                      aria-pressed={showPassword}
                      aria-label={showPassword ? s.hidePassword : s.showPassword}
                      onClick={() => setShowPassword((v) => !v)}
                    >
                      {showPassword ? <EyeOff size={16} /> : <Eye size={16} />}
                    </button>
                  </span>
                </div>
              </div>
              <div className="ov-add-field-row">
                <span className="ov-add-field-icon" data-tone="indigo" aria-hidden="true"><Grid3X3 size={17} /></span>
                <label className="ov-add-field">
                  <span>{vi ? "Mã xác thực một lần (2FA)" : "One-time code (2FA)"}</span>
                  <input type="text" className="font-mono-code" value={totp} placeholder="JBSWY3DPEHPK3PXP / otpauth://" autoComplete="off" onChange={(e) => setTotp(e.target.value)} />
                </label>
                <button type="button" className="ov-add-qr-btn" title={vi ? "Dán khóa 2FA" : "Paste 2FA secret"} aria-label={vi ? "Dán khóa 2FA" : "Paste 2FA secret"} onClick={() => void pasteTotp()}>
                  <ClipboardPaste size={16} />
                </button>
              </div>
              {totp.trim().length >= 8 ? (
                <div className="ov-add-totp-preview">
                  <TotpRing secretOrUri={totp} compact onCopy={(code) => { void onCopyText(code, vi ? "Đã sao chép mã 2FA" : "Copied 2FA code"); }} />
                </div>
              ) : null}
              <div className="ov-add-field-row">
                <span className="ov-add-field-icon" data-tone="violet" aria-hidden="true"><Fingerprint size={17} /></span>
                <div className="ov-add-field">
                  <span>Passkey</span>
                  {passkeys.length > 0 ? (
                    <span className="ov-add-passkey-list">
                      {passkeys.map((cred) => (
                        <span key={cred.credentialId} className="ov-add-passkey-row">
                          <span className="ov-add-passkey-copy">
                            <strong>{cred.rpId}</strong>
                            <small>{cred.userName || cred.userDisplayName || "ECDSA P-256"}</small>
                          </span>
                          <button
                            type="button"
                            className="ov-add-passkey-del"
                            title={s.remove}
                            aria-label={s.remove}
                            onClick={() => setPasskeys((prev) => prev.filter((p) => p.credentialId !== cred.credentialId))}
                          >
                            <Trash2 size={14} />
                          </button>
                        </span>
                      ))}
                    </span>
                  ) : (
                    <strong className="ov-add-passkey-empty">{vi ? "Chưa có Passkey" : "No passkey yet"}</strong>
                  )}
                </div>
                {passkeys.length > 0 ? <span className="ov-add-passkey-badge">{vi ? "Đã bật" : "Enabled"}</span> : null}
              </div>
              {uris.map((u, idx) => (
                <div className="ov-add-field-row" key={idx}>
                  <span className="ov-add-field-icon" data-tone="teal" aria-hidden="true"><ExternalLink size={17} /></span>
                  <label className="ov-add-field">
                    <span>{s.websitesLabel}{idx > 0 ? ` ${idx + 1}` : ""}</span>
                    <input type="text" value={u} placeholder="https://..." title={u} onChange={(e) => setUris((prev) => prev.map((val, i) => (i === idx ? e.target.value : val)))} />
                  </label>
                  {idx === uris.length - 1 ? (
                    <button type="button" className="ov-add-url-add" title={s.addWebsite} aria-label={s.addWebsite} onClick={() => setUris((prev) => [...prev, ""])}>
                      <Plus size={15} />
                    </button>
                  ) : null}
                  {uris.length > 1 ? (
                    <button type="button" className="ov-add-url-del" aria-label={s.delete} onClick={() => setUris((prev) => prev.filter((_, i) => i !== idx))}>
                      <Trash2 size={14} />
                    </button>
                  ) : null}
                </div>
              ))}
            </section>
          ) : templateId === "totp" ? (
            <section className="ov-add-card ov-add-generic" aria-label={vi ? "Thông tin Mã 2FA" : "2FA details"}>
              <div className="ov-add-generic-head">
                <strong>{vi ? "Thông tin Mã 2FA" : "2FA details"}</strong>
              </div>
              <label className="ov-add-generic-field">
                <span>{vi ? "Tài khoản liên kết" : "Linked account"}</span>
                <input type="text" value={username} placeholder="user@example.com" autoComplete="off" onChange={(e) => setUsername(e.target.value)} />
              </label>
              <label className="ov-add-generic-field">
                <span>{vi ? "Khóa bí mật (Secret / otpauth://)" : "Secret / otpauth://"}</span>
                <span className="ov-add-totp-input-row">
                  <input type="text" className="font-mono-code" value={totp} placeholder="JBSWY3DPEHPK3PXP" autoComplete="off" onChange={(e) => setTotp(e.target.value)} />
                  <button type="button" className="ov-add-qr-btn" title={vi ? "Dán khóa 2FA" : "Paste 2FA secret"} aria-label={vi ? "Dán khóa 2FA" : "Paste 2FA secret"} onClick={() => void pasteTotp()}>
                    <ClipboardPaste size={16} />
                  </button>
                </span>
              </label>
              {totp.trim().length >= 8 ? (
                <div className="ov-add-totp-preview">
                  <TotpRing secretOrUri={totp} compact onCopy={(code) => { void onCopyText(code, vi ? "Đã sao chép mã 2FA" : "Copied 2FA code"); }} />
                </div>
              ) : null}
              {uris.map((u, idx) => (
                <label className="ov-add-generic-field" key={idx}>
                  <span>{s.websitesLabel}</span>
                  <input type="text" value={u} placeholder="https://..." onChange={(e) => setUris((prev) => prev.map((val, i) => (i === idx ? e.target.value : val)))} />
                </label>
              ))}
            </section>
          ) : templateId === "payment_card" ? (
            <section className="ov-add-card ov-add-generic" aria-label={vi ? "Thông tin thẻ thanh toán" : "Payment card details"}>
              <div className="ov-add-generic-head"><strong>{vi ? "Thông tin thẻ thanh toán" : "Payment card details"}</strong></div>
              <label className="ov-add-generic-field"><span>{vi ? "Tên chủ thẻ" : "Cardholder name"}</span><input type="text" value={cardholderName} autoComplete="off" onChange={(e) => setCardholderName(e.target.value)} /></label>
              <label className="ov-add-generic-field"><span>{vi ? "Thương hiệu" : "Brand"}</span><input type="text" value={brand} placeholder="Visa, Mastercard..." autoComplete="off" onChange={(e) => setBrand(e.target.value)} /></label>
              <label className="ov-add-generic-field"><span>{vi ? "Số thẻ" : "Card number"}</span><input type="text" className="font-mono-code" value={cardNumber} inputMode="numeric" autoComplete="off" onChange={(e) => setCardNumber(e.target.value)} /></label>
              <div className="ov-add-generic-grid3">
                <label className="ov-add-generic-field"><span>{vi ? "Tháng hết hạn" : "Expiry month"}</span><input type="text" className="font-mono-code" value={expMonth} placeholder="MM" inputMode="numeric" onChange={(e) => setExpMonth(e.target.value)} /></label>
                <label className="ov-add-generic-field"><span>{vi ? "Năm hết hạn" : "Expiry year"}</span><input type="text" className="font-mono-code" value={expYear} placeholder="YYYY" inputMode="numeric" onChange={(e) => setExpYear(e.target.value)} /></label>
                <label className="ov-add-generic-field"><span>CVV / CVC</span><input type="password" className="font-mono-code" value={cardCode} inputMode="numeric" autoComplete="off" onChange={(e) => setCardCode(e.target.value)} /></label>
              </div>
              <label className="ov-add-generic-field"><span>{vi ? "Mã PIN thẻ" : "Card PIN"}</span><input type="password" className="font-mono-code" value={cardPin} inputMode="numeric" autoComplete="off" onChange={(e) => setCardPin(e.target.value)} /></label>
            </section>
          ) : templateId === "identity" ? (
            <section className="ov-add-card ov-add-generic" aria-label={vi ? "Thông tin danh tính" : "Identity details"}>
              <div className="ov-add-generic-head"><strong>{vi ? "Thông tin danh tính" : "Identity details"}</strong></div>
              <div className="ov-add-generic-grid3">
                <label className="ov-add-generic-field"><span>{vi ? "Họ" : "First name"}</span><input type="text" value={firstName} onChange={(e) => setFirstName(e.target.value)} /></label>
                <label className="ov-add-generic-field"><span>{vi ? "Tên đệm" : "Middle name"}</span><input type="text" value={middleName} onChange={(e) => setMiddleName(e.target.value)} /></label>
                <label className="ov-add-generic-field"><span>{vi ? "Tên" : "Last name"}</span><input type="text" value={lastName} onChange={(e) => setLastName(e.target.value)} /></label>
              </div>
              <div className="ov-add-generic-grid2">
                <label className="ov-add-generic-field"><span>Email</span><input type="email" value={idEmail} onChange={(e) => setIdEmail(e.target.value)} /></label>
                <label className="ov-add-generic-field"><span>{vi ? "Số điện thoại" : "Phone"}</span><input type="tel" value={phone} onChange={(e) => setPhone(e.target.value)} /></label>
              </div>
              <label className="ov-add-generic-field"><span>{vi ? "Công ty / Tổ chức" : "Company / Organization"}</span><input type="text" value={company} onChange={(e) => setCompany(e.target.value)} /></label>
              <label className="ov-add-generic-field"><span>{vi ? "Địa chỉ (dòng 1)" : "Address line 1"}</span><input type="text" value={address1} onChange={(e) => setAddress1(e.target.value)} /></label>
              <label className="ov-add-generic-field"><span>{vi ? "Địa chỉ (dòng 2)" : "Address line 2"}</span><input type="text" value={address2} onChange={(e) => setAddress2(e.target.value)} /></label>
              <div className="ov-add-generic-grid2">
                <label className="ov-add-generic-field"><span>{vi ? "Thành phố" : "City"}</span><input type="text" value={city} onChange={(e) => setCity(e.target.value)} /></label>
                <label className="ov-add-generic-field"><span>{vi ? "Tỉnh / Bang" : "State / Province"}</span><input type="text" value={stateRegion} onChange={(e) => setStateRegion(e.target.value)} /></label>
              </div>
              <div className="ov-add-generic-grid2">
                <label className="ov-add-generic-field"><span>{vi ? "Mã bưu chính" : "Postal code"}</span><input type="text" value={postalCode} onChange={(e) => setPostalCode(e.target.value)} /></label>
                <label className="ov-add-generic-field"><span>{vi ? "Quốc gia" : "Country"}</span><input type="text" value={country} onChange={(e) => setCountry(e.target.value)} /></label>
              </div>
            </section>
          ) : (
            <section className="ov-add-card ov-add-generic" aria-label={`${vi ? "Thông tin" : "Details"} ${activeType?.label ?? ""}`}>
              <div className="ov-add-generic-head">
                <strong>{vi ? "Thông tin" : "Details"} {activeType?.label}</strong>
              </div>
              {templateDefs.map((def) => {
                const fieldName = templateFieldName(def, vi);
                const field = customFields.find((f) => f.name === fieldName);
                return (
                  <label className="ov-add-generic-field" key={fieldName}>
                    <span>{fieldName}</span>
                    <input
                      type={def.type === FieldType.Hidden ? "password" : "text"}
                      className={def.mono ? "font-mono-code" : ""}
                      value={field?.value ?? ""}
                      placeholder={vi ? def.placeholderVi : def.placeholderEn}
                      autoComplete="off"
                      onChange={(e) => {
                        if (field) updateField(field.id, { value: e.target.value });
                        else {
                          setCustomFields((prev) => [
                            ...prev,
                            { id: nextFieldIdRef.current++, name: fieldName, value: e.target.value, type: def.type },
                          ]);
                        }
                      }}
                    />
                  </label>
                );
              })}
            </section>
          )}

          <section className="ov-add-card ov-add-recovery" aria-label={s.recoveryCodesTitle}>
            <RecoveryCodeGridEditor
              field={recoveryField}
              s={s}
              onChangeValue={(nextVal) => upsertRecovery({ value: nextVal })}
              onChangeName={(nextName) => upsertRecovery({ name: nextName })}
              onDelete={() => {
                if (recoveryField.id !== -1) {
                  setCustomFields((prev) => prev.filter((f) => f.id !== recoveryField.id));
                }
              }}
            />
          </section>

          <section className="ov-add-card ov-add-notes" aria-label={vi ? "Ghi chú và trường tùy chỉnh" : "Notes and custom fields"}>
            <div className="ov-add-notes-head">
              <span className="ov-add-notes-title">
                <span className="ov-add-field-icon" data-tone="violet" aria-hidden="true"><StickyNote size={14} /></span>
                <span>{vi ? "Ghi chú bảo mật & Trường tùy chỉnh" : "Secure notes & Custom fields"}</span>
              </span>
              <span className="ov-add-add-field-wrap">
                <button type="button" className="ov-add-add-field" popoverTarget={addMorePopoverId}>
                  <Plus size={13} /><span>{s.addMore}</span><ChevronDown size={12} />
                </button>
                <span id={addMorePopoverId} ref={addMorePopoverRef} popover="auto" className="ov-popover ov-popover-end">
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addText, FieldType.Text)}><span>{s.addText}</span></button>
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addUrl, FieldType.Text)}><span>{s.addUrl}</span></button>
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addEmail, FieldType.Text)}><span>{s.addEmail}</span></button>
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addAddress, FieldType.Text)}><span>{s.addAddress}</span></button>
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addDate, FieldType.Text)}><span>{s.addDate}</span></button>
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addOtp, FieldType.Hidden)}><span>{s.addOtp}</span></button>
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addPasswordField, FieldType.Hidden)}><span>{s.addPasswordField}</span></button>
                  <button type="button" className="ov-popover-item" onClick={() => addCustomField(s.addPhone, FieldType.Text)}><span>{s.addPhone}</span></button>
                  <button
                    type="button"
                    className="ov-popover-item"
                    onClick={() =>
                      addCustomField(
                        s.addSecQuestion,
                        FieldType.Hidden,
                        generatePassword({ length: 16, lowercase: true, uppercase: true, digits: true, symbols: false }),
                      )
                    }
                  >
                    <span>{s.addSecQuestion}</span>
                  </button>
                </span>
              </span>
            </div>
            <textarea
              rows={2}
              value={notes}
              placeholder={vi ? "Nhập ghi chú riêng tư, câu hỏi bảo mật..." : "Private notes, security questions..."}
              onChange={(e) => setNotes(e.target.value)}
            />
            {extraFields.length > 0 ? (
              <div className="ov-add-extra-fields">
                {extraFields.map((field) => (
                  <div className="ov-add-extra-field" key={field.id}>
                    <span className="ov-add-extra-head">
                      <input
                        type="text"
                        value={field.name}
                        placeholder={s.fieldLabelPlaceholder}
                        onChange={(e) => updateField(field.id, { name: e.target.value })}
                      />
                      <button
                        type="button"
                        aria-label={s.delete}
                        onClick={() => setCustomFields((prev) => prev.filter((f) => f.id !== field.id))}
                      >
                        <Trash2 size={14} />
                      </button>
                    </span>
                    <input
                      type={field.type === FieldType.Hidden ? "password" : "text"}
                      className={field.type === FieldType.Hidden ? "font-mono-code" : ""}
                      value={field.value}
                      placeholder={s.fieldValuePlaceholder}
                      autoComplete="off"
                      onChange={(e) => updateField(field.id, { value: e.target.value })}
                    />
                  </div>
                ))}
              </div>
            ) : null}
          </section>

          {error ? <div className="ov-add-error" role="alert">{error}</div> : null}
        </main>
      </div>
    </form>
  );
}
