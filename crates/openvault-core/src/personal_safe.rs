use aes_gcm::{
    aead::{Aead, KeyInit, Payload},
    Aes256Gcm, Nonce,
};
use argon2::{Algorithm, Argon2, Params, Version};
use base64::{engine::general_purpose::STANDARD as B64_STD, Engine as _};
use hmac::{Hmac, Mac};
use pbkdf2::pbkdf2_hmac;
use sha2::{Digest, Sha256};
use zeroize::Zeroize;

use crate::cipher_string::{protect_symmetric_key, unprotect_symmetric_key};
use crate::error::{CryptoError, CryptoResult};
use crate::kdf::{
    random_bytes, stretch_master_key, validate_kdf_config, KdfConfig, KdfType, SymmetricKey,
};

pub const SAFE_MAX_FILE_BYTES: usize = 5 * 1024 * 1024;
pub const SAFE_MAX_THUMB_BYTES: usize = 128 * 1024;
pub const OVSF_MAGIC: &[u8; 4] = b"OVSF";
pub const OVSF_VERSION: u8 = 1;
pub const OVSF_SUITE_AES256_GCM: u8 = 1;
pub const OVSF_HEADER_BYTES: usize = 18;
pub const OVSF_IV_BYTES: usize = 12;
pub const OVSF_TAG_BYTES: usize = 16;
pub const OVSF_OVERHEAD_BYTES: usize = OVSF_HEADER_BYTES + OVSF_TAG_BYTES;

pub const SAFE_RECOVERY_KEY_BYTES: usize = 20;
pub const DEFAULT_RECOVERY_KDF_ITERATIONS: u32 = 100_000;
pub const SAFE_PASSPHRASE_MIN_LENGTH: usize = 8;
pub const SAFE_PASSPHRASE_MAX_LENGTH: usize = 128;
pub const SAFE_PIN_VERIFIER_DOMAIN: &[u8] = b"OV-SAFE-PIN-VERIFIER-v1";

const CROCKFORD_ALPHABET: &[u8] = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OvsfBlobKind {
    Blob,
    Thumb,
}

pub fn encode_crockford_base32(bytes: &[u8]) -> CryptoResult<String> {
    if bytes.is_empty() {
        return Err(CryptoError::InvalidRecoveryKey(
            "Cannot encode empty buffer".to_string(),
        ));
    }
    let mut bits: u32 = 0;
    let mut value: u32 = 0;
    let mut out = String::new();
    for &b in bytes {
        value = (value << 8) | (b as u32);
        bits += 8;
        while bits >= 5 {
            bits -= 5;
            out.push(CROCKFORD_ALPHABET[((value >> bits) & 0x1f) as usize] as char);
        }
    }
    if bits > 0 {
        out.push(CROCKFORD_ALPHABET[((value << (5 - bits)) & 0x1f) as usize] as char);
    }
    Ok(out)
}

pub fn decode_crockford_base32(input: &str) -> CryptoResult<Vec<u8>> {
    let normalized: String = input
        .trim()
        .to_uppercase()
        .chars()
        .filter(|&c| !c.is_whitespace() && c != '-')
        .map(|c| match c {
            'I' | 'L' => '1',
            'O' => '0',
            _ => c,
        })
        .collect();
    if normalized.is_empty() {
        return Err(CryptoError::InvalidRecoveryKey(
            "Recovery key cannot be empty".to_string(),
        ));
    }
    let mut bits: u32 = 0;
    let mut value: u32 = 0;
    let mut out = Vec::new();
    for ch in normalized.bytes() {
        let idx = CROCKFORD_ALPHABET
            .iter()
            .position(|&c| c == ch)
            .ok_or_else(|| {
                CryptoError::InvalidRecoveryKey(format!(
                    "Invalid recovery key character: {}",
                    ch as char
                ))
            })? as u32;
        value = (value << 5) | idx;
        bits += 5;
        if bits >= 8 {
            bits -= 8;
            out.push(((value >> bits) & 0xff) as u8);
        }
    }
    Ok(out)
}

