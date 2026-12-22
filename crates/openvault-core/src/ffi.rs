use std::ffi::{CStr, CString};
use std::os::raw::c_char;

use base64::{engine::general_purpose::STANDARD as B64_STD, Engine as _};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::antiphishing::detect_lookalike_domain;
use crate::backup::{
    backup_key_fingerprint_hex, decrypt_backup_payload, derive_vault_backup_key,
    encrypt_backup_payload,
};
use crate::cipher_string::{
    decrypt_string, decrypt_string_auto, encrypt_string, encrypt_string_with_aad,
    protect_symmetric_key, unprotect_symmetric_key,
};
use crate::error::{CryptoError, CryptoResult};
use crate::generator::{generate_eff_passphrase, generate_random_password};
use crate::item_kind::resolve_item_kind;
use crate::kdf::{
    derive_master_key, derive_master_password_hash, generate_user_symmetric_key,
    stretch_master_key, KdfConfig, KdfType, SymmetricKey,
};
use crate::passkey::{create_passkey_credential, sign_passkey_assertion};
use crate::personal_safe::{
    decrypt_safe_file_binary, derive_safe_pin_verifier, encrypt_safe_file_binary,
    format_recovery_key, generate_recovery_key, protect_safe_key_with_passcode,
    protect_safe_key_with_recovery_key, unprotect_safe_key_with_passcode,
    unprotect_safe_key_with_recovery_key, OvsfBlobKind,
};
use crate::totp::generate_totp;
use crate::watchtower::{classify_password_strength, estimate_password_entropy_bits, hibp_sha1_prefix_and_suffix};

#[derive(Serialize)]
struct FfiResponse {
    ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    data: Option<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<String>,
}

fn parse_sym_key(b64: &str) -> CryptoResult<SymmetricKey> {
    let raw = B64_STD
        .decode(b64.trim())
        .map_err(|e| CryptoError::InvalidInput(format!("Invalid key Base64: {e}")))?;
    SymmetricKey::from_raw(&raw)
}

