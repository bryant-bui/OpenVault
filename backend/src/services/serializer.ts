import type { CipherInput } from "../schemas/bitwarden.js";

export interface UserRow {
  id: string;
  email: string;
  username?: string | null;
  name: string | null;
  master_password_hash: string;
  password_salt: string;
  server_kdf_iterations: number;
  master_password_hint: string | null;
  symmetric_key: string;
  public_key: string | null;
  private_key: string | null;
  security_stamp: string;
  kdf_type: number;
  kdf_iterations: number;
  kdf_memory: number | null;
  kdf_parallelism: number | null;
  // Follow-up L-CR-1 (spec §2.5): random per-account KDF salt (Base64),
  // NULL for legacy accounts that use the email-derived salt.
  kdf_salt: string | null;
  recovery_encrypted_key?: string | null;
  recovery_salt?: string | null;
  recovery_kdf_iterations?: number | null;
  recovery_verifier_hash?: string | null;
  revision_date: string;
  created_at: string;
  updated_at: string;
}

export interface FolderRow {
  id: string;
  user_id: string;
  name: string;
  revision_date: string;
  created_at: string;
}

export interface CipherRow {
  id: string;
  user_id: string;
  folder_id: string | null;
  type: number;
  data_json: string;
  favorite: number;
  reprompt: number;
  deleted_at: string | null;
  revision_date: string;
  created_at: string;
}

export function serializeProfile(user: UserRow) {
  return {
    object: "profile",
    id: user.id,
    name: user.name,
    email: user.email,
    username: user.username ?? null,
    // There is NO email-verification flow on this server: accounts are
    // created by direct registration, so claiming `emailVerified: true`
    // was false advertising. Clients must not treat the email as verified.
    emailVerified: false,
    premium: true,
    premiumFromOrganization: false,
    masterPasswordHint: user.master_password_hint,
    culture: "en-US",
    twoFactorEnabled: false,
    key: user.symmetric_key,
    privateKey: user.private_key,
    securityStamp: user.security_stamp,
    forcePasswordReset: false,
    usesKeyConnector: false,
    avatarColor: "#0572EC",
    creationDate: user.created_at,
    organizations: [],
    providers: [],
    providerOrganizations: [],
  };
}

export function serializeFolder(row: FolderRow) {
  return {
    object: "folder",
    id: row.id,
    name: row.name,
    revisionDate: row.revision_date,
  };
}

export function serializeCipher(row: CipherRow) {
  const data = JSON.parse(row.data_json) as Omit<
    CipherInput,
    "type" | "folderId" | "organizationId" | "favorite" | "reprompt"
  >;

  return {
    object: "cipherDetails",
    id: row.id,
    organizationId: null,
    folderId: row.folder_id,
    type: row.type,
    name: data.name,
    notes: data.notes ?? null,
    favorite: row.favorite === 1,
    reprompt: row.reprompt,
    login: data.login ?? null,
    secureNote: data.secureNote ?? null,
    card: data.card ?? null,
    identity: data.identity ?? null,
    fields: data.fields ?? null,
    passwordHistory: data.passwordHistory ?? null,
    attachments: null,
    collectionIds: [],
    organizationUseTotp: true,
    edit: true,
    viewPassword: true,
    permissions: {
      delete: true,
      restore: true,
    },
    creationDate: row.created_at,
    revisionDate: row.revision_date,
    deletedDate: row.deleted_at,
  };
}

export function serializeServerConfig(origin: string) {
  // L-BE-2: no detailed version string and no git hash on a public
  // endpoint — that is fingerprinting material for attackers.
  return {
    object: "config",
    server: {
      name: "OpenVault",
      url: origin,
    },
    environment: {
      vault: origin,
      api: `${origin}/api`,
      identity: `${origin}/identity`,
      notifications: null,
      sso: null,
    },
    featureStates: {
      // The server never verifies FIDO2/WebAuthn assertions: passkeys are
      // stored as encrypted cipher data only. Advertising this capability
      // was misleading, so it is reported as unavailable.
      "fido2-vault-credentials": false,
    },
  };
}
