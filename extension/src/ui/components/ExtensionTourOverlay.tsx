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
    { id:"autofill", title:isVi?"Tự điền an toàn":"Safe autofill", description:isVi?"OpenVault cảnh báo trang giả mạo trước khi điền.":"OpenVault warns about lookalike sites before filling." },
    { id:"vault", title:isVi?"Mọi mục trong một kho":"Everything in one vault", description:isVi?"Đăng nhập, thẻ, ghi chú và mã 2FA ở cùng một nơi.":"Logins, cards, notes and 2FA codes in one place." },
    { id:"vault-plus", title:isVi?"Vault+ cho tài liệu riêng":"Vault+ for private documents", description:isVi?"Giữ PDF và ảnh nhạy cảm trong kho riêng.":"Keep sensitive PDFs and images in a private vault." },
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