pub fn format_recovery_key(raw_bytes: &[u8]) -> CryptoResult<String> {
    if raw_bytes.len() != SAFE_RECOVERY_KEY_BYTES {
        return Err(CryptoError::InvalidRecoveryKey(format!(
            "Recovery key must be {SAFE_RECOVERY_KEY_BYTES} bytes"
        )));
    }
    let encoded = encode_crockford_base32(raw_bytes)?;
    let groups: Vec<&str> = encoded
        .as_bytes()
        .chunks(4)
        .map(|c| std::str::from_utf8(c).expect("ascii"))
        .collect();
    Ok(format!("OVRK-{}", groups.join("-")))
}

pub fn generate_recovery_key() -> (String, Vec<u8>) {
    let raw = random_bytes(SAFE_RECOVERY_KEY_BYTES);
    let formatted = format_recovery_key(&raw).expect("20 bytes");
    (formatted, raw)
}

pub fn parse_recovery_key(input: &str) -> CryptoResult<Vec<u8>> {
    let mut cleaned: String = input
        .trim()
        .to_uppercase()
        .chars()
        .filter(|&c| !c.is_whitespace() && c != '-')
        .collect();
    if let Some(stripped) = cleaned.strip_prefix("OVRK") {
        cleaned = stripped.to_string();
    }
    if cleaned.len() != 32 {
        return Err(CryptoError::InvalidRecoveryKey(
            "Recovery key must contain 32 Crockford Base32 characters".to_string(),
        ));
    }
    let decoded = decode_crockford_base32(&cleaned)?;
    if decoded.len() != SAFE_RECOVERY_KEY_BYTES {
        return Err(CryptoError::InvalidRecoveryKey(
            "Decoded recovery key length mismatch".to_string(),
        ));
    }
    Ok(decoded)
}

pub fn validate_safe_pin(pin: &str) -> CryptoResult<()> {
    if pin.len() != 6 || !pin.bytes().all(|b| b.is_ascii_digit()) {
        return Err(CryptoError::InvalidInput(
            "Vault+ PIN must be exactly 6 numeric digits".to_string(),
        ));
    }
    Ok(())
}

pub fn validate_safe_passphrase(passphrase: &str) -> CryptoResult<()> {
    let char_len = passphrase.chars().count();
    if char_len < SAFE_PASSPHRASE_MIN_LENGTH || char_len > SAFE_PASSPHRASE_MAX_LENGTH {
        return Err(CryptoError::InvalidInput(format!(
            "Vault+ passphrase must be {SAFE_PASSPHRASE_MIN_LENGTH}..={SAFE_PASSPHRASE_MAX_LENGTH} characters"
        )));
    }
    Ok(())
}

fn derive_safe_wrapping_key(
    secret: &str,
    salt: &[u8],
    kdf_config: &KdfConfig,
    is_passphrase: bool,
    for_new_account: bool,
) -> CryptoResult<SymmetricKey> {
    if is_passphrase {
        validate_safe_passphrase(secret)?;
    } else {
        validate_safe_pin(secret)?;
    }
    validate_kdf_config(kdf_config, for_new_account)?;
    if salt.len() != 16 {
        return Err(CryptoError::InvalidInput(format!(
            "Passcode salt must be 16 bytes, got {}",
            salt.len()
        )));
    }

    let mut secret_bytes = secret.as_bytes().to_vec();
    let mut derived = [0u8; 32];
    let res = match kdf_config.kdf {
        KdfType::Argon2id => {
            let mem = kdf_config.kdf_memory.unwrap_or(64) * 1024;
            let par = kdf_config.kdf_parallelism.unwrap_or(4);
            let params = Params::new(mem, kdf_config.kdf_iterations, par, Some(32))
                .map_err(|e| CryptoError::InvalidKdfConfig(format!("Argon2id params: {e}")))?;
            Argon2::new(Algorithm::Argon2id, Version::V0x13, params)
                .hash_password_into(&secret_bytes, salt, &mut derived)
                .map_err(|e| CryptoError::InvalidKdfConfig(format!("Argon2id failed: {e}")))?;
            Ok(())
        }
        KdfType::Pbkdf2Sha256 => {
            pbkdf2_hmac::<Sha256>(&secret_bytes, salt, kdf_config.kdf_iterations, &mut derived);
            Ok(())
        }
    };
    secret_bytes.zeroize();
    res?;
    let key = stretch_master_key(&derived);
    derived.zeroize();
    key
}

