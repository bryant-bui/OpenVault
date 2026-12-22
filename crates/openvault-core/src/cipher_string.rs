use aes::Aes256;
use base64::{engine::general_purpose::STANDARD as B64_STD, Engine as _};
use cipher::{block_padding::Pkcs7, BlockDecryptMut, BlockEncryptMut, KeyIvInit};
use hmac::{Hmac, Mac};
use sha2::Sha256;
use subtle::ConstantTimeEq;
use zeroize::Zeroize;

use crate::error::{CryptoError, CryptoResult};
use crate::kdf::{random_bytes, SymmetricKey};

type Aes256CbcEnc = cbc::Encryptor<Aes256>;
type Aes256CbcDec = cbc::Decryptor<Aes256>;

pub const ENCRYPTION_TYPE_2: u8 = 2;
pub const ENCRYPTION_TYPE_7_AAD: u8 = 7;
pub const AAD_MAC_DOMAIN: &[u8] = b"OV-CipherString-AAD-v1";

pub fn build_cipher_aad(cipher_id: &str, field_name: &str) -> CryptoResult<String> {
    let id = cipher_id.trim();
    let field = field_name.trim();
    if id.is_empty() || field.is_empty() {
        return Err(CryptoError::InvalidInput(
            "cipherId and fieldName must be non-empty".to_string(),
        ));
    }
    if id.contains(':') || field.contains(':') {
        return Err(CryptoError::InvalidInput(
            "cipherId and fieldName must not contain ':'".to_string(),
        ));
    }
    Ok(format!("{id}:{field}"))
}

fn compute_hmac_sha256(mac_key: &[u8; 32], parts: &[&[u8]]) -> [u8; 32] {
    let mut mac = <Hmac<Sha256> as Mac>::new_from_slice(mac_key).expect("32B key");
    for part in parts {
        mac.update(part);
    }
    let out = mac.finalize().into_bytes();
    let mut arr = [0u8; 32];
    arr.copy_from_slice(&out);
    arr
}

fn aes_cbc_encrypt(enc_key: &[u8; 32], iv: &[u8; 16], plaintext: &[u8]) -> CryptoResult<Vec<u8>> {
    let mut buf = vec![0u8; plaintext.len() + 16];
    buf[..plaintext.len()].copy_from_slice(plaintext);
    let cipher = Aes256CbcEnc::new_from_slices(enc_key, iv)
        .map_err(|e| CryptoError::InvalidInput(format!("AES-CBC init: {e}")))?;
    let ct = cipher
        .encrypt_padded_mut::<Pkcs7>(&mut buf, plaintext.len())
        .map_err(|e| CryptoError::InvalidInput(format!("AES-CBC encrypt: {e}")))?;
    Ok(ct.to_vec())
}

fn aes_cbc_decrypt(enc_key: &[u8; 32], iv: &[u8; 16], ciphertext: &[u8]) -> CryptoResult<Vec<u8>> {
    let mut buf = ciphertext.to_vec();
    let cipher = Aes256CbcDec::new_from_slices(enc_key, iv)
        .map_err(|e| CryptoError::DecryptionFailed(format!("AES-CBC init: {e}")))?;
    let pt = cipher
        .decrypt_padded_mut::<Pkcs7>(&mut buf)
        .map_err(|_| CryptoError::DecryptionFailed("PKCS#7 padding invalid".to_string()))?;
    let out = pt.to_vec();
    buf.zeroize();
    Ok(out)
}

fn parse_cipher_string(cipher_string: &str, expected_type: u8) -> CryptoResult<(Vec<u8>, Vec<u8>, Vec<u8>)> {
    let expected_prefix = format!("{expected_type}.");
    if !cipher_string.starts_with(&expected_prefix) {
        return Err(CryptoError::InvalidCipherString(format!(
            "Expected '{expected_prefix}' CipherString"
        )));
    }
    let body = &cipher_string[expected_prefix.len()..];
    let parts: Vec<&str> = body.split('|').collect();
    if parts.len() != 3 {
        return Err(CryptoError::InvalidCipherString(
            "CipherString must have 3 segments".to_string(),
        ));
    }
    let iv = B64_STD
        .decode(parts[0])
        .map_err(|_| CryptoError::InvalidCipherString("Invalid IV Base64".to_string()))?;
    let ct = B64_STD
        .decode(parts[1])
        .map_err(|_| CryptoError::InvalidCipherString("Invalid ciphertext Base64".to_string()))?;
    let mac = B64_STD
        .decode(parts[2])
        .map_err(|_| CryptoError::InvalidCipherString("Invalid MAC Base64".to_string()))?;
    if iv.len() != 16 {
        return Err(CryptoError::InvalidCipherString(format!(
            "Invalid IV length: {}",
            iv.len()
        )));
    }
    if mac.len() != 32 {
        return Err(CryptoError::InvalidCipherString(format!(
            "Invalid MAC length: {}",
            mac.len()
        )));
    }
    if ct.len() < 16 || ct.len() % 16 != 0 {
        return Err(CryptoError::InvalidCipherString(format!(
            "Invalid AES-CBC ciphertext length: {}",
            ct.len()
        )));
    }
    Ok((iv, ct, mac))
}

