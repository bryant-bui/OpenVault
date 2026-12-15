import { Sparkles, X } from "lucide-react";
import { useState } from "react";
import { getStrings, type AppLanguage } from "../../shared/i18n.js";

export interface ExtensionTourStep {
  id: string;
  title: string;
  description: string;
}

export function getExtensionTourSteps(lang: AppLanguage): ExtensionTourStep[] {
  const isVi = lang === "vi";
  return [
    {
      id: "autofill-antiphishing",
      title: isVi
        ? "Tự động điền & Chống lừa đảo"
        : "Smart Autofill & Anti-Phishing",
      description: isVi
        ? "OpenVault tự động phát hiện tên miền giả mạo trước khi bạn điền mật khẩu hoặc dùng Passkey trong iframe."
        : "OpenVault inspects lookalike domains before autofilling credentials and supports Passkeys across iframes.",
    },
    {
      id: "16-kinds-generator",
      title: isVi
        ? "16 Loại Mục & Trình Tạo EFF 464px"
        : "16 Item Kinds & 464px EFF Generator",
      description: isVi
        ? "Lưu đăng nhập, thẻ thành viên, ví crypto, SSH key, Wi-Fi cùng ngăn kéo tạo cụm từ EFF 7.776 từ."
        : "Organize logins, crypto wallets, SSH keys, and Wi-Fi alongside a spacious 464px EFF passphrase drawer.",
    },
    {
      id: "vault-plus-pin",
      title: isVi
        ? "Két Vault+ Độc Lập & PIN Tiện Ích"
        : "Isolated Vault+ & Optional PIN",
      description: isVi
        ? "Giữ tài liệu PDF và ảnh nhạy cảm trong Vault+, hoặc mở Side Panel để quản lý song song khi duyệt web."
        : "Protect private PDFs and images in Vault+, or open Side Panel while browsing.",
    },
  ];
}

export const EXT_TOUR_STORAGE_KEY = "ov_ext_tour_seen";

export function markExtensionTourSeen(seen: boolean): void {
  try {
    if (seen) {
      localStorage.setItem(EXT_TOUR_STORAGE_KEY, "1");
    } else {
      localStorage.removeItem(EXT_TOUR_STORAGE_KEY);
    }
    if (typeof chrome !== "undefined" && chrome.storage?.local) {
      void chrome.storage.local.set({ [EXT_TOUR_STORAGE_KEY]: seen });
    }
  } catch {
    // Ignore storage error
  }
}

interface ExtensionTourOverlayProps {
  language: AppLanguage;
  onFinish: () => void;
}

export function ExtensionTourOverlay({
  language,
  onFinish,
}: ExtensionTourOverlayProps) {
  const s = getStrings(language);
  const steps = getExtensionTourSteps(language);
  const [stepIdx, setStepIdx] = useState(0);
  const current = steps[stepIdx] ?? steps[0]!;
  const isLast = stepIdx === steps.length - 1;

  const complete = () => {
    markExtensionTourSeen(true);
    onFinish();
  };

  return (
    <div className="ov-tour-overlay" role="dialog" aria-modal="true" aria-label={s.replayTour}>
      <div className="ov-tour-card">
        <div className="flex items-center justify-between gap-2">
          <span className="inline-flex items-center gap-1.5 text-[11.5px] font-bold uppercase tracking-wider text-[var(--accent)]">
            <Sparkles size={14} />
            <span>
              {stepIdx + 1} / {steps.length}
            </span>
          </span>
          <button
            type="button"
            onClick={complete}
            className="ov-icon-btn w-7 h-7"
            aria-label={s.tourSkip}
          >
            <X size={15} />
          </button>
        </div>

        <h3 className="text-[16px] font-bold m-0 text-[var(--text-primary)]">
          {current.title}
        </h3>
        <p className="text-[13px] leading-relaxed m-0 text-[var(--text-secondary)]">
          {current.description}
        </p>

        <div className="flex items-center justify-between pt-2">
          <button
            type="button"
            onClick={complete}
            className="ov-btn-ghost px-3 py-1.5 text-[12.5px]"
          >
            {s.tourSkip}
          </button>
          <button
            type="button"
            onClick={() => {
              if (isLast) {
                complete();
              } else {
                setStepIdx((i) => i + 1);
              }
            }}
            className="ov-btn-primary px-4 py-1.5 text-[12.5px]"
          >
            {isLast ? s.tourDone : s.tourNext}
          </button>
        </div>
      </div>
    </div>
  );
}
