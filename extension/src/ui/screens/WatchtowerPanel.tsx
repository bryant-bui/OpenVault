import {
  CipherType,
  estimatePasswordStrength,
  type CipherPayload,
} from "@openvault/crypto-core";
import {
  AlertTriangle,
  CheckCircle2,
  ChevronRight,
  Fingerprint,
  KeyRound,
  RefreshCw,
  Shield,
  ShieldCheck,
  Sparkles,
  X,
} from "../components/twotone.js";
import { useEffect, useMemo, useRef, useState } from "react";
import { getBrowserLanguage, getStrings, type AppLanguage } from "../../shared/i18n.js";
import { parseHostname } from "../../shared/domain-match.js";
import type { WatchtowerScanResponse } from "../../shared/types.js";
import { BrandAvatar } from "../components/BrandAvatar.js";
import { sendBg } from "../components/bridge.js";

interface WatchtowerPanelProps {
  ciphers: CipherPayload[];
  language?: AppLanguage;
  showFavicons?: boolean;
  onOpenItem?: (cipher: CipherPayload) => void;
  onEditItem?: (cipher: CipherPayload) => void;
  onOpenGenerator?: () => void;
  onClose: () => void;
}

type Kind = "breached" | "phishing" | "weak" | "reused" | "totp" | "passkey";
type Filter = "all" | "reused" | "totp" | "passkey";

interface Row {
  cipher: CipherPayload;
  kind: Kind;
  label: string;
  meta: string;
  points: number;
  segments: number;
  tone: string;
  actionLabel: string;
  action: "edit" | "open" | "generator";
}

interface ScanState {
  at: string;
  breached: Record<string, number>;
  phishingIds: string[];
  twoFaHosts: string[];
  passkeyHosts: string[];
  hibpOk: boolean;
  phishingOk: boolean;
  indexOk: boolean;
}

interface Snapshot {
  month: string; // YYYY-MM
  score: number;
  total: number;
  safe: number;
  risk: number;
  breached: number | null;
}

const SCAN_KEY = "ov_watchtower_last_scan_v1";
const HISTORY_KEY = "ov_watchtower_monthly_history_v1";
const PRIORITY: Record<Kind, number> = {
  breached: 0, phishing: 1, weak: 2, reused: 3, totp: 4, passkey: 5,
};
const PENALTY: Record<Kind, number> = {
  breached: 80, phishing: 80, weak: 60, reused: 50, totp: 20, passkey: 10,
};

function hostOf(c: CipherPayload): string | null {
  for (const u of c.login?.uris ?? []) {
    const h = parseHostname(u.uri);
    if (h) return h;
  }
  return null;
}

function ageLabel(c: CipherPayload, vi: boolean): string {
  const raw = c.revisionDate || c.creationDate;
  if (!raw) return "";
  const days = Math.floor((Date.now() - new Date(raw).getTime()) / 86_400_000);
  if (!Number.isFinite(days) || days < 0) return "";
  if (days < 30) return vi ? `${days} ngày` : `${days}d`;
  const months = Math.floor(days / 30);
  if (months < 24) return vi ? `${months} tháng` : `${months}mo`;
  return vi ? `${Math.floor(months / 12)} năm` : `${Math.floor(months / 12)}y`;
}

async function sha1Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-1", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("").toUpperCase();
}

function smoothPath(pts: { x: number; y: number }[]): string {
  if (pts.length === 0) return "";
  if (pts.length === 1) return `M0,${pts[0]!.y} L272,${pts[0]!.y}`;
  let d = `M${pts[0]!.x},${pts[0]!.y}`;
  for (let i = 1; i < pts.length; i++) {
    const p = pts[i - 1]!;
    const q = pts[i]!;
    const mx = (p.x + q.x) / 2;
    d += ` C${mx},${p.y} ${mx},${q.y} ${q.x},${q.y}`;
  }
  return d;
}