fn parse_32_bytes(b64: &str) -> CryptoResult<[u8; 32]> {
    let raw = B64_STD
        .decode(b64.trim())
        .map_err(|e| CryptoError::InvalidInput(format!("Invalid 32-byte Base64: {e}")))?;
    if raw.len() != 32 {
        return Err(CryptoError::InvalidInput(format!(
            "Expected 32 bytes, got {}",
            raw.len()
        )));
    }
    let mut arr = [0u8; 32];
    arr.copy_from_slice(&raw);
    Ok(arr)
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct KdfInput {
    kdf: u8,
    kdf_iterations: u32,
    kdf_memory: Option<u32>,
    kdf_parallelism: Option<u32>,
}

impl KdfInput {
    fn to_config(&self) -> CryptoResult<KdfConfig> {
        Ok(KdfConfig {
            kdf: KdfType::from_u8(self.kdf)?,
            kdf_iterations: self.kdf_iterations,
            kdf_memory: self.kdf_memory,
            kdf_parallelism: self.kdf_parallelism,
        })
    }
}

pub fn dispatch_ffi(op: &str, payload_json: &str) -> CryptoResult<Value> {
    let val: Value = if payload_json.trim().is_empty() {
        Value::Object(Default::default())
    } else {
        serde_json::from_str(payload_json)
            .map_err(|e| CryptoError::InvalidInput(format!("Invalid JSON payload: {e}")))?
    };

    match op {
        "derive_master_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                password: String,
                email: String,
                config: KdfInput,
                salt_b64: Option<String>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let salt_vec = match r.salt_b64 {
                Some(s) if !s.is_empty() => Some(
                    B64_STD
                        .decode(s)
                        .map_err(|e| CryptoError::InvalidInput(e.to_string()))?,
                ),
                _ => None,
            };
            let mk = derive_master_key(
                &r.password,
                &r.email,
                &r.config.to_config()?,
                salt_vec.as_deref(),
            )?;
            Ok(serde_json::json!({ "masterKeyB64": B64_STD.encode(mk) }))
        }
        "derive_master_password_hash" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                master_key_b64: String,
                password: String,
                iterations: Option<u32>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let mk = parse_32_bytes(&r.master_key_b64)?;
            let hash = derive_master_password_hash(&mk, &r.password, r.iterations.unwrap_or(1))?;
            Ok(serde_json::json!({ "hash": hash }))
        }
        "stretch_master_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                master_key_b64: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let mk = parse_32_bytes(&r.master_key_b64)?;
            let sym = stretch_master_key(&mk)?;
            Ok(serde_json::json!({ "symmetricKeyB64": B64_STD.encode(sym.raw()) }))
        }
        "generate_user_symmetric_key" => {
            let sym = generate_user_symmetric_key();
            Ok(serde_json::json!({ "symmetricKeyB64": B64_STD.encode(sym.raw()) }))
        }
        "encrypt_string" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                plaintext: String,
                key_b64: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let key = parse_sym_key(&r.key_b64)?;
            let ct = encrypt_string(&r.plaintext, &key, None)?;
            Ok(serde_json::json!({ "cipherString": ct }))
        }
        "decrypt_string" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                cipher_string: String,
                key_b64: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let key = parse_sym_key(&r.key_b64)?;
            let pt = decrypt_string(&r.cipher_string, &key)?;
            Ok(serde_json::json!({ "plaintext": pt }))
        }
        "encrypt_string_with_aad" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                plaintext: String,
                key_b64: String,
                aad: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let key = parse_sym_key(&r.key_b64)?;
            let ct = encrypt_string_with_aad(&r.plaintext, &key, &r.aad, None)?;
            Ok(serde_json::json!({ "cipherString": ct }))
        }
        "decrypt_string_auto" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                cipher_string: String,
                key_b64: String,
                aad: Option<String>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let key = parse_sym_key(&r.key_b64)?;
            let pt = decrypt_string_auto(&r.cipher_string, &key, r.aad.as_deref())?;
            Ok(serde_json::json!({ "plaintext": pt }))
        }
        "protect_symmetric_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                target_key_b64: String,
                wrapping_key_b64: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let target = parse_sym_key(&r.target_key_b64)?;
            let wrapping = parse_sym_key(&r.wrapping_key_b64)?;
            let cs = protect_symmetric_key(&target, &wrapping, None)?;
            Ok(serde_json::json!({ "cipherString": cs }))
        }
        "unprotect_symmetric_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                encrypted_key: String,
                wrapping_key_b64: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let wrapping = parse_sym_key(&r.wrapping_key_b64)?;
            let target = unprotect_symmetric_key(&r.encrypted_key, &wrapping)?;
            Ok(serde_json::json!({ "symmetricKeyB64": B64_STD.encode(target.raw()) }))
        }
        "generate_totp" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                secret_or_uri: String,
                timestamp_ms: u64,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let res = generate_totp(&r.secret_or_uri, r.timestamp_ms)?;
            Ok(serde_json::json!({
                "code": res.code,
                "period": res.period,
                "remainingSeconds": res.remaining_seconds,
                "expiresAtMs": res.expires_at_ms
            }))
        }
        "generate_recovery_key" => {
            let (formatted, raw) = generate_recovery_key();
            Ok(serde_json::json!({
                "formatted": formatted,
                "rawB64": B64_STD.encode(raw),
            }))
        }
        "format_recovery_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                raw_b64: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let raw = B64_STD
                .decode(r.raw_b64)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            Ok(serde_json::json!({ "formatted": format_recovery_key(&raw)? }))
        }
        "protect_safe_key_with_passphrase" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                safe_key_b64: String,
                passphrase: String,
                config: KdfInput,
                is_passphrase: Option<bool>,
                for_new_account: Option<bool>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let safe_key = parse_sym_key(&r.safe_key_b64)?;
            let (salt_b64, encrypted) = protect_safe_key_with_passcode(
                &safe_key,
                &r.passphrase,
                &r.config.to_config()?,
                r.is_passphrase.unwrap_or(true),
                None,
                None,
                r.for_new_account.unwrap_or(true),
            )?;
            Ok(serde_json::json!({
                "saltB64": salt_b64,
                "encryptedSafeKey": encrypted,
            }))
        }
        "unprotect_safe_key_with_passphrase" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                encrypted_safe_key: String,
                passphrase: String,
                salt_b64: String,
                config: KdfInput,
                is_passphrase: Option<bool>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let safe_key = unprotect_safe_key_with_passcode(
                &r.encrypted_safe_key,
                &r.passphrase,
                &r.salt_b64,
                &r.config.to_config()?,
                r.is_passphrase.unwrap_or(true),
            )?;
            Ok(serde_json::json!({ "safeKeyB64": B64_STD.encode(safe_key.raw()) }))
        }
        "derive_safe_pin_verifier" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                secret: String,
                salt_b64: String,
                config: KdfInput,
                is_passphrase: Option<bool>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let (verifier_b64, verifier_hash_hex) = derive_safe_pin_verifier(
                &r.secret,
                &r.salt_b64,
                &r.config.to_config()?,
                r.is_passphrase.unwrap_or(true),
            )?;
            Ok(serde_json::json!({
                "verifierB64": verifier_b64,
                "verifierHashHex": verifier_hash_hex,
            }))
        }
        "protect_safe_key_with_recovery_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                safe_key_b64: String,
                recovery_key: String,
                iterations: Option<u32>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let safe_key = parse_sym_key(&r.safe_key_b64)?;
            let (salt_b64, encrypted) = protect_safe_key_with_recovery_key(
                &safe_key,
                &r.recovery_key,
                r.iterations.unwrap_or(100_000),
                None,
                None,
            )?;
            Ok(serde_json::json!({
                "saltB64": salt_b64,
                "encryptedSafeKey": encrypted,
            }))
        }
        "unprotect_safe_key_with_recovery_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                encrypted_safe_key: String,
                recovery_key: String,
                salt_b64: String,
                iterations: u32,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let safe_key = unprotect_safe_key_with_recovery_key(
                &r.encrypted_safe_key,
                &r.recovery_key,
                &r.salt_b64,
                r.iterations,
            )?;
            Ok(serde_json::json!({ "safeKeyB64": B64_STD.encode(safe_key.raw()) }))
        }
        "encrypt_safe_file_binary" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                plaintext_b64: String,
                file_key_b64: String,
                item_id: String,
                kind: Option<String>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let pt = B64_STD
                .decode(r.plaintext_b64)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let fk = parse_32_bytes(&r.file_key_b64)?;
            let kind = match r.kind.as_deref() {
                Some("thumb") => OvsfBlobKind::Thumb,
                _ => OvsfBlobKind::Blob,
            };
            let env = encrypt_safe_file_binary(&pt, &fk, &r.item_id, kind, None)?;
            Ok(serde_json::json!({ "envelopeB64": B64_STD.encode(env) }))
        }
        "decrypt_safe_file_binary" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                envelope_b64: String,
                file_key_b64: String,
                item_id: String,
                kind: Option<String>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let env = B64_STD
                .decode(r.envelope_b64)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let fk = parse_32_bytes(&r.file_key_b64)?;
            let kind = match r.kind.as_deref() {
                Some("thumb") => OvsfBlobKind::Thumb,
                _ => OvsfBlobKind::Blob,
            };
            let pt = decrypt_safe_file_binary(&env, &fk, &r.item_id, kind)?;
            Ok(serde_json::json!({ "plaintextB64": B64_STD.encode(pt) }))
        }
        "derive_vault_backup_key" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                user_key_b64: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let sym = parse_sym_key(&r.user_key_b64)?;
            let key = derive_vault_backup_key(&sym)?;
            Ok(serde_json::json!({
                "backupKeyB64": B64_STD.encode(key),
                "fingerprintHex": backup_key_fingerprint_hex(&key),
            }))
        }
        "encrypt_backup_payload" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                plaintext_b64: String,
                key_b64: String,
                user_id: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let pt = B64_STD
                .decode(r.plaintext_b64)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let key = parse_32_bytes(&r.key_b64)?;
            let env = encrypt_backup_payload(&pt, &key, &r.user_id, None)?;
            Ok(serde_json::json!({ "envelopeB64": B64_STD.encode(env) }))
        }
        "decrypt_backup_payload" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                envelope_b64: String,
                key_b64: String,
                user_id: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let env = B64_STD
                .decode(r.envelope_b64)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let key = parse_32_bytes(&r.key_b64)?;
            let pt = decrypt_backup_payload(&env, &key, &r.user_id)?;
            Ok(serde_json::json!({ "plaintextB64": B64_STD.encode(pt) }))
        }
        "create_passkey_credential" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                rp_id: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let c = create_passkey_credential(&r.rp_id)?;
            Ok(serde_json::json!({
                "credentialIdB64Url": c.credential_id_b64url,
                "keyValuePkcs8B64Url": c.key_value_pkcs8_b64url,
                "publicKeySpkiB64": B64_STD.encode(c.public_key_spki_der),
                "authenticatorDataB64": B64_STD.encode(c.authenticator_data),
                "attestationObjectB64": B64_STD.encode(c.attestation_object),
                "counter": c.counter,
            }))
        }
        "sign_passkey_assertion" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                pkcs8_b64_url: String,
                rp_id: String,
                client_data_hash_b64: String,
                current_counter: u32,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let hash = B64_STD
                .decode(r.client_data_hash_b64)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let s = sign_passkey_assertion(&r.pkcs8_b64_url, &r.rp_id, &hash, r.current_counter)?;
            Ok(serde_json::json!({
                "authenticatorDataB64": B64_STD.encode(s.authenticator_data),
                "signatureDerB64": B64_STD.encode(s.signature_der),
                "nextCounter": s.next_counter,
            }))
        }
        "detect_lookalike_domain" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                current_host: String,
                saved_domains: Vec<String>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let hit = detect_lookalike_domain(&r.current_host, &r.saved_domains);
            Ok(serde_json::json!({ "match": hit }))
        }
        "hibp_sha1_prefix_and_suffix" => {
            #[derive(Deserialize)]
            struct Req {
                password: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let (prefix5, suffix35) = hibp_sha1_prefix_and_suffix(&r.password);
            Ok(serde_json::json!({ "prefix5": prefix5, "suffix35": suffix35 }))
        }
        "classify_password_strength" => {
            #[derive(Deserialize)]
            struct Req {
                password: String,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            Ok(serde_json::json!({
                "entropyBits": estimate_password_entropy_bits(&r.password),
                "strength": classify_password_strength(&r.password),
            }))
        }
        "resolve_item_kind" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                cipher_type: u8,
                secure_note_type: Option<u8>,
                ov_kind_field: Option<String>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let kind = resolve_item_kind(
                r.cipher_type,
                r.secure_note_type,
                r.ov_kind_field.as_deref(),
            );
            Ok(serde_json::json!({ "kind": kind }))
        }
        "generate_eff_passphrase" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                word_count: Option<usize>,
                separator: Option<String>,
                capitalize: Option<bool>,
                include_number: Option<bool>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let out = generate_eff_passphrase(
                r.word_count.unwrap_or(5),
                r.separator.as_deref().unwrap_or("-"),
                r.capitalize.unwrap_or(true),
                r.include_number.unwrap_or(true),
            );
            Ok(serde_json::json!({ "passphrase": out }))
        }
        "generate_random_password" => {
            #[derive(Deserialize)]
            #[serde(rename_all = "camelCase")]
            struct Req {
                length: Option<usize>,
                upper: Option<bool>,
                lower: Option<bool>,
                digits: Option<bool>,
                symbols: Option<bool>,
                avoid_ambiguous: Option<bool>,
            }
            let r: Req = serde_json::from_value(val)
                .map_err(|e| CryptoError::InvalidInput(e.to_string()))?;
            let pw = generate_random_password(
                r.length.unwrap_or(16),
                r.upper.unwrap_or(true),
                r.lower.unwrap_or(true),
                r.digits.unwrap_or(true),
                r.symbols.unwrap_or(true),
                r.avoid_ambiguous.unwrap_or(false),
            )?;
            Ok(serde_json::json!({ "password": pw }))
        }
        _ => Err(CryptoError::InvalidInput(format!("Unknown FFI op: {op}"))),
    }
}

