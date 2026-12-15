use serde::{Deserialize, Serialize};

pub const OV_KIND_FIELD: &str = "_ov_kind";
pub const OV_ICON_FIELD: &str = "_ov_icon";
pub const OV_ALLOW_SUBDOMAIN_FIELD: &str = "_ov_allow_subdomain";
pub const OV_CARD_THEME_FIELD: &str = "_ov_card_theme";
pub const OV_CARD_BRAND_COLOR_FIELD: &str = "_ov_card_brand_color";
pub const OV_PIN_FIELD: &str = "_ov_pin";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum VaultItemKind {
    Login,
    PaymentCard,
    BankAccount,
    CryptoWallet,
    MembershipCard,
    Passport,
    IdCard,
    DriverLicense,
    MedicalRecord,
    SecureNote,
    Identity,
    SoftwareLicense,
    SshKey,
    ApiCredential,
    Server,
    Wifi,
}

impl VaultItemKind {
    pub fn from_wire(raw: &str) -> Option<Self> {
        match raw.trim() {
            "login" => Some(Self::Login),
            "payment_card" => Some(Self::PaymentCard),
            "bank_account" => Some(Self::BankAccount),
            "crypto_wallet" => Some(Self::CryptoWallet),
            "membership_card" => Some(Self::MembershipCard),
            "passport" => Some(Self::Passport),
            "id_card" => Some(Self::IdCard),
            "driver_license" => Some(Self::DriverLicense),
            "medical_record" => Some(Self::MedicalRecord),
            "secure_note" => Some(Self::SecureNote),
            "identity" => Some(Self::Identity),
            "software_license" => Some(Self::SoftwareLicense),
            "ssh_key" => Some(Self::SshKey),
            "api_credential" => Some(Self::ApiCredential),
            "server" => Some(Self::Server),
            "wifi" => Some(Self::Wifi),
            _ => None,
        }
    }

    pub fn base_cipher_type(self) -> u8 {
        match self {
            Self::Login => 1,
            Self::PaymentCard => 3,
            Self::Identity => 4,
            _ => 2,
        }
    }

    pub fn secure_note_type(self) -> Option<u8> {
        match self {
            Self::Login | Self::PaymentCard | Self::Identity => None,
            Self::SoftwareLicense => Some(1),
            Self::Passport => Some(2),
            Self::IdCard => Some(3),
            _ => Some(0),
        }
    }
}

pub fn resolve_item_kind(
    cipher_type: u8,
    secure_note_type: Option<u8>,
    ov_kind_field: Option<&str>,
) -> VaultItemKind {
    if let Some(raw) = ov_kind_field {
        if let Some(parsed) = VaultItemKind::from_wire(raw) {
            return parsed;
        }
    }
    match cipher_type {
        1 => VaultItemKind::Login,
        3 => VaultItemKind::PaymentCard,
        4 => VaultItemKind::Identity,
        _ => match secure_note_type {
            Some(1) => VaultItemKind::SoftwareLicense,
            Some(2) => VaultItemKind::Passport,
            Some(3) => VaultItemKind::IdCard,
            _ => VaultItemKind::SecureNote,
        },
    }
}