pub fn encrypt_bytes(
    plaintext: &[u8],
    key: &SymmetricKey,
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<String> {
    let iv_vec = match explicit_iv {
        Some(v) => {
            if v.len() != 16 {
                return Err(CryptoError::InvalidInput("AES-CBC IV must be 16 bytes".to_string()));
            }
            v.to_vec()
        }
        None => random_bytes(16),
    };
    let mut iv = [0u8; 16];
    iv.copy_from_slice(&iv_vec);

    let ct = aes_cbc_encrypt(&key.enc_key, &iv, plaintext)?;
    let mac = compute_hmac_sha256(&key.mac_key, &[&iv, &ct]);
    Ok(format!(
        "2.{}|{}|{}",
        B64_STD.encode(iv),
        B64_STD.encode(ct),
        B64_STD.encode(mac)
    ))
}

pub fn encrypt_string(
    plaintext: &str,
    key: &SymmetricKey,
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<String> {
    encrypt_bytes(plaintext.as_bytes(), key, explicit_iv)
}

pub fn encrypt_bytes_with_aad(
    plaintext: &[u8],
    key: &SymmetricKey,
    aad: &[u8],
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<String> {
    if aad.is_empty() {
        return Err(CryptoError::InvalidInput(
            "Type 7 CipherString requires non-empty AAD".to_string(),
        ));
    }
    let iv_vec = match explicit_iv {
        Some(v) => {
            if v.len() != 16 {
                return Err(CryptoError::InvalidInput("AES-CBC IV must be 16 bytes".to_string()));
            }
            v.to_vec()
        }
        None => random_bytes(16),
    };
    let mut iv = [0u8; 16];
    iv.copy_from_slice(&iv_vec);

    let ct = aes_cbc_encrypt(&key.enc_key, &iv, plaintext)?;
    let mac = compute_hmac_sha256(&key.mac_key, &[AAD_MAC_DOMAIN, &[0x00], aad, &[0x00], &iv, &ct]);
    Ok(format!(
        "7.{}|{}|{}",
        B64_STD.encode(iv),
        B64_STD.encode(ct),
        B64_STD.encode(mac)
    ))
}

pub fn encrypt_string_with_aad(
    plaintext: &str,
    key: &SymmetricKey,
    aad: &str,
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<String> {
    encrypt_bytes_with_aad(plaintext.as_bytes(), key, aad.as_bytes(), explicit_iv)
}

pub fn decrypt_bytes(cipher_string: &str, key: &SymmetricKey) -> CryptoResult<Vec<u8>> {
    let (iv_vec, ct, mac) = parse_cipher_string(cipher_string, ENCRYPTION_TYPE_2)?;
    let mut iv = [0u8; 16];
    iv.copy_from_slice(&iv_vec);
    let expected_mac = compute_hmac_sha256(&key.mac_key, &[&iv, &ct]);
    if expected_mac.ct_eq(&mac).unwrap_u8() != 1 {
        return Err(CryptoError::MacVerificationFailed);
    }
    aes_cbc_decrypt(&key.enc_key, &iv, &ct)
}

pub fn decrypt_string(cipher_string: &str, key: &SymmetricKey) -> CryptoResult<String> {
    let bytes = decrypt_bytes(cipher_string, key)?;
    String::from_utf8(bytes)
        .map_err(|e| CryptoError::DecryptionFailed(format!("Invalid UTF-8: {e}")))
}

pub fn decrypt_bytes_with_aad(
    cipher_string: &str,
    key: &SymmetricKey,
    aad: &[u8],
) -> CryptoResult<Vec<u8>> {
    if aad.is_empty() {
        return Err(CryptoError::InvalidInput(
            "Type 7 CipherString requires non-empty AAD".to_string(),
        ));
    }
    let (iv_vec, ct, mac) = parse_cipher_string(cipher_string, ENCRYPTION_TYPE_7_AAD)?;
    let mut iv = [0u8; 16];
    iv.copy_from_slice(&iv_vec);
    let expected_mac =
        compute_hmac_sha256(&key.mac_key, &[AAD_MAC_DOMAIN, &[0x00], aad, &[0x00], &iv, &ct]);
    if expected_mac.ct_eq(&mac).unwrap_u8() != 1 {
        return Err(CryptoError::MacVerificationFailed);
    }
    aes_cbc_decrypt(&key.enc_key, &iv, &ct)
}

pub fn decrypt_bytes_auto(
    cipher_string: &str,
    key: &SymmetricKey,
    aad: Option<&[u8]>,
) -> CryptoResult<Vec<u8>> {
    if cipher_string.starts_with("7.") {
        let aad_bytes = aad.ok_or_else(|| {
            CryptoError::InvalidCipherString(
                "Type 7 CipherString requires AAD to decrypt".to_string(),
            )
        })?;
        return decrypt_bytes_with_aad(cipher_string, key, aad_bytes);
    }
    decrypt_bytes(cipher_string, key)
}

pub fn decrypt_string_auto(
    cipher_string: &str,
    key: &SymmetricKey,
    aad: Option<&str>,
) -> CryptoResult<String> {
    let bytes = decrypt_bytes_auto(cipher_string, key, aad.map(|s| s.as_bytes()))?;
    String::from_utf8(bytes)
        .map_err(|e| CryptoError::DecryptionFailed(format!("Invalid UTF-8: {e}")))
}

pub fn protect_symmetric_key(
    target_key: &SymmetricKey,
    wrapping_key: &SymmetricKey,
    explicit_iv: Option<&[u8]>,
) -> CryptoResult<String> {
    let mut raw = target_key.raw();
    let res = encrypt_bytes(&raw, wrapping_key, explicit_iv);
    raw.zeroize();
    res
}

pub fn unprotect_symmetric_key(
    encrypted_key: &str,
    wrapping_key: &SymmetricKey,
) -> CryptoResult<SymmetricKey> {
    let mut raw = decrypt_bytes(encrypted_key, wrapping_key)?;
    let res = SymmetricKey::from_raw(&raw);
    raw.zeroize();
    res
}
