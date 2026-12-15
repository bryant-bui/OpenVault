use thiserror::Error;

#[derive(Debug, Error)]
pub enum CryptoError {
    #[error("Invalid input: {0}")]
    InvalidInput(String),

    #[error("Invalid KDF configuration: {0}")]
    InvalidKdfConfig(String),

    #[error("Invalid CipherString: {0}")]
    InvalidCipherString(String),

    #[error("MAC verification failed")]
    MacVerificationFailed,

    #[error("Decryption failed: {0}")]
    DecryptionFailed(String),

    #[error("Invalid TOTP input: {0}")]
    InvalidTotp(String),

    #[error("Invalid recovery key: {0}")]
    InvalidRecoveryKey(String),

    #[error("Invalid binary envelope: {0}")]
    InvalidEnvelope(String),

    #[error("Passkey error: {0}")]
    PasskeyError(String),
}

pub type CryptoResult<T> = Result<T, CryptoError>;
