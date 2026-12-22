import { generatePassphraseWithEntropy } from "@openvault/crypto-core";
import { Check, Copy, KeyRound, Plus, RefreshCw, X } from "../components/twotone.js";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { getBrowserLanguage, getStrings, type AppLanguage } from "../../shared/i18n.js";
import { ColorPassword } from "../components/ColorPassword.js";

interface GeneratorScreenProps {
  language?: AppLanguage;
  autoCopyOnGenerate?: boolean;
  onCopyText: (text: string, label: string) => Promise<void>;
  onUsePassword?: (password: string) => void;
  onClose?: () => void;
}
type GenMode = "random" | "passphrase" | "pronounceable" | "pin";
type SymbolSet = "all" | "url" | "basic";
const SYMBOL_SETS: Record<SymbolSet, string> = { all: "!@#$%&*?", url: "-_!@", basic: "!@#" };
const SYLLABLES = ["va","lo","ri","ka","zen","tu","mi","so","no","pa","xe","qu","ra","fi","do","sen"];

/** Unbiased CSPRNG integer in [0, max) via rejection sampling. Never Math.random. */
function secureInt(max: number): number {
  const limit = 0x100000000 - (0x100000000 % max);
  const buf = new Uint32Array(1);
  for (;;) {
    crypto.getRandomValues(buf);
    if (buf[0]! < limit) return buf[0]! % max;
  }
}
const pick = (pool: string) => pool[secureInt(pool.length)]!;
function secureShuffle<T>(items: T[]): T[] {
  const out = [...items];
  for (let i = out.length - 1; i > 0; i--) {
    const j = secureInt(i + 1);
    [out[i], out[j]] = [out[j]!, out[i]!];
  }
  return out;
}

