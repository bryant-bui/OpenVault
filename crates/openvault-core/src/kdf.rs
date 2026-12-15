use argon2::{Algorithm, Argon2, Params, Version};
use base64::{engine::general_purpose::STANDARD as B64_STD, Engine as _};
use hmac::{Hmac, Mac};
use pbkdf2::pbkdf2_hmac;
use rand::{rngs::OsRng, RngCore};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use zeroize::{Zeroize, ZeroizeOnDrop};

use crate::error::{CryptoError, CryptoResult};

pub const MIN_PBKDF2_ITERATIONS_LEGACY: u32 = 100_000;
pub const MIN_PBKDF2_ITERATIONS_NEW_ACCOUNT: u32 = 600_000;
pub const MAX_PBKDF2_ITERATIONS: u32 = 2_000_000;
pub const MIN_ARGON2ID_TIME_LEGACY: u32 = 1;
pub const MIN_ARGON2ID_MEMORY_MIB_LEGACY: u32 = 15;
pub const MIN_ARGON2ID_TIME_NEW_ACCOUNT: u32 = 2;
pub const MIN_ARGON2ID_MEMORY_MIB_NEW_ACCOUNT: u32 = 32;
pub const MAX_ARGON2ID_TIME: u32 = 10;
pub const MAX_ARGON2ID_MEMORY_MIB: u32 = 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[repr(u8)]
pub enum KdfType {
    Pbkdf2Sha256 = 0,
    Argon2id = 1,
}

