import { estimatePasswordStrength } from "@openvault/crypto-core";
import {
  ArrowLeft,
  ArrowRight,
  Check,
  CheckCircle2,
  ClipboardPaste,
  Copy,
  Database,
  Eye,
  EyeOff,
  Fingerprint,
  Globe,
  Info,
  KeyRound,
  Languages,
  Loader2,
  Lock,
  RefreshCw,
  ShieldCheck,
  Sparkles,
  UserSquare2,
} from "../components/twotone.js";
import { useEffect, useMemo, useState } from "react";
import { isInsecureServerUrl } from "../../shared/api.js";
import { DEFAULT_SERVER_URL } from "../../shared/constants.js";
import {
  getBrowserLanguage,
  type AppLanguage,
  type LanguagePreference,
} from "../../shared/i18n.js";
import { AuthShell } from "../components/AuthShell.js";
import { OnboardingScreen } from "./OnboardingScreen.js";
import { sendBg } from "../components/bridge.js";

interface AuthScreenProps {
  initialServerUrl: string;
  initialMode?: AuthMode;
  initialEmail?: string;
  onBackToUnlock?: () => void;
  language?: AppLanguage;
  languageExplicit?: boolean;
  onSelectLanguage?: (language: LanguagePreference) => Promise<void> | void;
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
  initialMode: initialModeProp,
  initialEmail = "",
  onBackToUnlock,
  language = getBrowserLanguage(),
  languageExplicit = false,
  onSelectLanguage,
  onAuthenticated,
  onToast,
}: AuthScreenProps) {
  const isVi = language === "vi";
  const [mode, setMode] = useState<AuthMode>(() => initialModeProp ?? initialMode());
  const [serverUrl, setServerUrl] = useState(initialServerUrl || DEFAULT_SERVER_URL);
  const [showServerConfig, setShowServerConfig] = useState(false);
  const [name, setName] = useState("");
  const [username, setUsername] = useState("");
  const [email, setEmail] = useState(initialEmail);
  const [masterPassword, setMasterPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [langMenuOpen, setLangMenuOpen] = useState(false);

  useEffect(() => {
    if (!langMenuOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") setLangMenuOpen(false);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [langMenuOpen]);

  const [recoveryScope, setRecoveryScope] = useState<"vault" | "vaultplus">("vault");
  const [recoveryKeyInput, setRecoveryKeyInput] = useState("");
  const [newPassword, setNewPassword] = useState("");
  const [confirmNewPassword, setConfirmNewPassword] = useState("");
  const [vaultPlusMasterPassword, setVaultPlusMasterPassword] = useState("");
  const [vaultPlusNewPin, setVaultPlusNewPin] = useState("");
  const [vaultPlusConfirmPin, setVaultPlusConfirmPin] = useState("");
  const [vaultPlusRotateKey, setVaultPlusRotateKey] = useState(false);
  const [vaultPlusRecoveredKey, setVaultPlusRecoveredKey] = useState<string | null>(null);
  const [vaultPlusRecoveredSaved, setVaultPlusRecoveredSaved] = useState(false);

  const [createdRecoveryKey, setCreatedRecoveryKey] = useState<string | null>(null);
  const [recoveryKitConfigured, setRecoveryKitConfigured] = useState(false);
  const [recoverySaved, setRecoverySaved] = useState(false);
  const [setupPin, setSetupPin] = useState("");
  const [setupPinConfirm, setSetupPinConfirm] = useState("");
  const [registeredAccount, setRegisteredAccount] = useState<{ email: string; serverUrl: string } | null>(null);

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
    if (registeredAccount) {
      if (registeredAccount.email === email.trim() && registeredAccount.serverUrl === serverUrl) {
        go("register-step2");
      } else {
        setError(
          isVi
            ? "Tài khoản đã được tạo. Hãy hoàn tất bước 2 hoặc đăng nhập bằng tài khoản đó."
            : "This account was already created. Finish step 2 or sign in with it.",
        );
      }
      return;
    }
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
      setRegisteredAccount({ email: email.trim(), serverUrl });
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
    if (vaultPlusRecoveredKey) {
      await finishVaultPlusRecovery();
      return;
    }
    if (recoveryScope === "vaultplus") {
      await handleVaultPlusRecovery();
      return;
    }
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


  const switchRecoveryScope = (scope: "vault" | "vaultplus") => {
    if (scope === recoveryScope || submitting || vaultPlusRecoveredKey) return;
    setRecoveryScope(scope);
    setError(null);
    // The two scopes use different keys and secrets; never carry them across.
    setRecoveryKeyInput("");
    setNewPassword("");
    setConfirmNewPassword("");
    setVaultPlusMasterPassword("");
    setVaultPlusNewPin("");
    setVaultPlusConfirmPin("");
    setVaultPlusRotateKey(false);
  };

  const pasteRecoveryKey = async () => {
    try {
      const text = await navigator.clipboard.readText();
      if (!text.trim()) throw new Error("empty");
      setRecoveryKeyInput(text.trim().toUpperCase());
      setError(null);
    } catch {
      setError(
        isVi
          ? "Chưa dán được từ bộ nhớ tạm. Hãy bấm vào ô khóa rồi nhấn Ctrl+V."
          : "Could not paste from the clipboard. Click the key field and press Ctrl+V.",
      );
    }
  };

  const handleVaultPlusRecovery = async () => {
    if (!onBackToUnlock) {
      setError(
        isVi
          ? "Hãy đăng nhập kho chính trước, rồi khôi phục Vault+ bằng khóa và mật khẩu chính."
          : "Sign in to the main vault first, then recover Vault+ with its key and your master password.",
      );
      return;
    }
    if (!recoveryKeyInput.trim() || !vaultPlusMasterPassword) {
      setError(
        isVi
          ? "Nhập khóa khôi phục Vault+ và mật khẩu chính."
          : "Enter the Vault+ recovery key and your master password.",
      );
      return;
    }
    if (!/^\d{6}$/.test(vaultPlusNewPin) || vaultPlusNewPin !== vaultPlusConfirmPin) {
      setError(
        isVi ? "Mã PIN mới phải gồm 6 chữ số và khớp nhau." : "The new PIN must be 6 digits and match.",
      );
      return;
    }
    setSubmitting(true);
    try {
      const result = await sendBg<{ recoveryKey: string | null }>({
        type: "SAFE_RECOVER",
        recoveryKey: recoveryKeyInput.trim(),
        newPin: vaultPlusNewPin,
        rotateRecoveryKey: vaultPlusRotateKey,
        masterPassword: vaultPlusMasterPassword,
      });
      setRecoveryKeyInput("");
      setVaultPlusMasterPassword("");
      setVaultPlusNewPin("");
      setVaultPlusConfirmPin("");
      if (result.recoveryKey) {
        setVaultPlusRecoveredKey(result.recoveryKey);
        setVaultPlusRecoveredSaved(false);
      } else {
        onToast(isVi ? "Đã khôi phục và mở khóa Vault+." : "Vault+ recovered and unlocked.", "success");
        await onAuthenticated();
      }
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : isVi
            ? "Khóa khôi phục Vault+ hoặc mật khẩu chính không đúng."
            : "The Vault+ recovery key or master password is incorrect.",
      );
    } finally {
      setSubmitting(false);
    }
  };

  const finishVaultPlusRecovery = async () => {
    if (!vaultPlusRecoveredSaved) {
      setError(
        isVi
          ? "Hãy lưu khóa khôi phục Vault+ mới rồi xác nhận trước khi tiếp tục."
          : "Save the new Vault+ recovery key and confirm before continuing.",
      );
      return;
    }
    setVaultPlusRecoveredKey(null);
    onToast(isVi ? "Đã khôi phục và mở khóa Vault+." : "Vault+ recovered and unlocked.", "success");
    await onAuthenticated();
  };

  const copyVaultPlusRecoveredKey = async () => {
    if (!vaultPlusRecoveredKey) return;
    try {
      await navigator.clipboard.writeText(vaultPlusRecoveredKey);
      void sendBg({
        type: "SCHEDULE_CLIPBOARD_CLEAR",
        expectedText: vaultPlusRecoveredKey,
      }).catch(() => undefined);
      onToast(isVi ? "Đã sao chép khóa khôi phục Vault+." : "Vault+ recovery key copied.", "success");
    } catch {
      onToast(isVi ? "Không sao chép được. Hãy chép lại thủ công." : "Copy failed. Write it down manually.", "error");
    }
  };

  const copyRecoveryKey = async () => {
    if (!createdRecoveryKey) return;
    try {
      await navigator.clipboard.writeText(createdRecoveryKey);
      void sendBg({
        type: "SCHEDULE_CLIPBOARD_CLEAR",
        expectedText: createdRecoveryKey,
      }).catch(() => undefined);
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
          <Database size={16} />
          <span className="ov-auth-server-copy">
            <strong>{isVi ? "Máy chủ đồng bộ" : "Sync server"}</strong>
          </span>
        </span>
        <span className="ov-auth-server-host">{serverHost}</span>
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
    labelAction?: React.ReactNode,
    FieldIcon: typeof Lock = Lock,
  ) => (
    <label className="ov-auth-field">
      <span className="ov-auth-field-label">
        <span>{label}</span>
        {labelAction}
      </span>
      <span className="ov-auth-input-wrap">
        <FieldIcon size={16} />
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


  const strengthLabel = !masterPassword
    ? ""
    : isVi
      ? ["Yếu", "Khá", "Tốt", "Mạnh", "Rất mạnh"][strength.score]
      : ["Weak", "Fair", "Good", "Strong", "Excellent"][strength.score];
  const strengthBars = !masterPassword ? 0 : Math.min(4, strength.score + 1);
  const strengthColor =
    strength.score <= 1 ? "var(--danger)" : strength.score === 2 ? "var(--warning)" : "var(--success)";

  const pinBoxes = (
    label: string,
    value: string,
    setValue: (value: string) => void,
    idPrefix: string,
  ) => (
    <div className="ov-auth-field">
      <span>{label}</span>
      <div className="ov-register-pin-row">
        {Array.from({ length: 6 }, (_, index) => (
          <input
            key={index}
            id={`${idPrefix}-${index}`}
            type="password"
            inputMode="numeric"
            autoComplete="off"
            maxLength={1}
            aria-label={`${label} ${index + 1}`}
            value={value[index] ?? ""}
            onChange={(e) => {
              const digit = e.target.value.replace(/\D/g, "").slice(-1);
              const next = (value.slice(0, index) + digit + value.slice(index + 1)).slice(0, 6);
              setValue(next);
              if (digit && index < 5) document.getElementById(`${idPrefix}-${index + 1}`)?.focus();
            }}
            onKeyDown={(e) => {
              if (e.key === "Backspace" && !value[index] && index > 0) {
                document.getElementById(`${idPrefix}-${index - 1}`)?.focus();
              }
            }}
            onPaste={(e) => {
              e.preventDefault();
              setValue(e.clipboardData.getData("text").replace(/\D/g, "").slice(0, 6));
            }}
          />
        ))}
      </div>
    </div>
  );

  const registerHeroNote = (
    <span className="ov-auth-hero-check ov-auth-hero-check-stack ov-register-hero-checks">
      <span>
        <CheckCircle2 size={15} />
        {isVi ? "Mã hóa ngay trên thiết bị này" : "Encrypted on this device"}
      </span>
      <span>
        <CheckCircle2 size={15} />
        {isVi
          ? "Mất cả mật khẩu chính và khóa khôi phục thì không lấy lại được kho"
          : "If you lose both the master password and recovery key, the vault cannot be recovered"}
      </span>
    </span>
  );

  if (mode === "onboarding") {
    return (
      <OnboardingScreen
        language={language}
        onLogin={() => leaveOnboarding("login")}
        onRegister={() => leaveOnboarding("register")}
      />
    );
  }

  if (mode === "register-step2") {
    return (
      <AuthShell
        eyebrow={isVi ? "Bước 2 / 2" : "Step 2 / 2"}
        heroIcon={<UserSquare2 size={26} />}
        title={isVi ? "Khởi tạo kho mật khẩu mới" : "Create your new vault"}
        description={
          isVi
            ? "Tạo tài khoản, đặt mã PIN mở nhanh và lưu khóa khôi phục."
            : "Create an account, set a quick PIN and save your recovery key."
        }
        heroNote={registerHeroNote}
        heroFooter={
          <div className="ov-auth-hero-actions">
            <button type="button" className="ov-auth-hero-link" onClick={() => go("onboarding")}>
              {isVi ? "Giới thiệu" : "Introduction"}
            </button>
            <button type="button" className="ov-auth-hero-link" onClick={() => go("login")}>
              {isVi ? "Đã có tài khoản" : "I have an account"}
            </button>
          </div>
        }
      >
        <form className="ov-auth-panel ov-register-panel" onSubmit={handleRegisterStep2}>
          <div className="ov-auth-heading">
            <h2>{isVi ? "Mã PIN nhanh & khóa khôi phục" : "Quick PIN & recovery key"}</h2>
            <p>
              {isVi
                ? "Lưu khóa khôi phục phòng trường hợp quên mật khẩu chính."
                : "Save the recovery key in case you forget your master password."}
            </p>
          </div>

          {pinBoxes(
            isVi ? "Mã PIN 6 số mở nhanh trên trình duyệt (tùy chọn)" : "6-digit quick PIN for this browser (optional)",
            setupPin,
            setSetupPin,
            "ov-register-pin",
          )}
          {pinBoxes(
            isVi ? "Nhập lại mã PIN" : "Confirm PIN",
            setupPinConfirm,
            setSetupPinConfirm,
            "ov-register-pin-confirm",
          )}

          {createdRecoveryKey && recoveryKitConfigured ? (
            <div className="ov-auth-recovery-key ov-register-recovery">
              <div>
                <span className="ov-register-recovery-title">
                  <ShieldCheck size={15} />
                  {isVi ? "Khóa khôi phục" : "Recovery key"}
                </span>
                <button type="button" className="ov-register-copy" onClick={() => void copyRecoveryKey()}>
                  {isVi ? "Sao chép" : "Copy"}
                </button>
              </div>
              <code>{createdRecoveryKey}</code>
              <label className="ov-auth-check">
                <input
                  type="checkbox"
                  checked={recoverySaved}
                  onChange={(e) => setRecoverySaved(e.target.checked)}
                />
                <span>{isVi ? "Tôi đã lưu lại khóa khôi phục ở nơi an toàn" : "I saved the recovery key somewhere safe"}</span>
              </label>
            </div>
          ) : (
            <p className="ov-auth-warning">
              {isVi
                ? "Tài khoản đã tạo nhưng chưa thiết lập được khóa khôi phục trên máy chủ. Hãy tạo khóa trong app Android sau khi vào kho."
                : "Your account was created, but the recovery key could not be set up on the server. Create one in the Android app after entering your vault."}
            </p>
          )}

          {error ? <p className="ov-auth-error" role="alert">{error}</p> : null}
          <div className="ov-register-actions">
            <button type="button" className="ov-register-back" onClick={() => go("register")}>
              {isVi ? "Quay lại" : "Back"}
            </button>
            <button type="submit" disabled={submitting} className="ov-btn-primary ov-auth-primary ov-register-complete">
              {submitting ? <Loader2 size={17} className="animate-spin" /> : null}
              <span>{isVi ? "Hoàn tất & mở kho" : "Finish & open vault"}</span>
              {!submitting ? <Check size={16} /> : null}
            </button>
          </div>
        </form>
      </AuthShell>
    );
  }

  if (mode === "recovery") {
    const isVaultPlus = recoveryScope === "vaultplus";
    return (
      <AuthShell
        shellClassName="ov-recovery-shell"
        eyebrow={isVi ? "Khôi phục" : "Recovery"}
        heroIcon={<KeyRound size={26} />}
        title={isVi ? "Khôi phục bằng khóa khẩn cấp" : "Recover with your emergency key"}
        description={
          isVi
            ? "Dùng khóa khôi phục để mở lại kho chính hoặc két Vault+ khi quên mật khẩu hay mã PIN."
            : "Use a recovery key to reopen the main vault or Vault+ when you forget your password or PIN."
        }
        heroNote={
          <span className="ov-recovery-hero-note">
            <Info size={16} />
            <span>
              {isVi
                ? "Khóa được kiểm tra ngay trên thiết bị này; khóa gốc không được gửi lên máy chủ."
                : "The key is checked on this device; the original key is not sent to the server."}
            </span>
          </span>
        }
        heroFooter={
          <div className="ov-auth-hero-actions ov-recovery-hero-actions">
            <button
              type="button"
              className="ov-auth-hero-link"
              onClick={() => (onBackToUnlock ? onBackToUnlock() : go("login"))}
            >
              {onBackToUnlock
                ? isVi
                  ? "Quay lại mở khóa"
                  : "Back to unlock"
                : isVi
                  ? "Quay lại đăng nhập"
                  : "Back to sign in"}
            </button>
            <button
              type="button"
              className="ov-auth-hero-link is-muted"
              onClick={() => go(onBackToUnlock ? "login" : "register")}
            >
              {onBackToUnlock
                ? isVi
                  ? "Đăng nhập khác"
                  : "Use another account"
                : isVi
                  ? "Tạo tài khoản"
                  : "Create account"}
            </button>
          </div>
        }
      >
        <form className="ov-auth-panel ov-recovery-panel" onSubmit={handleRecovery}>
          <div className="ov-recovery-scope" role="group" aria-label={isVi ? "Chọn nơi khôi phục" : "Choose what to recover"}>
            <button
              type="button"
              aria-pressed={!isVaultPlus}
              className={!isVaultPlus ? "is-active" : ""}
              disabled={submitting || Boolean(vaultPlusRecoveredKey)}
              onClick={() => switchRecoveryScope("vault")}
            >
              {isVi ? "Kho mật khẩu chính" : "Main vault"}
            </button>
            <button
              type="button"
              aria-pressed={isVaultPlus}
              className={isVaultPlus ? "is-active" : ""}
              disabled={submitting || Boolean(vaultPlusRecoveredKey)}
              onClick={() => switchRecoveryScope("vaultplus")}
            >
              {isVi ? "Két mật Vault+" : "Vault+ safe"}
            </button>
          </div>

          <div className="ov-auth-heading">
            <h2>
              {vaultPlusRecoveredKey
                ? isVi
                  ? "Lưu khóa khôi phục Vault+ mới"
                  : "Save your new Vault+ recovery key"
                : isVaultPlus
                  ? isVi
                    ? "Nhập khóa khôi phục Vault+"
                    : "Enter your Vault+ recovery key"
                  : isVi
                    ? "Nhập khóa khôi phục Kho chính"
                    : "Enter your main vault recovery key"}
            </h2>
            <p>
              {vaultPlusRecoveredKey
                ? isVi
                  ? "Khóa cũ không còn dùng được. Hãy lưu khóa mới ở nơi an toàn."
                  : "The old key no longer works. Save the new key somewhere safe."
                : isVaultPlus
                  ? isVi
                    ? "Xác thực bằng mật khẩu chính, rồi đặt mã PIN Vault+ mới."
                    : "Confirm with your master password, then set a new Vault+ PIN."
                  : isVi
                    ? "Dán khóa khôi phục bạn đã lưu, rồi đặt mật khẩu chính mới."
                    : "Paste the recovery key you saved, then set a new master password."}
            </p>
          </div>

          {vaultPlusRecoveredKey ? (
            <div className="ov-auth-recovery-key ov-register-recovery">
              <div>
                <span className="ov-register-recovery-title">
                  <ShieldCheck size={15} />
                  {isVi ? "Khóa khôi phục Vault+ mới" : "New Vault+ recovery key"}
                </span>
                <button type="button" className="ov-register-copy" onClick={() => void copyVaultPlusRecoveredKey()}>
                  {isVi ? "Sao chép" : "Copy"}
                </button>
              </div>
              <code>{vaultPlusRecoveredKey}</code>
              <label className="ov-auth-check">
                <input
                  type="checkbox"
                  checked={vaultPlusRecoveredSaved}
                  onChange={(e) => setVaultPlusRecoveredSaved(e.target.checked)}
                />
                <span>{isVi ? "Tôi đã lưu lại khóa khôi phục ở nơi an toàn" : "I saved the recovery key somewhere safe"}</span>
              </label>
            </div>
          ) : (
            <>
              {!isVaultPlus ? (
                <label className="ov-auth-field">
                  <span>{isVi ? "Email tài khoản" : "Account email"}</span>
                  <span className="ov-auth-input-wrap">
                    <Globe size={16} />
                    <input
                      type="email"
                      value={email}
                      onChange={(e) => setEmail(e.target.value)}
                      autoComplete="email"
                      placeholder="you@example.com"
                    />
                  </span>
                </label>
              ) : null}

              <label className="ov-auth-field">
                <span className="ov-auth-field-label">
                  <span>{isVi ? "Mã khóa khôi phục" : "Recovery key"}</span>
                  <button type="button" className="ov-recovery-paste" onClick={() => void pasteRecoveryKey()}>
                    <ClipboardPaste size={14} />
                    {isVi ? "Dán từ bộ nhớ tạm" : "Paste from clipboard"}
                  </button>
                </span>
                <span className="ov-auth-input-wrap">
                  <KeyRound size={16} />
                  <input
                    className="font-mono-code ov-recovery-key-input"
                    value={recoveryKeyInput}
                    onChange={(e) => setRecoveryKeyInput(e.target.value.toUpperCase())}
                    autoComplete="off"
                    spellCheck={false}
                    placeholder="OVRK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX"
                  />
                </span>
              </label>

              {!isVaultPlus ? (
                <>
                  {passwordField(
                    isVi ? "Đặt mật khẩu chính mới" : "Set a new master password",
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
                </>
              ) : (
                <>
                  {passwordField(
                    isVi ? "Mật khẩu chính để xác thực" : "Master password to confirm",
                    vaultPlusMasterPassword,
                    setVaultPlusMasterPassword,
                    "current-password",
                    isVi ? "Nhập mật khẩu chính" : "Enter your master password",
                  )}
                  <div className="ov-recovery-pin-grid">
                    <label className="ov-auth-field">
                      <span>{isVi ? "Mã PIN mới (6 số)" : "New PIN (6 digits)"}</span>
                      <span className="ov-auth-input-wrap">
                        <Lock size={16} />
                        <input
                          type="password"
                          inputMode="numeric"
                          autoComplete="new-password"
                          maxLength={6}
                          value={vaultPlusNewPin}
                          onChange={(e) => setVaultPlusNewPin(e.target.value.replace(/\D/g, "").slice(0, 6))}
                          placeholder="••••••"
                        />
                      </span>
                    </label>
                    <label className="ov-auth-field">
                      <span>{isVi ? "Nhập lại mã PIN" : "Confirm PIN"}</span>
                      <span className="ov-auth-input-wrap">
                        <Lock size={16} />
                        <input
                          type="password"
                          inputMode="numeric"
                          autoComplete="new-password"
                          maxLength={6}
                          value={vaultPlusConfirmPin}
                          onChange={(e) => setVaultPlusConfirmPin(e.target.value.replace(/\D/g, "").slice(0, 6))}
                          placeholder="••••••"
                        />
                      </span>
                    </label>
                  </div>
                  <label className="ov-auth-check ov-recovery-rotate">
                    <input
                      type="checkbox"
                      checked={vaultPlusRotateKey}
                      onChange={(e) => setVaultPlusRotateKey(e.target.checked)}
                    />
                    <span>{isVi ? "Tạo khóa khôi phục Vault+ mới sau khi khôi phục" : "Create a new Vault+ recovery key after recovery"}</span>
                  </label>
                  <div className="ov-recovery-context">
                    <Database size={16} />
                    <span>
                      <strong>{email || (isVi ? "Chưa đăng nhập kho chính" : "Main vault not signed in")}</strong>
                      <small>{serverHost}</small>
                    </span>
                  </div>
                  {!onBackToUnlock ? (
                    <p className="ov-auth-warning">
                      {isVi
                        ? "Hãy đăng nhập kho chính trước. Vault+ cần mật khẩu chính để xác thực khi khôi phục."
                        : "Sign in to the main vault first. Vault+ recovery needs your master password to confirm."}
                    </p>
                  ) : null}
                </>
              )}
            </>
          )}

          {error ? <p className="ov-auth-error" role="alert">{error}</p> : null}
          <button
            type="submit"
            disabled={submitting || (isVaultPlus && !onBackToUnlock && !vaultPlusRecoveredKey)}
            className="ov-btn-primary ov-auth-primary ov-auth-submit ov-recovery-submit"
          >
            {submitting ? <Loader2 size={17} className="animate-spin" /> : <Lock size={17} />}
            <span>
              {submitting
                ? isVi
                  ? "Đang kiểm tra khóa…"
                  : "Checking the key…"
                : vaultPlusRecoveredKey
                  ? isVi
                    ? "Hoàn tất & mở Vault+"
                    : "Finish & open Vault+"
                  : isVaultPlus
                    ? isVi
                      ? "Xác minh khóa & mở Vault+"
                      : "Verify key & open Vault+"
                    : isVi
                      ? "Xác minh khóa & mở lại kho"
                      : "Verify key & reopen vault"}
            </span>
            {!submitting ? <ArrowRight size={16} /> : null}
          </button>
        </form>
      </AuthShell>
    );
  }

  const isRegister = mode === "register";
  const langLabel = isVi ? "Ngôn ngữ" : "Language";
  const languageMenu =
    !isRegister && onSelectLanguage ? (
      <div className="ov-auth-lang">
        <button
          type="button"
          className="ov-auth-lang-btn"
          aria-label={langLabel}
          title={langLabel}
          aria-haspopup="listbox"
          aria-expanded={langMenuOpen}
          data-open={langMenuOpen}
          onClick={() => setLangMenuOpen((v) => !v)}
        >
          <Languages size={17} aria-hidden="true" />
        </button>
        {langMenuOpen ? (
          <>
            <button
              type="button"
              className="ov-set-menu-scrim"
              aria-label={isVi ? "Đóng" : "Close"}
              onClick={() => setLangMenuOpen(false)}
            />
            <div className="ov-auth-lang-menu" role="listbox" aria-label={langLabel}>
              {(
                [
                  { id: null, label: "Chrome" },
                  { id: "vi", label: "Tiếng Việt" },
                  { id: "en", label: "English" },
                ] as const
              ).map((opt) => {
                const active =
                  opt.id === null
                    ? !languageExplicit
                    : Boolean(languageExplicit) && language === opt.id;
                return (
                  <button
                    key={opt.label}
                    type="button"
                    role="option"
                    aria-selected={active}
                    data-active={active}
                    className="ov-auth-lang-item"
                    onClick={() => {
                      setLangMenuOpen(false);
                      void onSelectLanguage(opt.id);
                    }}
                  >
                    <span>{opt.label}</span>
                    {active ? <Check size={14} aria-hidden="true" /> : null}
                  </button>
                );
              })}
            </div>
          </>
        ) : null}
      </div>
    ) : undefined;

  return (
    <AuthShell
      eyebrow={isRegister ? (isVi ? "Bước 1 / 2" : "Step 1 / 2") : undefined}
      heroIcon={isRegister ? <UserSquare2 size={26} /> : <KeyRound size={26} />}
      contentTopRight={languageMenu}
      heroTopAction={
        !isRegister ? (
          <button type="button" className="ov-auth-hero-pill" onClick={() => go("onboarding")}>
            {isVi ? "Giới thiệu" : "Introduction"}
          </button>
        ) : undefined
      }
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
            ? "Tạo tài khoản, đặt mã PIN mở nhanh và lưu khóa khôi phục."
            : "Create an account, set a quick PIN and save your recovery key."
          : isVi
            ? "Đồng bộ mật khẩu, mã 2FA và két Vault+ đã mã hóa từ tài khoản OpenVault."
            : "Sync your encrypted passwords, 2FA codes and Vault+ safe from your OpenVault account."
      }
      heroNote={
        isRegister ? (
          registerHeroNote
        ) : (
          <span className="ov-auth-hero-check ov-auth-hero-check-stack">
            <span>
              <ShieldCheck size={15} />
              {isVi ? "Mật khẩu chính không bao giờ rời thiết bị" : "Your master password never leaves this device"}
            </span>
            <small>
              {isVi
                ? "Kho chỉ được mở khóa ngay trên trình duyệt này."
                : "Your vault is unlocked only in this browser."}
            </small>
          </span>
        )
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
      <form className={`ov-auth-panel${isRegister ? " ov-register-panel" : ""}`} onSubmit={isRegister ? handleRegisterStep1 : handleLogin}>
        <div className="ov-auth-heading">
          <h2>
            {isRegister
              ? isVi
                ? "Thông tin & mật khẩu chính"
                : "Details & master password"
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
                ? "Nhập tên đăng nhập/email và mật khẩu chính để tải kho về trình duyệt."
                : "Enter your username/email and master password to load your vault in this browser."}
          </p>
        </div>

        {isRegister ? (
          <>
            <label className="ov-auth-field">
              <span className="ov-auth-field-label">
                <span>{isVi ? "Địa chỉ máy chủ" : "Server address"}</span>
                <span className="ov-register-server-kind">{isVi ? "Máy chủ riêng / tự lưu trữ" : "Cloud / Self-hosted"}</span>
              </span>
              <span className="ov-auth-input-wrap">
                <Database size={16} />
                <input
                  type="url"
                  className="font-mono-code ov-register-server-input"
                  value={serverUrl}
                  onChange={(e) => setServerUrl(e.target.value)}
                  placeholder="https://openvault-api.your-account.workers.dev"
                  aria-label={isVi ? "Địa chỉ máy chủ" : "Server address"}
                />
              </span>
              {serverUrlInsecure ? (
                <small className="ov-register-field-error">
                  {isVi
                    ? "Máy chủ phải dùng HTTPS; chỉ localhost/127.0.0.1 được dùng http://."
                    : "Server must use HTTPS; only localhost/127.0.0.1 may use http://."}
                </small>
              ) : null}
            </label>

            <div className="ov-auth-field">
              <span>{isVi ? "Tên hiển thị & Email" : "Display name & Email"}</span>
              <div className="ov-register-name-email">
                <span className="ov-auth-input-wrap">
                  <input value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" placeholder={isVi ? "Họ và tên" : "Full name"} aria-label={isVi ? "Tên hiển thị" : "Display name"} />
                </span>
                <span className="ov-auth-input-wrap">
                  <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" placeholder="Email" aria-label="Email" />
                </span>
              </div>
            </div>

            <label className="ov-auth-field">
              <span>{isVi ? "Tên đăng nhập (tùy chọn)" : "Username (optional)"}</span>
              <span className="ov-auth-input-wrap">
                <input value={username} onChange={(e) => setUsername(e.target.value)} autoComplete="username" placeholder="username" />
              </span>
            </label>

            <div className="ov-auth-field">
              <span className="ov-auth-field-label">
                <span>{isVi ? "Mật khẩu chính (tối thiểu 10 ký tự)" : "Master password (at least 10 characters)"}</span>
                {masterPassword ? (
                  <span className="ov-register-strength-label" style={{ color: strengthColor }} aria-live="polite">
                    {strengthLabel} · {strength.entropyBits} bit
                  </span>
                ) : null}
              </span>
              <span className="ov-auth-input-wrap">
                <KeyRound size={16} />
                <input
                  type={showPassword ? "text" : "password"}
                  value={masterPassword}
                  onChange={(e) => setMasterPassword(e.target.value)}
                  autoComplete="new-password"
                  placeholder={isVi ? "Nhập mật khẩu chính" : "Enter master password"}
                />
                <button
                  type="button"
                  onClick={() => setShowPassword((v) => !v)}
                  aria-label={showPassword ? (isVi ? "Ẩn mật khẩu" : "Hide password") : isVi ? "Hiện mật khẩu" : "Show password"}
                >
                  {showPassword ? <EyeOff size={17} /> : <Eye size={17} />}
                </button>
              </span>
              <div className="ov-register-strength-bars" aria-hidden="true">
                {[0, 1, 2, 3].map((index) => (
                  <span key={index} style={index < strengthBars ? { background: strengthColor } : undefined} />
                ))}
              </div>
            </div>

            <label className="ov-auth-field">
              <span>{isVi ? "Xác nhận mật khẩu chính" : "Confirm master password"}</span>
              <span className="ov-auth-input-wrap">
                <input
                  type={showPassword ? "text" : "password"}
                  value={confirmPassword}
                  onChange={(e) => setConfirmPassword(e.target.value)}
                  autoComplete="new-password"
                  placeholder={isVi ? "Nhập lại mật khẩu chính" : "Re-enter master password"}
                />
              </span>
            </label>
          </>
        ) : (
          <>
            <label className="ov-auth-field">
              <span>{isVi ? "Tên đăng nhập hoặc email" : "Username or email"}</span>
              <span className="ov-auth-input-wrap">
                <UserSquare2 size={16} />
                <input
                  type="text"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  autoComplete="username"
                  placeholder={isVi ? "Tên đăng nhập hoặc email" : "Username or email"}
                />
              </span>
            </label>
            {passwordField(
              isVi ? "Mật khẩu chính" : "Master password",
              masterPassword,
              setMasterPassword,
              "current-password",
              isVi ? "Nhập mật khẩu chính" : "Enter master password",
              <button type="button" className="ov-auth-link" onClick={() => go("recovery")}>
                {isVi ? "Quên mật khẩu?" : "Forgot password?"}
              </button>,
              KeyRound,
            )}
            {serverField}
          </>
        )}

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
                  ? "Tiếp tục: Thiết lập PIN & khóa khôi phục"
                  : "Continue: Set up PIN & recovery key"
                : isVi
                  ? "Đăng nhập & mở kho"
                  : "Sign in & open vault"}
          </span>
          {!submitting ? <ArrowRight size={17} /> : null}
        </button>
        {!isRegister ? (
          <p className="ov-auth-switch ov-auth-switch-row">
            {isVi ? "Chưa có tài khoản OpenVault?" : "New to OpenVault?"}{" "}
            <button type="button" className="ov-auth-link" onClick={() => go("register")}>
              {isVi ? "Tạo tài khoản mới" : "Create account"}
            </button>
          </p>
        ) : null}
      </form>
    </AuthShell>
  );
}
