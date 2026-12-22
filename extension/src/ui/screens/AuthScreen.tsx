import { estimatePasswordStrength } from "@openvault/crypto-core";
import {
  ArrowLeft,
  ArrowRight,
  Check,
  Copy,
  Eye,
  EyeOff,
  Fingerprint,
  Globe,
  KeyRound,
  Loader2,
  Lock,
  RefreshCw,
  ShieldCheck,
  Sparkles,
} from "../components/twotone.js";
import { useMemo, useState } from "react";
import { isInsecureServerUrl } from "../../shared/api.js";
import { DEFAULT_SERVER_URL } from "../../shared/constants.js";
import type { AppLanguage } from "../../shared/i18n.js";
import { AuthShell } from "../components/AuthShell.js";
import { sendBg } from "../components/bridge.js";

interface AuthScreenProps {
  initialServerUrl: string;
  language?: AppLanguage;
  onAuthenticated: () => Promise<void>;
  onToast: (text: string, tone?: "info" | "success" | "error") => void;
}

type AuthMode = "onboarding" | "login" | "register" | "register-step2" | "recovery";

const ONBOARDING_SEEN_KEY = "ov_ext_onboarding_seen";
const USERNAME_RE = /^[a-z0-9][a-z0-9._-]{2,31}$/;

