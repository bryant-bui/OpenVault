import {
  buildCipherAad,
  decryptStringAuto,
  decryptString,
  encryptString,
  encryptStringWithAad,
} from "./cipher-string.js";
import type {
  CipherCard,
  CipherField,
  CipherIdentity,
  CipherLogin,
  CipherPayload,
  Fido2Credential,
  FolderPayload,
  SymmetricKey,
} from "./types.js";

async function encOpt(value: string | null | undefined, key: SymmetricKey): Promise<string | null> {
  if (value === null || value === undefined || value === "") return null;
  return encryptString(value, key);
}

async function decOpt(value: string | null | undefined, key: SymmetricKey): Promise<string | null> {
  if (value === null || value === undefined || value === "") return null;
  return decryptString(value, key);
}

async function encryptFido2(cred: Fido2Credential, key: SymmetricKey): Promise<Fido2Credential> {
  const [
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
  ] = await Promise.all([
    encryptString(cred.credentialId, key),
    encryptString(cred.keyType, key),
    encryptString(cred.keyAlgorithm, key),
    encryptString(cred.keyCurve, key),
    encryptString(cred.keyValue, key),
    encryptString(cred.rpId, key),
    encOpt(cred.rpName, key),
    encOpt(cred.userHandle, key),
    encOpt(cred.userName, key),
    encOpt(cred.userDisplayName, key),
    encryptString(cred.counter, key),
    encryptString(cred.discoverable, key),
  ]);

  return {
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
    creationDate: cred.creationDate,
  };
}

async function decryptFido2(cred: Fido2Credential, key: SymmetricKey): Promise<Fido2Credential> {
  const [
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
  ] = await Promise.all([
    decryptString(cred.credentialId, key),
    decryptString(cred.keyType, key),
    decryptString(cred.keyAlgorithm, key),
    decryptString(cred.keyCurve, key),
    decryptString(cred.keyValue, key),
    decryptString(cred.rpId, key),
    decOpt(cred.rpName, key),
    decOpt(cred.userHandle, key),
    decOpt(cred.userName, key),
    decOpt(cred.userDisplayName, key),
    decryptString(cred.counter, key),
    decryptString(cred.discoverable, key),
  ]);

  return {
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
    creationDate: cred.creationDate,
  };
}

export async function encryptCipher(
  plain: CipherPayload,
  key: SymmetricKey,
): Promise<CipherPayload> {
  const name = await encryptString(plain.name, key);
  const notes = await encOpt(plain.notes, key);

  let login: CipherLogin | null = null;
  if (plain.login) {
    const uris = plain.login.uris
      ? await Promise.all(
          plain.login.uris.map(async (u) => ({
            uri: await encOpt(u.uri, key),
            match: u.match ?? null,
          })),
        )
      : null;

    const fido2Credentials = plain.login.fido2Credentials
      ? await Promise.all(plain.login.fido2Credentials.map((c) => encryptFido2(c, key)))
      : null;

    login = {
      uris,
      username: await encOpt(plain.login.username, key),
      password: await encOpt(plain.login.password, key),
      passwordRevisionDate: plain.login.passwordRevisionDate ?? null,
      totp: await encOpt(plain.login.totp, key),
      fido2Credentials,
    };
  }

  let card: CipherCard | null = null;
  if (plain.card) {
    card = {
      cardholderName: await encOpt(plain.card.cardholderName, key),
      brand: await encOpt(plain.card.brand, key),
      number: await encOpt(plain.card.number, key),
      expMonth: await encOpt(plain.card.expMonth, key),
      expYear: await encOpt(plain.card.expYear, key),
      code: await encOpt(plain.card.code, key),
    };
  }

  let identity: CipherIdentity | null = null;
  if (plain.identity) {
    identity = {
      title: await encOpt(plain.identity.title, key),
      firstName: await encOpt(plain.identity.firstName, key),
      middleName: await encOpt(plain.identity.middleName, key),
      lastName: await encOpt(plain.identity.lastName, key),
      address1: await encOpt(plain.identity.address1, key),
      address2: await encOpt(plain.identity.address2, key),
      address3: await encOpt(plain.identity.address3, key),
      city: await encOpt(plain.identity.city, key),
      state: await encOpt(plain.identity.state, key),
      postalCode: await encOpt(plain.identity.postalCode, key),
      country: await encOpt(plain.identity.country, key),
      company: await encOpt(plain.identity.company, key),
      email: await encOpt(plain.identity.email, key),
      phone: await encOpt(plain.identity.phone, key),
      ssn: await encOpt(plain.identity.ssn, key),
      username: await encOpt(plain.identity.username, key),
      passportNumber: await encOpt(plain.identity.passportNumber, key),
      licenseNumber: await encOpt(plain.identity.licenseNumber, key),
    };
  }

  const fields: CipherField[] | null = plain.fields
    ? await Promise.all(
        plain.fields.map(async (f) => ({
          name: await encOpt(f.name, key),
          value: await encOpt(f.value, key),
          type: f.type,
          linkedId: f.linkedId ?? null,
        })),
      )
    : null;

  return {
    ...plain,
    name,
    notes,
    login,
    secureNote: plain.secureNote ?? null,
    card,
    identity,
    fields,
  };
}

