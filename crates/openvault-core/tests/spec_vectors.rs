use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;

use base64::{engine::general_purpose::STANDARD as B64_STD, Engine as _};
use openvault_core::antiphishing::detect_lookalike_domain;
use openvault_core::backup::{
    backup_key_fingerprint_hex, decrypt_backup_payload, derive_vault_backup_key,
    encrypt_backup_payload,
};
use openvault_core::cipher_string::{
    build_cipher_aad, decrypt_bytes_auto, decrypt_string, decrypt_string_auto, encrypt_string,
    encrypt_string_with_aad,
};
use openvault_core::ffi::dispatch_ffi;
use openvault_core::generator::{eff_wordlist, generate_eff_passphrase, generate_random_password};
use openvault_core::item_kind::{resolve_item_kind, VaultItemKind};
use openvault_core::kdf::{
    derive_master_key, derive_master_key_with_random_salt, derive_master_password_hash,
    stretch_master_key, KdfConfig, KdfType, SymmetricKey,
};
use openvault_core::passkey::{
    create_passkey_credential, sign_passkey_assertion, verify_passkey_assertion,
};
use openvault_core::personal_safe::{
    decrypt_safe_file_binary, derive_safe_pin_verifier, encrypt_safe_file_binary,
    format_recovery_key, parse_recovery_key, protect_safe_key_with_passcode,
    protect_safe_key_with_recovery_key, unprotect_safe_key_with_passcode,
    unprotect_safe_key_with_recovery_key, OvsfBlobKind,
};
use openvault_core::totp::generate_totp;
use openvault_core::watchtower::{
    check_domain_security, classify_password_strength, hibp_sha1_prefix_and_suffix,
    PasskeyDirectoryEntry, PasswordStrength, SecurityIndexSnapshot, TwoFaDirectoryEntry,
};
use serde::Deserialize;
use sha2::{Digest, Sha256};

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Vectors {
    pbkdf2: Pbkdf2Vec,
    argon2id: Argon2Vec,
    random_kdf_salt: RandomSaltVec,
    cipher_string_type2: CipherVec,
    totp_rfc6238: Vec<TotpSuite>,
    personal_safe: PersonalSafeVec,
    ovbk_binary: OvbkVec,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Pbkdf2Vec {
    email: String,
    master_password: String,
    iterations: u32,
    expected_master_key_hex: String,
    expected_master_password_hash_b64: String,
    expected_local_master_password_hash_b64: String,
    expected_stretched_enc_key_hex: String,
    expected_stretched_mac_key_hex: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Argon2Vec {
    email: String,
    master_password: String,
    iterations: u32,
    memory_mi_b: u32,
    parallelism: u32,
    expected_salt_hex: String,
    expected_master_key_hex: String,
    expected_master_password_hash_b64: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct RandomSaltVec {
    master_password: String,
    salt_b64: String,
    argon2id_iterations: u32,
    argon2id_memory_mi_b: u32,
    argon2id_parallelism: u32,
    expected_argon2id_master_key_hex: String,
    pbkdf2_iterations: u32,
    expected_pbkdf2_master_key_hex: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CipherVec {
    enc_key_hex: String,
    mac_key_hex: String,
    iv_hex: String,
    plaintext: String,
    expected_cipher_string: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct TotpSuite {
    secret_base32: String,
    digits: u32,
    period: u64,
    algorithm: String,
    cases: Vec<TotpCase>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct TotpCase {
    unix_seconds: u64,
    expected_code: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PersonalSafeVec {
    safe_key_hex: String,
    pin_wrap: PinWrapVec,
    recovery_key: RecoveryKeyVec,
    ovsf_binary: OvsfVec,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PinWrapVec {
    pin: String,
    salt_b64: String,
    iv_hex: String,
    kdf_type: u8,
    kdf_iterations: u32,
    kdf_memory_mi_b: u32,
    kdf_parallelism: u32,
    expected_encrypted_safe_key: String,
    expected_verifier_b64: String,
    expected_verifier_hash_hex: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct RecoveryKeyVec {
    raw_hex: String,
    expected_formatted: String,
    salt_b64: String,
    iv_hex: String,
    iterations: u32,
    expected_encrypted_safe_key: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct OvsfVec {
    item_id: String,
    file_key_hex: String,
    iv_hex: String,
    plaintext_utf8: String,
    expected_blob_b64: String,
    expected_thumb_b64: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct OvbkVec {
    user_key_enc_hex: String,
    user_id: String,
    iv_hex: String,
    plaintext_utf8: String,
    expected_vault_backup_key_hex: String,
    expected_key_fingerprint_hex: String,
    expected_envelope_b64: String,
}

fn load_vectors() -> Vectors {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let path = manifest_dir.join("../../spec/test-vectors.json");
    let raw = fs::read_to_string(path).expect("read spec/test-vectors.json");
    serde_json::from_str(&raw).expect("parse spec/test-vectors.json")
}

#[test]
fn matches_all_spec_test_vectors_byte_for_byte() {
    let v = load_vectors();

    // 1. PBKDF2-SHA256 + HKDF-Expand
    let pbkdf2_cfg = KdfConfig {
        kdf: KdfType::Pbkdf2Sha256,
        kdf_iterations: v.pbkdf2.iterations,
        kdf_memory: None,
        kdf_parallelism: None,
    };
    let mk = derive_master_key(&v.pbkdf2.master_password, &v.pbkdf2.email, &pbkdf2_cfg, None)
        .expect("pbkdf2 master key");
    assert_eq!(hex::encode(mk), v.pbkdf2.expected_master_key_hex);
    assert_eq!(
        derive_master_password_hash(&mk, &v.pbkdf2.master_password, 1).unwrap(),
        v.pbkdf2.expected_master_password_hash_b64
    );
    assert_eq!(
        derive_master_password_hash(&mk, &v.pbkdf2.master_password, 2).unwrap(),
        v.pbkdf2.expected_local_master_password_hash_b64
    );
    let stretched = stretch_master_key(&mk).unwrap();
    assert_eq!(
        hex::encode(stretched.enc_key),
        v.pbkdf2.expected_stretched_enc_key_hex
    );
    assert_eq!(
        hex::encode(stretched.mac_key),
        v.pbkdf2.expected_stretched_mac_key_hex
    );

    // 2. Argon2id
    let email_salt = Sha256::digest(v.argon2id.email.trim().to_lowercase().as_bytes());
    assert_eq!(hex::encode(email_salt), v.argon2id.expected_salt_hex);
    let argon_cfg = KdfConfig {
        kdf: KdfType::Argon2id,
        kdf_iterations: v.argon2id.iterations,
        kdf_memory: Some(v.argon2id.memory_mi_b),
        kdf_parallelism: Some(v.argon2id.parallelism),
    };
    let mk_argon =
        derive_master_key(&v.argon2id.master_password, &v.argon2id.email, &argon_cfg, None)
            .expect("argon2id master key");
    assert_eq!(hex::encode(mk_argon), v.argon2id.expected_master_key_hex);
    assert_eq!(
        derive_master_password_hash(&mk_argon, &v.argon2id.master_password, 1).unwrap(),
        v.argon2id.expected_master_password_hash_b64
    );

    // 3. Random per-account KDF salt (§2.5)
    let rand_argon_cfg = KdfConfig {
        kdf: KdfType::Argon2id,
        kdf_iterations: v.random_kdf_salt.argon2id_iterations,
        kdf_memory: Some(v.random_kdf_salt.argon2id_memory_mi_b),
        kdf_parallelism: Some(v.random_kdf_salt.argon2id_parallelism),
    };
    let mk_rand_argon = derive_master_key_with_random_salt(
        &v.random_kdf_salt.master_password,
        &v.random_kdf_salt.salt_b64,
        &rand_argon_cfg,
    )
    .unwrap();
    assert_eq!(
        hex::encode(mk_rand_argon),
        v.random_kdf_salt.expected_argon2id_master_key_hex
    );

    let rand_pbkdf2_cfg = KdfConfig {
        kdf: KdfType::Pbkdf2Sha256,
        kdf_iterations: v.random_kdf_salt.pbkdf2_iterations,
        kdf_memory: None,
        kdf_parallelism: None,
    };
    let mk_rand_pbkdf2 = derive_master_key_with_random_salt(
        &v.random_kdf_salt.master_password,
        &v.random_kdf_salt.salt_b64,
        &rand_pbkdf2_cfg,
    )
    .unwrap();
    assert_eq!(
        hex::encode(mk_rand_pbkdf2),
        v.random_kdf_salt.expected_pbkdf2_master_key_hex
    );

    // 4. CipherString Type 2 + Type 7 AAD-bound
    let mut enc_k = [0u8; 32];
    let mut mac_k = [0u8; 32];
    enc_k.copy_from_slice(&hex::decode(&v.cipher_string_type2.enc_key_hex).unwrap());
    mac_k.copy_from_slice(&hex::decode(&v.cipher_string_type2.mac_key_hex).unwrap());
    let sym = SymmetricKey::from_parts(enc_k, mac_k);
    let iv = hex::decode(&v.cipher_string_type2.iv_hex).unwrap();
    let cs = encrypt_string(&v.cipher_string_type2.plaintext, &sym, Some(&iv)).unwrap();
    assert_eq!(cs, v.cipher_string_type2.expected_cipher_string);
    assert_eq!(
        decrypt_string(&cs, &sym).unwrap(),
        v.cipher_string_type2.plaintext
    );

    let aad = build_cipher_aad("item-123", "password").unwrap();
    assert_eq!(aad, "item-123:password");
    assert_eq!(build_cipher_aad(" item-123 ", " login.password ").unwrap(), "item-123:login.password");
    assert!(build_cipher_aad("   ", "password").is_err());
    assert!(build_cipher_aad("item:1", "password").is_err());
    assert!(build_cipher_aad("item-1", "login:password").is_err());
    let cs7 = encrypt_string_with_aad("secret-value", &sym, &aad, None).unwrap();
    assert!(cs7.starts_with("7."));
    assert_eq!(
        decrypt_string_auto(&cs7, &sym, Some(&aad)).unwrap(),
        "secret-value"
    );
    assert!(decrypt_bytes_auto(&cs7, &sym, Some(b"other:password")).is_err());

    // Fixed-IV Type 7 cross-platform vector check against TS buildCipherAad("item-123", "password")
    let cs7_fixed = encrypt_string_with_aad("secret-value", &sym, &aad, Some(&iv)).unwrap();
    assert_eq!(
        decrypt_string_auto(&cs7_fixed, &sym, Some("item-123:password")).unwrap(),
        "secret-value"
    );

    // FFI Vault+ 6-digit PIN roundtrip (#12): isPassphrase=false allows PINs, true rejects <8 chars
    let call_ffi = |op: &str, payload: serde_json::Value| -> serde_json::Value {
        let c_op = std::ffi::CString::new(op).unwrap();
        let c_payload = std::ffi::CString::new(payload.to_string()).unwrap();
        let ptr = openvault_core::ffi::ov_core_call(c_op.as_ptr(), c_payload.as_ptr());
        assert!(!ptr.is_null());
        let s = unsafe { std::ffi::CStr::from_ptr(ptr) }.to_str().unwrap().to_owned();
        openvault_core::ffi::ov_core_free_string(ptr);
        serde_json::from_str(&s).unwrap()
    };
    let pin_kdf = serde_json::json!({ "kdf": 1, "kdfIterations": 1, "kdfMemory": 16, "kdfParallelism": 1 });
    let safe_key_b64 = base64::engine::general_purpose::STANDARD.encode(hex::decode(&v.personal_safe.safe_key_hex).unwrap());
    let reject_pin_as_pass = call_ffi(
        "protect_safe_key_with_passphrase",
        serde_json::json!({
            "safeKeyB64": safe_key_b64,
            "passphrase": "482916",
            "config": pin_kdf,
            "isPassphrase": true,
            "forNewAccount": false
        }),
    );
    assert_eq!(reject_pin_as_pass["ok"], false);
    let wrapped_pin = call_ffi(
        "protect_safe_key_with_passphrase",
        serde_json::json!({
            "safeKeyB64": safe_key_b64,
            "passphrase": "482916",
            "config": pin_kdf,
            "isPassphrase": false,
            "forNewAccount": false
        }),
    );
    assert_eq!(wrapped_pin["ok"], true, "{wrapped_pin}");
    let unwrapped_pin = call_ffi(
        "unprotect_safe_key_with_passphrase",
        serde_json::json!({
            "encryptedSafeKey": wrapped_pin["data"]["encryptedSafeKey"],
            "passphrase": "482916",
            "saltB64": wrapped_pin["data"]["saltB64"],
            "config": pin_kdf,
            "isPassphrase": false
        }),
    );
    assert_eq!(unwrapped_pin["ok"], true, "{unwrapped_pin}");
    assert_eq!(unwrapped_pin["data"]["safeKeyB64"], safe_key_b64);

    // 5. TOTP RFC 6238 (all 18 cases)
    for suite in &v.totp_rfc6238 {
        let uri = format!(
            "otpauth://totp/OpenVault:test?secret={}&algorithm={}&digits={}&period={}",
            suite.secret_base32, suite.algorithm, suite.digits, suite.period
        );
        for c in &suite.cases {
            let res = generate_totp(&uri, c.unix_seconds * 1000).unwrap();
            assert_eq!(res.code, c.expected_code);
        }
    }

    // 6. Personal Safe PIN wrap + verifier (§9.6) + Recovery Key + OVSF v1
    let safe_raw = hex::decode(&v.personal_safe.safe_key_hex).unwrap();
    let safe_key = SymmetricKey::from_raw(&safe_raw).unwrap();

    let pw_cfg = KdfConfig {
        kdf: KdfType::from_u8(v.personal_safe.pin_wrap.kdf_type).unwrap(),
        kdf_iterations: v.personal_safe.pin_wrap.kdf_iterations,
        kdf_memory: Some(v.personal_safe.pin_wrap.kdf_memory_mi_b),
        kdf_parallelism: Some(v.personal_safe.pin_wrap.kdf_parallelism),
    };
    let pin_salt = B64_STD.decode(&v.personal_safe.pin_wrap.salt_b64).unwrap();
    let pin_iv = hex::decode(&v.personal_safe.pin_wrap.iv_hex).unwrap();
    let (_, enc_safe) = protect_safe_key_with_passcode(
        &safe_key,
        &v.personal_safe.pin_wrap.pin,
        &pw_cfg,
        false,
        Some(&pin_salt),
        Some(&pin_iv),
        false,
    )
    .unwrap();
    assert_eq!(
        enc_safe,
        v.personal_safe.pin_wrap.expected_encrypted_safe_key
    );
    let unwrapped = unprotect_safe_key_with_passcode(
        &enc_safe,
        &v.personal_safe.pin_wrap.pin,
        &v.personal_safe.pin_wrap.salt_b64,
        &pw_cfg,
        false,
    )
    .unwrap();
    assert_eq!(unwrapped.raw(), safe_key.raw());

    let (verifier_b64, verifier_hash_hex) = derive_safe_pin_verifier(
        &v.personal_safe.pin_wrap.pin,
        &v.personal_safe.pin_wrap.salt_b64,
        &pw_cfg,
        false,
    )
    .unwrap();
    assert_eq!(verifier_b64, v.personal_safe.pin_wrap.expected_verifier_b64);
    assert_eq!(
        verifier_hash_hex,
        v.personal_safe.pin_wrap.expected_verifier_hash_hex
    );

    let rk_raw = hex::decode(&v.personal_safe.recovery_key.raw_hex).unwrap();
    let rk_formatted = format_recovery_key(&rk_raw).unwrap();
    assert_eq!(rk_formatted, v.personal_safe.recovery_key.expected_formatted);
    assert_eq!(parse_recovery_key(&rk_formatted).unwrap(), rk_raw);

    let rk_salt = B64_STD.decode(&v.personal_safe.recovery_key.salt_b64).unwrap();
    let rk_iv = hex::decode(&v.personal_safe.recovery_key.iv_hex).unwrap();
    let (_, rk_enc) = protect_safe_key_with_recovery_key(
        &safe_key,
        &rk_formatted,
        v.personal_safe.recovery_key.iterations,
        Some(&rk_salt),
        Some(&rk_iv),
    )
    .unwrap();
    assert_eq!(
        rk_enc,
        v.personal_safe.recovery_key.expected_encrypted_safe_key
    );
    let rk_unwrapped = unprotect_safe_key_with_recovery_key(
        &rk_enc,
        &rk_formatted,
        &v.personal_safe.recovery_key.salt_b64,
        v.personal_safe.recovery_key.iterations,
    )
    .unwrap();
    assert_eq!(rk_unwrapped.raw(), safe_key.raw());

    let mut file_key = [0u8; 32];
    file_key.copy_from_slice(&hex::decode(&v.personal_safe.ovsf_binary.file_key_hex).unwrap());
    let ovsf_iv = hex::decode(&v.personal_safe.ovsf_binary.iv_hex).unwrap();
    let blob = encrypt_safe_file_binary(
        v.personal_safe.ovsf_binary.plaintext_utf8.as_bytes(),
        &file_key,
        &v.personal_safe.ovsf_binary.item_id,
        OvsfBlobKind::Blob,
        Some(&ovsf_iv),
    )
    .unwrap();
    assert_eq!(
        B64_STD.encode(&blob),
        v.personal_safe.ovsf_binary.expected_blob_b64
    );
    assert_eq!(
        decrypt_safe_file_binary(
            &blob,
            &file_key,
            &v.personal_safe.ovsf_binary.item_id,
            OvsfBlobKind::Blob
        )
        .unwrap(),
        v.personal_safe.ovsf_binary.plaintext_utf8.as_bytes()
    );

    let thumb = encrypt_safe_file_binary(
        v.personal_safe.ovsf_binary.plaintext_utf8.as_bytes(),
        &file_key,
        &v.personal_safe.ovsf_binary.item_id,
        OvsfBlobKind::Thumb,
        Some(&ovsf_iv),
    )
    .unwrap();
    assert_eq!(
        B64_STD.encode(&thumb),
        v.personal_safe.ovsf_binary.expected_thumb_b64
    );

    // 7. OVBK v1 Binary Backup Envelope
    let mut user_enc = [0u8; 32];
    user_enc.copy_from_slice(&hex::decode(&v.ovbk_binary.user_key_enc_hex).unwrap());
    let user_key = SymmetricKey::from_parts(user_enc, [0u8; 32]);
    let backup_key = derive_vault_backup_key(&user_key).unwrap();
    assert_eq!(
        hex::encode(backup_key),
        v.ovbk_binary.expected_vault_backup_key_hex
    );
    assert_eq!(
        backup_key_fingerprint_hex(&backup_key),
        v.ovbk_binary.expected_key_fingerprint_hex
    );
    let ovbk_iv = hex::decode(&v.ovbk_binary.iv_hex).unwrap();
    let env_bytes = encrypt_backup_payload(
        v.ovbk_binary.plaintext_utf8.as_bytes(),
        &backup_key,
        &v.ovbk_binary.user_id,
        Some(&ovbk_iv),
    )
    .unwrap();
    assert_eq!(
        B64_STD.encode(&env_bytes),
        v.ovbk_binary.expected_envelope_b64
    );
    assert_eq!(
        decrypt_backup_payload(&env_bytes, &backup_key, &v.ovbk_binary.user_id).unwrap(),
        v.ovbk_binary.plaintext_utf8.as_bytes()
    );
}

#[test]
fn passkey_antiphishing_watchtower_and_item_kinds_work() {
    // Passkey ES256 P-256 create + sign + verify
    let created = create_passkey_credential("github.com").unwrap();
    let client_hash = Sha256::digest(b"{\"type\":\"webauthn.get\"}");
    let signed = sign_passkey_assertion(
        &created.key_value_pkcs8_b64url,
        "github.com",
        client_hash.as_slice(),
        0,
    )
    .unwrap();
    assert_eq!(signed.next_counter, 1);
    assert!(verify_passkey_assertion(
        &created.public_key_spki_der,
        &signed.authenticator_data,
        client_hash.as_slice(),
        &signed.signature_der
    )
    .unwrap());

    // Anti-phishing lookalike detection
    let saved = vec!["github.com".to_string(), "microsoft.com".to_string()];
    assert!(detect_lookalike_domain("https://gist.github.com/test", &saved).is_none());
    assert!(detect_lookalike_domain("https://githuh.com/login", &saved).is_some());
    assert!(detect_lookalike_domain("https://rnicrosoft.com", &saved).is_some());
    assert!(detect_lookalike_domain("https://github.com.evil-auth.net", &saved).is_some());

    // Watchtower HIBP prefix + SecurityIndex lookup
    let (prefix5, suffix35) = hibp_sha1_prefix_and_suffix("password");
    assert_eq!(prefix5, "5BAA6");
    assert_eq!(suffix35.len(), 35);
    assert_eq!(classify_password_strength("123456"), PasswordStrength::Weak);

    let mut two_fa = HashMap::new();
    two_fa.insert(
        "github.com".to_string(),
        TwoFaDirectoryEntry {
            methods: vec!["totp".to_string()],
            doc: Some("https://docs.github.com/2fa".to_string()),
        },
    );
    let mut passkeys = HashMap::new();
    passkeys.insert(
        "github.com".to_string(),
        PasskeyDirectoryEntry {
            passwordless: Some("allowed".to_string()),
            mfa: None,
            doc: None,
        },
    );
    let idx = SecurityIndexSnapshot {
        schema_version: 1,
        updated_at: "2026-12-13T00:00:00Z".to_string(),
        attribution: "test".to_string(),
        two_fa,
        passkeys,
    };
    let check = check_domain_security("https://www.github.com/login", &idx).unwrap();
    assert!(check.supports_two_fa);
    assert!(check.supports_passkey);

    // 16 item kinds & legacy fallbacks
    assert_eq!(resolve_item_kind(1, None, None), VaultItemKind::Login);
    assert_eq!(resolve_item_kind(3, None, None), VaultItemKind::PaymentCard);
    assert_eq!(resolve_item_kind(4, None, None), VaultItemKind::Identity);
    assert_eq!(
        resolve_item_kind(2, Some(1), None),
        VaultItemKind::SoftwareLicense
    );
    assert_eq!(resolve_item_kind(2, Some(2), None), VaultItemKind::Passport);
    assert_eq!(resolve_item_kind(2, Some(3), None), VaultItemKind::IdCard);
    assert_eq!(resolve_item_kind(2, Some(0), None), VaultItemKind::SecureNote);
    assert_eq!(
        resolve_item_kind(2, Some(0), Some("membership_card")),
        VaultItemKind::MembershipCard
    );
    assert_eq!(
        resolve_item_kind(2, Some(0), Some("ssh_key")),
        VaultItemKind::SshKey
    );
    assert_eq!(
        resolve_item_kind(2, Some(0), Some("wifi")),
        VaultItemKind::Wifi
    );

    // EFF 7,776-word generator + FFI dispatch
    assert_eq!(eff_wordlist().len(), 7776);
    let phrase = generate_eff_passphrase(5, "-", true, true);
    assert_eq!(phrase.split('-').count(), 5);
    let pw = generate_random_password(20, true, true, true, true, true).unwrap();
    assert_eq!(pw.len(), 20);

    let key_resp = dispatch_ffi("generate_user_symmetric_key", "{}").unwrap();
    let sym_b64 = key_resp["symmetricKeyB64"].as_str().unwrap().to_string();
    let enc_resp = dispatch_ffi(
        "encrypt_string",
        &serde_json::json!({ "plaintext": "hello ffi", "keyB64": sym_b64 }).to_string(),
    )
    .unwrap();
    let dec_resp = dispatch_ffi(
        "decrypt_string",
        &serde_json::json!({
            "cipherString": enc_resp["cipherString"].as_str().unwrap(),
            "keyB64": sym_b64
        })
        .to_string(),
    )
    .unwrap();
    assert_eq!(dec_resp["plaintext"].as_str().unwrap(), "hello ffi");
}