pub fn protect_safe_key_with_passcode(
    safe_key: &SymmetricKey,
    secret: &str,
    kdf_config: &KdfConfig,
    is_passphrase: bool,
    explicit_salt: Option<&[u8]>,
    explicit_iv: Option<&[u8]>,
    for_new_account: bool,
) -> CryptoResult<(String, String)> {
    let salt = match explicit_salt {
        Some(s) => s.to_vec(),
        None => random_bytes(16),
    };
    let wrapping_key =
        derive_safe_wrapping_key(secret, &salt, kdf_config, is_passphrase, for_new_account)?;
    let encrypted = protect_symmetric_key(safe_key, &wrapping_key, explicit_iv)?;
    Ok((B64_STD.encode(salt), encrypted))
}

pub fn unprotect_safe_key_with_passcode(
    encrypted_safe_key: &str,
    secret: &str,
    salt_b64: &str,
    kdf_config: &KdfConfig,
    is_passphrase: bool,
) -> CryptoResult<SymmetricKey> {
    let salt = B64_STD
        .decode(salt_b64.trim())
        .map_err(|e| CryptoError::InvalidInput(format!("Invalid salt Base64: {e}")))?;
    let wrapping_key = derive_safe_wrapping_key(secret, &salt, kdf_config, is_passphrase, false)?;
    unprotect_symmetric_key(encrypted_safe_key, &wrapping_key)
}

pub fn derive_safe_pin_verifier(
    secret: &str,
    salt_b64: &str,
    kdf_config: &KdfConfig,
    is_passphrase: bool,
) -> CryptoResult<(String, String)> {
    let salt = B64_STD
        .decode(salt_b64.trim())
        .map_err(|e| CryptoError::InvalidInput(format!("Invalid salt Base64: {e}")))?;
    let wrapping_key = derive_safe_wrapping_key(secret, &salt, kdf_config, is_passphrase, false)?;
    let mut mac = <Hmac<Sha256> as Mac>::new_from_slice(&wrapping_key.mac_key).expect("32B key");
    mac.update(SAFE_PIN_VERIFIER_DOMAIN);
    let verifier_bytes = mac.finalize().into_bytes();
    let verifier_b64 = B64_STD.encode(verifier_bytes);
    let verifier_hash_hex = hex::encode(Sha256::digest(verifier_b64.as_bytes()));
    Ok((verifier_b64, verifier_hash_hex))
}

fn derive_recovery_wrapping_key(
    recovery_key_str_or_raw: Result<&str, &[u8]>,
    salt: &[u8],
    iterations: u32,
) -> CryptoResult<SymmetricKey> {
    if salt.len() != 16 {
        return Err(CryptoError::InvalidInput(format!(
            "Recovery salt must be 16 bytes, got {}",
            salt.len()
        )));
    }
    if iterations < 1_000 {
        return Err(CryptoError::InvalidInput(format!(
            "Invalid recovery KDF iterations: {iterations}"
        )));
    }
    let mut raw = match recovery_key_str_or_raw {
        Ok(s) => parse_recovery_key(s)?,
        Err(b) => b.to_vec(),
    };
    if raw.len() != SAFE_RECOVERY_KEY_BYTES {
        raw.zeroize();
        return Err(CryptoError::InvalidRecoveryKey(format!(
            "Recovery key must be {SAFE_RECOVERY_KEY_BYTES} bytes"
        )));
    }
    let mut derived = [0u8; 32];
    pbkdf2_hmac::<Sha256>(&raw, salt, iterations, &mut derived);
    raw.zeroize();
    let key = stretch_master_key(&derived);
    derived.zeroize();
    key
}