export async function decryptCipher(
  encrypted: CipherPayload,
  key: SymmetricKey,
): Promise<CipherPayload> {
  const name = await decryptString(encrypted.name, key);
  const notes = await decOpt(encrypted.notes, key);

  let login: CipherLogin | null = null;
  if (encrypted.login) {
    const uris = encrypted.login.uris
      ? await Promise.all(
          encrypted.login.uris.map(async (u) => ({
            uri: await decOpt(u.uri, key),
            match: u.match ?? null,
          })),
        )
      : null;

    const fido2Credentials = encrypted.login.fido2Credentials
      ? await Promise.all(encrypted.login.fido2Credentials.map((c) => decryptFido2(c, key)))
      : null;

    login = {
      uris,
      username: await decOpt(encrypted.login.username, key),
      password: await decOpt(encrypted.login.password, key),
      passwordRevisionDate: encrypted.login.passwordRevisionDate ?? null,
      totp: await decOpt(encrypted.login.totp, key),
      fido2Credentials,
    };
  }

  let card: CipherCard | null = null;
  if (encrypted.card) {
    card = {
      cardholderName: await decOpt(encrypted.card.cardholderName, key),
      brand: await decOpt(encrypted.card.brand, key),
      number: await decOpt(encrypted.card.number, key),
      expMonth: await decOpt(encrypted.card.expMonth, key),
      expYear: await decOpt(encrypted.card.expYear, key),
      code: await decOpt(encrypted.card.code, key),
    };
  }

  let identity: CipherIdentity | null = null;
  if (encrypted.identity) {
    identity = {
      title: await decOpt(encrypted.identity.title, key),
      firstName: await decOpt(encrypted.identity.firstName, key),
      middleName: await decOpt(encrypted.identity.middleName, key),
      lastName: await decOpt(encrypted.identity.lastName, key),
      address1: await decOpt(encrypted.identity.address1, key),
      address2: await decOpt(encrypted.identity.address2, key),
      address3: await decOpt(encrypted.identity.address3, key),
      city: await decOpt(encrypted.identity.city, key),
      state: await decOpt(encrypted.identity.state, key),
      postalCode: await decOpt(encrypted.identity.postalCode, key),
      country: await decOpt(encrypted.identity.country, key),
      company: await decOpt(encrypted.identity.company, key),
      email: await decOpt(encrypted.identity.email, key),
      phone: await decOpt(encrypted.identity.phone, key),
      ssn: await decOpt(encrypted.identity.ssn, key),
      username: await decOpt(encrypted.identity.username, key),
      passportNumber: await decOpt(encrypted.identity.passportNumber, key),
      licenseNumber: await decOpt(encrypted.identity.licenseNumber, key),
    };
  }

  const fields: CipherField[] | null = encrypted.fields
    ? await Promise.all(
        encrypted.fields.map(async (f) => ({
          name: await decOpt(f.name, key),
          value: await decOpt(f.value, key),
          type: f.type,
          linkedId: f.linkedId ?? null,
        })),
      )
    : null;

  return {
    ...encrypted,
    name,
    notes,
    login,
    secureNote: encrypted.secureNote ?? null,
    card,
    identity,
    fields,
  };
}

export async function encryptFolder(
  folder: FolderPayload,
  key: SymmetricKey,
): Promise<FolderPayload> {
  return {
    ...folder,
    name: await encryptString(folder.name, key),
  };
}

export async function decryptFolder(
  folder: FolderPayload,
  key: SymmetricKey,
): Promise<FolderPayload> {
  return {
    ...folder,
    name: await decryptString(folder.name, key),
  };
}

