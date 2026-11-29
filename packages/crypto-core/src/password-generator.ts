import { EFF_LARGE_WORDLIST } from "./eff-large-wordlist.js";

const LOWER = "abcdefghijklmnopqrstuvwxyz";
const LOWER_SAFE = "abcdefghijkmnopqrstuvwxyz"; // omits l
const UPPER = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
const UPPER_SAFE = "ABCDEFGHJKLMNPQRSTUVWXYZ"; // omits I, O
const DIGITS = "0123456789";
const DIGITS_SAFE = "23456789"; // omits 0, 1
const SYMBOLS = "!@#$%^&*()-_=+[]{};:,.<>?";

export interface PasswordGeneratorOptions {
  length: number;
  lowercase?: boolean;
  uppercase?: boolean;
  digits?: boolean;
  symbols?: boolean;
  avoidAmbiguous?: boolean;
}

/**
 * Unbiased uniform random integer in [0, max) using CSPRNG rejection sampling.
 */
export function secureRandomInt(max: number): number {
  if (!Number.isInteger(max) || max <= 0 || max > 0xffffffff) {
    throw new Error(`Invalid max value: ${max}`);
  }
  const range = 0x100000000;
  const limit = range - (range % max);
  const buf = new Uint32Array(1);
  while (true) {
    crypto.getRandomValues(buf);
    const val = buf[0]!;
    if (val < limit) {
      return val % max;
    }
  }
}

function pickChar(charset: string): string {
  return charset[secureRandomInt(charset.length)]!;
}

/**
 * Fisher-Yates shuffle backed by CSPRNG.
 */
function secureShuffle<T>(arr: T[]): T[] {
  for (let i = arr.length - 1; i > 0; i--) {
    const j = secureRandomInt(i + 1);
    const tmp = arr[i]!;
    arr[i] = arr[j]!;
    arr[j] = tmp;
  }
  return arr;
}

export function generatePassword(options: PasswordGeneratorOptions): string {
  const {
    length = 20,
    lowercase = true,
    uppercase = true,
    digits = true,
    symbols = true,
    avoidAmbiguous = false,
  } = options;

  const pools: string[] = [];
  if (lowercase) pools.push(avoidAmbiguous ? LOWER_SAFE : LOWER);
  if (uppercase) pools.push(avoidAmbiguous ? UPPER_SAFE : UPPER);
  if (digits) pools.push(avoidAmbiguous ? DIGITS_SAFE : DIGITS);
  if (symbols) pools.push(SYMBOLS);

  if (pools.length === 0) {
    throw new Error("At least one character set must be enabled");
  }
  if (!Number.isInteger(length) || length < pools.length || length > 128) {
    throw new Error(`Invalid password length: ${length}`);
  }

  const combined = pools.join("");
  const chars: string[] = [];

  // Guarantee at least one character from each enabled pool
  for (const pool of pools) {
    chars.push(pickChar(pool));
  }
  while (chars.length < length) {
    chars.push(pickChar(combined));
  }

  return secureShuffle(chars).join("");
}

/**
 * Passphrase wordlist (audit M-CR-4): the EFF Large Wordlist, 7,776 words.
 * The previous list had only 128 words — 4 words ≈ 28 bits, brute-forceable
 * offline if used as a master password. 5 words from this list ≈ 65 bits
 * (≈ 73 bits with the 2-digit number). Android `PasswordGenerator.kt` must
 * adopt the same list and defaults; until it does, passphrases generated on
 * Android remain at the old strength.
 */
export const PASSPHRASE_WORDS: readonly string[] = EFF_LARGE_WORDLIST;
export const PASSPHRASE_WORDLIST_SIZE = EFF_LARGE_WORDLIST.length; // 7776
/** Default word count (audit M-CR-4): was 4 (≈ 52 bits), now 5 (≈ 65 bits). */
export const PASSPHRASE_DEFAULT_WORD_COUNT = 5;
export const PASSPHRASE_MIN_WORD_COUNT = 3;
export const PASSPHRASE_MAX_WORD_COUNT = 10;

export interface PassphraseOptions {
  wordCount?: number;
  separator?: string;
  capitalize?: boolean;
  includeNumber?: boolean;
}

