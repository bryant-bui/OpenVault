use hmac::{Hmac, Mac};
use sha1::Sha1;
use sha2::{Sha256, Sha512};

use crate::error::{CryptoError, CryptoResult};

pub const TOTP_MIN_SECRET_BITS: usize = 80;
pub const TOTP_MIN_SECRET_BYTES: usize = 10;
pub const TOTP_MIN_SECRET_BASE32_CHARS: usize = 16;
pub const TOTP_DIGITS_MIN: u32 = 6;
pub const TOTP_DIGITS_MAX: u32 = 8;
pub const TOTP_PERIOD_MIN_SECONDS: u64 = 5;
pub const TOTP_PERIOD_MAX_SECONDS: u64 = 120;
pub const TOTP_PERIOD_DEFAULT_SECONDS: u64 = 30;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TotpAlgorithm {
    Sha1,
    Sha256,
    Sha512,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TotpParams {
    pub secret: String,
    pub algorithm: TotpAlgorithm,
    pub digits: u32,
    pub period: u64,
    pub issuer: Option<String>,
    pub label: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TotpCodeResult {
    pub code: String,
    pub period: u64,
    pub remaining_seconds: u64,
    pub expires_at_ms: u64,
}

pub fn decode_base32(input: &str) -> CryptoResult<Vec<u8>> {
    const ALPHABET: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    let cleaned: String = input
        .trim()
        .to_uppercase()
        .chars()
        .filter(|&c| !c.is_whitespace() && c != '-' && c != '=')
        .collect();
    if cleaned.is_empty() {
        return Err(CryptoError::InvalidTotp("Empty Base32 secret".to_string()));
    }
    let mut bits: u32 = 0;
    let mut value: u32 = 0;
    let mut out = Vec::new();
    for ch in cleaned.bytes() {
        let idx = ALPHABET
            .iter()
            .position(|&b| b == ch)
            .ok_or_else(|| CryptoError::InvalidTotp(format!("Invalid Base32 char: {}", ch as char)))?
            as u32;
        value = (value << 5) | idx;
        bits += 5;
        if bits >= 8 {
            bits -= 8;
            out.push(((value >> bits) & 0xff) as u8);
        }
    }
    Ok(out)
}

fn validate_secret_len(secret: &str) -> CryptoResult<()> {
    let cleaned: String = secret
        .to_uppercase()
        .chars()
        .filter(|&c| !c.is_whitespace() && c != '-' && c != '=')
        .collect();
    if cleaned.len() < TOTP_MIN_SECRET_BASE32_CHARS {
        return Err(CryptoError::InvalidTotp(format!(
            "TOTP secret too short: {} chars (minimum {TOTP_MIN_SECRET_BASE32_CHARS})",
            cleaned.len()
        )));
    }
    Ok(())
}

fn normalize_algorithm(alg: Option<&str>) -> CryptoResult<TotpAlgorithm> {
    let clean: String = alg
        .unwrap_or("SHA1")
        .to_uppercase()
        .chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .collect();
    match clean.as_str() {
        "SHA1" => Ok(TotpAlgorithm::Sha1),
        "SHA256" => Ok(TotpAlgorithm::Sha256),
        "SHA512" => Ok(TotpAlgorithm::Sha512),
        _ => Err(CryptoError::InvalidTotp(format!(
            "Unsupported TOTP algorithm: {clean}"
        ))),
    }
}

fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let Ok(hex_str) = std::str::from_utf8(&bytes[i + 1..i + 3]) {
                if let Ok(val) = u8::from_str_radix(hex_str, 16) {
                    out.push(val);
                    i += 3;
                    continue;
                }
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).to_string()
}

pub fn parse_totp_input(input: &str) -> CryptoResult<TotpParams> {
    let trimmed = input.trim();
    if trimmed.is_empty() {
        return Err(CryptoError::InvalidTotp("TOTP secret or URI is empty".to_string()));
    }
    if !trimmed.to_lowercase().starts_with("otpauth://") {
        validate_secret_len(trimmed)?;
        return Ok(TotpParams {
            secret: trimmed.to_string(),
            algorithm: TotpAlgorithm::Sha1,
            digits: 6,
            period: TOTP_PERIOD_DEFAULT_SECONDS,
            issuer: None,
            label: None,
        });
    }

    let rest = &trimmed["otpauth://".len()..];
    let (host_and_path, query) = match rest.split_once('?') {
        Some((hp, q)) => (hp, q),
        None => (rest, ""),
    };
    let (otp_type, raw_path) = match host_and_path.split_once('/') {
        Some((h, p)) => (h, p),
        None => (host_and_path, ""),
    };
    if !otp_type.eq_ignore_ascii_case("totp") {
        return Err(CryptoError::InvalidTotp(format!(
            "Unsupported OTP type: {otp_type}"
        )));
    }

    let mut secret: Option<String> = None;
    let mut algorithm: Option<String> = None;
    let mut digits: u32 = 6;
    let mut period: u64 = TOTP_PERIOD_DEFAULT_SECONDS;
    let mut issuer_param: Option<String> = None;

    for pair in query.split('&').filter(|s| !s.is_empty()) {
        let (k, v) = pair.split_once('=').unwrap_or((pair, ""));
        let key = percent_decode(k).to_lowercase();
        let val = percent_decode(v);
        match key.as_str() {
            "secret" => secret = Some(val),
            "algorithm" => algorithm = Some(val),
            "digits" => {
                digits = val.parse::<u32>().map_err(|_| {
                    CryptoError::InvalidTotp(format!("Invalid TOTP digits: {val}"))
                })?;
            }
            "period" => {
                period = val.parse::<u64>().map_err(|_| {
                    CryptoError::InvalidTotp(format!("Invalid TOTP period: {val}"))
                })?;
            }
            "issuer" => {
                if !val.is_empty() {
                    issuer_param = Some(val);
                }
            }
            _ => {}
        }
    }

    let secret = secret.ok_or_else(|| {
        CryptoError::InvalidTotp("otpauth URI missing 'secret' parameter".to_string())
    })?;
    if digits < TOTP_DIGITS_MIN || digits > TOTP_DIGITS_MAX {
        return Err(CryptoError::InvalidTotp(format!(
            "Invalid TOTP digits: {digits}"
        )));
    }
    if period < TOTP_PERIOD_MIN_SECONDS || period > TOTP_PERIOD_MAX_SECONDS {
        return Err(CryptoError::InvalidTotp(format!(
            "Invalid TOTP period: {period}"
        )));
    }
    validate_secret_len(&secret)?;
    let alg = normalize_algorithm(algorithm.as_deref())?;

    let decoded_label = percent_decode(raw_path.trim_start_matches('/'));
    let issuer = issuer_param.or_else(|| {
        decoded_label
            .split_once(':')
            .map(|(iss, _)| iss.trim().to_string())
            .filter(|s| !s.is_empty())
    });

    Ok(TotpParams {
        secret: secret.trim().to_string(),
        algorithm: alg,
        digits,
        period,
        issuer,
        label: if decoded_label.is_empty() {
            None
        } else {
            Some(decoded_label)
        },
    })
}

pub fn generate_totp(secret_or_uri: &str, timestamp_ms: u64) -> CryptoResult<TotpCodeResult> {
    let params = parse_totp_input(secret_or_uri)?;
    let secret_bytes = decode_base32(&params.secret)?;
    if secret_bytes.len() < TOTP_MIN_SECRET_BYTES {
        return Err(CryptoError::InvalidTotp(format!(
            "TOTP secret too short: {} bytes decoded (min {TOTP_MIN_SECRET_BYTES})",
            secret_bytes.len()
        )));
    }

    let epoch_seconds = timestamp_ms / 1000;
    let counter = epoch_seconds / params.period;
    let counter_be = counter.to_be_bytes();

    let digest: Vec<u8> = match params.algorithm {
        TotpAlgorithm::Sha1 => {
            let mut mac = <Hmac<Sha1> as Mac>::new_from_slice(&secret_bytes)
                .map_err(|e| CryptoError::InvalidTotp(format!("HMAC: {e}")))?;
            mac.update(&counter_be);
            mac.finalize().into_bytes().to_vec()
        }
        TotpAlgorithm::Sha256 => {
            let mut mac = <Hmac<Sha256> as Mac>::new_from_slice(&secret_bytes)
                .map_err(|e| CryptoError::InvalidTotp(format!("HMAC: {e}")))?;
            mac.update(&counter_be);
            mac.finalize().into_bytes().to_vec()
        }
        TotpAlgorithm::Sha512 => {
            let mut mac = <Hmac<Sha512> as Mac>::new_from_slice(&secret_bytes)
                .map_err(|e| CryptoError::InvalidTotp(format!("HMAC: {e}")))?;
            mac.update(&counter_be);
            mac.finalize().into_bytes().to_vec()
        }
    };

    let offset = (digest[digest.len() - 1] & 0x0f) as usize;
    let binary: u32 = (((digest[offset] & 0x7f) as u32) << 24)
        | ((digest[offset + 1] as u32) << 16)
        | ((digest[offset + 2] as u32) << 8)
        | (digest[offset + 3] as u32);
    let mod_val = 10u32.pow(params.digits);
    let code = format!("{:0width$}", binary % mod_val, width = params.digits as usize);

    let elapsed = epoch_seconds % params.period;
    let remaining_seconds = params.period - elapsed;
    let expires_at_ms = (epoch_seconds + remaining_seconds) * 1000;

    Ok(TotpCodeResult {
        code,
        period: params.period,
        remaining_seconds,
        expires_at_ms,
    })
}