pub fn protect_safe_key_with_recovery_key(
    safe_key: &SymmetricKey,
    recovery_key: &str,
    iterations: u32,
    explicit_salt: Option<&[u8]>,
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<(String, String)> {
    let salt = match explicit_salt {
        Some(s) => s.to_vec(),
        None => random_bytes(16),
    };
    let wrapping_key = derive_recovery_wrapping_key(Ok(recovery_key), &salt, iterations)?;
    let encrypted = protect_symmetric_key(safe_key, &wrapping_key, explicit_iv)?;
    Ok((B64_STD.encode(salt), encrypted))
}

pub fn unprotect_safe_key_with_recovery_key(
    encrypted_safe_key: &str,
    recovery_key: &str,
    salt_b64: &str,
    iterations: u32,
) -> CryptoResult<SymmetricKey> {
    let salt = B64_STD
        .decode(salt_b64.trim())
        .map_err(|e| CryptoError::InvalidInput(format!("Invalid salt Base64: {e}")))?;
    let wrapping_key = derive_recovery_wrapping_key(Ok(recovery_key), &salt, iterations)?;
    unprotect_symmetric_key(encrypted_safe_key, &wrapping_key)
}

pub fn build_ovsf_aad(item_id: &str, kind: OvsfBlobKind) -> CryptoResult<Vec<u8>> {
    let clean = item_id.trim();
    if clean.is_empty() {
        return Err(CryptoError::InvalidInput(
            "itemId is required for OVSF AAD binding".to_string(),
        ));
    }
    Ok(match kind {
        OvsfBlobKind::Blob => format!("OVSF:v1:{clean}").into_bytes(),
        OvsfBlobKind::Thumb => format!("OVSF:v1:thumb:{clean}").into_bytes(),
    })
}

pub fn encrypt_safe_file_binary(
    plaintext: &[u8],
    file_key: &[u8; 32],
    item_id: &str,
    kind: OvsfBlobKind,
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<Vec<u8>> {
    let max_plain = match kind {
        OvsfBlobKind::Thumb => SAFE_MAX_THUMB_BYTES,
        OvsfBlobKind::Blob => SAFE_MAX_FILE_BYTES,
    };
    if plaintext.len() > max_plain {
        return Err(CryptoError::InvalidInput(format!(
            "File exceeds maximum allowed size ({max_plain} bytes)"
        )));
    }
    let iv_vec = match explicit_iv {
        Some(v) => {
            if v.len() != OVSF_IV_BYTES {
                return Err(CryptoError::InvalidInput(
                    "OVSF IV must be 12 bytes".to_string(),
                ));
            }
            v.to_vec()
        }
        None => random_bytes(OVSF_IV_BYTES),
    };
    let aad = build_ovsf_aad(item_id, kind)?;
    let cipher = Aes256Gcm::new_from_slice(file_key)
        .map_err(|e| CryptoError::InvalidInput(format!("AES-GCM key: {e}")))?;
    let nonce = Nonce::from_slice(&iv_vec);
    let ct_and_tag = cipher
        .encrypt(
            nonce,
            Payload {
                msg: plaintext,
                aad: &aad,
            },
        )
        .map_err(|_| CryptoError::InvalidInput("AES-GCM encryption failed".to_string()))?;

    let mut out = Vec::with_capacity(OVSF_HEADER_BYTES + ct_and_tag.len());
    out.extend_from_slice(OVSF_MAGIC);
    out.push(OVSF_VERSION);
    out.push(OVSF_SUITE_AES256_GCM);
    out.extend_from_slice(&iv_vec);
    out.extend_from_slice(&ct_and_tag);
    Ok(out)
}

pub fn decrypt_safe_file_binary(
    envelope: &[u8],
    file_key: &[u8; 32],
    item_id: &str,
    kind: OvsfBlobKind,
) -> CryptoResult<Vec<u8>> {
    if envelope.len() < OVSF_OVERHEAD_BYTES {
        return Err(CryptoError::InvalidEnvelope(format!(
            "OVSF envelope too short: {} bytes",
            envelope.len()
        )));
    }
    if &envelope[..4] != OVSF_MAGIC {
        return Err(CryptoError::InvalidEnvelope(
            "Invalid OVSF magic header".to_string(),
        ));
    }
    if envelope[4] != OVSF_VERSION {
        return Err(CryptoError::InvalidEnvelope(format!(
            "Unsupported OVSF version: {}",
            envelope[4]
        )));
    }
    if envelope[5] != OVSF_SUITE_AES256_GCM {
        return Err(CryptoError::InvalidEnvelope(format!(
            "Unsupported OVSF suite: {}",
            envelope[5]
        )));
    }
    let iv = &envelope[6..OVSF_HEADER_BYTES];
    let ct_and_tag = &envelope[OVSF_HEADER_BYTES..];
    let aad = build_ovsf_aad(item_id, kind)?;
    let cipher = Aes256Gcm::new_from_slice(file_key)
        .map_err(|e| CryptoError::InvalidInput(format!("AES-GCM key: {e}")))?;
    cipher
        .decrypt(
            Nonce::from_slice(iv),
            Payload {
                msg: ct_and_tag,
                aad: &aad,
            },
        )
        .map_err(|_| CryptoError::MacVerificationFailed)
}
