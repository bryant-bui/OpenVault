import {
  CipherType,
  analyzeVaultWatchtower,
  estimatePasswordStrength,
  type CipherPayload,
} from "@openvault/crypto-core";
import { Edit3, Fingerprint, Lock, ShieldCheck, X } from "../components/twotone.js";
import { useMemo, useState } from "react";
import { getBrowserLanguage, getStrings, type AppLanguage } from "../../shared/i18n.js";

interface WatchtowerPanelProps {
  ciphers: CipherPayload[];
  language?: AppLanguage;
  onFilterWeak: () => void;
  onFilter2FA: () => void;
  onOpenItem?: (cipher: CipherPayload) => void;
  onEditItem?: (cipher: CipherPayload) => void;
  onClose: () => void;
}

/**
 * 1Password Watchtower local zero-knowledge security health dashboard
 * with geometrically pure circular arc gauge and smooth animated count-up (#12).
 */
export function WatchtowerPanel({
  ciphers,
  language = getBrowserLanguage(),
  onFilterWeak,
  onFilter2FA,
  onOpenItem,
  onEditItem,
  onClose,
}: WatchtowerPanelProps) {
  const s = getStrings(language);

  const stats = useMemo(() => {
    const activeLogins = ciphers.filter((c) => !c.deletedDate && c.type === CipherType.Login);
    const pwCounts = new Map<string, number>();

    let weakCount = 0;
    let totpCount = 0;
    let passkeyCount = 0;

    for (const c of activeLogins) {
      const pw = c.login?.password ?? "";
      if (pw) {
        pwCounts.set(pw, (pwCounts.get(pw) ?? 0) + 1);
        if (estimatePasswordStrength(pw).score <= 1) {
          weakCount++;
        }
      }
      if (c.login?.totp) totpCount++;
      if (c.login?.fido2Credentials && c.login.fido2Credentials.length > 0) passkeyCount++;
    }

    const v2Audit = analyzeVaultWatchtower(ciphers);
    const reusedCount = v2Audit.reusedCount;

    const total = activeLogins.length;
    if (total === 0) {
      return {
        score: 1000,
        label: s.isVi ? "Sẵn sàng" : "Ready",
        total: 0,
        weakCount: 0,
        reusedCount: 0,
        totpCount: 0,
        passkeyCount: 0,
      };
    }

    const weakPenalty = (weakCount / total) * 340;
    const reusePenalty = (reusedCount / total) * 260;
    const bonus = Math.min(80, ((totpCount + passkeyCount) / total) * 80);
    const score = Math.round(Math.max(150, Math.min(1000, 920 - weakPenalty - reusePenalty + bonus)));

    const label = s.isVi
      ? score >= 850
        ? "Rất tốt"
        : score >= 700
          ? "Tốt"
          : score >= 500
            ? "Trung bình"
            : "Cần cải thiện"
      : score >= 850
        ? "FANTASTIC"
        : score >= 700
          ? "VERY GOOD"
          : score >= 500
            ? "GOOD"
            : "NEEDS WORK";

    return { score, label, total, weakCount, reusedCount, totpCount, passkeyCount };
  }, [ciphers, s.isVi]);

  const displayedScore = stats.score;
  const progress = Math.max(0.02, Math.min(1, stats.score / 1000));
  const gaugeColor =
    stats.score >= 800 ? "var(--success)" : stats.score >= 600 ? "var(--warning)" : "var(--danger)";

  const [actionFilter, setActionFilter] = useState<"all" | "weak" | "totp" | "passkey">("all");
  const actionItems = useMemo(() => {
    const logins = ciphers.filter((c) => !c.deletedDate && c.type === CipherType.Login);
    const counts = new Map<string, number>();
    for (const c of logins) {
      const pw = c.login?.password ?? "";
      if (pw) counts.set(pw, (counts.get(pw) ?? 0) + 1);
    }
    type Row = { cipher: CipherPayload; kind: "weak" | "totp" | "passkey"; label: string; hint: string };
    const rows: Row[] = [];
    for (const c of logins) {
      const pw = c.login?.password ?? "";
      const reused = pw ? (counts.get(pw) ?? 0) : 0;
      if (pw && estimatePasswordStrength(pw).score <= 1) {
        rows.push({ cipher: c, kind: "weak", label: s.isVi ? "Mật khẩu yếu" : "Weak password", hint: c.login?.username ?? "" });
      } else if (reused > 1) {
        rows.push({ cipher: c, kind: "weak", label: s.isVi ? `Trùng ×${reused}` : `Reused ×${reused}`, hint: c.login?.username ?? "" });
      }
      if (!c.login?.totp) {
        rows.push({ cipher: c, kind: "totp", label: s.isVi ? "Chưa bật 2FA" : "No 2FA yet", hint: c.login?.username ?? "" });
      }
      if (!(c.login?.fido2Credentials && c.login.fido2Credentials.length > 0)) {
        rows.push({ cipher: c, kind: "passkey", label: s.isVi ? "Chưa có Passkey" : "No passkey yet", hint: c.login?.username ?? "" });
      }
    }
    return rows;
  }, [ciphers, s.isVi]);
  const visibleActions = actionItems.filter((r) => actionFilter === "all" || r.kind === actionFilter);
  const riskCount = stats.weakCount + stats.reusedCount;
  const safeCount = Math.max(0, stats.total - riskCount);

  return (
    <div className="ov-watchtower flex-1 flex flex-col min-h-0">
      <div className="ov-watch-head shrink-0 flex items-center justify-between gap-2">
        <div className="flex items-center gap-2 min-w-0">
          <span className="ov-menu-icon"><ShieldCheck size={16} /></span>
          <h2 className="text-[15px] font-bold m-0">{s.watchtowerTitle}</h2>
          <span className="ov-watch-count">{stats.total} {s.isVi ? "mục đăng nhập" : "logins"}</span>
        </div>
        <button type="button" onClick={onClose} className="ov-icon-btn w-8 h-8" aria-label={s.close}>
          <X size={15} />
        </button>
      </div>

      <div className="ov-watch-body flex-1 min-h-0">
        <section className="ov-watch-score ov-card">
          <div className="ov-watch-score-label">{s.vaultHealthScore}</div>
          <div className="ov-watch-ring">
            <svg width="132" height="132" viewBox="0 0 132 132" aria-hidden="true">
              <circle cx="66" cy="66" r="54" fill="none" stroke="var(--surface-subtle)" strokeWidth="11" />
              <circle
                cx="66" cy="66" r="54" fill="none"
                stroke={gaugeColor} strokeWidth="11" strokeLinecap="round"
                strokeDasharray={2 * Math.PI * 54}
                strokeDashoffset={2 * Math.PI * 54 * (1 - progress)}
                transform="rotate(-90 66 66)"
              />
            </svg>
            <div className="ov-watch-ring-center">
              <div className="ov-watch-score-num">{displayedScore}</div>
              <div className="ov-watch-score-max">/ 1000</div>
              <div className="ov-watch-score-tag">{stats.label}</div>
            </div>
          </div>
          <div className="ov-watch-stats">
            <div><strong>{safeCount}</strong><span>{s.isVi ? "An toàn" : "Safe"}</span></div>
            <div><strong>{riskCount}</strong><span>{s.isVi ? "Rủi ro" : "At risk"}</span></div>
            <div><strong>{stats.totpCount + stats.passkeyCount}</strong><span>2FA · Passkey</span></div>
          </div>
          <p className="ov-watch-note">{s.watchtowerLocalNote(stats.total)}</p>
          <div className="ov-watch-quick">
            <button type="button" onClick={onFilterWeak} className="ov-btn-ghost px-3 py-1.5 text-[12px] inline-flex items-center gap-1.5">
              <Lock size={13} />{s.weakAndReusedCard} ({riskCount})
            </button>
            <button type="button" onClick={onFilter2FA} className="ov-btn-ghost px-3 py-1.5 text-[12px] inline-flex items-center gap-1.5">
              <Fingerprint size={13} />{s.twoFaAndPasskeyCard} ({stats.totpCount + stats.passkeyCount})
            </button>
          </div>
        </section>

        <section className="ov-watch-actions ov-card">
          <div className="ov-watch-actions-head">
            <span>{s.isVi ? "Cần xử lý" : "Needs attention"}</span>
            <span className="ov-menu-count">{visibleActions.length}</span>
          </div>
          <div className="ov-filter-row">
            {([
              ["all", s.allItems],
              ["weak", s.isVi ? "Yếu / trùng" : "Weak / reused"],
              ["totp", "2FA"],
              ["passkey", "Passkey"],
            ] as const).map(([id, label]) => (
              <button
                key={id}
                type="button"
                data-active={actionFilter === id}
                className="ov-filter-chip"
                onClick={() => setActionFilter(id)}
              >
                {label}
              </button>
            ))}
          </div>
          <div className="ov-watch-list ov-scroll">
            {visibleActions.length === 0 ? (
              <p className="ov-watch-empty">
                {s.isVi ? "Không còn mục nào cần xử lý ở mục này." : "Nothing left to fix here."}
              </p>
            ) : (
              visibleActions.map((row, i) => (
                <div key={`${row.cipher.id ?? row.cipher.name}-${row.kind}-${i}`} className="ov-watch-row">
                  <button
                    type="button"
                    className="ov-watch-row-main"
                    onClick={() => onOpenItem?.(row.cipher)}
                  >
                    <span className="ov-watch-row-name">{row.cipher.name}</span>
                    <span className="ov-watch-row-sub">
                      <span className={`ov-watch-tag is-${row.kind}`}>{row.label}</span>
                      {row.hint ? <span className="truncate">{row.hint}</span> : null}
                    </span>
                  </button>
                  <button
                    type="button"
                    className="ov-btn-ghost px-2.5 py-1 text-[11.5px] inline-flex items-center gap-1 shrink-0"
                    onClick={() => onEditItem?.(row.cipher)}
                  >
                    <Edit3 size={12} />
                    {s.isVi ? "Sửa ngay" : "Fix now"}
                  </button>
                </div>
              ))
            )}
          </div>
        </section>
      </div>
    </div>
  );
}
