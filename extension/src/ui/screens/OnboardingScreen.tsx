import { useState } from "react";
import { getBrowserLanguage, type AppLanguage } from "../../shared/i18n.js";
import { OpenVaultLogo } from "../components/OpenVaultLogo.js";
import {
  ArrowLeft,
  ArrowRight,
  CheckCircle2,
  KeyRound,
  RefreshCw,
  Shield,
  ShieldAlert,
  ShieldCheck,
  Sparkles,
} from "../components/twotone.js";

interface OnboardingScreenProps {
  language?: AppLanguage;
  onLogin: () => void;
  onRegister: () => void;
}

/**
 * Extension onboarding, rebuilt page-by-page from the Stitch HTML Bùi
 * supplied on 2026-12-22. Layout/content/interactions follow that file;
 * visual system follows Android: Be Vietnam Pro, Twotone, logo 1A,
 * Android colours/pattern, accent + dark mode, flat surfaces.
 */
export function OnboardingScreen({
  language = getBrowserLanguage(),
  onLogin,
  onRegister,
}: OnboardingScreenProps) {
  const isVi = language === "vi";
  const [step, setStep] = useState(0);

  const steps = [
    {
      icon: ShieldCheck,
      title: isVi
        ? "Bảo mật mọi tài khoản ngay trên trình duyệt"
        : "Protect every account in your browser",
      description: isVi
        ? "Dữ liệu được mã hóa trên thiết bị trước khi đồng bộ. Chỉ bạn giữ mật khẩu chính."
        : "Data is encrypted on your device before it syncs. Only you hold the master password.",
    },
    {
      icon: Sparkles,
      title: isVi
        ? "Tự động điền & tạo mật khẩu mạnh tức thì"
        : "Autofill and create strong passwords instantly",
      description: isVi
        ? "Đăng nhập nhanh trên trang web và dùng mã 2FA ngay khi cần."
        : "Sign in quickly on websites and use 2FA codes when you need them.",
    },
    {
      icon: ShieldCheck,
      title: isVi
        ? "Watchtower cảnh báo & Két bảo mật Vault+"
        : "Watchtower alerts & the Vault+ safe",
      description: isVi
        ? "Theo dõi sức khỏe mật khẩu và lưu tài liệu nhạy cảm trong két riêng."
        : "Keep an eye on password health and store sensitive documents in a separate safe.",
    },
    {
      icon: CheckCircle2,
      title: isVi ? "Sẵn sàng bắt đầu với OpenVault" : "Ready to start with OpenVault",
      description: isVi
        ? "Tạo kho mới hoặc đăng nhập tài khoản hiện có để đồng bộ dữ liệu."
        : "Create a new vault or sign in to sync your existing data.",
    },
  ];
  const current = steps[step] ?? steps[0]!;
  const HeroIcon = current.icon;
  const isLast = step === steps.length - 1;

  return (
    <main className="ov-ob-shell">
      <aside className="ov-ob-hero">
        <div className="ov-ob-hero-top">
          <div className="ov-ob-brand">
            <span className="ov-ob-brand-mark">
              <OpenVaultLogo variant="light" size={24} />
            </span>
            <span>OpenVault</span>
          </div>
          <span className="ov-ob-version">Extension 0.0.4</span>
        </div>

        <div className="ov-ob-hero-copy" key={`hero-${step}`}>
          <span className="ov-ob-hero-icon">
            <HeroIcon size={28} />
          </span>
          <div>
            <span className="ov-ob-step-tag">
              {isVi ? `Bước ${step + 1} / 4` : `Step ${step + 1} / 4`}
            </span>
            <h1>{current.title}</h1>
            <p>{current.description}</p>
          </div>
        </div>

        <div className="ov-ob-hero-bottom">
          <div
            className="ov-ob-dots"
            role="tablist"
            aria-label={isVi ? "Các bước giới thiệu" : "Introduction steps"}
          >
            {steps.map((_, index) => (
              <button
                key={index}
                type="button"
                role="tab"
                aria-selected={index === step}
                aria-label={isVi ? `Bước ${index + 1}` : `Step ${index + 1}`}
                data-active={index === step}
                onClick={() => setStep(index)}
              />
            ))}
          </div>
          <button type="button" className="ov-ob-skip" onClick={onLogin}>
            {isVi ? "Bỏ qua" : "Skip"}
          </button>
        </div>
      </aside>

      <section className="ov-ob-content">
        <div className="ov-ob-topline">
          <span className="ov-ob-open-source">
            <i aria-hidden="true" />
            {isVi ? "Trình quản lý mật khẩu mã nguồn mở" : "Open-source password manager"}
          </span>
          <button type="button" className="ov-ob-login-link" onClick={onLogin}>
            {isVi ? "Đã có tài khoản? Đăng nhập" : "Already have an account? Sign in"}
          </button>
        </div>

        <div className="ov-ob-preview" key={`preview-${step}`}>
          {step === 0 ? (
            <>
              <div className="ov-ob-preview-head">
                <div className="ov-ob-preview-title">
                  <span className="ov-ob-preview-icon is-accent">
                    <Shield size={22} />
                  </span>
                  <div>
                    <h2>{isVi ? "Chỉ bạn mở được kho" : "Only you can open your vault"}</h2>
                    <p>
                      {isVi
                        ? "Dữ liệu được mã hóa trước khi rời khỏi thiết bị"
                        : "Data is encrypted before it leaves your device"}
                    </p>
                  </div>
                </div>
                <span className="ov-ob-badge is-success">
                  {isVi ? "Trên thiết bị" : "On device"}
                </span>
              </div>
              <div className="ov-ob-feature-grid">
                <article>
                  <Sparkles size={18} className="is-accent" />
                  <h3>{isVi ? "Điền tự động 1 chạm" : "One-tap autofill"}</h3>
                  <p>{isVi ? "Hỗ trợ mật khẩu, Passkey & 2FA TOTP" : "Passwords, passkeys & TOTP 2FA"}</p>
                </article>
                <article>
                  <KeyRound size={18} className="is-success" />
                  <h3>{isVi ? "Két mật Vault+" : "Vault+ safe"}</h3>
                  <p>{isVi ? "Lưu CCCD, hộ chiếu & tệp PDF quan trọng" : "Store IDs, passports & important PDFs"}</p>
                </article>
                <article>
                  <ShieldAlert size={18} className="is-warning" />
                  <h3>Watchtower</h3>
                  <p>{isVi ? "Phát hiện mật khẩu yếu & rò rỉ dữ liệu" : "Find weak & leaked passwords"}</p>
                </article>
                <article>
                  <RefreshCw size={18} className="is-accent" />
                  <h3>{isVi ? "Đồng bộ đa thiết bị" : "Sync across devices"}</h3>
                  <p>{isVi ? "Kho luôn sẵn sàng khi bạn cần" : "Your vault is ready whenever you are"}</p>
                </article>
              </div>
            </>
          ) : null}

          {step === 1 ? (
            <>
              <div className="ov-ob-preview-head">
                <div className="ov-ob-preview-title">
                  <span className="ov-ob-preview-icon is-accent">
                    <Sparkles size={22} />
                  </span>
                  <div>
                    <h2>{isVi ? "Gợi ý đúng tại ô nhập" : "Suggestions right in the field"}</h2>
                    <p>
                      {isVi
                        ? "Nhận diện đúng tên miền, tránh trang giả mạo"
                        : "Matches the right domain and avoids lookalike sites"}
                    </p>
                  </div>
                </div>
                <span className="ov-ob-badge is-mono">Ctrl+Shift+L</span>
              </div>
              <div className="ov-ob-demo-card">
                <div className="ov-ob-demo-row">
                  <div className="ov-ob-demo-account">
                    <span>G</span>
                    <div>
                      <strong>{isVi ? "Tài khoản mẫu" : "Sample account"}</strong>
                      <small>{isVi ? "Kèm mã 2FA khi cần" : "With a 2FA code when needed"}</small>
                    </div>
                  </div>
                  <span className="ov-ob-demo-fill">{isVi ? "Điền ngay" : "Fill now"}</span>
                </div>
                <div className="ov-ob-demo-divider" />
                <div className="ov-ob-demo-foot">
                  <span>{isVi ? "Trình tạo mật khẩu mạnh" : "Strong password generator"}</span>
                  <strong>{isVi ? "Sẵn sàng" : "Ready"}</strong>
                </div>
              </div>
            </>
          ) : null}

          {step === 2 ? (
            <div className="ov-ob-two-cards">
              <article className="is-warning">
                <span className="ov-ob-preview-icon is-warning">
                  <ShieldAlert size={18} />
                </span>
                <h3>{isVi ? "Watchtower Bảo Mật" : "Watchtower Security"}</h3>
                <p>
                  {isVi
                    ? "Chấm điểm an toàn, lọc mật khẩu trùng lặp, yếu hoặc lộ dữ liệu để đổi ngay."
                    : "Score safety and find reused, weak or leaked passwords to change."}
                </p>
                <strong>{isVi ? "Kiểm tra khi bạn muốn" : "Check whenever you like"}</strong>
              </article>
              <article className="is-success">
                <span className="ov-ob-preview-icon is-success">
                  <Shield size={18} />
                </span>
                <h3>{isVi ? "Két mật Vault+" : "Vault+ safe"}</h3>
                <p>
                  {isVi
                    ? "Khóa riêng cho tài liệu quan trọng, tự khóa theo thời gian bạn chọn."
                    : "A separate lock for important documents, with auto-lock you control."}
                </p>
                <strong>{isVi ? "Khóa riêng" : "Separate lock"}</strong>
              </article>
            </div>
          ) : null}

          {step === 3 ? (
            <div className="ov-ob-ready">
              <span className="ov-ob-ready-icon">
                <CheckCircle2 size={28} />
              </span>
              <div>
                <h2>{isVi ? "Tất cả đã sẵn sàng" : "Everything is ready"}</h2>
                <p>
                  {isVi
                    ? "Mở OpenVault trên trình duyệt để tự động điền khi đăng nhập."
                    : "Open OpenVault in your browser to autofill when you sign in."}
                </p>
              </div>
              <div className="ov-ob-stat-grid">
                <div>
                  <strong className="is-accent">{isVi ? "Trên thiết bị" : "On device"}</strong>
                  <span>{isVi ? "Mã hóa trước khi đồng bộ" : "Encrypted before sync"}</span>
                </div>
                <div>
                  <strong className="is-success">MIT</strong>
                  <span>{isVi ? "Mã nguồn mở" : "Open source"}</span>
                </div>
                <div>
                  <strong>2FA</strong>
                  <span>TOTP & Passkey</span>
                </div>
              </div>
            </div>
          ) : null}
        </div>

        <div className="ov-ob-controls">
          <button
            type="button"
            className="ov-ob-back"
            disabled={step === 0}
            onClick={() => setStep((value) => Math.max(0, value - 1))}
          >
            <ArrowLeft size={16} />
            <span>{isVi ? "Quay lại" : "Back"}</span>
          </button>

          {isLast ? (
            <div className="ov-ob-final-actions">
              <button type="button" className="ov-ob-login-btn" onClick={onLogin}>
                {isVi ? "Đăng nhập" : "Sign in"}
              </button>
              <button type="button" className="ov-ob-next" onClick={onRegister}>
                <span>{isVi ? "Tạo tài khoản mới" : "Create account"}</span>
                <ArrowRight size={16} />
              </button>
            </div>
          ) : (
            <button
              type="button"
              className="ov-ob-next"
              onClick={() => setStep((value) => Math.min(steps.length - 1, value + 1))}
            >
              <span>{isVi ? "Tiếp tục" : "Continue"}</span>
              <ArrowRight size={16} />
            </button>
          )}
        </div>
      </section>
    </main>
  );
}
