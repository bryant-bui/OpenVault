use aes_gcm::{
    aead::{Aead, KeyInit, Payload},
    Aes256Gcm, Nonce,
};
use sha2::{Digest, Sha256};

use crate::error::{CryptoError, CryptoResult};
use crate::kdf::{hkdf_expand_sha256, random_bytes, SymmetricKey};

pub const BACKUP_ENVELOPE_MAGIC: &[u8; 4] = b"OVBK";
pub const BACKUP_ENVELOPE_VERSION: u8 = 1;
pub const BACKUP_ENVELOPE_SUITE_AES256_GCM: u8 = 1;
pub const BACKUP_ENVELOPE_HEADER_BYTES: usize = 18;
pub const BACKUP_ENVELOPE_IV_BYTES: usize = 12;
pub const BACKUP_ENVELOPE_TAG_BYTES: usize = 16;
pub const BACKUP_ENVELOPE_OVERHEAD_BYTES: usize =
    BACKUP_ENVELOPE_HEADER_BYTES + BACKUP_ENVELOPE_TAG_BYTES;
pub const BACKUP_VAULT_KEY_HKDF_INFO: &[u8] = b"OVBK:v1:user-key";
pub const MAX_BACKUP_PLAINTEXT_BYTES: usize = 25 * 1024 * 1024;
pub const BACKUP_KEY_BYTES: usize = 32;

pub fn derive_vault_backup_key(user_key: &SymmetricKey) -> CryptoResult<[u8; 32]> {
    let vec = hkdf_expand_sha256(&user_key.enc_key, BACKUP_VAULT_KEY_HKDF_INFO, BACKUP_KEY_BYTES)?;
    let mut key = [0u8; 32];
    key.copy_from_slice(&vec);
    Ok(key)
}

pub fn backup_key_fingerprint_hex(key: &[u8; 32]) -> String {
    hex::encode(Sha256::digest(key))
}

pub fn build_backup_envelope_aad(user_id: &str) -> CryptoResult<Vec<u8>> {
    let clean = user_id.trim();
    if clean.is_empty() {
        return Err(CryptoError::InvalidInput(
            "userId is required for backup envelope AAD binding".to_string(),
        ));
    }
    Ok(format!("OVBK:v1:{clean}").into_bytes())
}

pub fn encrypt_backup_payload(
    plaintext: &[u8],
    key: &[u8; 32],
    user_id: &str,
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<Vec<u8>> {
    if plaintext.len() > MAX_BACKUP_PLAINTEXT_BYTES {
        return Err(CryptoError::InvalidInput(format!(
            "Backup payload exceeds maximum allowed size ({MAX_BACKUP_PLAINTEXT_BYTES} bytes)"
        )));
    }
    let iv_vec = match explicit_iv {
        Some(v) => {
            if v.len() != BACKUP_ENVELOPE_IV_BYTES {
                return Err(CryptoError::InvalidInput(
                    "Backup envelope IV must be 12 bytes".to_string(),
                ));
            }
            v.to_vec()
        }
        None => random_bytes(BACKUP_ENVELOPE_IV_BYTES),
    };
    let aad = build_backup_envelope_aad(user_id)?;
    let cipher = Aes256Gcm::new_from_slice(key)
        .map_err(|e| CryptoError::InvalidInput(format!("AES-GCM key: {e}")))?;
    let ct_and_tag = cipher
        .encrypt(
            Nonce::from_slice(&iv_vec),
            Payload {
                msg: plaintext,
                aad: &aad,
            },
        )
        .map_err(|_| CryptoError::InvalidInput("Backup AES-GCM encryption failed".to_string()))?;

    let mut out = Vec::with_capacity(BACKUP_ENVELOPE_HEADER_BYTES + ct_and_tag.len());
    out.extend_from_slice(BACKUP_ENVELOPE_MAGIC);
    out.push(BACKUP_ENVELOPE_VERSION);
    out.push(BACKUP_ENVELOPE_SUITE_AES256_GCM);
    out.extend_from_slice(&iv_vec);
    out.extend_from_slice(&ct_and_tag);
    Ok(out)
}

pub fn decrypt_backup_payload(
    envelope: &[u8],
    key: &[u8; 32],
    user_id: &str,
) -> CryptoResult<Vec<u8>> {
    if envelope.len() < BACKUP_ENVELOPE_OVERHEAD_BYTES {
        return Err(CryptoError::InvalidEnvelope(format!(
            "Backup envelope too short: {} bytes",
            envelope.len()
        )));
    }
    if &envelope[..4] != BACKUP_ENVELOPE_MAGIC {
        return Err(CryptoError::InvalidEnvelope(
            "Invalid backup envelope magic header".to_string(),
        ));
    }
    if envelope[4] != BACKUP_ENVELOPE_VERSION {
        return Err(CryptoError::InvalidEnvelope(format!(
            "Unsupported backup envelope version: {}",
            envelope[4]
        )));
    }
    if envelope[5] != BACKUP_ENVELOPE_SUITE_AES256_GCM {
        return Err(CryptoError::InvalidEnvelope(format!(
            "Unsupported backup envelope suite: {}",
            envelope[5]
        )));
    }
    let iv = &envelope[6..BACKUP_ENVELOPE_HEADER_BYTES];
    let ct_and_tag = &envelope[BACKUP_ENVELOPE_HEADER_BYTES..];
    let aad = build_backup_envelope_aad(user_id)?;
    let cipher = Aes256Gcm::new_from_slice(key)
        .map_err(|e| CryptoError::InvalidInput(format!("AES-GCM key: {e}")))?;
    cipher
        .decrypt(
            Nonce::from_slice(iv),
            Payload {
                msg: ct_and_tag,
                aad: &aad,
            },
        )
        .map_err(|_| {
            CryptoError::InvalidEnvelope(
                "Backup envelope authentication failed (wrong key, wrong user, or tampered data)"
                    .to_string(),
            )
        })
}
