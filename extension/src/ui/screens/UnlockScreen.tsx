import { ArrowRight, Eye, EyeOff, KeyRound, Loader2, Lock, ShieldCheck } from "../components/twotone.js";
import { Fragment, useCallback, useEffect, useId, useRef, useState, type CSSProperties } from "react";
import { getBrowserLanguage, getStrings, type AppLanguage } from "../../shared/i18n.js";
import { normalizeAvatarDataUrl } from "../../shared/media.js";
import { AuthShell } from "../components/AuthShell.js";
import { sendBg } from "../components/bridge.js";
import { ConfirmDialog } from "../components/ConfirmDialog.js";

interface UnlockScreenProps {
  email?: string;
  accountName?: string | null;
  accountAvatarBase64?: string | null;
  language?: AppLanguage;
  pinEnabled: boolean;
  pinAvailableNow: boolean;
  pinRemainingAttempts: number;
  pinLength: number;
  onUnlocked: () => Promise<void>;
  onLoggedOut: () => Promise<void>;
  onRecover?: () => void;
}

type UnlockPhase = "idle" | "success" | "exit";

function initialsFor(label: string): string {
  const clean = label.includes("@") ? (label.split("@")[0] ?? "").replace(/[._-]+/g, " ") : label;
  const parts = clean.trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return "OV";
  if (parts.length === 1) return (parts[0] ?? "").slice(0, 2).toUpperCase();
  return ((parts[0]?.[0] ?? "") + (parts[parts.length - 1]?.[0] ?? "")).toUpperCase();
}

function UnlockOrb() {
  const uid = useId().replace(/[^a-zA-Z0-9_-]/g, "");
  const clipId = `ov-shackle-clip-${uid}`;
  const maskId = `ov-keyhole-mask-${uid}`;
  return (
    <div className="ov-unlock-orb" aria-hidden="true">
      <span className="ov-unlock-ripple is-1" />
      <span className="ov-unlock-ripple is-2" />
      <span className="ov-unlock-capsule">
        <svg className="ov-unlock-padlock" viewBox="0 0 40 38" fill="none">
          <defs>
            <clipPath id={clipId}>
              <rect x="-12" y="-12" width="66" height="28" />
            </clipPath>
            <mask id={maskId}>
              <rect x="0" y="0" width="40" height="38" fill="white" />
              <circle cx="20" cy="22.6" r="2.1" fill="black" />
              <path d="M18.85 23.8L18.35 27.6h3.3l-.5-3.8Z" fill="black" />
            </mask>
          </defs>
          <g clipPath={`url(#${clipId})`}>
            <path
              className="ov-unlock-shackle"
              d="M14 16V10.2a6 6 0 0 1 12 0V20.5"
              stroke="currentColor"
              strokeWidth="3.6"
              strokeLinecap="butt"
            />
          </g>
          <rect x="9" y="16" width="22" height="16.5" rx="3.2" fill="currentColor" mask={`url(#${maskId})`} />
        </svg>
      </span>
    </div>
  );
}

/**
 * PIN / Master Password Unlock Opt A from Bùi's Stitch code, rendered with the Android
 * design system. The padlock animation runs only after the background
 * worker has verified the PIN / master password; a wrong PIN, lockout
 * or error restores the inputs with no fake unlock.
 */