impl KdfType {
    pub fn from_u8(v: u8) -> CryptoResult<Self> {
        match v {
            0 => Ok(Self::Pbkdf2Sha256),
            1 => Ok(Self::Argon2id),
            _ => Err(CryptoError::InvalidKdfConfig(format!(
                "Unsupported KDF type: {v}"
            ))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct KdfConfig {
    pub kdf: KdfType,
    pub kdf_iterations: u32,
    pub kdf_memory: Option<u32>,
    pub kdf_parallelism: Option<u32>,
}

impl Default for KdfConfig {
    fn default() -> Self {
        Self {
            kdf: KdfType::Argon2id,
            kdf_iterations: 3,
            kdf_memory: Some(64),
            kdf_parallelism: Some(4),
        }
    }
}

#[derive(Clone, Zeroize, ZeroizeOnDrop)]
pub struct SymmetricKey {
    pub enc_key: [u8; 32],
    pub mac_key: [u8; 32],
}

impl SymmetricKey {
    pub fn from_raw(raw: &[u8]) -> CryptoResult<Self> {
        if raw.len() != 64 {
            return Err(CryptoError::InvalidInput(format!(
                "Symmetric key must be 64 bytes, got {}",
                raw.len()
            )));
        }
        let mut enc_key = [0u8; 32];
        let mut mac_key = [0u8; 32];
        enc_key.copy_from_slice(&raw[..32]);
        mac_key.copy_from_slice(&raw[32..]);
        Ok(Self { enc_key, mac_key })
    }

    pub fn from_parts(enc_key: [u8; 32], mac_key: [u8; 32]) -> Self {
        Self { enc_key, mac_key }
    }

    pub fn raw(&self) -> [u8; 64] {
        let mut out = [0u8; 64];
        out[..32].copy_from_slice(&self.enc_key);
        out[32..].copy_from_slice(&self.mac_key);
        out
    }
}

pub fn normalize_email(email: &str) -> String {
    email.trim().to_lowercase()
}

pub fn random_bytes(len: usize) -> Vec<u8> {
    let mut buf = vec![0u8; len];
    OsRng.fill_bytes(&mut buf);
    buf
}

pub fn generate_user_symmetric_key() -> SymmetricKey {
    let mut raw = [0u8; 64];
    OsRng.fill_bytes(&mut raw);
    let key = SymmetricKey::from_raw(&raw).expect("64 bytes");
    raw.zeroize();
    key
}

pub fn validate_kdf_config(config: &KdfConfig, for_new_account: bool) -> CryptoResult<()> {
    match config.kdf {
        KdfType::Pbkdf2Sha256 => {
            let min = if for_new_account {
                MIN_PBKDF2_ITERATIONS_NEW_ACCOUNT
            } else {
                MIN_PBKDF2_ITERATIONS_LEGACY
            };
            if config.kdf_iterations < min || config.kdf_iterations > MAX_PBKDF2_ITERATIONS {
                return Err(CryptoError::InvalidKdfConfig(format!(
                    "Invalid PBKDF2 iterations: {} (expected {}..={})",
                    config.kdf_iterations, min, MAX_PBKDF2_ITERATIONS
                )));
            }
            Ok(())
        }
        KdfType::Argon2id => {
            let iterations = config.kdf_iterations;
            let memory = config.kdf_memory.unwrap_or(64);
            let parallelism = config.kdf_parallelism.unwrap_or(4);
            let min_time = if for_new_account {
                MIN_ARGON2ID_TIME_NEW_ACCOUNT
            } else {
                MIN_ARGON2ID_TIME_LEGACY
            };
            let min_mem = if for_new_account {
                MIN_ARGON2ID_MEMORY_MIB_NEW_ACCOUNT
            } else {
                MIN_ARGON2ID_MEMORY_MIB_LEGACY
            };
            if iterations < min_time || iterations > MAX_ARGON2ID_TIME {
                return Err(CryptoError::InvalidKdfConfig(format!(
                    "Invalid Argon2id iterations: {iterations} (expected {min_time}..={MAX_ARGON2ID_TIME})"
                )));
            }
            if memory < min_mem || memory > MAX_ARGON2ID_MEMORY_MIB {
                return Err(CryptoError::InvalidKdfConfig(format!(
                    "Invalid Argon2id memory: {memory} MiB (expected {min_mem}..={MAX_ARGON2ID_MEMORY_MIB})"
                )));
            }
            if parallelism < 1 || parallelism > 16 {
                return Err(CryptoError::InvalidKdfConfig(format!(
                    "Invalid Argon2id parallelism: {parallelism} (expected 1..=16)"
                )));
            }
            Ok(())
        }
    }
}

pub fn validate_kdf_salt_b64(salt_b64: &str) -> CryptoResult<Vec<u8>> {
    let salt = B64_STD
        .decode(salt_b64.trim())
        .map_err(|e| CryptoError::InvalidInput(format!("Invalid KDF salt Base64: {e}")))?;
    if salt.len() != 16 && salt.len() != 32 {
        return Err(CryptoError::InvalidInput(format!(
            "KDF salt must be 16 or 32 bytes, got {}",
            salt.len()
        )));
    }
    Ok(salt)
}

pub fn derive_master_key(
    master_password: &str,
    email: &str,
    config: &KdfConfig,
    salt_override: Option<&[u8]>,
) -> CryptoResult<[u8; 32]> {
    validate_kdf_config(config, false)?;
    let normalized = normalize_email(email);
    let mut password_bytes = master_password.as_bytes().to_vec();
    let mut out = [0u8; 32];

    let res = match config.kdf {
        KdfType::Pbkdf2Sha256 => {
            let salt = salt_override.unwrap_or_else(|| normalized.as_bytes());
            pbkdf2_hmac::<Sha256>(&password_bytes, salt, config.kdf_iterations, &mut out);
            Ok(out)
        }
        KdfType::Argon2id => {
            let email_digest = Sha256::digest(normalized.as_bytes());
            let salt = salt_override.unwrap_or(email_digest.as_slice());
            let memory_kib = config.kdf_memory.unwrap_or(64) * 1024;
            let parallelism = config.kdf_parallelism.unwrap_or(4);
            let params = Params::new(memory_kib, config.kdf_iterations, parallelism, Some(32))
                .map_err(|e| CryptoError::InvalidKdfConfig(format!("Argon2id params: {e}")))?;
            let argon2 = Argon2::new(Algorithm::Argon2id, Version::V0x13, params);
            argon2
                .hash_password_into(&password_bytes, salt, &mut out)
                .map_err(|e| CryptoError::InvalidKdfConfig(format!("Argon2id failed: {e}")))?;
            Ok(out)
        }
    };

    password_bytes.zeroize();
    res
}

pub fn derive_master_key_with_random_salt(
    master_password: &str,
    salt_b64: &str,
    config: &KdfConfig,
) -> CryptoResult<[u8; 32]> {
    let salt = validate_kdf_salt_b64(salt_b64)?;
    derive_master_key(master_password, "", config, Some(&salt))
}

pub fn derive_master_password_hash(
    master_key: &[u8; 32],
    master_password: &str,
    iterations: u32,
) -> CryptoResult<String> {
    if iterations != 1 && iterations != 2 {
        return Err(CryptoError::InvalidInput(
            "Master password hash iterations must be 1 or 2".to_string(),
        ));
    }
    let mut password_bytes = master_password.as_bytes().to_vec();
    let mut out = [0u8; 32];
    pbkdf2_hmac::<Sha256>(master_key, &password_bytes, iterations, &mut out);
    password_bytes.zeroize();
    let b64 = B64_STD.encode(out);
    out.zeroize();
    Ok(b64)
}

pub fn hkdf_expand_sha256(
    prk: &[u8],
    info: &[u8],
    output_len: usize,
) -> CryptoResult<Vec<u8>> {
    if output_len == 0 || output_len > 255 * 32 {
        return Err(CryptoError::InvalidInput(
            "Invalid HKDF-Expand output length".to_string(),
        ));
    }
    let blocks = (output_len + 31) / 32;
    let mut okm = Vec::with_capacity(blocks * 32);
    let mut prev: Vec<u8> = Vec::new();
    for i in 1..=blocks {
        let mut mac = <Hmac<Sha256> as Mac>::new_from_slice(prk)
            .map_err(|e| CryptoError::InvalidInput(format!("HMAC key error: {e}")))?;
        mac.update(&prev);
        mac.update(info);
        mac.update(&[i as u8]);
        let block = mac.finalize().into_bytes();
        okm.extend_from_slice(&block);
        prev = block.to_vec();
    }
    okm.truncate(output_len);
    prev.zeroize();
    Ok(okm)
}

pub fn stretch_master_key(master_key: &[u8; 32]) -> CryptoResult<SymmetricKey> {
    let enc_vec = hkdf_expand_sha256(master_key, b"enc", 32)?;
    let mac_vec = hkdf_expand_sha256(master_key, b"mac", 32)?;
    let mut enc_key = [0u8; 32];
    let mut mac_key = [0u8; 32];
    enc_key.copy_from_slice(&enc_vec);
    mac_key.copy_from_slice(&mac_vec);
    Ok(SymmetricKey { enc_key, mac_key })
}