export interface BitwardenExportJson {
  encrypted?: boolean;
  folders?: { id: string; name: string }[];
  items?: CipherPayload[];
}

export interface EncryptedImportPayload {
  folders: { name: string }[];
  ciphers: CipherPayload[];
  folderRelationships: { key: number; value: number }[];
}

/**
 * Converts an unencrypted Bitwarden JSON export into an encrypted
 * POST /api/ciphers/import request payload ready to send to the backend.
 */
export async function prepareBitwardenImport(
  exportData: BitwardenExportJson,
  key: SymmetricKey,
): Promise<EncryptedImportPayload> {
  if (exportData.encrypted) {
    throw new Error("Encrypted Bitwarden JSON imports must be decrypted before re-encrypting for import");
  }

  const sourceFolders = exportData.folders ?? [];
  const sourceItems = exportData.items ?? [];

  const folderIndexById = new Map<string, number>();
  const encryptedFolders: { name: string }[] = [];

  for (let i = 0; i < sourceFolders.length; i++) {
    const folder = sourceFolders[i]!;
    folderIndexById.set(folder.id, i);
    encryptedFolders.push({ name: await encryptString(folder.name, key) });
  }

  const encryptedCiphers: CipherPayload[] = [];
  const folderRelationships: { key: number; value: number }[] = [];

  for (let i = 0; i < sourceItems.length; i++) {
    const item = sourceItems[i]!;
    const encrypted = await encryptCipher(
      {
        ...item,
        id: undefined,
        folderId: null,
        organizationId: null,
      },
      key,
    );
    encryptedCiphers.push(encrypted);

    if (item.folderId && folderIndexById.has(item.folderId)) {
      folderRelationships.push({
        key: i,
        value: folderIndexById.get(item.folderId)!,
      });
    }
  }

  return {
    folders: encryptedFolders,
    ciphers: encryptedCiphers,
    folderRelationships,
  };
}

// --- AAD-bound cipher encryption (audit M-CR-2; OPT-IN, DEFAULT OFF) ---

async function encOptAad(
  value: string | null | undefined,
  key: SymmetricKey,
  aad: string,
): Promise<string | null> {
  if (value === null || value === undefined || value === "") return null;
  return encryptStringWithAad(value, key, aad);
}

async function decOptAad(
  value: string | null | undefined,
  key: SymmetricKey,
  aad: string,
): Promise<string | null> {
  if (value === null || value === undefined || value === "") return null;
  return decryptStringAuto(value, key, aad);
}

async function encryptFido2WithAad(
  cred: Fido2Credential,
  key: SymmetricKey,
  cipherId: string,
  index: number,
): Promise<Fido2Credential> {
  const base = `login.fido2Credentials[${index}]`;
  const aad = (field: string): string => buildCipherAad(cipherId, `${base}.${field}`);
  const [
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
  ] = await Promise.all([
    encryptStringWithAad(cred.credentialId, key, aad("credentialId")),
    encryptStringWithAad(cred.keyType, key, aad("keyType")),
    encryptStringWithAad(cred.keyAlgorithm, key, aad("keyAlgorithm")),
    encryptStringWithAad(cred.keyCurve, key, aad("keyCurve")),
    encryptStringWithAad(cred.keyValue, key, aad("keyValue")),
    encryptStringWithAad(cred.rpId, key, aad("rpId")),
    encOptAad(cred.rpName, key, aad("rpName")),
    encOptAad(cred.userHandle, key, aad("userHandle")),
    encOptAad(cred.userName, key, aad("userName")),
    encOptAad(cred.userDisplayName, key, aad("userDisplayName")),
    encryptStringWithAad(cred.counter, key, aad("counter")),
    encryptStringWithAad(cred.discoverable, key, aad("discoverable")),
  ]);

  return {
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
    creationDate: cred.creationDate,
  };
}

