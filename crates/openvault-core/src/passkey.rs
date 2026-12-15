use base64::{engine::general_purpose::URL_SAFE_NO_PAD as B64URL, Engine as _};
use p256::{
    ecdsa::{
        signature::{Signer, Verifier},
        Signature, SigningKey, VerifyingKey,
    },
    pkcs8::{DecodePrivateKey, DecodePublicKey, EncodePrivateKey, EncodePublicKey},
    SecretKey,
};
use rand::rngs::OsRng;
use sha2::{Digest, Sha256};

use crate::error::{CryptoError, CryptoResult};
use crate::kdf::random_bytes;

#[derive(Debug, Clone)]
pub enum CborValue {
    Int(i64),
    Bytes(Vec<u8>),
    Text(String),
    Map(Vec<(CborValue, CborValue)>),
}

fn encode_cbor_head(major_type: u8, value: u64, out: &mut Vec<u8>) {
    let mt = major_type << 5;
    if value < 24 {
        out.push(mt | (value as u8));
    } else if value <= 0xff {
        out.push(mt | 24);
        out.push(value as u8);
    } else if value <= 0xffff {
        out.push(mt | 25);
        out.extend_from_slice(&(value as u16).to_be_bytes());
    } else if value <= 0xffff_ffff {
        out.push(mt | 26);
        out.extend_from_slice(&(value as u32).to_be_bytes());
    } else {
        out.push(mt | 27);
        out.extend_from_slice(&value.to_be_bytes());
    }
}

pub fn encode_cbor(value: &CborValue) -> Vec<u8> {
    let mut out = Vec::new();
    encode_cbor_into(value, &mut out);
    out
}

fn encode_cbor_into(value: &CborValue, out: &mut Vec<u8>) {
    match value {
        CborValue::Int(n) => {
            if *n >= 0 {
                encode_cbor_head(0, *n as u64, out);
            } else {
                encode_cbor_head(1, (-1 - *n) as u64, out);
            }
        }
        CborValue::Bytes(b) => {
            encode_cbor_head(2, b.len() as u64, out);
            out.extend_from_slice(b);
        }
        CborValue::Text(s) => {
            let b = s.as_bytes();
            encode_cbor_head(3, b.len() as u64, out);
            out.extend_from_slice(b);
        }
        CborValue::Map(entries) => {
            encode_cbor_head(5, entries.len() as u64, out);
            for (k, v) in entries {
                encode_cbor_into(k, out);
                encode_cbor_into(v, out);
            }
        }
    }
}

pub fn encode_cose_p256_public_key(x: &[u8], y: &[u8]) -> CryptoResult<Vec<u8>> {
    if x.len() != 32 || y.len() != 32 {
        return Err(CryptoError::PasskeyError(
            "P-256 coordinates must be 32 bytes each".to_string(),
        ));
    }
    let cose_map = CborValue::Map(vec![
        (CborValue::Int(1), CborValue::Int(2)),   // kty: EC2
        (CborValue::Int(3), CborValue::Int(-7)),  // alg: ES256
        (CborValue::Int(-1), CborValue::Int(1)),  // crv: P-256
        (CborValue::Int(-2), CborValue::Bytes(x.to_vec())),
        (CborValue::Int(-3), CborValue::Bytes(y.to_vec())),
    ]);
    Ok(encode_cbor(&cose_map))
}

#[derive(Debug, Clone)]
pub struct CreatedPasskey {
    pub credential_id_b64url: String,
    pub key_value_pkcs8_b64url: String,
    pub public_key_spki_der: Vec<u8>,
    pub credential_id_bytes: Vec<u8>,
    pub authenticator_data: Vec<u8>,
    pub attestation_object: Vec<u8>,
    pub rp_id: String,
    pub counter: u32,
}

#[derive(Debug, Clone)]
pub struct SignedPasskeyAssertion {
    pub authenticator_data: Vec<u8>,
    pub signature_der: Vec<u8>,
    pub next_counter: u32,
}

