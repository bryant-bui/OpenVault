import { ArrowRight, Eye, EyeOff, Loader2, Lock, ShieldCheck } from "../components/twotone.js";
import { Fragment, useCallback, useEffect, useId, useRef, useState } from "react";
import { getBrowserLanguage, getStrings, type AppLanguage } from "../../shared/i18n.js";
import { normalizeAvatarDataUrl } from "../../shared/media.js";
import { AuthShell } from "../components/AuthShell.js";
import { sendBg } from "../components/bridge.js";
import { ConfirmDialog } from "../components/ConfirmDialog.js";
import { OpenVaultLogo } from "../components/OpenVaultLogo.js";

interface UnlockScreenProps {
  email?: string;
  accountAvatarBase64?: string | null;
  language?: AppLanguage;
  pinEnabled: boolean;
  pinAvailableNow: boolean;
  pinRemainingAttempts: number;
  pinLength: number;
  onUnlocked: () => Promise<void>;
  onLoggedOut: () => Promise<void>;
}

/**
 * Group 1 unlock screens: Stitch two-column layout with the Android
 * design system. PIN auto-submits on the final digit; master password
 * uses a full-width primary action. Security behaviour is unchanged.
 */
export function UnlockScreen({
  email = "",
  accountAvatarBase64,
  language = getBrowserLanguage(),
  pinEnabled,
  pinAvailableNow,
  pinRemainingAttempts,
  pinLength,
  onUnlocked,
  onLoggedOut,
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
  const [unlocking, setUnlocking] = useState(false);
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

  const finishUnlock = useCallback(async () => {
    setUnlocking(true);
    const reduced = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
    if (!reduced) await new Promise((r) => window.setTimeout(r, 240));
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
        setPin("");
        await finishUnlock();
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
    if (!masterPassword || loading || unlocking) return;
    setError(null);
    setLoading(true);
    try {
      await sendBg({ type: "UNLOCK", masterPassword });
      setMasterPassword("");
      await finishUnlock();
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : s.isVi
            ? "Mật khẩu chính không đúng."
            : "Incorrect master password.",
      );
      setShakeKey((k) => k + 1);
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
  const accountLabel = email || (s.isVi ? "Tài khoản OpenVault" : "OpenVault account");

  return (
    <>
      <AuthShell
        eyebrow={s.isVi ? "Kho đang khóa" : "Vault locked"}
        title={s.isVi ? "Kho mật khẩu đã được khóa" : "Your vault is locked"}
        description={
          usePin
            ? s.isVi
              ? `Nhập mã PIN ${safeSlotCount} chữ số để tiếp tục.`
              : `Enter your ${safeSlotCount}-digit PIN to continue.`
            : s.isVi
              ? "Nhập mật khẩu chính để mở kho và tiếp tục."
              : "Enter your master password to open your vault."
        }
        heroNote={
          <span className="ov-auth-account">
            {avatarUrl ? <img src={avatarUrl} alt="" /> : <OpenVaultLogo variant="light" size={34} />}
            <span>
              <small>{s.isVi ? "Xin chào" : "Hello"}</small>
              <strong>{accountLabel}</strong>
            </span>
          </span>
        }
        heroFooter={
          <div className="ov-auth-hero-actions">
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
                {s.useMasterPassword}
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
                {s.usePin(remainingAttempts)}
              </button>
            ) : (
              <span />
            )}
            <button type="button" className="ov-auth-hero-link" onClick={() => setConfirmLogout(true)}>
              {s.signOut}
            </button>
          </div>
        }
      >
        <div className="ov-auth-panel ov-unlock-panel">
          {pinEnabled && !pinAvailable && !pinWiped ? (
            <p className="ov-auth-notice">{s.pinRestartNotice}</p>
          ) : null}

          <div className={`ov-unlock-mark ${unlocking ? "is-unlocking" : ""}`} aria-hidden="true">
            <OpenVaultLogo size={72} rotated={unlocking} />
          </div>

          {usePin ? (
            <form
              onSubmit={(e) => {
                e.preventDefault();
                if (pin.length >= 4) void submitPin(pin);
              }}
              className="ov-unlock-form"
              noValidate
            >
              <div className="ov-auth-heading ov-unlock-heading">
                <h2>{loading || unlocking ? s.unlocking : `${s.enterPinPrompt} (${safeSlotCount})`}</h2>
                <p>
                  {s.isVi
                    ? "Nhập đủ số, kho sẽ tự mở."
                    : "The vault opens as soon as the PIN is complete."}
                </p>
              </div>

              {useSegmentedBoxes ? (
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
              ) : (
                <>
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
                  <button type="submit" disabled={loading || unlocking || pin.length < 4} className="ov-btn-primary ov-auth-primary ov-auth-submit">
                    <span>{loading || unlocking ? s.unlocking : s.unlockHeading}</span>
                    <ArrowRight size={17} />
                  </button>
                </>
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
            </form>
          ) : (
            <form onSubmit={handleMasterSubmit} className="ov-unlock-form">
              <div className="ov-auth-heading ov-unlock-heading">
                <h2>{s.isVi ? "Nhập mật khẩu chính" : "Enter master password"}</h2>
                <p>{s.isVi ? "Mật khẩu chỉ dùng để mở kho trên thiết bị này." : "It only unlocks the vault on this device."}</p>
              </div>
              <label className="ov-auth-field">
                <span>{s.isVi ? "Mật khẩu chính" : "Master password"}</span>
                <span
                  key={shakeKey}
                  className={`ov-auth-input-wrap ${shakeKey > 0 && error ? "ov-pin-shake is-error" : ""}`}
                >
                  <Lock size={16} />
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
                    placeholder={s.isVi ? "Nhập mật khẩu chính" : "Enter master password"}
                    aria-invalid={error ? "true" : "false"}
                    aria-describedby={error ? errorId : undefined}
                  />
                  <button
                    type="button"
                    onClick={() => setShowMasterPassword((v) => !v)}
                    aria-label={showMasterPassword ? s.hidePassword : s.showPassword}
                  >
                    {showMasterPassword ? <EyeOff size={17} /> : <Eye size={17} />}
                  </button>
                </span>
              </label>
              <div className="ov-unlock-status" aria-live="polite">
                {error ? <span id={errorId} className="is-error">{error}</span> : <span>{s.isVi ? "OpenVault đang khóa." : "OpenVault is locked."}</span>}
              </div>
              <button
                type="submit"
                disabled={loading || unlocking || !masterPassword}
                className="ov-btn-primary ov-auth-primary ov-auth-submit"
              >
                {loading || unlocking ? <Loader2 size={17} className="animate-spin" /> : null}
                <span>{loading || unlocking ? s.unlocking : s.isVi ? "Mở khóa kho" : "Unlock vault"}</span>
                {!loading && !unlocking ? <ArrowRight size={17} /> : null}
              </button>
            </form>
          )}

          <p className="ov-unlock-local-note">
            <ShieldCheck size={15} />
            {s.isVi ? "Giải mã ngay trên thiết bị này" : "Decrypted on this device"}
          </p>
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