async function decryptFido2WithAad(
  cred: Fido2Credential,
  key: SymmetricKey,
  cipherId: string,
  index: number,
): Promise<Fido2Credential> {
  const base = `login.fido2Credentials[${index}]`;
  const aad = (field: string): string => buildCipherAad(cipherId, `${base}.${field}`);
  const [
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
  ] = await Promise.all([
    decryptStringAuto(cred.credentialId, key, aad("credentialId")),
    decryptStringAuto(cred.keyType, key, aad("keyType")),
    decryptStringAuto(cred.keyAlgorithm, key, aad("keyAlgorithm")),
    decryptStringAuto(cred.keyCurve, key, aad("keyCurve")),
    decryptStringAuto(cred.keyValue, key, aad("keyValue")),
    decryptStringAuto(cred.rpId, key, aad("rpId")),
    decOptAad(cred.rpName, key, aad("rpName")),
    decOptAad(cred.userHandle, key, aad("userHandle")),
    decOptAad(cred.userName, key, aad("userName")),
    decOptAad(cred.userDisplayName, key, aad("userDisplayName")),
    decryptStringAuto(cred.counter, key, aad("counter")),
    decryptStringAuto(cred.discoverable, key, aad("discoverable")),
  ]);

  return {
    credentialId,
    keyType,
    keyAlgorithm,
    keyCurve,
    keyValue,
    rpId,
    rpName,
    userHandle,
    userName,
    userDisplayName,
    counter,
    discoverable,
    creationDate: cred.creationDate,
  };
}

/**
 * Encrypts a cipher with AAD-bound (Type 7) fields (audit M-CR-2).
 * Every field's MAC covers `cipherId + field name`, so a field transplanted
 * into another cipher (or another field of the same cipher) fails verification.
 *
 * OPT-IN AND DEFAULT OFF: `encryptCipher` (Type 2) remains the default.
 * Do NOT call this until the server's CipherString schema accepts the `7.`
 * prefix — otherwise the server will reject the cipher on sync/import.
 * The cipher MUST already have a stable `id` (client-generated UUID or the
 * server-assigned id); new ciphers should be created with a client UUID
 * first, then encrypted with this function. Decryption
 * (`decryptCipherWithAad`) accepts both Type 7 and legacy Type 2 fields, so
 * rollout can be gradual, cipher by cipher.
 */
export async function encryptCipherWithAad(
  plain: CipherPayload,
  key: SymmetricKey,
  cipherId?: string,
): Promise<CipherPayload> {
  const id = (cipherId ?? plain.id ?? "").trim();
  if (!id) {
    throw new Error(
      "AAD-bound encryption requires a stable cipher id (pass cipherId or set plain.id to a client-generated UUID)",
    );
  }
  const aad = (field: string): string => buildCipherAad(id, field);

  const name = await encryptStringWithAad(plain.name, key, aad("name"));
  const notes = await encOptAad(plain.notes, key, aad("notes"));

  let login: CipherLogin | null = null;
  if (plain.login) {
    const uris = plain.login.uris
      ? await Promise.all(
          plain.login.uris.map(async (u, i) => ({
            uri: await encOptAad(u.uri, key, aad(`login.uris[${i}].uri`)),
            match: u.match ?? null,
          })),
        )
      : null;

    const fido2Credentials = plain.login.fido2Credentials
      ? await Promise.all(
          plain.login.fido2Credentials.map((c, i) => encryptFido2WithAad(c, key, id, i)),
        )
      : null;

    login = {
      uris,
      username: await encOptAad(plain.login.username, key, aad("login.username")),
      password: await encOptAad(plain.login.password, key, aad("login.password")),
      passwordRevisionDate: plain.login.passwordRevisionDate ?? null,
      totp: await encOptAad(plain.login.totp, key, aad("login.totp")),
      fido2Credentials,
    };
  }

  let card: CipherCard | null = null;
  if (plain.card) {
    card = {
      cardholderName: await encOptAad(plain.card.cardholderName, key, aad("card.cardholderName")),
      brand: await encOptAad(plain.card.brand, key, aad("card.brand")),
      number: await encOptAad(plain.card.number, key, aad("card.number")),
      expMonth: await encOptAad(plain.card.expMonth, key, aad("card.expMonth")),
      expYear: await encOptAad(plain.card.expYear, key, aad("card.expYear")),
      code: await encOptAad(plain.card.code, key, aad("card.code")),
    };
  }

  let identity: CipherIdentity | null = null;
  if (plain.identity) {
    const identityFields = [
      "title",
      "firstName",
      "middleName",
      "lastName",
      "address1",
      "address2",
      "address3",
      "city",
      "state",
      "postalCode",
      "country",
      "company",
      "email",
      "phone",
      "ssn",
      "username",
      "passportNumber",
      "licenseNumber",
    ] as const;
    const encryptedEntries = await Promise.all(
      identityFields.map(async (f) => [f, await encOptAad(plain.identity?.[f], key, aad(`identity.${f}`))] as const),
    );
    identity = Object.fromEntries(encryptedEntries) as CipherIdentity;
  }

  const fields: CipherField[] | null = plain.fields
    ? await Promise.all(
        plain.fields.map(async (f, i) => ({
          name: await encOptAad(f.name, key, aad(`fields[${i}].name`)),
          value: await encOptAad(f.value, key, aad(`fields[${i}].value`)),
          type: f.type,
          linkedId: f.linkedId ?? null,
        })),
      )
    : null;

  return {
    ...plain,
    name,
    notes,
    login,
    secureNote: plain.secureNote ?? null,
    card,
    identity,
    fields,
  };
}

