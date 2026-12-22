use std::collections::HashMap;

use serde::{Deserialize, Serialize};
use sha1::{Digest as _, Sha1};

use crate::antiphishing::normalize_host;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TwoFaDirectoryEntry {
    pub methods: Vec<String>,
    pub doc: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PasskeyDirectoryEntry {
    pub passwordless: Option<String>,
    pub mfa: Option<String>,
    pub doc: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SecurityIndexSnapshot {
    pub schema_version: u32,
    pub updated_at: String,
    pub attribution: String,
    pub two_fa: HashMap<String, TwoFaDirectoryEntry>,
    pub passkeys: HashMap<String, PasskeyDirectoryEntry>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DomainSecurityCheck {
    pub domain: String,
    pub supports_two_fa: bool,
    pub two_fa_methods: Vec<String>,
    pub two_fa_doc: Option<String>,
    pub supports_passkey: bool,
    pub passkey_doc: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum PasswordStrength {
    Weak,
    Fair,
    Good,
    Strong,
}

/// HIBP k-anonymity lookup only. HIBP's range protocol is defined in
/// terms of SHA-1, so this is not password storage or authentication:
/// callers send only the 5-character prefix to the server and compare
/// the 35-character suffix locally. Never persist or transmit the
/// suffix/full digest as a credential verifier.
pub fn hibp_sha1_prefix_and_suffix(password: &str) -> (String, String) {
    let hex_upper = hex::encode_upper(Sha1::digest(password.as_bytes()));
    (hex_upper[..5].to_string(), hex_upper[5..].to_string())
}

pub fn estimate_password_entropy_bits(password: &str) -> f64 {
    if password.is_empty() {
        return 0.0;
    }
    let mut has_lower = false;
    let mut has_upper = false;
    let mut has_digit = false;
    let mut has_symbol = false;
    for ch in password.chars() {
        if ch.is_ascii_lowercase() {
            has_lower = true;
        } else if ch.is_ascii_uppercase() {
            has_upper = true;
        } else if ch.is_ascii_digit() {
            has_digit = true;
        } else {
            has_symbol = true;
        }
    }
    let mut pool = 0u32;
    if has_lower {
        pool += 26;
    }
    if has_upper {
        pool += 26;
    }
    if has_digit {
        pool += 10;
    }
    if has_symbol {
        pool += 32;
    }
    let pool_f = (pool.max(1) as f64).log2();
    ((password.chars().count() as f64) * pool_f * 10.0).round() / 10.0
}

pub fn classify_password_strength(password: &str) -> PasswordStrength {
    let bits = estimate_password_entropy_bits(password);
    if password.chars().count() < 8 || bits < 40.0 {
        PasswordStrength::Weak
    } else if bits < 60.0 {
        PasswordStrength::Fair
    } else if bits < 80.0 {
        PasswordStrength::Good
    } else {
        PasswordStrength::Strong
    }
}

pub fn check_domain_security(
    host_or_url: &str,
    index: &SecurityIndexSnapshot,
) -> Option<DomainSecurityCheck> {
    let host = normalize_host(host_or_url)?;
    let two_fa = index.two_fa.get(&host);
    let passkey = index.passkeys.get(&host);
    Some(DomainSecurityCheck {
        domain: host,
        supports_two_fa: two_fa.is_some(),
        two_fa_methods: two_fa.map(|e| e.methods.clone()).unwrap_or_default(),
        two_fa_doc: two_fa.and_then(|e| e.doc.clone()),
        supports_passkey: passkey.is_some(),
        passkey_doc: passkey.and_then(|e| e.doc.clone()),
    })
}