function buildModel(ciphers: CipherPayload[], scan: ScanState | null, vi: boolean) {
  const seen = new Set<string>();
  const logins = ciphers.filter((c) => {
    if (c.deletedDate || c.type !== CipherType.Login) return false;
    if (c.id) {
      if (seen.has(c.id)) return false;
      seen.add(c.id);
    }
    return true;
  });
  const pwCounts = new Map<string, number>();
  for (const c of logins) {
    const pw = c.login?.password ?? "";
    if (pw) pwCounts.set(pw, (pwCounts.get(pw) ?? 0) + 1);
  }
  const twoFaHosts = new Set(scan?.twoFaHosts ?? []);
  const passkeyHosts = new Set(scan?.passkeyHosts ?? []);
  const hostKnown = (host: string | null, set: Set<string>) => {
    if (!host) return false;
    let h = host;
    while (h.includes(".")) {
      if (set.has(h)) return true;
      h = h.slice(h.indexOf(".") + 1);
    }
    return false;
  };

  const rows: Row[] = [];
  let weak = 0, reused = 0, breached = 0, phishing = 0;
  let missingTotp = 0, missingPasskey = 0, score = 0, riskIds = new Set<string>();
  let pwLogins = 0, withTotp = 0, withPasskey = 0, fresh = 0;

  for (const c of logins) {
    const pw = c.login?.password ?? "";
    const host = hostOf(c);
    const age = ageLabel(c, vi);
    const meta = [c.login?.username || host || "", age].filter(Boolean).join(" · ");
    let penalty = 0;
    const push = (kind: Kind, label: string, segments: number, tone: string,
      actionLabel: string, action: Row["action"], rowMeta = meta) => {
      rows.push({ cipher: c, kind, label, meta: rowMeta, points: PENALTY[kind], segments, tone, actionLabel, action });
    };
    if (pw) pwLogins++;
    if (c.login?.totp) withTotp++;
    if ((c.login?.fido2Credentials?.length ?? 0) > 0) withPasskey++;
    const rev = c.revisionDate || c.creationDate;
    if (rev && Date.now() - new Date(rev).getTime() < 365 * 86_400_000) fresh++;

    if (pw && scan?.hibpOk && c.id && scan.breached[c.id]) {
      breached++; penalty += PENALTY.breached; riskIds.add(c.id);
      push("breached", vi ? "Đã lộ lọt" : "Breached", 1, "rose",
        vi ? "Đổi" : "Change", "generator",
        [meta, vi ? `${scan.breached[c.id]!.toLocaleString("vi-VN")} lần lộ` : `${scan.breached[c.id]!.toLocaleString()} breaches`].filter(Boolean).join(" · "));
    }
    if (scan?.phishingOk && c.id && scan.phishingIds.includes(c.id)) {
      phishing++; penalty += PENALTY.phishing; riskIds.add(c.id);
      push("phishing", vi ? "Trang giả mạo" : "Phishing site", 1, "rose",
        vi ? "Xem" : "View", "open");
    }
    if (pw && estimatePasswordStrength(pw).score <= 1) {
      weak++; penalty += PENALTY.weak; if (c.id) riskIds.add(c.id);
      push("weak", vi ? "Yếu" : "Weak", 1, "rose", vi ? "Đổi" : "Change", "generator");
    }
    const group = pw ? (pwCounts.get(pw) ?? 0) : 0;
    if (group > 1) {
      reused++; penalty += PENALTY.reused; if (c.id) riskIds.add(c.id);
      push("reused", vi ? `Trùng ×${group}` : `Reused ×${group}`, 2, "amber",
        vi ? "Đổi" : "Change", "generator");
    }
    if (pw && !c.login?.totp && (!scan?.indexOk || hostKnown(host, twoFaHosts))) {
      missingTotp++;
      if (scan?.indexOk) penalty += PENALTY.totp;
      push("totp", vi ? "Thiếu 2FA" : "No 2FA", 3, "orange",
        vi ? "Bật 2FA" : "Enable 2FA", "edit",
        [c.login?.username || host || "", scan?.indexOk ? (vi ? "Hỗ trợ TOTP" : "TOTP supported") : ""].filter(Boolean).join(" · "));
    }
    if (!(c.login?.fido2Credentials?.length) && (!scan?.indexOk || hostKnown(host, passkeyHosts))) {
      missingPasskey++;
      if (scan?.indexOk) penalty += PENALTY.passkey;
      push("passkey", "Passkey", 3, "indigo",
        vi ? "Cài đặt" : "Set up", "edit",
        [host || c.login?.username || "", scan?.indexOk ? "FIDO2" : ""].filter(Boolean).join(" · "));
    }
    score += Math.max(0, 100 - penalty);
  }

  rows.sort((a, b) => PRIORITY[a.kind] - PRIORITY[b.kind] || a.cipher.name.localeCompare(b.cipher.name));
  const total = logins.length;
  const risk = riskIds.size;
  return {
    logins, rows, total, pwLogins, weak, reused,
    breached: scan?.hibpOk ? breached : null,
    phishing: scan?.phishingOk ? phishing : null,
    missingTotp, missingPasskey, score,
    maxScore: total * 100,
    pct: total ? Math.round((score / (total * 100)) * 100) : 100,
    safe: Math.max(0, total - risk), risk,
    pwPct: pwLogins ? Math.round(((pwLogins - weak) / pwLogins) * 100) : 100,
    totpPct: total ? Math.round((withTotp / total) * 100) : 0,
    passkeyPct: total ? Math.round((withPasskey / total) * 100) : 0,
    freshPct: total ? Math.round((fresh / total) * 100) : 0,
    hibpPct: scan?.hibpOk && pwLogins ? Math.round(((pwLogins - breached) / pwLogins) * 100) : null,
  };
}