/**
 * Decrypts a cipher whose fields may be Type 7 (AAD-bound) or legacy Type 2.
 * Type 7 fields are verified against `cipherId + field name`; Type 2 fields
 * verify as before (no context binding — see spec §11 threat model).
 * Use this instead of `decryptCipher` once any cipher may contain Type 7
 * fields; it is a drop-in replacement for Type 2-only ciphers.
 */
export async function decryptCipherWithAad(
  encrypted: CipherPayload,
  key: SymmetricKey,
  cipherId?: string,
): Promise<CipherPayload> {
  const id = (cipherId ?? encrypted.id ?? "").trim();
  if (!id) {
    throw new Error(
      "AAD-bound decryption requires a stable cipher id (pass cipherId or set encrypted.id)",
    );
  }
  const aad = (field: string): string => buildCipherAad(id, field);

  const name = await decryptStringAuto(encrypted.name, key, aad("name"));
  const notes = await decOptAad(encrypted.notes, key, aad("notes"));

  let login: CipherLogin | null = null;
  if (encrypted.login) {
    const uris = encrypted.login.uris
      ? await Promise.all(
          encrypted.login.uris.map(async (u, i) => ({
            uri: await decOptAad(u.uri, key, aad(`login.uris[${i}].uri`)),
            match: u.match ?? null,
          })),
        )
      : null;

    const fido2Credentials = encrypted.login.fido2Credentials
      ? await Promise.all(
          encrypted.login.fido2Credentials.map((c, i) => decryptFido2WithAad(c, key, id, i)),
        )
      : null;

    login = {
      uris,
      username: await decOptAad(encrypted.login.username, key, aad("login.username")),
      password: await decOptAad(encrypted.login.password, key, aad("login.password")),
      passwordRevisionDate: encrypted.login.passwordRevisionDate ?? null,
      totp: await decOptAad(encrypted.login.totp, key, aad("login.totp")),
      fido2Credentials,
    };
  }

  let card: CipherCard | null = null;
  if (encrypted.card) {
    card = {
      cardholderName: await decOptAad(encrypted.card.cardholderName, key, aad("card.cardholderName")),
      brand: await decOptAad(encrypted.card.brand, key, aad("card.brand")),
      number: await decOptAad(encrypted.card.number, key, aad("card.number")),
      expMonth: await decOptAad(encrypted.card.expMonth, key, aad("card.expMonth")),
      expYear: await decOptAad(encrypted.card.expYear, key, aad("card.expYear")),
      code: await decOptAad(encrypted.card.code, key, aad("card.code")),
    };
  }

  let identity: CipherIdentity | null = null;
  if (encrypted.identity) {
    const identityFields = [
      "title",
      "firstName",
      "middleName",
      "lastName",
      "address1",
      "address2",
      "address3",
      "city",
      "state",
      "postalCode",
      "country",
      "company",
      "email",
      "phone",
      "ssn",
      "username",
      "passportNumber",
      "licenseNumber",
    ] as const;
    const decryptedEntries = await Promise.all(
      identityFields.map(async (f) => [f, await decOptAad(encrypted.identity?.[f], key, aad(`identity.${f}`))] as const),
    );
    identity = Object.fromEntries(decryptedEntries) as CipherIdentity;
  }

  const fields: CipherField[] | null = encrypted.fields
    ? await Promise.all(
        encrypted.fields.map(async (f, i) => ({
          name: await decOptAad(f.name, key, aad(`fields[${i}].name`)),
          value: await decOptAad(f.value, key, aad(`fields[${i}].value`)),
          type: f.type,
          linkedId: f.linkedId ?? null,
        })),
      )
    : null;

  return {
    ...encrypted,
    name,
    notes,
    login,
    secureNote: encrypted.secureNote ?? null,
    card,
    identity,
    fields,
  };
}
