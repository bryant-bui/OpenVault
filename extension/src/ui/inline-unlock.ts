import "./inline-unlock.css";
import type {
  BgRequest,
  BgResponse,
  InlineUnlockContextResponse,
} from "../shared/types.js";

/**
 * Trusted inline unlock frame (extension origin).
 *
 * The PIN / master password fields live ONLY in this extension-origin
 * iframe - never in the host page DOM - so a hostile page cannot keylog
 * them with a capture-phase listener. The host page also cannot read this
 * frame's DOM (cross-origin). Unlock requests go straight from here to
 * the background with a short-lived, tab-bound challenge nonce created by
 * the content script; the background rejects unlocks from any other
 * sender (see service-worker INLINE_UNLOCK_*).
 */

const $ = <T extends HTMLElement>(id: string): T =>
  document.getElementById(id) as T;

const card = $("card");
const titleEl = $("title");
const subtitleEl = $("subtitle");
const pinPill = $("pinPill");
const closeBtn = $<HTMLButtonElement>("closeBtn");
const form = $<HTMLFormElement>("unlockForm");
const pinSection = $("pinSection");
const pinBoxes = $("pinBoxes");
const pinInput = $<HTMLInputElement>("pinInput");
const pinLongInput = $<HTMLInputElement>("pinLongInput");
const masterSection = $("masterSection");
const masterInput = $<HTMLInputElement>("masterInput");
const eyeBtn = $<HTMLButtonElement>("eyeBtn");
const errorEl = $("error");
const submitBtn = $<HTMLButtonElement>("submitBtn");
const submitLabel = $("submitLabel");
const modeBtn = $<HTMLButtonElement>("modeBtn");
const attemptsEl = $("attempts");
const noteEl = $("note");

let nonce = "";
let parentOrigin = "";
let ctx: InlineUnlockContextResponse | null = null;
let mode: "pin" | "master" = "pin";
let busy = false;
let obscured = false;
let pinLength = 6;

const vi = () => (ctx?.language ?? "vi") === "vi";
const L = (a: string, b: string) => (vi() ? a : b);

function postToParent(type: string, extra: Record<string, unknown> = {}): void {
  try {
    window.parent.postMessage(
      { type, ...extra },
      parentOrigin || "*",
    );
  } catch {
    // Parent gone.
  }
}

function reportHeight(): void {
  postToParent("OV_INLINE_UNLOCK_RESIZE", {
    height: Math.ceil(card.getBoundingClientRect().height),
  });
}

async function sendBg<T>(request: BgRequest): Promise<BgResponse<T>> {
  return (await chrome.runtime.sendMessage(request)) as BgResponse<T>;
}

function clearSecrets(): void {
  pinInput.value = "";
  pinLongInput.value = "";
  masterInput.value = "";
  masterInput.type = "password";
  renderPinBoxes();
  updateSubmit();
}

function setError(message: string | null): void {
  errorEl.textContent = message ?? "";
  errorEl.classList.toggle("hidden", !message);
  reportHeight();
}

function shake(): void {
  card.classList.remove("shake");
  void card.offsetWidth;
  card.classList.add("shake");
}

function currentPin(): string {
  return (pinLength <= 8 ? pinInput.value : pinLongInput.value).replace(/\D/g, "");
}

function renderPinBoxes(): void {
  if (pinLength > 8) return;
  const value = pinInput.value.replace(/\D/g, "");
  const focused = document.activeElement === pinInput;
  Array.from(pinBoxes.children).forEach((box, i) => {
    const el = box as HTMLElement;
    el.textContent = i < value.length ? "●" : "";
    el.classList.toggle("filled", i < value.length);
    el.classList.toggle(
      "active",
      focused && i === Math.min(value.length, pinLength - 1),
    );
  });
}

function buildPinBoxes(): void {
  pinBoxes.replaceChildren();
  const segmented = pinLength <= 8;
  pinBoxes.classList.toggle("hidden", !segmented);
  pinInput.classList.toggle("hidden", !segmented);
  pinLongInput.classList.toggle("hidden", segmented);
  if (segmented) {
    for (let i = 0; i < pinLength; i++) {
      const box = document.createElement("div");
      box.className = "pin-box";
      pinBoxes.appendChild(box);
    }
  }
  renderPinBoxes();
}

