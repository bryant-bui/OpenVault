use rand::{rngs::OsRng, RngCore};

use crate::error::{CryptoError, CryptoResult};

const EFF_WORDS_RAW: &str = include_str!("eff_wordlist.txt");

pub const PASSPHRASE_MIN_WORDS: usize = 3;
pub const PASSPHRASE_MAX_WORDS: usize = 12;
pub const PASSWORD_MIN_LENGTH: usize = 8;
pub const PASSWORD_MAX_LENGTH: usize = 128;

pub fn eff_wordlist() -> Vec<&'static str> {
    EFF_WORDS_RAW
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty())
        .collect()
}

fn secure_random_index(max_exclusive: usize) -> usize {
    debug_assert!(max_exclusive > 0);
    let limit = max_exclusive as u64;
    let max_valid = (u64::MAX / limit) * limit;
    loop {
        let val = OsRng.next_u64();
        if val < max_valid {
            return (val % limit) as usize;
        }
    }
}

pub fn generate_eff_passphrase(
    word_count: usize,
    separator: &str,
    capitalize: bool,
    include_number: bool,
) -> String {
    let words_list = eff_wordlist();
    let count = word_count.clamp(PASSPHRASE_MIN_WORDS, PASSPHRASE_MAX_WORDS);
    let mut selected: Vec<String> = Vec::with_capacity(count);

    for _ in 0..count {
        let mut word = words_list[secure_random_index(words_list.len())].to_string();
        if !separator.is_empty() && word.contains(separator) {
            word = word.replace(separator, "");
        }
        if capitalize {
            let mut chars = word.chars();
            if let Some(first) = chars.next() {
                word = first.to_uppercase().collect::<String>() + chars.as_str();
            }
        }
        selected.push(word);
    }

    if include_number && !selected.is_empty() {
        let idx = secure_random_index(selected.len());
        let num = secure_random_index(90) + 10;
        selected[idx].push_str(&num.to_string());
    }

    selected.join(separator)
}

pub fn generate_random_password(
    length: usize,
    upper: bool,
    lower: bool,
    digits: bool,
    symbols: bool,
    avoid_ambiguous: bool,
) -> CryptoResult<String> {
    let target_len = length.clamp(PASSWORD_MIN_LENGTH, PASSWORD_MAX_LENGTH);

    let filter_amb = |s: &str| -> String {
        if !avoid_ambiguous {
            return s.to_string();
        }
        s.chars()
            .filter(|c| !"0O1lI|`'\"".contains(*c))
            .collect()
    };

    let mut sets: Vec<String> = Vec::new();
    if upper {
        sets.push(filter_amb("ABCDEFGHIJKLMNOPQRSTUVWXYZ"));
    }
    if lower {
        sets.push(filter_amb("abcdefghijklmnopqrstuvwxyz"));
    }
    if digits {
        sets.push(filter_amb("0123456789"));
    }
    if symbols {
        sets.push("!@#$%^&*()-_=+[]{}|;:,.<>?".to_string());
    }

    if sets.is_empty() {
        return Err(CryptoError::InvalidInput(
            "Select at least one character set".to_string(),
        ));
    }

    let combined: Vec<char> = sets.iter().flat_map(|s| s.chars()).collect();
    let mut chars: Vec<char> = Vec::with_capacity(target_len);

    for set in &sets {
        let set_chars: Vec<char> = set.chars().collect();
        if !set_chars.is_empty() {
            chars.push(set_chars[secure_random_index(set_chars.len())]);
        }
    }
    while chars.len() < target_len {
        chars.push(combined[secure_random_index(combined.len())]);
    }

    // Fisher-Yates shuffle
    for i in (1..chars.len()).rev() {
        let j = secure_random_index(i + 1);
        chars.swap(i, j);
    }

    Ok(chars.into_iter().collect())
}