export function UnlockScreen({
  email = "",
  accountName,
  accountAvatarBase64,
  language = getBrowserLanguage(),
  pinEnabled,
  pinAvailableNow,
  pinRemainingAttempts,
  pinLength,
  onUnlocked,
  onLoggedOut,
  onRecover,
}: UnlockScreenProps) {
  const s = getStrings(language);
  const safeSlotCount = pinLength >= 4 && pinLength <= 8 ? pinLength : 6;
  const useSegmentedBoxes = pinLength >= 4 && pinLength <= 8;
  const avatarUrl = normalizeAvatarDataUrl(accountAvatarBase64);

  const [pinAvailable, setPinAvailable] = useState(pinAvailableNow);
  const [pinWiped, setPinWiped] = useState(false);
  const [remainingAttempts, setRemainingAttempts] = useState(pinRemainingAttempts);
  const [usePin, setUsePin] = useState(pinAvailableNow);
  const [pin, setPin] = useState("");
  const [pinFocused, setPinFocused] = useState(false);
  const [shakeKey, setShakeKey] = useState(0);
  const [phase, setPhase] = useState<UnlockPhase>("idle");
  const [masterPassword, setMasterPassword] = useState("");
  const [showMasterPassword, setShowMasterPassword] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [confirmLogout, setConfirmLogout] = useState(false);

  const pinInputRef = useRef<HTMLInputElement>(null);
  const masterInputRef = useRef<HTMLInputElement>(null);
  const submittingRef = useRef(false);
  const errorId = useId();
  const pinInputId = useId();
  const unlocking = phase !== "idle";

  useEffect(() => {
    setPinAvailable(pinAvailableNow);
    setPinWiped(false);
    setUsePin(pinAvailableNow);
    setRemainingAttempts(pinRemainingAttempts);
  }, [pinAvailableNow, pinRemainingAttempts]);

  useEffect(() => {
    if (usePin) pinInputRef.current?.focus();
    else masterInputRef.current?.focus();
  }, [usePin]);

  const finishUnlock = useCallback(async (mode: "pin" | "master" = "pin") => {
    const reduced = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
    if (reduced) {
      setPin("");
      setMasterPassword("");
      await onUnlocked();
      return;
    }
    // Verified already: converge boxes -> capsule -> padlock shackle
    // lift/rotate + ripples (CSS timeline), then split-exit hero/content.
    setPhase("success");
    await new Promise((r) => window.setTimeout(r, mode === "master" ? 1470 : 1540));
    setPin("");
    setMasterPassword("");
    setPhase("exit");
    await new Promise((r) => window.setTimeout(r, 500));
    await onUnlocked();
  }, [onUnlocked]);

  const submitPin = useCallback(
    async (candidatePin: string) => {
      if (!candidatePin || submittingRef.current) return;
      submittingRef.current = true;
      setError(null);
      setLoading(true);
      try {
        await sendBg({ type: "UNLOCK_WITH_PIN", pin: candidatePin });
        await finishUnlock("pin");
      } catch (err) {
        const msg = err instanceof Error ? err.message : s.isVi ? "Mã PIN không chính xác." : "Incorrect PIN.";
        setError(msg);
        setShakeKey((k) => k + 1);
        setPin("");
        if (msg.includes("hủy mã PIN") || msg.toLowerCase().includes("wiped")) {
          setPinAvailable(false);
          setPinWiped(true);
          setRemainingAttempts(0);
          setUsePin(false);
        } else {
          setRemainingAttempts((prev) => Math.max(0, prev - 1));
          window.requestAnimationFrame(() => pinInputRef.current?.focus());
        }
      } finally {
        setLoading(false);
        submittingRef.current = false;
      }
    },
    [finishUnlock, s.isVi],
  );

  const handlePinChange = (raw: string) => {
    if (loading || unlocking) return;
    setError(null);
    if (useSegmentedBoxes) {
      const cleaned = raw.replace(/\D/g, "").slice(0, safeSlotCount);
      setPin(cleaned);
      if (cleaned.length === safeSlotCount) void submitPin(cleaned);
    } else {
      setPin(raw);
    }
  };

  const handleMasterSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (loading || unlocking) return;
    if (!masterPassword) { masterInputRef.current?.focus(); return; }
    setError(null);
    setLoading(true);
    try {
      await sendBg({ type: "UNLOCK", masterPassword });
      await finishUnlock("master");
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : s.isVi
            ? "Mật khẩu chính không đúng."
            : "Incorrect master password.",
      );
      setShakeKey((k) => k + 1);
      setMasterPassword("");
      setShowMasterPassword(false);
      window.requestAnimationFrame(() => masterInputRef.current?.focus());
    } finally {
      setLoading(false);
    }
  };

  const handleConfirmLogout = async () => {
    setConfirmLogout(false);
    await sendBg({ type: "LOGOUT" });
    await onLoggedOut();
  };

  const splitAfterIndex = safeSlotCount === 6 ? 2 : safeSlotCount === 8 ? 3 : -1;
  const accountLabel = accountName?.trim() || email || (s.isVi ? "Tài khoản OpenVault" : "OpenVault account");

  return (
    <>
      <AuthShell
        shellClassName={`ov-unlock-shell is-${phase} ${usePin ? "is-pin-mode" : "is-master-mode"}`}
        heroTopAction={<span className="ov-unlock-ext-pill">Extension</span>}
        heroIcon={<Lock size={28} />}
        title={s.isVi ? "Kho mật khẩu đã được khóa" : "Your vault is locked"}
        description={
          usePin
            ? s.isVi
              ? `Nhập mã PIN ${safeSlotCount} chữ số để tiếp tục tự động điền và quản lý tài khoản.`
              : `Enter your ${safeSlotCount}-digit PIN to keep autofilling and managing accounts.`
            : s.isVi
              ? "Nhập Master Password để giải mã kho và tiếp tục tự động điền tài khoản."
              : "Enter your master password to decrypt the vault and keep autofilling accounts."
        }
        heroNote={
          <span className="ov-auth-account ov-unlock-account">
            {avatarUrl ? (
              <img src={avatarUrl} alt="" />
            ) : (
              <span className="ov-unlock-initials" aria-hidden="true">{initialsFor(accountLabel)}</span>
            )}
            <span>
              <small>{s.isVi ? "Xin chào," : "Hello,"}</small>
              <strong>{accountLabel}</strong>
            </span>
          </span>
        }
        heroFooter={
          <div className="ov-auth-hero-actions ov-unlock-hero-actions">
            {usePin ? (
              <button
                type="button"
                className="ov-auth-hero-link"
                onClick={() => {
                  setUsePin(false);
                  setPin("");
                  setError(null);
                }}
              >
                {s.isVi ? "Dùng Master Password" : "Use master password"}
              </button>
            ) : pinAvailable ? (
              <button
                type="button"
                className="ov-auth-hero-link"
                onClick={() => {
                  setUsePin(true);
                  setMasterPassword("");
                  setError(null);
                }}
              >
                {s.isVi ? "Dùng mã PIN" : "Use PIN"}
              </button>
            ) : (
              <span />
            )}
            <span className="ov-unlock-hero-links">
              {onRecover ? (
                <button type="button" className="ov-auth-hero-link is-muted" onClick={onRecover}>
                  {s.isVi ? "Khôi phục" : "Recover"}
                </button>
              ) : null}
              <button type="button" className="ov-auth-hero-link is-muted" onClick={() => setConfirmLogout(true)}>
                {s.signOut}
              </button>
            </span>
          </div>
        }
      >
        <div className="ov-auth-panel ov-unlock-panel">
          {pinEnabled && !pinAvailable && !pinWiped ? (
            <p className="ov-auth-notice">{s.pinRestartNotice}</p>
          ) : null}

          {usePin ? (
            <form
              onSubmit={(e) => {
                e.preventDefault();
                if (pin.length === safeSlotCount) void submitPin(pin);
                else pinInputRef.current?.focus();
              }}
              className="ov-unlock-form"
              noValidate
            >
              <div className="ov-auth-heading ov-unlock-heading">
                <h2>{s.isVi ? `Nhập mã PIN (${safeSlotCount})` : `Enter PIN (${safeSlotCount})`}</h2>
                <p>
                  {s.isVi
                    ? `Nhập ${safeSlotCount} chữ số PIN cá nhân từ bàn phím để mở khóa kho`
                    : `Type your ${safeSlotCount}-digit PIN to unlock the vault`}
                </p>
              </div>

              {useSegmentedBoxes ? (
                <div className="ov-pin-stage">
                  <div className="ov-pin-wrapper" onClick={() => pinInputRef.current?.focus()}>
                    <label htmlFor={pinInputId} className="sr-only">{s.enterPinPrompt}</label>
                    <input
                      ref={pinInputRef}
                      id={pinInputId}
                      type="password"
                      inputMode="numeric"
                      autoComplete="off"
                      maxLength={safeSlotCount}
                      value={pin}
                      disabled={loading || unlocking}
                      autoFocus
                      aria-invalid={error ? "true" : "false"}
                      aria-describedby={error ? errorId : undefined}
                      onFocus={() => setPinFocused(true)}
                      onBlur={() => setPinFocused(false)}
                      onChange={(e) => handlePinChange(e.target.value)}
                      className="ov-pin-native-input"
                    />
                    <div
                      key={shakeKey}
                      className={`ov-pin-slots ${shakeKey > 0 && error ? "ov-pin-shake" : ""}`}
                      aria-hidden="true"
                    >
                      {Array.from({ length: safeSlotCount }).map((_, idx) => {
                        const isFilled = idx < pin.length;
                        const isActive = pinFocused && !loading && idx === Math.min(pin.length, safeSlotCount - 1);
                        return (
                          <Fragment key={idx}>
                            <div
                              className="ov-pin-slot"
                              style={{ "--i": idx } as CSSProperties}
                              data-active={isActive ? "true" : "false"}
                              data-filled={isFilled ? "true" : "false"}
                              data-error={error ? "true" : "false"}
                              data-loading={loading || unlocking ? "true" : "false"}
                            >
                              {isFilled ? <span className="ov-pin-dot" /> : isActive ? <span className="ov-pin-caret" /> : null}
                            </div>
                            {idx === splitAfterIndex ? <div className="ov-pin-gap" /> : null}
                          </Fragment>
                        );
                      })}
                    </div>
                  </div>

                  <UnlockOrb />
                </div>
              ) : (
                <input
                  ref={pinInputRef}
                  id={pinInputId}
                  type="password"
                  inputMode="numeric"
                  autoComplete="off"
                  placeholder={s.enterPinPrompt}
                  value={pin}
                  disabled={loading || unlocking}
                  autoFocus
                  aria-invalid={error ? "true" : "false"}
                  aria-describedby={error ? errorId : undefined}
                  onChange={(e) => handlePinChange(e.target.value)}
                  className="ov-input font-mono-code ov-unlock-pin-input"
                />
              )}

              <div className="ov-unlock-status" aria-live="polite">
                {loading || unlocking ? (
                  <span><Loader2 size={14} className="animate-spin" /> {s.unlocking}</span>
                ) : error ? (
                  <span id={errorId} className="is-error">{error}</span>
                ) : (
                  <span>{s.isVi ? `Còn ${remainingAttempts} lần thử` : `${remainingAttempts} attempts left`}</span>
                )}
              </div>

              <div className="ov-unlock-footer">
                <button
                  type="submit"
                  disabled={loading || unlocking || pin.length !== safeSlotCount}
                  className="ov-btn-primary ov-auth-primary ov-auth-submit"
                >
                  <span>{loading || unlocking ? s.unlocking : s.isVi ? "Mở khóa kho" : "Unlock vault"}</span>
                  <ArrowRight size={17} />
                </button>
                <p className="ov-unlock-local-note">
                  <ShieldCheck size={15} />
                  {s.isVi ? "Giải mã ngay trên thiết bị này" : "Decrypted on this device"}
                </p>
              </div>
            </form>
          ) : (
            <form onSubmit={handleMasterSubmit} className="ov-unlock-form is-master">
              <div className="ov-auth-heading ov-unlock-heading">
                <h2>{s.isVi ? "Nhập Master Password" : "Enter Master Password"}</h2>
                <p>
                  {s.isVi
                    ? "Nhập mật khẩu chính của bạn để giải mã và mở khóa kho"
                    : "Enter your master password to decrypt and unlock the vault"}
                </p>
              </div>

              <div className="ov-master-stage">
                <div
                  key={shakeKey}
                  className={`ov-master-field-wrap ${shakeKey > 0 && error ? "ov-pin-shake is-error" : ""}`}
                >
                  <KeyRound size={18} aria-hidden="true" />
                  <input
                    ref={masterInputRef}
                    type={showMasterPassword ? "text" : "password"}
                    value={masterPassword}
                    disabled={loading || unlocking}
                    onChange={(e) => {
                      setMasterPassword(e.target.value);
                      if (error) setError(null);
                    }}
                    autoFocus
                    autoComplete="current-password"
                    placeholder={s.isVi ? "Nhập Master Password..." : "Enter Master Password..."}
                    aria-label="Master Password"
                    aria-invalid={error ? "true" : "false"}
                    aria-describedby={error ? errorId : undefined}
                  />
                  <button
                    type="button"
                    disabled={loading || unlocking}
                    onClick={() => setShowMasterPassword((v) => !v)}
                    aria-label={showMasterPassword ? s.hidePassword : s.showPassword}
                  >
                    {showMasterPassword ? <EyeOff size={17} /> : <Eye size={17} />}
                  </button>
                </div>
                <UnlockOrb />
              </div>

              {loading || unlocking || error ? (
                <div className="ov-unlock-status" aria-live="polite">
                  {error ? (
                    <span id={errorId} className="is-error">{error}</span>
                  ) : (
                    <span><Loader2 size={14} className="animate-spin" /> {s.unlocking}</span>
                  )}
                </div>
              ) : null}

              <div className="ov-unlock-footer is-master">
                <button
                  type="submit"
                  disabled={loading || unlocking}
                  className="ov-btn-primary ov-auth-primary ov-auth-submit"
                >
                  {loading || unlocking ? <Loader2 size={17} className="animate-spin" /> : null}
                  <span>{loading || unlocking ? s.unlocking : s.isVi ? "Mở khóa kho" : "Unlock vault"}</span>
                  {!loading && !unlocking ? <ArrowRight size={17} /> : null}
                </button>
                <p className="ov-unlock-local-note">
                  <ShieldCheck size={15} />
                  {s.isVi ? "Giải mã ngay trên thiết bị này" : "Decrypted on this device"}
                </p>
              </div>
            </form>
          )}
        </div>
      </AuthShell>

      <ConfirmDialog
        open={confirmLogout}
        title={s.signOutTitle}
        description={s.signOutDesc}
        confirmLabel={s.signOut}
        onConfirm={() => void handleConfirmLogout()}
        onCancel={() => setConfirmLogout(false)}
      />
    </>
  );
}