function initialMode(): AuthMode {
  try {
    const hash = window.location.hash.replace(/^#/, "");
    if (hash === "login" || hash === "register" || hash === "recovery" || hash === "onboarding") {
      return hash;
    }
    return localStorage.getItem(ONBOARDING_SEEN_KEY) === "1" ? "login" : "onboarding";
  } catch {
    return "onboarding";
  }
}

function markOnboardingSeen() {
  try {
    localStorage.setItem(ONBOARDING_SEEN_KEY, "1");
  } catch {
    // Storage can be unavailable in some extension contexts; onboarding
    // simply shows again next time instead of blocking sign-in.
  }
}

interface RegisterResult {
  email: string;
  serverUrl: string;
  recoveryKey: string | null;
  recoveryKitConfigured: boolean;
}

export function AuthScreen({
  initialServerUrl,
  language = "en",
  onAuthenticated,
  onToast,
}: AuthScreenProps) {
  const isVi = language === "vi";
  const [mode, setMode] = useState<AuthMode>(initialMode);
  const [serverUrl, setServerUrl] = useState(initialServerUrl || DEFAULT_SERVER_URL);
  const [showServerConfig, setShowServerConfig] = useState(false);
  const [name, setName] = useState("");
  const [username, setUsername] = useState("");
  const [email, setEmail] = useState("");
  const [masterPassword, setMasterPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [recoveryKeyInput, setRecoveryKeyInput] = useState("");
  const [newPassword, setNewPassword] = useState("");
  const [confirmNewPassword, setConfirmNewPassword] = useState("");

  const [createdRecoveryKey, setCreatedRecoveryKey] = useState<string | null>(null);
  const [recoveryKitConfigured, setRecoveryKitConfigured] = useState(false);
  const [recoverySaved, setRecoverySaved] = useState(false);
  const [setupPin, setSetupPin] = useState("");
  const [setupPinConfirm, setSetupPinConfirm] = useState("");

  const strength = estimatePasswordStrength(masterPassword);
  const serverUrlInsecure = isInsecureServerUrl(serverUrl);
  const serverHost = useMemo(() => serverUrl.replace(/^https?:\/\//, ""), [serverUrl]);

  const go = (next: AuthMode) => {
    setError(null);
    setMode(next);
  };

  const leaveOnboarding = (next: AuthMode) => {
    markOnboardingSeen();
    go(next);
  };

  const validateServer = (): boolean => {
    if (!serverUrlInsecure) return true;
    setError(
      isVi
        ? "Máy chủ phải dùng HTTPS. Chỉ localhost/127.0.0.1 được dùng http://."
        : "Server must use HTTPS. Only localhost/127.0.0.1 may use http://.",
    );
    setShowServerConfig(true);
    return false;
  };

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    if (!validateServer()) return;
    if (!email.trim() || !masterPassword) {
      setError(
        isVi
          ? "Nhập tên đăng nhập/email và mật khẩu chính."
          : "Enter your username/email and master password.",
      );
      return;
    }
    setSubmitting(true);
    try {
      await sendBg({
        type: "LOGIN",
        serverUrl,
        email: email.trim(),
        masterPassword,
      });
      setMasterPassword("");
      markOnboardingSeen();
      onToast(isVi ? "Đăng nhập thành công." : "Signed in.", "success");
      await onAuthenticated();
    } catch (err) {
      setError(err instanceof Error ? err.message : isVi ? "Không thể kết nối máy chủ." : "Unable to reach server.");
    } finally {
      setSubmitting(false);
    }
  };

  const handleRegisterStep1 = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    if (!validateServer()) return;
    const cleanUsername = username.trim().toLowerCase();
    if (!email.trim() || !masterPassword) {
      setError(isVi ? "Nhập email và mật khẩu chính." : "Enter your email and master password.");
      return;
    }
    if (cleanUsername && !USERNAME_RE.test(cleanUsername)) {
      setError(
        isVi
          ? "Tên đăng nhập gồm 3–32 ký tự chữ thường, số, dấu chấm, gạch dưới hoặc gạch ngang."
          : "Username must be 3–32 lowercase letters, numbers, dots, underscores or hyphens.",
      );
      return;
    }
    if (masterPassword.length < 10) {
      setError(
        isVi
          ? "Mật khẩu chính cần ít nhất 10 ký tự."
          : "Master password needs at least 10 characters.",
      );
      return;
    }
    if (masterPassword !== confirmPassword) {
      setError(isVi ? "Mật khẩu xác nhận không khớp." : "Passwords do not match.");
      return;
    }
    setSubmitting(true);
    try {
      const result = await sendBg<RegisterResult>({
        type: "REGISTER",
        serverUrl,
        email: email.trim(),
        username: cleanUsername || undefined,
        name: name.trim(),
        masterPassword,
        masterPasswordHint: undefined,
      });
      setMasterPassword("");
      setConfirmPassword("");
      setCreatedRecoveryKey(result.recoveryKey);
      setRecoveryKitConfigured(result.recoveryKitConfigured);
      setRecoverySaved(false);
      markOnboardingSeen();
      go("register-step2");
    } catch (err) {
      setError(err instanceof Error ? err.message : isVi ? "Không thể kết nối máy chủ." : "Unable to reach server.");
    } finally {
      setSubmitting(false);
    }
  };

  const handleRegisterStep2 = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    if (createdRecoveryKey && !recoverySaved) {
      setError(
        isVi
          ? "Hãy lưu khóa khôi phục rồi xác nhận trước khi tiếp tục."
          : "Save the recovery key and confirm before continuing.",
      );
      return;
    }
    if (setupPin || setupPinConfirm) {
      if (!/^\d{6}$/.test(setupPin)) {
        setError(isVi ? "Mã PIN phải gồm đúng 6 chữ số." : "PIN must be exactly 6 digits.");
        return;
      }
      if (setupPin !== setupPinConfirm) {
        setError(isVi ? "Hai mã PIN không khớp." : "PINs do not match.");
        return;
      }
    }
    setSubmitting(true);
    try {
      if (setupPin) {
        await sendBg({ type: "SET_PIN", pin: setupPin, requireMasterOnRestart: true });
      }
      setSetupPin("");
      setSetupPinConfirm("");
      setCreatedRecoveryKey(null);
      onToast(isVi ? "Đã tạo tài khoản OpenVault." : "OpenVault account created.", "success");
      await onAuthenticated();
    } catch (err) {
      setError(err instanceof Error ? err.message : isVi ? "Chưa lưu được mã PIN." : "Could not save the PIN.");
    } finally {
      setSubmitting(false);
    }
  };

  const handleRecovery = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    if (!validateServer()) return;
    if (!email.trim() || !recoveryKeyInput.trim() || !newPassword) {
      setError(
        isVi
          ? "Nhập email, khóa khôi phục và mật khẩu mới."
          : "Enter your email, recovery key and new password.",
      );
      return;
    }
    if (newPassword.length < 10) {
      setError(
        isVi
          ? "Mật khẩu mới cần ít nhất 10 ký tự."
          : "New password needs at least 10 characters.",
      );
      return;
    }
    if (newPassword !== confirmNewPassword) {
      setError(isVi ? "Mật khẩu xác nhận không khớp." : "Passwords do not match.");
      return;
    }
    setSubmitting(true);
    try {
      await sendBg({
        type: "RECOVER_ACCOUNT",
        serverUrl,
        email: email.trim(),
        recoveryKey: recoveryKeyInput.trim(),
        newMasterPassword: newPassword,
      });
      setRecoveryKeyInput("");
      setNewPassword("");
      setConfirmNewPassword("");
      markOnboardingSeen();
      onToast(
        isVi ? "Đã khôi phục tài khoản. Hãy giữ khóa khôi phục ở nơi an toàn." : "Account recovered. Keep your recovery key somewhere safe.",
        "success",
      );
      await onAuthenticated();
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : isVi
            ? "Email hoặc khóa khôi phục không đúng."
            : "Email or recovery key is incorrect.",
      );
    } finally {
      setSubmitting(false);
    }
  };

  const copyRecoveryKey = async () => {
    if (!createdRecoveryKey) return;
    try {
      await navigator.clipboard.writeText(createdRecoveryKey);
      onToast(isVi ? "Đã sao chép khóa khôi phục." : "Recovery key copied.", "success");
    } catch {
      onToast(isVi ? "Không sao chép được. Hãy chép lại thủ công." : "Copy failed. Write it down manually.", "error");
    }
  };

  const serverField = (
    <div className="ov-auth-server">
      <button
        type="button"
        onClick={() => setShowServerConfig((v) => !v)}
        aria-expanded={showServerConfig}
      >
        <span>
          <Globe size={16} />
          <span className="ov-auth-server-copy">
            <strong>{isVi ? "Máy chủ đồng bộ" : "Sync server"}</strong>
            <small>{serverHost}</small>
          </span>
        </span>
        <span className="ov-auth-link">{showServerConfig ? (isVi ? "Ẩn" : "Hide") : isVi ? "Đổi" : "Change"}</span>
      </button>
      {showServerConfig ? (
        <div className="ov-auth-server-edit">
          <input
            type="url"
            className="ov-input"
            value={serverUrl}
            onChange={(e) => setServerUrl(e.target.value)}
            placeholder="https://openvault-api.your-account.workers.dev"
            aria-label={isVi ? "Địa chỉ máy chủ" : "Server address"}
          />
          {serverUrlInsecure ? (
            <p className="ov-auth-error">
              {isVi
                ? "Máy chủ http:// không an toàn. Hãy dùng HTTPS; chỉ localhost/127.0.0.1 được dùng http://."
                : "An http:// server is insecure. Use HTTPS; only localhost/127.0.0.1 may use http://."}
            </p>
          ) : null}
        </div>
      ) : null}
    </div>
  );

  const passwordField = (
    label: string,
    value: string,
    onChange: (value: string) => void,
    autoComplete: string,
    placeholder: string,
  ) => (
    <label className="ov-auth-field">
      <span>{label}</span>
      <span className="ov-auth-input-wrap">
        <Lock size={16} />
        <input
          type={showPassword ? "text" : "password"}
          value={value}
          onChange={(e) => onChange(e.target.value)}
          autoComplete={autoComplete}
          placeholder={placeholder}
        />
        <button
          type="button"
          onClick={() => setShowPassword((v) => !v)}
          aria-label={showPassword ? (isVi ? "Ẩn mật khẩu" : "Hide password") : isVi ? "Hiện mật khẩu" : "Show password"}
        >
          {showPassword ? <EyeOff size={17} /> : <Eye size={17} />}
        </button>
      </span>
    </label>
  );

  if (mode === "onboarding") {
    const features = [
      {
        icon: ShieldCheck,
        title: isVi ? "Chỉ bạn mở được kho" : "Only you can open it",
        body: isVi ? "Dữ liệu được mã hóa trước khi đồng bộ." : "Data is encrypted before it syncs.",
      },
      {
        icon: Sparkles,
        title: isVi ? "Tự điền nhanh" : "Fast autofill",
        body: isVi ? "Mật khẩu, passkey và mã 2FA ngay trên trình duyệt." : "Passwords, passkeys and 2FA in your browser.",
      },
      {
        icon: KeyRound,
        title: "Vault+",
        body: isVi ? "Giữ tài liệu quan trọng trong két riêng." : "Keep important documents in a separate safe.",
      },
      {
        icon: RefreshCw,
        title: isVi ? "Đồng bộ mọi thiết bị" : "Syncs everywhere",
        body: isVi ? "Kho của bạn luôn sẵn sàng khi cần." : "Your vault is ready whenever you are.",
      },
    ];
    return (
      <AuthShell
        eyebrow={isVi ? "Chào mừng" : "Welcome"}
        title={isVi ? "Bảo mật mọi tài khoản ngay trên trình duyệt" : "Protect every account in your browser"}
        description={
          isVi
            ? "Chỉ bạn giữ chìa khóa mở kho của mình."
            : "Only you hold the key to your vault."
        }
        heroFooter={
          <button type="button" className="ov-auth-hero-link" onClick={() => leaveOnboarding("login")}>
            {isVi ? "Bỏ qua" : "Skip"}
          </button>
        }
      >
        <div className="ov-auth-panel ov-auth-onboarding">
          <div className="ov-auth-topline">
            <span>{isVi ? "Trình quản lý mật khẩu mã nguồn mở" : "Open-source password manager"}</span>
            <button type="button" className="ov-auth-link" onClick={() => leaveOnboarding("login")}>
              {isVi ? "Đã có tài khoản? Đăng nhập" : "Already have an account? Sign in"}
            </button>
          </div>
          <div className="ov-auth-feature-grid">
            {features.map((feature) => {
              const Icon = feature.icon;
              return (
                <article key={feature.title}>
                  <span className="ov-auth-feature-icon"><Icon size={20} /></span>
                  <h2>{feature.title}</h2>
                  <p>{feature.body}</p>
                </article>
              );
            })}
          </div>
          <div className="ov-auth-actions">
            <button type="button" className="ov-btn-ghost ov-auth-secondary" onClick={() => leaveOnboarding("login")}>
              {isVi ? "Đăng nhập" : "Sign in"}
            </button>
            <button type="button" className="ov-btn-primary ov-auth-primary" onClick={() => leaveOnboarding("register")}>
              <span>{isVi ? "Tạo tài khoản mới" : "Create account"}</span>
              <ArrowRight size={17} />
            </button>
          </div>
        </div>
      </AuthShell>
    );
  }

  if (mode === "register-step2") {
    return (
      <AuthShell
        eyebrow={isVi ? "Bước 2 / 2" : "Step 2 / 2"}
        title={isVi ? "Mã PIN và khóa khôi phục" : "PIN and recovery key"}
        description={
          isVi
            ? "Lưu khóa khôi phục để lấy lại kho khi quên mật khẩu chính."
            : "Save the recovery key so you can regain your vault if you forget your master password."
        }
        heroNote={
          <span className="ov-auth-hero-check">
            <ShieldCheck size={17} />
            {isVi ? "Khóa chỉ hiện lần này. Máy chủ không giữ bản rõ." : "Shown once. The server never stores it in plain text."}
          </span>
        }
      >
        <form className="ov-auth-panel" onSubmit={handleRegisterStep2}>
          <div className="ov-auth-heading">
            <h2>{isVi ? "Hoàn tất thiết lập" : "Finish setup"}</h2>
            <p>{isVi ? "PIN là tùy chọn. Khóa khôi phục thì bắt buộc lưu." : "The PIN is optional. Saving the recovery key is not."}</p>
          </div>

          {createdRecoveryKey && recoveryKitConfigured ? (
            <div className="ov-auth-recovery-key">
              <div>
                <span>{isVi ? "Khóa khôi phục" : "Recovery key"}</span>
                <button type="button" className="ov-auth-link" onClick={() => void copyRecoveryKey()}>
                  <Copy size={15} /> {isVi ? "Sao chép" : "Copy"}
                </button>
              </div>
              <code>{createdRecoveryKey}</code>
              <label className="ov-auth-check">
                <input
                  type="checkbox"
                  checked={recoverySaved}
                  onChange={(e) => setRecoverySaved(e.target.checked)}
                />
                <span>{isVi ? "Tôi đã lưu khóa ở nơi an toàn" : "I saved this key somewhere safe"}</span>
              </label>
            </div>
          ) : (
            <p className="ov-auth-warning">
              {isVi
                ? "Tài khoản đã tạo nhưng chưa thiết lập được khóa khôi phục trên máy chủ. Hãy tạo khóa trong app Android sau khi vào kho."
                : "Your account was created, but the recovery key could not be set up on the server. Create one in the Android app after entering your vault."}
            </p>
          )}

          <div className="ov-auth-two-col">
            <label className="ov-auth-field">
              <span>{isVi ? "Mã PIN 6 số (tùy chọn)" : "6-digit PIN (optional)"}</span>
              <span className="ov-auth-input-wrap">
                <Fingerprint size={16} />
                <input
                  type="password"
                  inputMode="numeric"
                  autoComplete="off"
                  maxLength={6}
                  value={setupPin}
                  onChange={(e) => setSetupPin(e.target.value.replace(/\D/g, "").slice(0, 6))}
                  placeholder="••••••"
                />
              </span>
            </label>
            <label className="ov-auth-field">
              <span>{isVi ? "Nhập lại PIN" : "Confirm PIN"}</span>
              <span className="ov-auth-input-wrap">
                <Fingerprint size={16} />
                <input
                  type="password"
                  inputMode="numeric"
                  autoComplete="off"
                  maxLength={6}
                  value={setupPinConfirm}
                  onChange={(e) => setSetupPinConfirm(e.target.value.replace(/\D/g, "").slice(0, 6))}
                  placeholder="••••••"
                />
              </span>
            </label>
          </div>

          {error ? <p className="ov-auth-error" role="alert">{error}</p> : null}
          <button type="submit" disabled={submitting} className="ov-btn-primary ov-auth-primary ov-auth-submit">
            {submitting ? <Loader2 size={17} className="animate-spin" /> : <Check size={17} />}
            <span>{isVi ? "Hoàn tất và mở kho" : "Finish and open vault"}</span>
          </button>
        </form>
      </AuthShell>
    );
  }

  if (mode === "recovery") {
    return (
      <AuthShell
        eyebrow={isVi ? "Khôi phục" : "Recovery"}
        title={isVi ? "Khôi phục bằng khóa" : "Recover with your key"}
        description={
          isVi
            ? "Dùng khóa khôi phục để đặt mật khẩu chính mới mà không mất dữ liệu."
            : "Use your recovery key to set a new master password without losing data."
        }
        heroNote={
          <span className="ov-auth-hero-check">
            <ShieldCheck size={17} />
            {isVi ? "Khóa được kiểm tra trên thiết bị này." : "The key is checked on this device."}
          </span>
        }
        heroFooter={
          <button type="button" className="ov-auth-hero-link" onClick={() => go("login")}>
            <ArrowLeft size={16} /> {isVi ? "Quay lại đăng nhập" : "Back to sign in"}
          </button>
        }
      >
        <form className="ov-auth-panel" onSubmit={handleRecovery}>
          <div className="ov-auth-heading">
            <h2>{isVi ? "Nhập khóa khôi phục kho chính" : "Enter your main vault recovery key"}</h2>
            <p>{isVi ? "Khóa có dạng OVRK-XXXX-XXXX-…" : "The key looks like OVRK-XXXX-XXXX-…"}</p>
          </div>
          <label className="ov-auth-field">
            <span>Email</span>
            <span className="ov-auth-input-wrap">
              <Globe size={16} />
              <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" placeholder="you@example.com" />
            </span>
          </label>
          <label className="ov-auth-field">
            <span>{isVi ? "Khóa khôi phục" : "Recovery key"}</span>
            <span className="ov-auth-input-wrap">
              <KeyRound size={16} />
              <input
                className="font-mono-code"
                value={recoveryKeyInput}
                onChange={(e) => setRecoveryKeyInput(e.target.value.toUpperCase())}
                autoComplete="off"
                placeholder="OVRK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX"
              />
            </span>
          </label>
          {passwordField(
            isVi ? "Mật khẩu chính mới" : "New master password",
            newPassword,
            setNewPassword,
            "new-password",
            isVi ? "Ít nhất 10 ký tự" : "At least 10 characters",
          )}
          {passwordField(
            isVi ? "Xác nhận mật khẩu mới" : "Confirm new password",
            confirmNewPassword,
            setConfirmNewPassword,
            "new-password",
            isVi ? "Nhập lại mật khẩu mới" : "Re-enter the new password",
          )}
          {serverField}
          {error ? <p className="ov-auth-error" role="alert">{error}</p> : null}
          <button type="submit" disabled={submitting} className="ov-btn-primary ov-auth-primary ov-auth-submit">
            {submitting ? <Loader2 size={17} className="animate-spin" /> : <Lock size={17} />}
            <span>{submitting ? (isVi ? "Đang khôi phục…" : "Recovering…") : isVi ? "Xác minh khóa và mở kho" : "Verify key and open vault"}</span>
          </button>
        </form>
      </AuthShell>
    );
  }

  const isRegister = mode === "register";
  return (
    <AuthShell
      eyebrow={isRegister ? (isVi ? "Bước 1 / 2" : "Step 1 / 2") : isVi ? "Đăng nhập" : "Sign in"}
      title={
        isRegister
          ? isVi
            ? "Khởi tạo kho mật khẩu mới"
            : "Create your new vault"
          : isVi
            ? "Đăng nhập vào kho của bạn"
            : "Sign in to your vault"
      }
      description={
        isRegister
          ? isVi
            ? "Tạo tài khoản, đặt mã PIN và lưu khóa khôi phục."
            : "Create an account, set a PIN and save your recovery key."
          : isVi
            ? "Đồng bộ mật khẩu, mã 2FA và Vault+ về trình duyệt."
            : "Sync passwords, 2FA codes and Vault+ to this browser."
      }
      heroNote={
        <span className="ov-auth-hero-check">
          <ShieldCheck size={17} />
          {isVi ? "Mật khẩu chính không rời khỏi thiết bị này." : "Your master password never leaves this device."}
        </span>
      }
      heroFooter={
        <div className="ov-auth-hero-actions">
          {!isRegister ? (
            <button type="button" className="ov-auth-hero-link" onClick={() => go("recovery")}>
              {isVi ? "Khôi phục bằng khóa" : "Recover with key"}
            </button>
          ) : (
            <button type="button" className="ov-auth-hero-link" onClick={() => go("onboarding")}>
              {isVi ? "Giới thiệu" : "Introduction"}
            </button>
          )}
          <button type="button" className="ov-auth-hero-link" onClick={() => go(isRegister ? "login" : "register")}>
            {isRegister ? (isVi ? "Đã có tài khoản" : "I have an account") : isVi ? "Tạo tài khoản" : "Create account"}
          </button>
        </div>
      }
    >
      <form className="ov-auth-panel" onSubmit={isRegister ? handleRegisterStep1 : handleLogin}>
        <div className="ov-auth-heading">
          <h2>
            {isRegister
              ? isVi
                ? "Thông tin và mật khẩu chính"
                : "Details and master password"
              : isVi
                ? "Đăng nhập tài khoản"
                : "Sign in"}
          </h2>
          <p>
            {isRegister
              ? isVi
                ? "Mật khẩu chính là chìa khóa duy nhất mở toàn bộ kho."
                : "Your master password is the only key to the whole vault."
              : isVi
                ? "Nhập thông tin để tải kho về trình duyệt."
                : "Enter your details to load your vault in this browser."}
          </p>
        </div>

        {isRegister ? (
          <div className="ov-auth-two-col">
            <label className="ov-auth-field">
              <span>{isVi ? "Tên hiển thị" : "Display name"}</span>
              <span className="ov-auth-input-wrap">
                <input value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" placeholder={isVi ? "Tên của bạn" : "Your name"} />
              </span>
            </label>
            <label className="ov-auth-field">
              <span>{isVi ? "Tên đăng nhập (tùy chọn)" : "Username (optional)"}</span>
              <span className="ov-auth-input-wrap">
                <input value={username} onChange={(e) => setUsername(e.target.value)} autoComplete="username" placeholder="username" />
              </span>
            </label>
          </div>
        ) : null}

        <label className="ov-auth-field">
          <span>{isRegister ? "Email" : isVi ? "Tên đăng nhập hoặc email" : "Username or email"}</span>
          <span className="ov-auth-input-wrap">
            <Globe size={16} />
            <input
              type={isRegister ? "email" : "text"}
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              autoComplete="username"
              placeholder={isRegister ? "you@example.com" : isVi ? "Tên đăng nhập hoặc email" : "Username or email"}
            />
          </span>
        </label>

        {passwordField(
          isVi ? "Mật khẩu chính" : "Master password",
          masterPassword,
          setMasterPassword,
          isRegister ? "new-password" : "current-password",
          isVi ? "Nhập mật khẩu chính" : "Enter master password",
        )}

        {isRegister && masterPassword ? (
          <div className="ov-auth-strength" aria-live="polite">
            <span>
              <i
                style={{
                  width: `${Math.min(100, (strength.score + 1) * 20)}%`,
                  background: strength.score <= 1 ? "var(--danger)" : strength.score === 2 ? "var(--warning)" : "var(--success)",
                }}
              />
            </span>
            <small>{strength.entropyBits} bit</small>
          </div>
        ) : null}

        {isRegister ? (
          <>
            {passwordField(
              isVi ? "Xác nhận mật khẩu chính" : "Confirm master password",
              confirmPassword,
              setConfirmPassword,
              "new-password",
              isVi ? "Nhập lại mật khẩu chính" : "Re-enter master password",
            )}
          </>
        ) : (
          <div className="ov-auth-forgot">
            <button type="button" className="ov-auth-link" onClick={() => go("recovery")}>
              {isVi ? "Quên mật khẩu?" : "Forgot password?"}
            </button>
          </div>
        )}

        {serverField}
        {error ? <p className="ov-auth-error" role="alert">{error}</p> : null}
        <button type="submit" disabled={submitting} className="ov-btn-primary ov-auth-primary ov-auth-submit">
          {submitting ? <Loader2 size={17} className="animate-spin" /> : null}
          <span>
            {submitting
              ? isRegister
                ? isVi
                  ? "Đang tạo tài khoản…"
                  : "Creating account…"
                : isVi
                  ? "Đang đăng nhập…"
                  : "Signing in…"
              : isRegister
                ? isVi
                  ? "Tiếp tục: PIN và khóa khôi phục"
                  : "Continue: PIN and recovery key"
                : isVi
                  ? "Đăng nhập và mở kho"
                  : "Sign in and open vault"}
          </span>
          {!submitting ? <ArrowRight size={17} /> : null}
        </button>
        <p className="ov-auth-switch">
          {isRegister
            ? isVi
              ? "Đã có tài khoản?"
              : "Already have an account?"
            : isVi
              ? "Chưa có tài khoản OpenVault?"
              : "New to OpenVault?"}{" "}
          <button type="button" className="ov-auth-link" onClick={() => go(isRegister ? "login" : "register")}>
            {isRegister ? (isVi ? "Đăng nhập" : "Sign in") : isVi ? "Tạo tài khoản mới" : "Create account"}
          </button>
        </p>
      </form>
    </AuthShell>
  );
}