/**
 * Watchtower (Stitch 2026-12-22 layout, Android system + Android scoring).
 * Local analysis is instant; HIBP/phishing/security-index only run on the
 * manual "Quét lại" action. HIBP sends only the 5-char SHA-1 prefix to the
 * user's own server proxy; suffix matching stays in this panel. History is
 * real stored monthly snapshots only — never invented months.
 */
export function WatchtowerPanel({
  ciphers,
  language = getBrowserLanguage(),
  showFavicons = true,
  onOpenItem,
  onEditItem,
  onOpenGenerator,
  onClose,
}: WatchtowerPanelProps) {
  const s = getStrings(language);
  const vi = s.isVi;
  const [filter, setFilter] = useState<Filter>("all");
  const [scan, setScan] = useState<ScanState | null>(null);
  const [history, setHistory] = useState<Snapshot[]>([]);
  const [scanning, setScanning] = useState(false);
  const [scanError, setScanError] = useState<string | null>(null);
  const [pointIdx, setPointIdx] = useState<number | null>(null);
  const [spotIdx, setSpotIdx] = useState(0);
  const spotTimer = useRef<number | null>(null);

  useEffect(() => {
    let alive = true;
    void chrome.storage.local.get([SCAN_KEY, HISTORY_KEY]).then((data) => {
      if (!alive) return;
      const savedScan = data[SCAN_KEY] as ScanState | undefined;
      if (savedScan && typeof savedScan.at === "string") setScan(savedScan);
      const savedHistory = data[HISTORY_KEY] as Snapshot[] | undefined;
      if (Array.isArray(savedHistory)) {
        setHistory(savedHistory.filter((h) => h && typeof h.month === "string"));
      }
    }).catch(() => undefined);
    return () => { alive = false; };
  }, []);

  const model = useMemo(() => buildModel(ciphers, scan, vi), [ciphers, scan, vi]);

  const currentMonth = new Date().toISOString().slice(0, 7);
  const points = useMemo(() => {
    const past = history.filter((h) => h.month !== currentMonth).slice(-3);
    return [
      ...past.map((h) => ({
        label: `T${Number(h.month.slice(5))}`,
        score: h.score, total: h.total, safe: h.safe, risk: h.risk, breached: h.breached,
        pct: h.total ? Math.round((h.score / (h.total * 100)) * 100) : 100,
      })),
      {
        label: vi ? "Nay" : "Now",
        score: model.score, total: model.total, safe: model.safe, risk: model.risk,
        breached: model.breached, pct: model.pct,
      },
    ];
  }, [history, currentMonth, model, vi]);
  const activePoint = points[Math.min(pointIdx ?? points.length - 1, points.length - 1)]!;
  const prevPoint = points[points.indexOf(activePoint) - 1];
  const delta = prevPoint ? activePoint.pct - prevPoint.pct : null;

  const spotlights = useMemo(() => {
    const seenIds = new Set<string>();
    const out: Row[] = [];
    for (const row of model.rows) {
      const key = row.cipher.id ?? row.cipher.name;
      if (seenIds.has(key)) continue;
      seenIds.add(key);
      out.push(row);
      if (out.length >= 3) break;
    }
    return out;
  }, [model.rows]);

  useEffect(() => { setSpotIdx(0); }, [spotlights.length]);
  useEffect(() => {
    if (spotlights.length < 2) return;
    spotTimer.current = window.setInterval(
      () => setSpotIdx((i) => (i + 1) % spotlights.length), 4500);
    return () => { if (spotTimer.current) window.clearInterval(spotTimer.current); };
  }, [spotlights.length]);

  const rescan = async () => {
    if (scanning) return;
    setScanning(true);
    setScanError(null);
    try {
      const hashes = new Map<string, string>(); // password -> sha1
      for (const c of model.logins) {
        const pw = c.login?.password ?? "";
        if (pw && !hashes.has(pw)) hashes.set(pw, await sha1Hex(pw));
      }
      const prefixes = [...new Set([...hashes.values()].map((h) => h.slice(0, 5)))];
      const hosts = [...new Set(model.logins.map(hostOf).filter((h): h is string => !!h))];
      const data = await sendBg<WatchtowerScanResponse>({
        type: "WATCHTOWER_SCAN", prefixes, hosts,
      });
      const breached: Record<string, number> = {};
      if (data.hibpOk) {
        const byHash = new Map<string, number>();
        for (const [pw, hash] of hashes) {
          const range = data.ranges[hash.slice(0, 5)] ?? "";
          for (const line of range.split("\n")) {
            const [suffix, countRaw] = line.trim().split(":");
            if (suffix && hash.slice(5) === suffix.toUpperCase()) {
              const count = Number(countRaw);
              if (count > 0) byHash.set(pw, count);
            }
          }
        }
        for (const c of model.logins) {
          const pw = c.login?.password ?? "";
          if (pw && c.id && byHash.has(pw)) breached[c.id] = byHash.get(pw)!;
        }
      }
      const phishingHosts = new Set(data.phishingHosts);
      const phishingIds = data.phishingOk
        ? model.logins.filter((c) => {
            const h = hostOf(c);
            return !!h && !!c.id && phishingHosts.has(h);
          }).map((c) => c.id!)
        : [];
      const next: ScanState = {
        at: new Date().toISOString(),
        breached, phishingIds,
        twoFaHosts: data.twoFaHosts, passkeyHosts: data.passkeyHosts,
        hibpOk: data.hibpOk, phishingOk: data.phishingOk, indexOk: data.indexOk,
      };
      setScan(next);
      setPointIdx(null);
      // Persist last scan + this month's real snapshot (aggregates only).
      const fresh = buildModel(ciphers, next, vi);
      const snapshot: Snapshot = {
        month: currentMonth, score: fresh.score, total: fresh.total,
        safe: fresh.safe, risk: fresh.risk,
        breached: data.hibpOk ? Object.keys(breached).length : null,
      };
      const nextHistory = [...history.filter((h) => h.month !== currentMonth), snapshot]
        .sort((a, b) => a.month.localeCompare(b.month)).slice(-12);
      setHistory(nextHistory);
      await chrome.storage.local.set({ [SCAN_KEY]: next, [HISTORY_KEY]: nextHistory });
      if (!data.hibpOk && !data.phishingOk && !data.indexOk) {
        setScanError(vi
          ? "Chưa quét được qua máy chủ. Kết quả cục bộ vẫn hiện bên dưới."
          : "Server scan failed. Local results are still shown below.");
      }
    } catch (err) {
      setScanError(err instanceof Error ? err.message : String(err));
    } finally {
      setScanning(false);
    }
  };

  const visibleRows = model.rows.filter((r) => filter === "all" || r.kind === filter);
  const filterCount = (f: Filter) =>
    f === "all" ? model.rows.length : model.rows.filter((r) => r.kind === f).length;
  const spot = spotlights[Math.min(spotIdx, Math.max(0, spotlights.length - 1))];

  const runAction = (row: Row) => {
    if (row.action === "generator") onOpenGenerator?.();
    else if (row.action === "open") onOpenItem?.(row.cipher);
    else onEditItem?.(row.cipher);
  };

  // Wave geometry (272x160 like the Stitch frame).
  const wavePts = points.map((p, i) => ({
    x: points.length === 1 ? 226 : 46 + (180 * i) / (points.length - 1),
    y: 128 - (p.pct / 100) * 98,
    riskY: 54 + (p.pct / 100) * 68,
  }));
  const activeWave = wavePts[points.indexOf(activePoint)] ?? wavePts[wavePts.length - 1]!;

  // Radar geometry: MK / 2FA / Key / Mới / HIBP.
  const radarValues = [
    model.pwPct, model.totpPct, model.passkeyPct, model.freshPct, model.hibpPct ?? 0,
  ];
  const radarCenter = { x: 60, y: 60 };
  const radarPt = (i: number, pct: number) => {
    const angle = (-90 + i * 72) * (Math.PI / 180);
    const r = 46 * Math.max(0, Math.min(100, pct)) / 100;
    return { x: radarCenter.x + r * Math.cos(angle), y: radarCenter.y + r * Math.sin(angle) };
  };
  const radarPoly = (pct: number) =>
    [0, 1, 2, 3, 4].map((i) => { const p = radarPt(i, pct); return `${p.x},${p.y}`; }).join(" ");
  const radarData = radarValues.map((v, i) => { const p = radarPt(i, v); return `${p.x},${p.y}`; }).join(" ");
  const radarColors = ["#10B981", "var(--accent)", "#6366F1", "#0EA5E9", "#10B981"];

  const ring = (pct: number, r: number, color: string, delay: number) => {
    const c = 2 * Math.PI * r;
    return (
      <>
        <circle cx="44" cy="44" r={r} fill="none" stroke="var(--surface-hover)" strokeWidth="5.5" />
        <circle cx="44" cy="44" r={r} fill="none" stroke={color} strokeWidth="5.5"
          strokeDasharray={`${(c * Math.max(0, Math.min(100, pct))) / 100} ${c}`}
          strokeLinecap="round" className="ov-wt-ring" style={{ animationDelay: `${delay}ms` }} />
      </>
    );
  };

  const scoreLabel = activePoint.pct >= 85 ? (vi ? "Mạnh" : "Strong")
    : activePoint.pct >= 70 ? (vi ? "Tốt" : "Good")
    : activePoint.pct >= 50 ? (vi ? "Trung bình" : "Fair")
    : (vi ? "Cần cải thiện" : "Needs work");

  return (
    <div className="ov-wt">
      <header className="ov-wt-head">
        <div className="ov-wt-head-title">
          <h1>Watchtower</h1>
          <span className="ov-wt-count-pill">
            <i aria-hidden="true" />
            {model.total} {vi ? "mục" : "items"}
          </span>
        </div>
        <div className="ov-wt-head-actions">
          <button type="button" className="ov-wt-rescan" onClick={() => void rescan()} disabled={scanning}>
            <RefreshCw size={14} className={scanning ? "animate-spin" : ""} />
            {scanning ? (vi ? "Đang quét..." : "Scanning...") : (vi ? "Quét lại" : "Rescan")}
          </button>
          <button type="button" className="ov-wt-close" onClick={onClose} aria-label={s.close}>
            <X size={16} />
          </button>
        </div>
      </header>

      {scanError ? <div className="ov-wt-error" role="alert">{scanError}</div> : null}

      <div className="ov-wt-workspace">
        <div className="ov-wt-leftcol">
          <section className="ov-wt-card ov-wt-score" aria-label={s.vaultHealthScore}>
            <div className="ov-wt-score-head">
              <div>
                <span className="ov-wt-eyebrow">{s.vaultHealthScore}</span>
                <div className="ov-wt-score-num">
                  <strong>{activePoint.score.toLocaleString(vi ? "vi-VN" : "en-US")}</strong>
                  <span>/ {Math.max(activePoint.total * 100, 0).toLocaleString(vi ? "vi-VN" : "en-US")}</span>
                </div>
              </div>
              <div className="ov-wt-score-side">
                <span className="ov-wt-badge">{activePoint.pct}% {scoreLabel}</span>
                <span className="ov-wt-delta" data-negative={delta !== null && delta < 0}>
                  {delta !== null
                    ? `${delta >= 0 ? "+" : ""}${delta}% ${vi ? "so với kỳ trước" : "vs previous"}`
                    : scan
                      ? `${vi ? "Quét" : "Scanned"} ${new Date(scan.at).toLocaleDateString(vi ? "vi-VN" : "en-US")}`
                      : vi ? "Chưa quét lộ lọt" : "Not breach-scanned yet"}
                </span>
              </div>
            </div>

            <div className="ov-wt-stats">
              <div><strong>{activePoint.safe}</strong><span data-tone="safe">{vi ? "An toàn" : "Safe"}</span></div>
              <div><strong data-tone="risk">{activePoint.risk}</strong><span data-tone="risk">{vi ? "Rủi ro" : "At risk"}</span></div>
              <div>
                <strong data-tone="accent">{activePoint.breached ?? "—"}</strong>
                <span>{vi ? "Lộ lọt" : "Breached"}</span>
              </div>
            </div>

            <div className="ov-wt-wave" role="slider" aria-label={vi ? "Lịch sử điểm bảo mật" : "Score history"}
              aria-valuemin={0} aria-valuemax={points.length - 1}
              aria-valuenow={points.indexOf(activePoint)} tabIndex={0}
              onClick={(e) => {
                const rect = e.currentTarget.getBoundingClientRect();
                const ratio = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
                setPointIdx(Math.min(points.length - 1, Math.floor(ratio * points.length)));
              }}
              onKeyDown={(e) => {
                const cur = points.indexOf(activePoint);
                if (e.key === "ArrowLeft") setPointIdx(Math.max(0, cur - 1));
                if (e.key === "ArrowRight") setPointIdx(Math.min(points.length - 1, cur + 1));
              }}>
              <svg viewBox="0 0 272 160" preserveAspectRatio="xMidYMax meet" aria-hidden="true">
                <defs>
                  <linearGradient id="ovWtWave" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor="var(--accent)" stopOpacity="0.30" />
                    <stop offset="100%" stopColor="var(--accent)" stopOpacity="0.01" />
                  </linearGradient>
                  <linearGradient id="ovWtRisk" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor="#BA1A1A" stopOpacity="0.14" />
                    <stop offset="100%" stopColor="#BA1A1A" stopOpacity="0.01" />
                  </linearGradient>
                </defs>
                {[36, 78, 120].map((y) => (
                  <line key={y} x1="0" y1={y} x2="272" y2={y} stroke="var(--surface-hover)"
                    strokeWidth="1" strokeDasharray="4 4" />
                ))}
                <path d={`${smoothPath(wavePts.map((p) => ({ x: p.x, y: p.riskY })))} L272,160 L0,160 Z`}
                  fill="url(#ovWtRisk)" className="ov-wt-wave-area" />
                <path d={smoothPath(wavePts.map((p) => ({ x: p.x, y: p.riskY })))}
                  fill="none" stroke="#BA1A1A" strokeOpacity="0.82" strokeWidth="1.75"
                  strokeLinecap="round" className="ov-wt-wave-stroke" />
                <path d={`${smoothPath(wavePts)} L272,160 L0,160 Z`}
                  fill="url(#ovWtWave)" className="ov-wt-wave-area" />
                <path d={smoothPath(wavePts)} fill="none" stroke="var(--accent)" strokeWidth="2.5"
                  strokeLinecap="round" className="ov-wt-wave-stroke" />
                {wavePts.map((p, i) => (
                  <circle key={i} cx={p.x} cy={p.y} r="2.75" fill="var(--accent)" fillOpacity="0.35" />
                ))}
                <line x1={activeWave.x} y1={activeWave.y} x2={activeWave.x} y2="160"
                  stroke="var(--accent)" strokeOpacity="0.25" strokeWidth="1.5" strokeDasharray="3 3"
                  className="ov-wt-wave-smooth" />
                <circle cx={activeWave.x} cy={activeWave.riskY} r="6" fill="#BA1A1A" fillOpacity="0.16"
                  className="ov-wt-wave-smooth ov-wt-halo" />
                <circle cx={activeWave.x} cy={activeWave.riskY} r="3" fill="#BA1A1A"
                  stroke="var(--surface)" strokeWidth="1.5" className="ov-wt-wave-smooth" />
                <circle cx={activeWave.x} cy={activeWave.y} r="9" fill="var(--accent)" fillOpacity="0.18"
                  className="ov-wt-wave-smooth ov-wt-halo" />
                <circle cx={activeWave.x} cy={activeWave.y} r="4.5" fill="var(--accent)"
                  stroke="var(--surface)" strokeWidth="2" className="ov-wt-wave-smooth" />
              </svg>
            </div>

            <div className="ov-wt-months" style={{ gridTemplateColumns: `repeat(${points.length},1fr)` }}>
              {points.map((p, i) => (
                <button key={`${p.label}-${i}`} type="button"
                  data-active={p === activePoint}
                  onClick={() => setPointIdx(i)}>
                  {p.label}
                </button>
              ))}
            </div>
          </section>

          <section className="ov-wt-card ov-wt-radar" aria-label={vi ? "Radar bảo mật 5 trục" : "Security radar"}>
            <div className="ov-wt-radar-head">
              <span><i aria-hidden="true" />{vi ? "Radar bảo mật" : "Security radar"}</span>
              <strong>{vi ? "5 lớp" : "5 layers"}</strong>
            </div>
            <div className="ov-wt-radar-body">
              <svg viewBox="0 0 120 116" aria-hidden="true">
                <polygon points={radarPoly(100)} fill="none" stroke="var(--surface-hover)" strokeWidth="1" />
                <polygon points={radarPoly(66)} fill="none" stroke="var(--surface-subtle)" strokeWidth="1" />
                <polygon points={radarPoly(33)} fill="none" stroke="var(--surface-subtle)" strokeWidth="1" />
                {[0, 1, 2, 3, 4].map((i) => {
                  const p = radarPt(i, 100);
                  return <line key={i} x1="60" y1="60" x2={p.x} y2={p.y} stroke="var(--surface-subtle)" strokeWidth="1" />;
                })}
                <g className="ov-wt-radar-poly">
                  <polygon points={radarData} fill="var(--accent)" fillOpacity="0.18"
                    stroke="var(--accent)" strokeWidth="2" strokeLinejoin="round" />
                  {radarValues.map((v, i) => {
                    const p = radarPt(i, v);
                    return <circle key={i} cx={p.x} cy={p.y} r="2.8" fill={radarColors[i]}
                      stroke="var(--surface)" strokeWidth="1" />;
                  })}
                </g>
                <text x="60" y="9" textAnchor="middle">MK</text>
                <text x="111" y="47" textAnchor="middle">2FA</text>
                <text x="92" y="107" textAnchor="middle">Key</text>
                <text x="28" y="107" textAnchor="middle">{vi ? "Mới" : "Fresh"}</text>
                <text x="9" y="47" textAnchor="middle">HIBP</text>
              </svg>
              <div className="ov-wt-radar-metrics">
                <div><span>HIBP</span><strong data-tone="safe">{model.hibpPct === null ? "—" : `${model.hibpPct}%`}</strong></div>
                <div><span>{vi ? "Mật khẩu" : "Passwords"}</span><strong>{model.pwPct}%</strong></div>
                <div><span>2FA</span><strong data-tone="accent">{model.totpPct}%</strong></div>
                <div><span>Passkey</span><strong data-tone="indigo">{model.passkeyPct}%</strong></div>
              </div>
            </div>
          </section>
        </div>

        <main className="ov-wt-maincol">
          <div className="ov-wt-toprow">
            <section className="ov-wt-card ov-wt-rings" aria-label={vi ? "Vòng bảo vệ 3 lớp" : "Protection rings"}>
              <div className="ov-wt-rings-svg">
                <svg viewBox="0 0 88 88" aria-hidden="true">
                  {ring(model.pwPct, 37, "#10B981", 0)}
                  {ring(model.totpPct, 28, "var(--accent)", 80)}
                  {ring(model.passkeyPct, 19, "#6366F1", 160)}
                </svg>
                <span className="ov-wt-rings-icon"><Shield size={15} /></span>
              </div>
              <div className="ov-wt-rings-legend">
                <div><span><i data-tone="safe" />MK</span><strong data-tone="safe">{model.pwPct}%</strong></div>
                <div><span><i data-tone="accent" />2FA</span><strong data-tone="accent">{model.totpPct}%</strong></div>
                <div><span><i data-tone="indigo" />Key</span><strong data-tone="indigo">{model.passkeyPct}%</strong></div>
              </div>
            </section>

            <section className="ov-wt-card ov-wt-spot" aria-label={vi ? "Ưu tiên cao nhất" : "Top priority"}
              onMouseEnter={() => { if (spotTimer.current) window.clearInterval(spotTimer.current); }}
              onMouseLeave={() => {
                if (spotlights.length >= 2) {
                  spotTimer.current = window.setInterval(
                    () => setSpotIdx((i) => (i + 1) % spotlights.length), 4500);
                }
              }}>
              {spot ? (
                <>
                  <div className="ov-wt-spot-main">
                    <BrandAvatar name={spot.cipher.name} type={spot.cipher.type}
                      uri={spot.cipher.login?.uris?.[0]?.uri} fields={spot.cipher.fields}
                      showFavicon={showFavicons} size="sm" />
                    <div className="ov-wt-spot-copy">
                      <div>
                        <strong>{spot.cipher.name}</strong>
                        <span className="ov-wt-tag" data-tone={spot.tone}>{spot.label}</span>
                      </div>
                      <small>{spot.meta}</small>
                    </div>
                    <button type="button" className="ov-wt-spot-cta" onClick={() => runAction(spot)}>
                      <Sparkles size={14} />
                      {spot.kind === "totp" ? (vi ? "Bật 2FA" : "Enable 2FA")
                        : spot.kind === "passkey" ? (vi ? "Cài đặt" : "Set up")
                        : (vi ? "Sửa ngay" : "Fix now")}
                    </button>
                  </div>
                  <div className="ov-wt-spot-foot">
                    <div className="ov-wt-segments" data-tone={spot.tone}>
                      {[0, 1, 2, 3, 4].map((i) => (
                        <span key={i} data-on={i < spot.segments} />
                      ))}
                    </div>
                    <strong data-tone={spot.tone}>{spot.segments * 20}%</strong>
                    {spotlights.length > 1 ? (
                      <div className="ov-wt-spot-nav">
                        <button type="button" aria-label={vi ? "Mục trước" : "Previous"}
                          onClick={() => setSpotIdx((spotIdx - 1 + spotlights.length) % spotlights.length)}>
                          <ChevronRight size={14} className="ov-wt-flip" />
                        </button>
                        <span className="ov-wt-spot-dots">
                          {spotlights.map((_, i) => (
                            <button key={i} type="button" data-active={i === spotIdx}
                              aria-label={`${vi ? "Mục" : "Item"} ${i + 1}`}
                              onClick={() => setSpotIdx(i)} />
                          ))}
                        </span>
                        <button type="button" aria-label={vi ? "Mục tiếp theo" : "Next"}
                          onClick={() => setSpotIdx((spotIdx + 1) % spotlights.length)}>
                          <ChevronRight size={14} />
                        </button>
                      </div>
                    ) : null}
                  </div>
                </>
              ) : (
                <div className="ov-wt-spot-empty">
                  <ShieldCheck size={20} />
                  <div>
                    <strong>{vi ? "Không có mục ưu tiên" : "Nothing urgent"}</strong>
                    <small>{vi ? "Kho đang ổn theo kiểm tra hiện tại." : "Your vault looks good on current checks."}</small>
                  </div>
                </div>
              )}
            </section>
          </div>

          <div className="ov-wt-filterbar">
            <div className="ov-wt-filter-title">
              <h2>{vi ? "Thao tác nhanh" : "Quick actions"}</h2>
              <span>{visibleRows.length}</span>
            </div>
            <div className="ov-wt-filters" role="tablist" aria-label={vi ? "Lọc nhanh" : "Quick filter"}>
              {([
                ["all", vi ? "Tất cả" : "All"],
                ["reused", `${vi ? "Trùng" : "Reused"} (${filterCount("reused")})`],
                ["totp", `2FA (${filterCount("totp")})`],
                ["passkey", `Passkey (${filterCount("passkey")})`],
              ] as [Filter, string][]).map(([id, label]) => (
                <button key={id} type="button" role="tab" aria-selected={filter === id}
                  data-active={filter === id} onClick={() => setFilter(id)}>
                  {label}
                </button>
              ))}
            </div>
          </div>

          <section className="ov-wt-card ov-wt-list" aria-label={vi ? "Danh sách thao tác nhanh" : "Quick action list"}>
            {visibleRows.length === 0 ? (
              <p className="ov-wt-empty">
                {model.total === 0
                  ? (vi ? "Chưa có mục đăng nhập nào để kiểm tra." : "No logins to check yet.")
                  : (vi ? "Không còn mục nào ở bộ lọc này." : "Nothing left in this filter.")}
              </p>
            ) : visibleRows.map((row, i) => (
              <div key={`${row.cipher.id ?? row.cipher.name}-${row.kind}-${i}`} className="ov-wt-row">
                <button type="button" className="ov-wt-row-main" onClick={() => onOpenItem?.(row.cipher)}>
                  <BrandAvatar name={row.cipher.name} type={row.cipher.type}
                    uri={row.cipher.login?.uris?.[0]?.uri} fields={row.cipher.fields}
                    showFavicon={showFavicons} size="sm" />
                  <span className="ov-wt-row-copy">
                    <span>
                      <strong>{row.cipher.name}</strong>
                      <em className="ov-wt-tag" data-tone={row.tone}>{row.label}</em>
                    </span>
                    <small>{row.meta}</small>
                  </span>
                </button>
                <div className="ov-wt-row-side">
                  <div className="ov-wt-row-meter">
                    <span className="ov-wt-mini-segments" data-tone={row.tone}>
                      {[0, 1, 2, 3].map((j) => <i key={j} data-on={j < row.segments} />)}
                    </span>
                    <strong>+{row.points}{vi ? "đ" : " pts"}</strong>
                  </div>
                  <button type="button" className="ov-wt-row-action" data-tone={row.tone}
                    onClick={() => runAction(row)}>
                    {row.kind === "totp" ? <Fingerprint size={13} />
                      : row.kind === "passkey" ? <Fingerprint size={13} />
                      : row.kind === "phishing" ? <AlertTriangle size={13} />
                      : <KeyRound size={13} />}
                    {row.actionLabel}
                  </button>
                </div>
              </div>
            ))}
          </section>

          <div className="ov-wt-dock">
            <div className="ov-wt-dock-status">
              <span className="ov-wt-hibp" data-scanned={!!scan?.hibpOk}>
                <CheckCircle2 size={13} />
                {scan?.hibpOk
                  ? `HIBP: ${model.breached ?? 0} ${vi ? "lộ lọt" : "breached"}`
                  : (vi ? "HIBP: chưa quét" : "HIBP: not scanned")}
              </span>
              <span className="ov-wt-local">
                {model.phishing !== null && model.phishing > 0
                  ? `${model.phishing} ${vi ? "trang giả mạo" : "phishing"}`
                  : (vi ? "Kiểm tra trên thiết bị" : "Checked on device")}
              </span>
            </div>
            <div className="ov-wt-dock-actions">
              <button type="button" className="ov-wt-dock-ghost" onClick={() => onOpenGenerator?.()}>
                <KeyRound size={14} />
                {vi ? "Tạo mật khẩu" : "Generate"}
              </button>
              <button type="button" className="ov-wt-dock-primary" onClick={onClose}>
                <ShieldCheck size={14} />
                {vi ? "Mở kho" : "Open vault"}
              </button>
            </div>
          </div>
        </main>
      </div>
    </div>
  );
}