function updateSubmit(): void {
  const ready =
    !busy &&
    !obscured &&
    Boolean(ctx) &&
    (mode === "pin"
      ? currentPin().length === pinLength
      : masterInput.value.length > 0);
  submitBtn.disabled = !ready;
  pinInput.disabled = busy || obscured;
  pinLongInput.disabled = busy || obscured;
  masterInput.disabled = busy || obscured;
  submitLabel.textContent = busy
    ? L("Đang mở khóa…", "Unlocking…")
    : L("Mở khóa & điền ngay", "Unlock & fill");
}

function render(): void {
  if (!ctx) return;
  document.documentElement.lang = ctx.language;
  titleEl.textContent = L("Kho đang khóa", "Vault is locked");
  subtitleEl.textContent = ctx.hostname
    ? L(`Mở khóa cho ${ctx.hostname}`, `Unlock for ${ctx.hostname}`)
    : L("Mở khóa bằng PIN ngay tại đây", "Unlock with your PIN here");
  pinPill.classList.toggle("hidden", mode !== "pin" || !ctx.pinAvailableNow);
  pinSection.classList.toggle("hidden", mode !== "pin");
  masterSection.classList.toggle("hidden", mode !== "master");
  modeBtn.textContent =
    mode === "pin"
      ? L("Dùng mật khẩu chính", "Use main password")
      : L("Dùng mã PIN", "Use PIN");
  modeBtn.classList.toggle(
    "hidden",
    mode === "master" && !ctx.pinAvailableNow,
  );
  attemptsEl.textContent =
    mode === "pin" && ctx.pinMaxAttempts > 0
      ? L(
          `Còn ${ctx.pinRemainingAttempts}/${ctx.pinMaxAttempts} lần thử PIN`,
          `${ctx.pinRemainingAttempts}/${ctx.pinMaxAttempts} PIN attempts left`,
        )
      : "";
  noteEl.textContent =
    mode === "pin"
      ? L(
          "PIN chỉ được nhập trong khung OpenVault này. Trang web không đọc được mã PIN của bạn.",
          "Your PIN is entered only in this OpenVault frame. The web page cannot read it.",
        )
      : L(
          "Mật khẩu chính chỉ được nhập trong khung OpenVault này. Trang web không đọc được mật khẩu của bạn.",
          "Your main password is entered only in this OpenVault frame. The web page cannot read it.",
        );
  closeBtn.setAttribute("aria-label", L("Đóng", "Close"));
  masterInput.placeholder = L("Mật khẩu chính", "Main password");
  buildPinBoxes();
  updateSubmit();
  reportHeight();
}

function focusCurrent(): void {
  if (mode === "pin") {
    (pinLength <= 8 ? pinInput : pinLongInput).focus();
  } else {
    masterInput.focus();
  }
  renderPinBoxes();
}

async function loadContext(): Promise<void> {
  if (!nonce) return;
  try {
    const res = await sendBg<InlineUnlockContextResponse>({
      type: "INLINE_UNLOCK_CONTEXT",
      nonce,
    });
    if (!res?.ok) {
      setError(
        res?.error ||
          L(
            "Phiên mở khóa đã hết hạn. Hãy đóng và mở lại OpenVault tại ô nhập.",
            "This unlock session expired. Close and reopen OpenVault at the field.",
          ),
      );
      return;
    }
    ctx = res.data;
    pinLength = Math.min(32, Math.max(4, ctx.pinLength || 6));
    mode = ctx.pinAvailableNow ? "pin" : "master";
    if (ctx.unlocked) {
      postToParent("OV_INLINE_UNLOCK_UNLOCKED");
      return;
    }
    render();
    focusCurrent();
  } catch {
    setError(
      L(
        "Không kết nối được OpenVault. Hãy thử lại.",
        "Could not reach OpenVault. Please try again.",
      ),
    );
  }
}