#[no_mangle]
pub extern "C" fn ov_core_call(op: *const c_char, payload_json: *const c_char) -> *mut c_char {
    let response = (|| -> CryptoResult<Value> {
        if op.is_null() {
            return Err(CryptoError::InvalidInput("Null op pointer".to_string()));
        }
        let op_str = unsafe { CStr::from_ptr(op) }
            .to_str()
            .map_err(|_| CryptoError::InvalidInput("Invalid UTF-8 op".to_string()))?;
        let payload_str = if payload_json.is_null() {
            "{}"
        } else {
            unsafe { CStr::from_ptr(payload_json) }
                .to_str()
                .map_err(|_| CryptoError::InvalidInput("Invalid UTF-8 payload".to_string()))?
        };
        dispatch_ffi(op_str, payload_str)
    })();

    let out = match response {
        Ok(data) => FfiResponse {
            ok: true,
            data: Some(data),
            error: None,
        },
        Err(err) => FfiResponse {
            ok: false,
            data: None,
            error: Some(err.to_string()),
        },
    };
    let json = serde_json::to_string(&out)
        .unwrap_or_else(|_| r#"{"ok":false,"error":"FFI serialization error"}"#.to_string());
    CString::new(json)
        .unwrap_or_else(|_| CString::new(r#"{"ok":false,"error":"NUL byte"}"#).expect("valid"))
        .into_raw()
}

#[no_mangle]
pub extern "C" fn ov_core_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            drop(CString::from_raw(ptr));
        }
    }
}
