import { CipherType, FieldType, SecureNoteType, type CipherField, type CipherPayload } from "./types.js";

export const OV_KIND_FIELD = "_ov_kind";
export const OV_CARD_THEME_FIELD = "_ov_card_theme";
export const OV_CARD_BRAND_COLOR_FIELD = "_ov_card_brand_color";
export const OV_PIN_FIELD = "_ov_pin";

export const VAULT_ITEM_KINDS = [
  "login",
  "payment_card",
  "bank_account",
  "crypto_wallet",
  "membership_card",
  "passport",
  "id_card",
  "driver_license",
  "medical_record",
  "secure_note",
  "identity",
  "software_license",
  "ssh_key",
  "api_credential",
  "server",
  "wifi",
] as const;

export type VaultItemKind = (typeof VAULT_ITEM_KINDS)[number];
export type VaultItemGroup = "login" | "financial" | "personal" | "developer";

export interface VaultItemKindMeta {
  kind: VaultItemKind;
  baseType: CipherType;
  secureNoteType?: SecureNoteType;
  group: VaultItemGroup;
  icon: string;
  labelVi: string;
  labelEn: string;
}

export const VAULT_ITEM_KIND_META: Record<VaultItemKind, VaultItemKindMeta> = {
  login: {
    kind: "login",
    baseType: CipherType.Login,
    group: "login",
    icon: "passkey",
    labelVi: "Đăng nhập",
    labelEn: "Login",
  },
  payment_card: {
    kind: "payment_card",
    baseType: CipherType.Card,
    group: "financial",
    icon: "credit_card",
    labelVi: "Thẻ thanh toán",
    labelEn: "Payment Card",
  },
  bank_account: {
    kind: "bank_account",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "financial",
    icon: "account_balance",
    labelVi: "Tài khoản ngân hàng",
    labelEn: "Bank Account",
  },
  crypto_wallet: {
    kind: "crypto_wallet",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "financial",
    icon: "account_balance_wallet",
    labelVi: "Ví tiền điện tử",
    labelEn: "Crypto Wallet",
  },
  membership_card: {
    kind: "membership_card",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "financial",
    icon: "loyalty",
    labelVi: "Thẻ thành viên",
    labelEn: "Membership Card",
  },
  passport: {
    kind: "passport",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Passport,
    group: "personal",
    icon: "menu_book",
    labelVi: "Hộ chiếu",
    labelEn: "Passport",
  },
  id_card: {
    kind: "id_card",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.IdCard,
    group: "personal",
    icon: "badge",
    labelVi: "CCCD / ID Card",
    labelEn: "ID Card",
  },
  driver_license: {
    kind: "driver_license",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "personal",
    icon: "directions_car",
    labelVi: "Bằng lái xe",
    labelEn: "Driver's License",
  },
  medical_record: {
    kind: "medical_record",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "personal",
    icon: "medical_information",
    labelVi: "Hồ sơ y tế",
    labelEn: "Medical Record",
  },
  secure_note: {
    kind: "secure_note",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "personal",
    icon: "description",
    labelVi: "Ghi chú bảo mật",
    labelEn: "Secure Note",
  },
  identity: {
    kind: "identity",
    baseType: CipherType.Identity,
    group: "personal",
    icon: "person",
    labelVi: "Danh tính",
    labelEn: "Identity",
  },
  software_license: {
    kind: "software_license",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Software,
    group: "developer",
    icon: "terminal",
    labelVi: "Mã phần mềm",
    labelEn: "Software License",
  },
  ssh_key: {
    kind: "ssh_key",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "developer",
    icon: "key",
    labelVi: "SSH Key",
    labelEn: "SSH Key",
  },
  api_credential: {
    kind: "api_credential",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "developer",
    icon: "api",
    labelVi: "API Credential",
    labelEn: "API Credential",
  },
  server: {
    kind: "server",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "developer",
    icon: "dns",
    labelVi: "Máy chủ (Server)",
    labelEn: "Server",
  },
  wifi: {
    kind: "wifi",
    baseType: CipherType.SecureNote,
    secureNoteType: SecureNoteType.Generic,
    group: "developer",
    icon: "wifi",
    labelVi: "Mạng Wi-Fi",
    labelEn: "Wi-Fi Network",
  },
};

const KIND_SET = new Set<string>(VAULT_ITEM_KINDS);

export function isVaultItemKind(value: string | null | undefined): value is VaultItemKind {
  return typeof value === "string" && KIND_SET.has(value.trim());
}

export function resolveVaultItemKind(
  cipher: Pick<CipherPayload, "type" | "secureNote" | "fields">,
): VaultItemKind {
  const kindField = cipher.fields?.find((f) => f.name === OV_KIND_FIELD)?.value?.trim();
  if (isVaultItemKind(kindField)) {
    return kindField;
  }

  switch (cipher.type) {
    case CipherType.Login:
      return "login";
    case CipherType.Card:
      return "payment_card";
    case CipherType.Identity:
      return "identity";
    case CipherType.SecureNote:
    default: {
      const noteType = cipher.secureNote?.type ?? SecureNoteType.Generic;
      if (noteType === SecureNoteType.Software) return "software_license";
      if (noteType === SecureNoteType.Passport) return "passport";
      if (noteType === SecureNoteType.IdCard) return "id_card";
      return "secure_note";
    }
  }
}

export function withVaultItemKind(cipher: CipherPayload, kind: VaultItemKind): CipherPayload {
  const meta = VAULT_ITEM_KIND_META[kind];
  const existingFields: CipherField[] = (cipher.fields ?? []).filter(
    (f) => f.name !== OV_KIND_FIELD,
  );
  if (kind !== "login" && kind !== "payment_card" && kind !== "identity" && kind !== "secure_note") {
    existingFields.push({
      name: OV_KIND_FIELD,
      value: kind,
      type: FieldType.Hidden,
    });
  }

  return {
    ...cipher,
    type: meta.baseType,
    secureNote:
      meta.baseType === CipherType.SecureNote
        ? { type: meta.secureNoteType ?? SecureNoteType.Generic }
        : cipher.secureNote ?? null,
    fields: existingFields.length > 0 ? existingFields : null,
  };
}