/**
 * Estimates the entropy (in bits) of a passphrase generated with the given
 * options, so the UI can display it (audit M-CR-4).
 *
 * - Each word: log2(7776) ≈ 12.92 bits (uniform draw from the EFF list).
 * - `includeNumber`: a 2-digit number (10–99) appended to one uniformly
 *   chosen word adds log2(wordCount × 90) bits.
 * - `capitalize`: adds NOTHING — it capitalises the first letter of every
 *   word deterministically, so an attacker knows it. It is a readability
 *   aid only; do not count it as entropy.
 * - `separator`: adds nothing (public formatting).
 *
 * Examples: 5 words ≈ 64.6 bits; 5 words + number ≈ 73.4 bits.
 * A passphrase used as a master password should be >= 5 words; 6 words
 * (≈ 77.5 bits, ≈ 86 bits with a number) is recommended for high-value vaults.
 */
export function estimatePassphraseEntropyBits(options: PassphraseOptions = {}): number {
  const {
    wordCount = PASSPHRASE_DEFAULT_WORD_COUNT,
    includeNumber = true,
  } = options;
  const count = Math.min(Math.max(PASSPHRASE_MIN_WORD_COUNT, wordCount), PASSPHRASE_MAX_WORD_COUNT);
  let bits = count * Math.log2(PASSPHRASE_WORDLIST_SIZE);
  if (includeNumber) {
    bits += Math.log2(count * 90);
  }
  return Math.round(bits * 10) / 10;
}

export interface GeneratedPassphrase {
  passphrase: string;
  wordCount: number;
  /** Estimated entropy in bits (see `estimatePassphraseEntropyBits`). */
  entropyBits: number;
  wordlistSize: number;
}

/** Like `generatePassphrase`, but also returns the entropy estimate for display. */
export function generatePassphraseWithEntropy(options: PassphraseOptions = {}): GeneratedPassphrase {
  const passphrase = generatePassphrase(options);
  const wordCount = Math.min(
    Math.max(PASSPHRASE_MIN_WORD_COUNT, options.wordCount ?? PASSPHRASE_DEFAULT_WORD_COUNT),
    PASSPHRASE_MAX_WORD_COUNT,
  );
  return {
    passphrase,
    wordCount,
    entropyBits: estimatePassphraseEntropyBits(options),
    wordlistSize: PASSPHRASE_WORDLIST_SIZE,
  };
}

export function generatePassphrase(options: PassphraseOptions = {}): string {
  const {
    wordCount = PASSPHRASE_DEFAULT_WORD_COUNT,
    separator = "-",
    capitalize = true,
    includeNumber = true,
  } = options;

  const count = Math.min(Math.max(PASSPHRASE_MIN_WORD_COUNT, wordCount), PASSPHRASE_MAX_WORD_COUNT);
  const words: string[] = [];
  for (let i = 0; i < count; i++) {
    let w = PASSPHRASE_WORDS[secureRandomInt(PASSPHRASE_WORDS.length)]!;
    // Four EFF words contain a hyphen; strip it when it would collide with
    // the separator so the output still splits into exactly `count` words.
    if (separator && w.includes(separator)) {
      w = w.split(separator).join("");
    }
    if (capitalize) {
      w = w[0]!.toUpperCase() + w.slice(1);
    }
    words.push(w);
  }
  if (includeNumber) {
    const idx = secureRandomInt(words.length);
    words[idx] = `${words[idx]}${secureRandomInt(90) + 10}`;
  }
  return words.join(separator);
}

export interface PasswordStrength {
  entropyBits: number;
  score: 0 | 1 | 2 | 3 | 4;
  label: "weak" | "fair" | "good" | "strong" | "excellent";
}

export function estimatePasswordStrength(password: string): PasswordStrength {
  if (!password) {
    return { entropyBits: 0, score: 0, label: "weak" };
  }
  let charsetSize = 0;
  if (/[a-z]/.test(password)) charsetSize += 26;
  if (/[A-Z]/.test(password)) charsetSize += 26;
  if (/[0-9]/.test(password)) charsetSize += 10;
  if (/[^a-zA-Z0-9]/.test(password)) charsetSize += 32;

  const entropyBits = Math.round(password.length * Math.log2(Math.max(charsetSize, 1)));

  if (entropyBits < 40) return { entropyBits, score: 0, label: "weak" };
  if (entropyBits < 60) return { entropyBits, score: 1, label: "fair" };
  if (entropyBits < 80) return { entropyBits, score: 2, label: "good" };
  if (entropyBits < 100) return { entropyBits, score: 3, label: "strong" };
  return { entropyBits, score: 4, label: "excellent" };
}