pub fn create_passkey_credential(rp_id: &str) -> CryptoResult<CreatedPasskey> {
    let clean_rp = rp_id.trim();
    if clean_rp.is_empty() {
        return Err(CryptoError::PasskeyError("rpId must not be empty".to_string()));
    }

    let secret = SecretKey::random(&mut OsRng);
    let signing_key = SigningKey::from(&secret);
    let verifying_key = signing_key.verifying_key();
    let encoded_pt = verifying_key.to_encoded_point(false);
    let x = encoded_pt
        .x()
        .ok_or_else(|| CryptoError::PasskeyError("Missing P-256 x coord".to_string()))?;
    let y = encoded_pt
        .y()
        .ok_or_else(|| CryptoError::PasskeyError("Missing P-256 y coord".to_string()))?;

    let pkcs8_der = secret
        .to_pkcs8_der()
        .map_err(|e| CryptoError::PasskeyError(format!("PKCS#8 encode: {e}")))?;
    let spki_der = verifying_key
        .to_public_key_der()
        .map_err(|e| CryptoError::PasskeyError(format!("SPKI encode: {e}")))?;

    let cred_id = random_bytes(32);
    let cose_pub = encode_cose_p256_public_key(x.as_slice(), y.as_slice())?;
    let rp_hash = Sha256::digest(clean_rp.as_bytes());
    let aaguid = [0u8; 16];
    let flags: u8 = 0x5d; // UP (0x01) | UV (0x04) | BE (0x08) | BS (0x10) | AT (0x40)

    let mut auth_data = Vec::with_capacity(37 + 16 + 2 + cred_id.len() + cose_pub.len());
    auth_data.extend_from_slice(&rp_hash);
    auth_data.push(flags);
    auth_data.extend_from_slice(&0u32.to_be_bytes());
    auth_data.extend_from_slice(&aaguid);
    auth_data.extend_from_slice(&(cred_id.len() as u16).to_be_bytes());
    auth_data.extend_from_slice(&cred_id);
    auth_data.extend_from_slice(&cose_pub);

    let att_obj = encode_cbor(&CborValue::Map(vec![
        (
            CborValue::Text("fmt".to_string()),
            CborValue::Text("none".to_string()),
        ),
        (
            CborValue::Text("attStmt".to_string()),
            CborValue::Map(vec![]),
        ),
        (
            CborValue::Text("authData".to_string()),
            CborValue::Bytes(auth_data.clone()),
        ),
    ]));

    Ok(CreatedPasskey {
        credential_id_b64url: B64URL.encode(&cred_id),
        key_value_pkcs8_b64url: B64URL.encode(pkcs8_der.as_bytes()),
        public_key_spki_der: spki_der.as_bytes().to_vec(),
        credential_id_bytes: cred_id,
        authenticator_data: auth_data,
        attestation_object: att_obj,
        rp_id: clean_rp.to_string(),
        counter: 0,
    })
}

pub fn sign_passkey_assertion(
    pkcs8_b64url: &str,
    rp_id: &str,
    client_data_hash: &[u8],
    current_counter: u32,
) -> CryptoResult<SignedPasskeyAssertion> {
    if client_data_hash.len() != 32 {
        return Err(CryptoError::PasskeyError(format!(
            "clientDataHash must be 32 bytes, got {}",
            client_data_hash.len()
        )));
    }
    let pkcs8_der = B64URL
        .decode(pkcs8_b64url.trim())
        .map_err(|e| CryptoError::PasskeyError(format!("Invalid PKCS#8 Base64Url: {e}")))?;
    let secret = SecretKey::from_pkcs8_der(&pkcs8_der)
        .map_err(|e| CryptoError::PasskeyError(format!("PKCS#8 decode: {e}")))?;
    let signing_key = SigningKey::from(&secret);

    let next_counter = current_counter.saturating_add(1);
    let rp_hash = Sha256::digest(rp_id.trim().as_bytes());
    let flags: u8 = 0x1d; // UP (0x01) | UV (0x04) | BE (0x08) | BS (0x10)

    let mut auth_data = Vec::with_capacity(37);
    auth_data.extend_from_slice(&rp_hash);
    auth_data.push(flags);
    auth_data.extend_from_slice(&next_counter.to_be_bytes());

    let mut signed_payload = Vec::with_capacity(37 + 32);
    signed_payload.extend_from_slice(&auth_data);
    signed_payload.extend_from_slice(client_data_hash);

    let sig: Signature = signing_key.sign(&signed_payload);
    let der = sig.to_der();

    Ok(SignedPasskeyAssertion {
        authenticator_data: auth_data,
        signature_der: der.as_bytes().to_vec(),
        next_counter,
    })
}

pub fn verify_passkey_assertion(
    public_key_spki_der: &[u8],
    authenticator_data: &[u8],
    client_data_hash: &[u8],
    signature_der: &[u8],
) -> CryptoResult<bool> {
    let verifying_key = VerifyingKey::from_public_key_der(public_key_spki_der)
        .map_err(|e| CryptoError::PasskeyError(format!("SPKI decode: {e}")))?;
    let sig = Signature::from_der(signature_der)
        .map_err(|e| CryptoError::PasskeyError(format!("DER signature decode: {e}")))?;

    let mut signed_payload = Vec::with_capacity(authenticator_data.len() + client_data_hash.len());
    signed_payload.extend_from_slice(authenticator_data);
    signed_payload.extend_from_slice(client_data_hash);

    Ok(verifying_key.verify(&signed_payload, &sig).is_ok())
}