export function GeneratorScreen({ language = getBrowserLanguage(), autoCopyOnGenerate = false, onCopyText, onUsePassword, onClose }: GeneratorScreenProps) {
  const s = getStrings(language);
  const vi = s.isVi;
  const [mode, setMode] = useState<GenMode>("random");
  const [length, setLength] = useState(20);
  const [wordCount, setWordCount] = useState(5);
  const [upper, setUpper] = useState(true);
  const [lower, setLower] = useState(true);
  const [digits, setDigits] = useState(true);
  const [symbols, setSymbols] = useState(true);
  const [symbolSet, setSymbolSet] = useState<SymbolSet>("all");
  const [avoidAmbiguous, setAvoidAmbiguous] = useState(false);
  const [startLetter, setStartLetter] = useState(false);
  const [noRepeat, setNoRepeat] = useState(true);
  const [password, setPassword] = useState("");
  const [entropyBits, setEntropyBits] = useState(0);
  const [copied, setCopied] = useState(false);
  const [spin, setSpin] = useState(0);
  const copyTimer = useRef<number | null>(null);

  const pools = useMemo(() => {
    const out: { id: string; chars: string }[] = [];
    if (upper) out.push({ id: "upper", chars: avoidAmbiguous ? "ABCDEFGHJKLMNPQRSTUVWXYZ" : "ABCDEFGHIJKLMNOPQRSTUVWXYZ" });
    if (lower) out.push({ id: "lower", chars: avoidAmbiguous ? "abcdefghijkmnopqrstuvwxyz" : "abcdefghijklmnopqrstuvwxyz" });
    if (digits) out.push({ id: "digits", chars: avoidAmbiguous ? "23456789" : "0123456789" });
    if (symbols) out.push({ id: "symbols", chars: SYMBOL_SETS[symbolSet] });
    return out;
  }, [upper, lower, digits, symbols, avoidAmbiguous, symbolSet]);

  const generate = useCallback((): { value: string; bits: number } => {
    if (mode === "passphrase") {
      const generated = generatePassphraseWithEntropy({ wordCount, separator: "-", capitalize: true, includeNumber: digits });
      return { value: generated.passphrase, bits: Math.round(generated.entropyBits) };
    }
    if (mode === "pin") {
      const pinLength = Math.min(12, Math.max(4, length > 12 ? 6 : length));
      let value = "";
      for (let i = 0; i < pinLength; i++) {
        let digit = String(secureInt(10));
        while (noRepeat && digit === value[value.length - 1]) digit = String(secureInt(10));
        value += digit;
      }
      return { value, bits: Math.round(pinLength * Math.log2(10)) };
    }
    if (mode === "pronounceable") {
      let body = "";
      let syllableCount = 0;
      while (body.length < Math.max(6, length - 2)) {
        body += SYLLABLES[secureInt(SYLLABLES.length)]!;
        syllableCount++;
      }
      body = body.slice(0, Math.max(6, length - 2));
      return { value: body + String(secureInt(90) + 10), bits: Math.round(syllableCount * Math.log2(SYLLABLES.length) + Math.log2(90)) };
    }
    const combined = pools.map((pool) => pool.chars).join("");
    const letterPools = pools.filter((pool) => pool.id === "upper" || pool.id === "lower");
    for (let attempt = 0; attempt < 200; attempt++) {
      const chars = pools.map((pool) => pick(pool.chars));
      while (chars.length < length) chars.push(pick(combined));
      const shuffled = secureShuffle(chars);
      if (startLetter && letterPools.length > 0 && !/[A-Za-z]/.test(shuffled[0]!)) {
        const letterIndex = shuffled.findIndex((char) => /[A-Za-z]/.test(char));
        if (letterIndex > 0) [shuffled[0], shuffled[letterIndex]] = [shuffled[letterIndex]!, shuffled[0]!];
      }
      if (noRepeat && shuffled.some((char, index) => index > 0 && char === shuffled[index - 1])) continue;
      return { value: shuffled.join(""), bits: Math.round(length * Math.log2(combined.length)) };
    }
    return { value: Array.from({ length }, () => pick(combined)).join(""), bits: Math.round(length * Math.log2(combined.length)) };
  }, [mode, wordCount, digits, length, noRepeat, pools, startLetter]);

  const regenerate = useCallback((userTriggered = false) => {
    const next = generate();
    setPassword(next.value);
    setEntropyBits(next.bits);
    setCopied(false);
    if (userTriggered && autoCopyOnGenerate) void onCopyText(next.value, vi ? "Đã tạo và sao chép mật khẩu mới" : "Generated and copied a new password");
  }, [generate, autoCopyOnGenerate, onCopyText, vi]);

  useEffect(() => { regenerate(false); }, [regenerate]);
  useEffect(() => () => { if (copyTimer.current !== null) window.clearTimeout(copyTimer.current); }, []);

  const strengthLevel = entropyBits >= 90 ? 4 : entropyBits >= 64 ? 3 : entropyBits >= 40 ? 2 : 1;
  const strengthLabel = mode === "pin"
    ? vi ? `PIN ${password.length} số` : `${password.length}-digit PIN`
    : `${strengthLevel >= 4 ? (vi ? "Tuyệt vời" : "Excellent") : strengthLevel === 3 ? (vi ? "Mạnh" : "Strong") : strengthLevel === 2 ? (vi ? "Tốt" : "Good") : vi ? "Cơ bản" : "Basic"} · ${entropyBits} bits`;
  const lengthLabel = mode === "passphrase"
    ? vi ? `${wordCount} từ` : `${wordCount} words`
    : mode === "pin" ? vi ? `${password.length} số` : `${password.length} digits`
    : vi ? `${length} ký tự` : `${length} characters`;

  const copyPassword = async (closeAfter = false) => {
    await onCopyText(password, vi ? "Đã sao chép mật khẩu" : "Copied password");
    setCopied(true);
    if (copyTimer.current !== null) window.clearTimeout(copyTimer.current);
    copyTimer.current = window.setTimeout(() => { setCopied(false); if (closeAfter) onClose?.(); }, 700);
  };
  const toggleChar = (value: boolean, setter: (next: boolean) => void) => {
    if (value && [upper, lower, digits, symbols].filter(Boolean).length <= 1) return;
    setter(!value);
  };
  const modes: { id: GenMode; label: string }[] = [
    { id: "random", label: vi ? "Ngẫu nhiên" : "Random" },
    { id: "passphrase", label: vi ? "Cụm từ" : "Passphrase" },
    { id: "pronounceable", label: vi ? "Dễ đọc" : "Pronounceable" },
    { id: "pin", label: vi ? "Mã PIN" : "PIN" },
  ];
  const charOptions = [
    { badge: "AB", label: vi ? "Chữ hoa" : "Uppercase", sub: "A–Z", value: upper, setter: setUpper },
    { badge: "ab", label: vi ? "Chữ thường" : "Lowercase", sub: "a–z", value: lower, setter: setLower },
    { badge: "09", label: vi ? "Chữ số" : "Digits", sub: "0–9", value: digits, setter: setDigits },
    { badge: "#@", label: vi ? "Ký tự" : "Symbols", sub: "!@#$", value: symbols, setter: setSymbols },
  ];
  const rules = [
    { label: vi ? "Tránh ký tự dễ nhầm" : "Avoid ambiguous characters", sub: vi ? "Loại bỏ 0, O, 1, l, I" : "Remove 0, O, 1, l, I", value: avoidAmbiguous, setter: setAvoidAmbiguous },
    { label: vi ? "Bắt đầu bằng chữ cái" : "Start with a letter", sub: vi ? "Tương thích hệ thống cũ" : "For older systems", value: startLetter, setter: setStartLetter },
    { label: vi ? "Không lặp ký tự liền kề" : "No adjacent repeats", sub: vi ? "Tránh aa, 11, ## liên tiếp" : "Avoid aa, 11, ##", value: noRepeat, setter: setNoRepeat },
  ];
  const switchButton = (value: boolean, onClick: () => void, label: string) => (
    <button type="button" role="switch" aria-checked={value} aria-label={label} data-on={value} className="ov-gen-switch" onClick={onClick}><span /></button>
  );

  return (
    <div className="ov-generator">
      <header className="ov-gen-head">
        <span className="ov-gen-head-icon"><KeyRound size={18} /></span>
        <div className="ov-gen-head-copy">
          <h2>{vi ? "Tạo mật khẩu" : "Password generator"}</h2>
          <p>{vi ? "Bảng điều khiển nhanh · Trượt bên phải" : "Quick panel · Right drawer"}</p>
        </div>
        <button type="button" className="ov-gen-round-btn" aria-label={vi ? "Tạo lại mật khẩu" : "Regenerate password"} onClick={() => { setSpin((v) => v + 360); regenerate(true); }}>
          <RefreshCw size={16} style={{ transform: `rotate(${spin}deg)` }} />
        </button>
        {onClose ? <button type="button" className="ov-gen-round-btn" aria-label={s.close} onClick={onClose}><X size={16} /></button> : null}
      </header>

      <main className="ov-gen-body ov-scroll">
        <section className="ov-gen-card">
          <div className="ov-gen-output-meta">
            <span className="ov-gen-entropy" data-level={strengthLevel}><span />{strengthLabel}</span>
            <strong>{lengthLabel}</strong>
          </div>
          <div className="ov-gen-output">
            <div className="ov-gen-output-value"><ColorPassword value={password} revealed /></div>
            <button type="button" className="ov-gen-copy-btn" aria-label={vi ? "Sao chép nhanh" : "Copy password"} onClick={() => void copyPassword(false)}>
              {copied ? <Check size={16} /> : <Copy size={16} />}
            </button>
          </div>
          <div className="ov-gen-segments" aria-hidden="true">
            {[1,2,3,4].map((segment) => <span key={segment} data-on={segment <= strengthLevel} data-level={strengthLevel} />)}
          </div>
          <div className="ov-gen-modes" role="tablist" aria-label={vi ? "Kiểu mật khẩu" : "Password type"}>
            {modes.map((item) => (
              <button key={item.id} type="button" role="tab" aria-selected={mode === item.id} data-active={mode === item.id} onClick={() => setMode(item.id)}>{item.label}</button>
            ))}
          </div>
        </section>

        <section className="ov-gen-card">
          <div className="ov-gen-length-head">
            <span>{mode === "passphrase" ? (vi ? "Số từ" : "Words") : vi ? "Độ dài" : "Length"}</span>
            <strong>{lengthLabel}</strong>
            <span className="ov-gen-stepper">
              <button type="button" aria-label={vi ? "Giảm độ dài" : "Decrease length"} onClick={() => mode === "passphrase" ? setWordCount((v) => Math.max(3, v - 1)) : setLength((v) => Math.max(mode === "pin" ? 4 : 8, v - 1))}><span className="ov-gen-minus" /></button>
              <button type="button" aria-label={vi ? "Tăng độ dài" : "Increase length"} onClick={() => mode === "passphrase" ? setWordCount((v) => Math.min(10, v + 1)) : setLength((v) => Math.min(mode === "pin" ? 12 : 32, v + 1))}><Plus size={15} /></button>
            </span>
          </div>
          <input type="range" min={mode === "passphrase" ? 3 : mode === "pin" ? 4 : 8} max={mode === "passphrase" ? 10 : mode === "pin" ? 12 : 32}
            value={mode === "passphrase" ? wordCount : mode === "pin" ? Math.min(12, Math.max(4, length > 12 ? 6 : length)) : length}
            onChange={(e) => mode === "passphrase" ? setWordCount(Number(e.target.value)) : setLength(Number(e.target.value))}
            className="ov-gen-slider" aria-label={mode === "passphrase" ? (vi ? "Số từ" : "Word count") : vi ? "Độ dài" : "Length"} />
          <div className="ov-gen-presets">
            <span>{vi ? "Mẫu nhanh" : "Presets"}</span>
            <button type="button" data-active={mode === "random" && length === 20} onClick={() => { setMode("random"); setLength(20); }}>{vi ? "Chuẩn" : "Standard"} <b>20</b></button>
            <button type="button" data-active={mode === "random" && length === 32} onClick={() => { setMode("random"); setLength(32); }}>{vi ? "Tối đa" : "Max"} <b>32</b></button>
            <button type="button" data-active={mode === "pin" && password.length === 6} onClick={() => { setMode("pin"); setLength(6); }}>PIN <b>{vi ? "6 số" : "6 digits"}</b></button>
          </div>
        </section>

        <section className="ov-gen-section">
          <h3>{vi ? "Thành phần ký tự" : "Character sets"}</h3>
          <div className="ov-gen-char-grid">
            {charOptions.map((option) => (
              <div key={option.badge} className="ov-gen-char" data-off={!option.value}>
                <span className="ov-gen-char-badge">{option.badge}</span>
                <span className="ov-gen-char-copy"><strong>{option.label}</strong><small>{option.sub}</small></span>
                {switchButton(option.value, () => toggleChar(option.value, option.setter), option.label)}
              </div>
            ))}
          </div>
        </section>

        <section className="ov-gen-card">
          <div className="ov-gen-symbol-head">
            <span>{vi ? "Nhóm ký tự đặc biệt" : "Symbol set"}</span>
            <strong>{symbolSet === "all" ? (vi ? "Đầy đủ" : "Full") : symbolSet === "url" ? (vi ? "An toàn URL" : "URL safe") : vi ? "Cơ bản" : "Basic"}</strong>
          </div>
          <div className="ov-gen-symbol-sets">
            <button type="button" data-active={symbolSet === "all"} onClick={() => setSymbolSet("all")}>!@#$%&amp;*?</button>
            <button type="button" data-active={symbolSet === "url"} onClick={() => setSymbolSet("url")}>{vi ? "An toàn URL" : "URL safe"}</button>
            <button type="button" data-active={symbolSet === "basic"} onClick={() => setSymbolSet("basic")}>{vi ? "Cơ bản (!@#)" : "Basic (!@#)"}</button>
          </div>
          <div className="ov-gen-rules">
            {rules.map((rule) => (
              <div key={rule.label} className="ov-gen-rule">
                <span><strong>{rule.label}</strong><small>{rule.sub}</small></span>
                {switchButton(rule.value, () => rule.setter(!rule.value), rule.label)}
              </div>
            ))}
          </div>
        </section>
      </main>

      <footer className="ov-gen-foot">
        <button type="button" onClick={() => { if (onUsePassword) { onUsePassword(password); void copyPassword(true); } else { void copyPassword(true); } }}>
          <Check size={17} />{copied ? (vi ? "Đã sao chép" : "Copied") : vi ? "Sao chép & dùng mật khẩu" : "Copy & use password"}
        </button>
      </footer>
    </div>
  );
}