async function submit(): Promise<void> {
  if (busy || obscured || !ctx || !nonce) return;
  const pin = currentPin();
  const masterPassword = masterInput.value;
  if (mode === "pin" && pin.length !== pinLength) return;
  if (mode === "master" && !masterPassword) return;

  busy = true;
  setError(null);
  updateSubmit();
  try {
    const res =
      mode === "pin"
        ? await sendBg<InlineUnlockContextResponse>({
            type: "INLINE_UNLOCK_PIN",
            nonce,
            pin,
          })
        : await sendBg<InlineUnlockContextResponse>({
            type: "INLINE_UNLOCK_MASTER",
            nonce,
            masterPassword,
          });
    clearSecrets();
    if (res?.ok) {
      postToParent("OV_INLINE_UNLOCK_UNLOCKED");
      return;
    }
    if (res && !res.ok && res.data) {
      ctx = { ...ctx, ...res.data };
      if (!ctx.pinAvailableNow && mode === "pin") mode = "master";
    }
    setError(
      res?.error ||
        L("Mở khóa không thành công.", "Unlock failed."),
    );
    shake();
    render();
    focusCurrent();
  } catch {
    clearSecrets();
    setError(
      L(
        "Không kết nối được OpenVault. Hãy thử lại.",
        "Could not reach OpenVault. Please try again.",
      ),
    );
    shake();
  } finally {
    busy = false;
    updateSubmit();
  }
}

form.addEventListener("submit", (e) => {
  e.preventDefault();
  void submit();
});

function maybeAutoSubmitPin(): void {
  if (mode !== "pin" || busy || obscured || !ctx) return;
  if (currentPin().length === pinLength) void submit();
}

pinInput.addEventListener("input", () => {
  pinInput.value = pinInput.value.replace(/\D/g, "").slice(0, pinLength);
  setError(null);
  renderPinBoxes();
  updateSubmit();
  maybeAutoSubmitPin();
});
pinInput.addEventListener("focus", renderPinBoxes);
pinInput.addEventListener("blur", renderPinBoxes);
pinLongInput.addEventListener("input", () => {
  pinLongInput.value = pinLongInput.value.replace(/\D/g, "").slice(0, pinLength);
  setError(null);
  updateSubmit();
  maybeAutoSubmitPin();
});
masterInput.addEventListener("input", () => {
  setError(null);
  updateSubmit();
});

modeBtn.addEventListener("click", () => {
  clearSecrets();
  setError(null);
  mode = mode === "pin" ? "master" : "pin";
  render();
  focusCurrent();
});

eyeBtn.addEventListener("click", () => {
  masterInput.type = masterInput.type === "password" ? "text" : "password";
  masterInput.focus();
});

closeBtn.addEventListener("click", () => {
  clearSecrets();
  if (nonce) {
    void sendBg({ type: "INLINE_UNLOCK_CANCEL", nonce }).catch(() => undefined);
  }
  postToParent("OV_INLINE_UNLOCK_CLOSE");
});

// Never keep a typed secret around once this frame loses focus or hides:
// an overlay that steals focus must not leave a half-typed PIN behind.
window.addEventListener("blur", () => {
  if (!busy) clearSecrets();
});
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState !== "visible") clearSecrets();
});
window.addEventListener("pagehide", clearSecrets);

window.addEventListener("message", (event: MessageEvent) => {
  // Only the embedding page (our content script, isolated world) may
  // configure this frame. The nonce is still validated by the background
  // against the tab/origin it was issued for, so a forged config from
  // another embedder cannot unlock anything.
  if (event.source !== window.parent) return;
  const data = event.data as
    | {
        type?: string;
        nonce?: string;
        theme?: string;
        accent?: string;
      }
    | undefined;
  if (!data?.type) return;

  if (data.type === "OV_INLINE_UNLOCK_CONFIG" && typeof data.nonce === "string") {
    parentOrigin = event.origin;
    nonce = data.nonce;
    if (data.theme === "dark" || data.theme === "light") {
      document.documentElement.dataset.theme = data.theme;
    }
    if (typeof data.accent === "string") {
      document.documentElement.dataset.accent = data.accent;
    }
    void loadContext();
    return;
  }

  if (data.type === "OV_INLINE_UNLOCK_OBSCURED") {
    obscured = true;
    clearSecrets();
    setError(
      L(
        "Khung OpenVault đang bị trang web che. Mã đã nhập đã bị xóa để an toàn.",
        "The OpenVault frame is covered by the page. Your entry was cleared for safety.",
      ),
    );
    updateSubmit();
    return;
  }

  if (data.type === "OV_INLINE_UNLOCK_VISIBLE") {
    obscured = false;
    setError(null);
    updateSubmit();
    focusCurrent();
  }
});

new ResizeObserver(() => reportHeight()).observe(card);
postToParent("OV_INLINE_UNLOCK_READY");
reportHeight();
