import {
  classifyField,
  formatTotpCode,
  type FieldDescriptor,
} from "../shared/field-classifier.js";
import {
  WEBAUTHN_BRIDGE_CHANNEL,
  type PasskeyPrepareCreateResponse,
  type PasskeyPrepareGetResponse,
  type SerializedCreateRequest,
  type SerializedCreateResponseData,
  type SerializedGetRequest,
  type SerializedGetResponseData,
  type SerializedWebAuthnRequest,
  type SerializedWebAuthnResponse,
  type WebAuthnBridgeRequestEnvelope,
  type WebAuthnBridgeResponseEnvelope,
} from "../shared/passkey-bridge.js";
import {
  createContentRuntimeGuard,
  type ContentChromeLike,
} from "./runtime-guard.js";
import type {
  AutofillCandidate,
  AutofillContextResponse,
  BgResponse,
  CardAutofillCandidate,
  IdentityAutofillCandidate,
  InlineFieldKind,
  PendingSaveCredential,
  TotpAutofillCandidate,
} from "../shared/types.js";

/**
 * OpenVault Content Script (ISOLATED World) — v0.2.0
 * - 1Password Slide-3 embedded circular keyhole trigger + crisp floating dropdown
 *   inside a CLOSED Shadow DOM (zero CSS bleed, unreachable by page scripts)
 * - Smart autofill for:
 *     1. Login credentials (+ automatic 2FA copy to clipboard)
 *     2. 2FA / TOTP codes (single input AND split 6-box OTP inputs)
 *     3. New-password strong password autosuggest (fills password + confirm password)
 *     4. Credit cards (cardholder, number, expiry MM/YY or separate fields/selects, CVV)
 *     5. Identities (full/first/middle/last name, email, phone, company, address, city, postal, country)
 * - Dispatches native HTMLInputElement/HTMLSelectElement setters + input/change events
 *   for React / Vue / Angular / Svelte compatibility
 * - Captures login form submissions to offer saving new credentials cleanly
 */

const HOST_ATTR = "data-openvault-bound";
const OVERLAY_ID = "openvault-shadow-host";

interface ShadowOverlay {
  host: HTMLDivElement;
  shadow: ShadowRoot;
  container: HTMLDivElement;
}

let overlayRef: ShadowOverlay | null = null;
let activeInput: HTMLInputElement | null = null;
let dropdownOpen = false;
let interactingWithOverlay = false;
let scanQueued = false;
let triggerInput: HTMLInputElement | null = null;
let lastKnownUrl = window.location.href;
let validateQueued = false;
let lastFilledCredential: { origin: string; username: string; cipherId?: string } | null = null;
let pendingConditionalPasskey: {
  req: SerializedGetRequest;
  prep: PasskeyPrepareGetResponse;
} | null = null;
let activeModalPasskey: { requestId: string; cancel: () => void } | null = null;
let otpCountdownTimer: number | null = null;
let contextInvalidated = false;
let domObserver: MutationObserver | null = null;
let validateTimer: number | null = null;

// Reloading the extension orphans this already-injected script: its DOM
// listeners/observers keep running while Chrome APIs start throwing
// "Extension context invalidated". Route every Chrome API through the guard
// and shut this copy down once, instead of leaving unhandled errors behind.
const runtimeGuard = createContentRuntimeGuard({
  getChrome: () => chrome as unknown as ContentChromeLike,
  onInvalidated: shutdownInvalidatedContentScript,
});

function shutdownInvalidatedContentScript(): void {
  if (contextInvalidated) return;
  contextInvalidated = true;
  domObserver?.disconnect();
  domObserver = null;
  if (validateTimer !== null) {
    window.clearInterval(validateTimer);
    validateTimer = null;
  }
  if (otpCountdownTimer !== null) {
    window.clearInterval(otpCountdownTimer);
    otpCountdownTimer = null;
  }
  pendingConditionalPasskey = null;
  try {
    // Settle a pending WebAuthn prompt so the page falls back natively
    // instead of hanging until its own timeout.
    activeModalPasskey?.cancel();
  } catch {
    // Best effort only; the overlay is removed below either way.
  }
  activeModalPasskey = null;
  overlayRef?.host.remove();
  overlayRef = null;
  activeInput = null;
  triggerInput = null;
  dropdownOpen = false;
  interactingWithOverlay = false;
  document
    .querySelectorAll(`[${HOST_ATTR}]`)
    .forEach((el) => el.removeAttribute(HOST_ATTR));
}

function contentScriptAlive(): boolean {
  return !contextInvalidated && runtimeGuard.isAlive();
}

// In-page UI follows the language chosen in Settings (sent with the autofill
// context); before the first context arrives it follows the Chrome UI language.
let uiLang: "vi" | "en" = (() => {
  const ui = runtimeGuard.uiLanguage();
  return ui.toLowerCase().startsWith("vi") ? "vi" : "en";
})();
function L(vi: string, en: string): string {
  return uiLang === "vi" ? vi : en;
}

// Theme/accent chosen in the popup are mirrored to extension storage by
// shared/theme.ts so in-page popovers match the popup (system by default).
let uiPrefsBound = false;
function applyUiPrefs(host: HTMLElement): void {
  const apply = (theme: unknown, accent: unknown) => {
    const pref = theme === "dark" || theme === "light" ? theme : "system";
    const dark =
      pref === "dark" ||
      (pref === "system" && window.matchMedia("(prefers-color-scheme: dark)").matches);
    host.dataset.theme = dark ? "dark" : "light";
    host.dataset.accent = typeof accent === "string" ? accent : "royal_blue";
  };
  if (!contentScriptAlive()) {
    apply("system", "royal_blue");
    return;
  }
  void runtimeGuard
    .storageGet(["ovUiTheme", "ovUiAccent"])
    .then((v) => {
      if (!contextInvalidated) apply(v?.ovUiTheme, v?.ovUiAccent);
    })
    .catch(() => apply("system", "royal_blue"));
  if (!uiPrefsBound) {
    uiPrefsBound = true;
    runtimeGuard.addStorageChangedListener((changes, area) => {
      if (area !== "local") return;
      if (changes.ovUiTheme || changes.ovUiAccent) {
        void runtimeGuard
          .storageGet(["ovUiTheme", "ovUiAccent"])
          .then(() => {
            if (!contextInvalidated && overlayRef) applyUiPrefs(overlayRef.host);
          })
          .catch(() => undefined);
      }
    });
    window
      .matchMedia("(prefers-color-scheme: dark)")
      .addEventListener?.("change", () => {
        if (!contextInvalidated && overlayRef) applyUiPrefs(overlayRef.host);
      });
  }
}

function queryInputsDeep(root: ParentNode): HTMLInputElement[] {
  const results: HTMLInputElement[] = [];
  const visited = new Set<ParentNode>();
  const walk = (node: ParentNode) => {
    if (visited.has(node)) return;
    visited.add(node);
    results.push(...Array.from(node.querySelectorAll<HTMLInputElement>("input")));
    for (const el of Array.from(node.querySelectorAll<HTMLElement>("*"))) {
      if (el.id === OVERLAY_ID) continue;
      if (el.shadowRoot) {
        walk(el.shadowRoot);
      }
    }
  };
  walk(root);
  return results;
}

function getDeepActiveElement(): Element | null {
  let active: Element | null = document.activeElement;
  while (active && active instanceof HTMLElement && active.shadowRoot?.activeElement) {
    active = active.shadowRoot.activeElement;
  }
  return active;
}

function getAccessibleLabelText(el: HTMLInputElement): string {
  const parts: string[] = [];
  if (el.labels) {
    for (const label of Array.from(el.labels)) {
      if (label.textContent) parts.push(label.textContent);
    }
  }
  const root = el.getRootNode();
  const rootParent: ParentNode =
    root instanceof ShadowRoot || root instanceof Document ? root : document;
  if (el.id) {
    const forLabel = rootParent.querySelector<HTMLLabelElement>(
      `label[for="${CSS.escape(el.id)}"]`,
    );
    if (forLabel?.textContent) parts.push(forLabel.textContent);
  }
  const wrappingLabel = el.closest("label");
  if (wrappingLabel?.textContent) parts.push(wrappingLabel.textContent);
  const labelledBy = el.getAttribute("aria-labelledby");
  if (labelledBy) {
    for (const id of labelledBy.trim().split(/\s+/)) {
      if (!id) continue;
      const refEl =
        rootParent.querySelector<HTMLElement>(`#${CSS.escape(id)}`) ?? document.getElementById(id);
      if (refEl?.textContent) parts.push(refEl.textContent);
    }
  }
  return parts.join(" ").replace(/\s+/g, " ").trim();
}

function isVisibleElement(el: HTMLElement): boolean {
  if ((el as HTMLInputElement).disabled || (el as HTMLInputElement).readOnly) return false;
  const rect = el.getBoundingClientRect();
  if (rect.width < 22 || rect.height < 16) return false;
  const style = window.getComputedStyle(el);
  return style.display !== "none" && style.visibility !== "hidden" && style.opacity !== "0";
}

function isVisibleInput(el: HTMLInputElement): boolean {
  if (!isVisibleElement(el)) return false;
  const rect = el.getBoundingClientRect();
  // Allow single-character OTP inputs (~26-48px wide), require >= 60px for standard inputs
  return el.maxLength === 1 ? rect.width >= 22 : rect.width >= 60;
}


function isInputUsable(el: HTMLInputElement | null): el is HTMLInputElement {
  if (!el || !el.isConnected || el.ownerDocument !== document) return false;
  if (!isVisibleInput(el) || detectFieldKind(el) === null) return false;
  const rect = el.getBoundingClientRect();
  if (
    rect.bottom <= 0 ||
    rect.right <= 0 ||
    rect.top >= window.innerHeight ||
    rect.left >= window.innerWidth
  ) return false;

  // SPA login screens are often kept mounted but hidden/translated/clipped
  // after sign-in. A floating trigger must not survive that transition.
  let node: Element | null = el;
  while (node) {
    const style = window.getComputedStyle(node);
    if (
      style.display === "none" ||
      style.visibility === "hidden" ||
      style.visibility === "collapse" ||
      Number.parseFloat(style.opacity || "1") === 0 ||
      style.contentVisibility === "hidden"
    ) return false;
    if (node instanceof HTMLElement && node.hidden) return false;
    const root = node.getRootNode();
    node = node.parentElement ?? (root instanceof ShadowRoot ? root.host : null);
  }

  // If another app layer now covers the field (logged-in shell over a kept
  // login form), the field is no longer the visible login field.
  const y = Math.min(window.innerHeight - 1, Math.max(0, rect.top + rect.height / 2));
  const xs = [rect.left + 12, rect.left + rect.width / 2, rect.right - 36]
    .map((x) => Math.min(window.innerWidth - 1, Math.max(0, x)));
  const hitUsable = xs.some((x) => {
    const hit = document.elementFromPoint(x, y);
    return Boolean(
      hit &&
        (hit === el ||
          hit === overlayRef?.host ||
          el.contains(hit) ||
          hit.contains(el)),
    );
  });
  if (!hitUsable) return false;
  return true;
}

function cleanupInlineUi(clearActive = true, cancelPasskeyPrompt = false): void {
  hideDropdown();
  hideTrigger();
  // The passkey card is a modal flow, not anchored to a login input:
  // account-settings pages (where passkeys are created) often have no
  // usable input at all, so stale-input cleanup must never remove it.
  // Only page/route lifecycle ends it, and then via cancel() so the
  // pending WebAuthn promise settles instead of hanging until timeout.
  if (cancelPasskeyPrompt) {
    if (activeModalPasskey) activeModalPasskey.cancel();
    else removePasskeyPrompt();
  }
  interactingWithOverlay = false;
  if (clearActive) activeInput = null;
}

function validateActiveInput(): boolean {
  if (!contentScriptAlive()) return false;
  // Deliberately excludes .ov-pk-card: the passkey modal must survive
  // pages with no (or a hidden/stale) login input.
  const hasInlineUi = Boolean(
    overlayRef?.container.querySelector(".ov-inline-trigger, .ov-dropdown"),
  );
  if (!hasInlineUi && !activeInput) return true;
  const input = triggerInput ?? activeInput;
  if (!isInputUsable(input)) {
    cleanupInlineUi();
    return false;
  }
  activeInput = input;
  const trigger = overlayRef?.container.querySelector<HTMLButtonElement>(".ov-inline-trigger");
  if (trigger) positionTriggerForInput(trigger, input);
  return true;
}

function handlePossibleRouteChange(): void {
  if (!contentScriptAlive()) return;
  if (window.location.href === lastKnownUrl) return;
  lastKnownUrl = window.location.href;
  // Inline UI only: an SPA query/hash update must not kill a pending
  // passkey modal. The site's own AbortSignal cancels it when needed.
  cleanupInlineUi();
  scheduleScan();
  window.setTimeout(scheduleScan, 120);
  window.setTimeout(scheduleScan, 500);
}

function queueValidateActiveInput(): void {
  if (!contentScriptAlive() || validateQueued) return;
  validateQueued = true;
  window.requestAnimationFrame(() => {
    validateQueued = false;
    handlePossibleRouteChange();
    validateActiveInput();
  });
}

function getFieldDescriptor(el: HTMLInputElement): FieldDescriptor {
  const root = el.getRootNode();
  const fallbackRoot: ParentNode =
    root instanceof ShadowRoot || root instanceof Document ? root : document;
  const scope: ParentNode = el.form ?? el.parentElement?.parentElement ?? fallbackRoot;
  const formInputs = queryInputsDeep(scope).filter(isVisibleInput);
  const passwordInputs = formInputs.filter((i) => i.type === "password");

  let siblingSingleCharInputCount = 0;
  if (el.maxLength === 1 && el.parentElement) {
    const groupScope = el.parentElement.parentElement ?? el.parentElement;
    siblingSingleCharInputCount = Array.from(
      groupScope.querySelectorAll<HTMLInputElement>("input"),
    ).filter((i) => isVisibleInput(i) && i.maxLength === 1 && i.type !== "password").length;
  }

  return {
    type: el.type || "text",
    name: el.name || "",
    id: el.id || "",
    autocomplete: el.autocomplete || el.getAttribute("autocomplete") || "",
    placeholder: el.placeholder || "",
    ariaLabel: el.getAttribute("aria-label") || "",
    labelText: getAccessibleLabelText(el),
    inputMode: el.inputMode || "",
    maxLength: el.maxLength > 0 ? el.maxLength : undefined,
    formHasPasswordField: passwordInputs.length > 0,
    formPasswordCount: passwordInputs.length,
    siblingSingleCharInputCount,
  };
}

function detectFieldKind(el: HTMLInputElement): InlineFieldKind | null {
  return classifyField(getFieldDescriptor(el));
}

function setNativeInputValue(input: HTMLInputElement, value: string): void {
  const proto = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value");
  if (proto?.set) {
    proto.set.call(input, value);
  } else {
    input.value = value;
  }
  input.dispatchEvent(new Event("input", { bubbles: true }));
  input.dispatchEvent(new Event("change", { bubbles: true }));
  input.dispatchEvent(new KeyboardEvent("keyup", { bubbles: true }));
}

function setNativeSelectValue(select: HTMLSelectElement, candidates: string[]): boolean {
  const normalized = candidates.map((c) => c.trim().toLowerCase()).filter(Boolean);
  if (normalized.length === 0) return false;

  for (const opt of Array.from(select.options)) {
    const val = opt.value.trim().toLowerCase();
    const txt = opt.text.trim().toLowerCase();
    if (normalized.includes(val) || normalized.includes(txt)) {
      const proto = Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, "value");
      if (proto?.set) {
        proto.set.call(select, opt.value);
      } else {
        select.value = opt.value;
      }
      select.dispatchEvent(new Event("input", { bubbles: true }));
      select.dispatchEvent(new Event("change", { bubbles: true }));
      return true;
    }
  }
  return false;
}

function fieldHintText(el: HTMLElement): string {
  const input = el as HTMLInputElement;
  const labelText =
    el instanceof HTMLInputElement
      ? getAccessibleLabelText(el)
      : el.id
        ? (document.querySelector<HTMLLabelElement>(`label[for="${CSS.escape(el.id)}"]`)
            ?.textContent ?? "")
        : "";
  return `${input.name ?? ""} ${el.id ?? ""} ${el.getAttribute("autocomplete") ?? ""} ${input.placeholder ?? ""} ${el.getAttribute("aria-label") ?? ""} ${labelText}`.toLowerCase();
}

function findCompanionLoginFields(anchor: HTMLInputElement): {
  usernameInput: HTMLInputElement | null;
  passwordInput: HTMLInputElement | null;
} {
  const root = anchor.getRootNode();
  const fallbackRoot: ParentNode =
    root instanceof ShadowRoot || root instanceof Document ? root : document;
  const scope: ParentNode = anchor.form ?? fallbackRoot;
  const inputs = queryInputsDeep(scope).filter(isVisibleInput);

  let passwordInput: HTMLInputElement | null = anchor.type === "password" ? anchor : null;
  let usernameInput: HTMLInputElement | null = anchor.type !== "password" ? anchor : null;

  if (!passwordInput) {
    passwordInput = inputs.find((i) => i.type === "password") ?? null;
  }
  if (!usernameInput && passwordInput) {
    const pwIndex = inputs.indexOf(passwordInput);
    for (let i = pwIndex - 1; i >= 0; i--) {
      const candidate = inputs[i]!;
      const kind = detectFieldKind(candidate);
      if (kind === "login" || candidate.type === "text" || candidate.type === "email") {
        usernameInput = candidate;
        break;
      }
    }
  }

  return { usernameInput, passwordInput };
}

function fillLoginFields(
  username: string,
  password: string,
  anchor?: HTMLInputElement | null,
): boolean {
  const inputs = queryInputsDeep(document).filter(isVisibleInput);
  const start =
    anchor ??
    inputs.find((i) => i.type === "password") ??
    inputs.find((i) => detectFieldKind(i) === "login") ??
    null;
  if (!start) return false;

  const { usernameInput, passwordInput } = findCompanionLoginFields(start);
  let filled = false;

  if (usernameInput && username) {
    setNativeInputValue(usernameInput, username);
    filled = true;
  }
  if (passwordInput && password) {
    setNativeInputValue(passwordInput, password);
    filled = true;
  }

  return filled;
}

function fillNewPasswordFields(password: string, anchor: HTMLInputElement): boolean {
  const scope: ParentNode = anchor.form ?? document;
  const passwordInputs = Array.from(scope.querySelectorAll<HTMLInputElement>("input")).filter(
    (i) => isVisibleInput(i) && i.type === "password",
  );
  const anchorIdx = passwordInputs.indexOf(anchor);
  if (anchorIdx === -1) {
    setNativeInputValue(anchor, password);
    return true;
  }

  // Fill the focused password field plus an adjacent confirmation password field if present
  setNativeInputValue(anchor, password);
  const nextPw = passwordInputs[anchorIdx + 1];
  if (nextPw) {
    const nextHint = fieldHintText(nextPw);
    const isCurrentField = /(current|old|existing|hiện tại|cũ)/.test(nextHint);
    if (!isCurrentField) {
      setNativeInputValue(nextPw, password);
    }
  }
  return true;
}

function fillTotpField(code: string, anchor: HTMLInputElement): boolean {
  // Handle split single-digit OTP boxes (e.g., 6 separate <input maxlength="1"> elements)
  if (anchor.maxLength === 1 && anchor.parentElement) {
    const container = anchor.parentElement.parentElement ?? anchor.parentElement;
    const boxes = Array.from(container.querySelectorAll<HTMLInputElement>("input")).filter(
      (i) => isVisibleInput(i) && i.maxLength === 1 && i.type !== "password",
    );
    if (boxes.length >= 4 && boxes.length <= 8) {
      const startIndex = Math.max(0, boxes.indexOf(anchor));
      const targets = boxes.length === code.length ? boxes : boxes.slice(startIndex);
      for (let i = 0; i < Math.min(code.length, targets.length); i++) {
        setNativeInputValue(targets[i]!, code[i]!);
      }
      targets[Math.min(code.length, targets.length) - 1]?.focus();
      return true;
    }
  }

  setNativeInputValue(anchor, code);
  return true;
}

function fillCardFields(
  card: CardAutofillCandidate,
  anchor?: HTMLInputElement | null,
): boolean {
  const scope: ParentNode = anchor?.form ?? document;
  const inputs = Array.from(scope.querySelectorAll<HTMLInputElement>("input")).filter(
    isVisibleInput,
  );
  const selects = Array.from(scope.querySelectorAll<HTMLSelectElement>("select")).filter(
    isVisibleElement,
  );

  const monthPadded = card.expMonth ? card.expMonth.replace(/\D/g, "").padStart(2, "0") : "";
  const monthRaw = monthPadded ? String(Number(monthPadded)) : "";
  const yearFull = card.expYear
    ? card.expYear.replace(/\D/g, "").length === 2
      ? `20${card.expYear.replace(/\D/g, "")}`
      : card.expYear.replace(/\D/g, "")
    : "";
  const yearShort = yearFull.slice(-2);

  let filledCount = 0;

  for (const input of inputs) {
    const ac = (input.autocomplete || "").trim().toLowerCase();
    const hint = fieldHintText(input);

    if (
      card.number &&
      (ac === "cc-number" || /(card.?num|cc.?num|ccnum|credit.?card.?num|số thẻ)/.test(hint))
    ) {
      setNativeInputValue(input, card.number);
      filledCount++;
    } else if (
      card.cardholderName &&
      (ac === "cc-name" || /(card.?holder|name.?on.?card|chủ thẻ)/.test(hint))
    ) {
      setNativeInputValue(input, card.cardholderName);
      filledCount++;
    } else if (card.code && (ac === "cc-csc" || /(\bcvv\b|\bcvc\b|\bcsc\b|security.?code)/.test(hint))) {
      setNativeInputValue(input, card.code);
      filledCount++;
    } else if (
      monthPadded &&
      yearShort &&
      (ac === "cc-exp" || /(expir|mm\s*\/\s*yy|card.?exp|ngày hết hạn)/.test(hint)) &&
      !/(month|tháng|year|năm)/.test(hint)
    ) {
      setNativeInputValue(input, `${monthPadded}/${yearShort}`);
      filledCount++;
    } else if (monthPadded && (ac === "cc-exp-month" || /(exp.?month|card.?month|tháng)/.test(hint))) {
      setNativeInputValue(input, monthPadded);
      filledCount++;
    } else if (yearFull && (ac === "cc-exp-year" || /(exp.?year|card.?year|năm)/.test(hint))) {
      setNativeInputValue(input, input.maxLength === 2 ? yearShort : yearFull);
      filledCount++;
    }
  }

  for (const select of selects) {
    const ac = (select.autocomplete || "").trim().toLowerCase();
    const hint = fieldHintText(select);
    if (monthPadded && (ac === "cc-exp-month" || /(month|tháng)/.test(hint))) {
      if (setNativeSelectValue(select, [monthPadded, monthRaw])) filledCount++;
    } else if (yearFull && (ac === "cc-exp-year" || /(year|năm)/.test(hint))) {
      if (setNativeSelectValue(select, [yearFull, yearShort])) filledCount++;
    }
  }

  // Fallback: if focused directly on a single unknown card input, at least fill card number
  if (filledCount === 0 && anchor && card.number) {
    setNativeInputValue(anchor, card.number);
    return true;
  }

  return filledCount > 0;
}

function fillIdentityFields(
  identity: IdentityAutofillCandidate,
  anchor?: HTMLInputElement | null,
): boolean {
  const scope: ParentNode = anchor?.form ?? document;
  const inputs = Array.from(scope.querySelectorAll<HTMLInputElement>("input")).filter(
    isVisibleInput,
  );
  let filledCount = 0;

  for (const input of inputs) {
    if (input.type === "password") continue;
    const ac = (input.autocomplete || "").trim().toLowerCase();
    const hint = fieldHintText(input);

    if (identity.email && (ac === "email" || input.type === "email" || /\bemail\b/.test(hint))) {
      setNativeInputValue(input, identity.email);
      filledCount++;
    } else if (
      identity.phone &&
      (ac === "tel" ||
        ac === "tel-national" ||
        input.type === "tel" ||
        /(phone|mobile|số điện thoại|điện thoại)/.test(hint))
    ) {
      setNativeInputValue(input, identity.phone);
      filledCount++;
    } else if (
      identity.firstName &&
      (ac === "given-name" || /(first.?name|given.?name|\bhọ\b(?!.*tên))/.test(hint))
    ) {
      setNativeInputValue(input, identity.firstName);
      filledCount++;
    } else if (
      identity.lastName &&
      (ac === "family-name" || /(last.?name|family.?name|surname)/.test(hint))
    ) {
      setNativeInputValue(input, identity.lastName);
      filledCount++;
    } else if (
      identity.fullName &&
      (ac === "name" || /(full.?name|your.?name|họ.?tên|họ và tên)/.test(hint))
    ) {
      setNativeInputValue(input, identity.fullName);
      filledCount++;
    } else if (
      identity.company &&
      (ac === "organization" || /(company|organization|công ty)/.test(hint))
    ) {
      setNativeInputValue(input, identity.company);
      filledCount++;
    } else if (
      identity.address2 &&
      (ac === "address-line2" || /(address.?2|apt|suite|tầng|căn hộ)/.test(hint))
    ) {
      setNativeInputValue(input, identity.address2);
      filledCount++;
    } else if (
      identity.address1 &&
      (ac === "street-address" ||
        ac === "address-line1" ||
        /(street|address|địa chỉ)/.test(hint))
    ) {
      setNativeInputValue(input, identity.address1);
      filledCount++;
    } else if (
      identity.city &&
      (ac === "address-level2" || /(city|thành phố|quận|huyện)/.test(hint))
    ) {
      setNativeInputValue(input, identity.city);
      filledCount++;
    } else if (
      identity.state &&
      (ac === "address-level1" || /(state|province|tỉnh|bang)/.test(hint))
    ) {
      setNativeInputValue(input, identity.state);
      filledCount++;
    } else if (
      identity.postalCode &&
      (ac === "postal-code" || /(postal|zip|mã bưu)/.test(hint))
    ) {
      setNativeInputValue(input, identity.postalCode);
      filledCount++;
    } else if (
      identity.country &&
      (ac === "country" || ac === "country-name" || /(country|quốc gia)/.test(hint))
    ) {
      setNativeInputValue(input, identity.country);
      filledCount++;
    }
  }

  return filledCount > 0;
}

// --- Closed Shadow DOM UI (1Password Slide-3 Aesthetic) ---

function ensureOverlay(): ShadowOverlay {
  if (contextInvalidated) {
    // Async work that finishes after shutdown must not resurrect visible UI.
    if (overlayRef) return overlayRef;
    const host = document.createElement("div");
    const shadow = host.attachShadow({ mode: "closed" });
    const container = document.createElement("div");
    shadow.appendChild(container);
    overlayRef = { host, shadow, container };
    return overlayRef;
  }
  if (overlayRef && document.documentElement.contains(overlayRef.host)) {
    return overlayRef;
  }

  const host = document.createElement("div");
  host.id = OVERLAY_ID;
  host.style.cssText = "position:fixed;inset:0;pointer-events:none;z-index:2147483647;";

  const shadow = host.attachShadow({ mode: "closed" });
  const style = document.createElement("style");
  style.textContent = `
    :host {
      all: initial;
      font-family: "Be Vietnam Pro", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
      --ov-surface: #ffffff;
      --ov-surface-subtle: #EEF0F3;
      --ov-surface-hover: #EDF1FE;
      --ov-text: #191B24;
      --ov-text-2: #45484F;
      --ov-divider: #E8EAEE;
      --ov-accent: #2454E8;
      --ov-accent-solid: #003BC3;
      --ov-accent-soft: #EDF1FE;
      --ov-success: #0E7032;
      --ov-success-soft: #E3F4E9;
      --ov-warning: #AD5F05;
      --ov-warning-soft: #FEF3E2;
      --ov-danger: #BA1A1A;
      --ov-danger-soft: #FFDAD6;
      --ov-chip-bg: #E8E9EA;
      --ov-chip-fg: #16181D;
      --ov-shadow: 0 18px 40px -12px rgba(27,43,104,0.20);
    }
    :host([data-theme="dark"]) {
      --ov-surface: #1E202B;
      --ov-surface-subtle: #282933;
      --ov-surface-hover: #282933;
      --ov-text: #E2E1EE;
      --ov-text-2: #C4C5D8;
      --ov-divider: #33343E;
      --ov-success: #4ADE80;
      --ov-success-soft: #122E1F;
      --ov-warning: #FBBF24;
      --ov-warning-soft: #362510;
      --ov-danger: #FFB4AB;
      --ov-danger-soft: #93000A;
      --ov-chip-bg: #3B4049;
      --ov-chip-fg: #FFFFFF;
      --ov-shadow: 0 18px 40px -12px rgba(0,0,0,0.45);
    }
    :host([data-accent="indigo"]) { --ov-accent:#5B4BE7; --ov-accent-solid:#4338CA; --ov-accent-soft:#EEF2FF; --ov-surface-hover:#EEF2FF; }
    :host([data-accent="emerald"]) { --ov-accent:#0D9488; --ov-accent-solid:#0F766E; --ov-accent-soft:#E6FAF7; --ov-surface-hover:#E6FAF7; }
    :host([data-accent="amber"]) { --ov-accent:#D97706; --ov-accent-solid:#B45309; --ov-accent-soft:#FEF6E6; --ov-surface-hover:#FEF6E6; }
    :host([data-accent="coral"]) { --ov-accent:#E11D48; --ov-accent-solid:#BE123C; --ov-accent-soft:#FFF0F2; --ov-surface-hover:#FFF0F2; }
    :host([data-accent="graphite"]) { --ov-accent:#334155; --ov-accent-solid:#1E293B; --ov-accent-soft:#F1F5F9; --ov-surface-hover:#F1F5F9; }
    :host([data-theme="dark"]) { --ov-surface-hover: #282933; }
    * { box-sizing: border-box; }
    button { font-family: inherit; }

    .ov-inline-trigger {
      position: fixed; pointer-events: auto; width: 20px; height: 20px;
      border-radius: 6px; border: 0; padding: 0;
      background: var(--ov-accent-solid); color: #ffffff;
      display: flex; align-items: center; justify-content: center; cursor: pointer;
      transition: transform 110ms ease;
    }
    .ov-inline-trigger:hover { transform: scale(1.08); }
    .ov-inline-trigger .ov-tip {
      position: absolute; bottom: calc(100% + 7px); right: -8px;
      background: #191B24; color: #ffffff; font-size: 11px; font-weight: 600;
      padding: 4px 8px; border-radius: 6px; white-space: nowrap; opacity: 0;
      pointer-events: none; transform: translateY(2px);
      transition: opacity 120ms ease, transform 120ms ease;
      box-shadow: 0 6px 16px rgba(0,0,0,0.3);
    }
    .ov-inline-trigger .ov-tip::after {
      content: ""; position: absolute; top: 100%; right: 14px;
      border: 5px solid transparent; border-top-color: #191B24;
    }
    .ov-inline-trigger:hover .ov-tip { opacity: 1; transform: translateY(0); }

    .ov-dropdown {
      position: fixed; pointer-events: auto; min-width: 274px; max-width: 350px;
      background: var(--ov-surface); color: var(--ov-text); border: 0;
      border-radius: 16px; box-shadow: var(--ov-shadow); overflow: hidden;
      padding: 6px; animation: ovPop 130ms cubic-bezier(0.16,1,0.3,1);
    }
    .ov-pop-head {
      display: flex; align-items: center; justify-content: space-between;
      padding: 4px 8px 6px;
    }
    .ov-pop-head-left {
      display: flex; align-items: center; gap: 5px;
      font-size: 10.5px; font-weight: 700; color: var(--ov-accent);
    }
    .ov-pop-head-key {
      font-family: ui-monospace, "Cascadia Code", Menlo, Consolas, monospace;
      font-size: 9.5px; color: var(--ov-text-2);
    }
    .ov-header {
      padding: 7px 9px 4px; font-size: 10.5px; font-weight: 700;
      text-transform: uppercase; letter-spacing: 0.04em; color: var(--ov-text-2);
    }
    .ov-list { max-height: 260px; overflow-y: auto; display: flex; flex-direction: column; gap: 2px; }
    .ov-item {
      width: 100%; border: 0; background: transparent; color: inherit; text-align: left;
      padding: 8px 10px; border-radius: 12px; display: flex; align-items: center;
      gap: 9px; cursor: pointer; transition: background 110ms ease;
    }
    .ov-item:hover { background: var(--ov-surface-hover); }
    .ov-avatar {
      width: 28px; height: 28px; border-radius: 8px;
      background: var(--ov-accent-solid); color: #fff; font-weight: 700; font-size: 12px;
      display: flex; align-items: center; justify-content: center; flex-shrink: 0;
    }
    .ov-avatar-emerald, .ov-avatar-violet, .ov-avatar-amber, .ov-avatar-passkey {
      background: var(--ov-chip-bg); color: var(--ov-chip-fg);
    }
    .ov-meta { min-width: 0; flex: 1; }
    .ov-name { font-size: 12.5px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .ov-sub { font-size: 11px; color: var(--ov-text-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 1px; }
    .ov-code {
      font-family: ui-monospace, "Cascadia Code", Menlo, Consolas, monospace;
      font-size: 12.5px; font-weight: 700; letter-spacing: 0.04em; color: var(--ov-accent);
      margin-top: 2px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
    }
    .ov-badge {
      font-size: 9.5px; font-weight: 700; padding: 2px 6px; border-radius: 6px;
      background: var(--ov-success-soft); color: var(--ov-success); flex-shrink: 0;
      font-family: ui-monospace, Menlo, Consolas, monospace;
    }
    .ov-badge-accent { background: var(--ov-accent-soft); color: var(--ov-accent); }
    .ov-suggest-row { display: flex; align-items: center; gap: 4px; }
    .ov-refresh-btn {
      width: 28px; height: 28px; border: 0; border-radius: 8px;
      background: var(--ov-surface-subtle); color: var(--ov-text); cursor: pointer;
      display: flex; align-items: center; justify-content: center; flex-shrink: 0;
    }
    .ov-divider { height: 1px; background: var(--ov-divider); margin: 4px 6px; }
    .ov-empty { padding: 12px 14px; font-size: 12px; color: var(--ov-text-2); text-align: center; line-height: 1.45; }
    .ov-gen-row {
      width: 100%; border: 0; background: transparent; text-align: left;
      padding: 7px 10px; border-radius: 12px; display: flex; align-items: center; gap: 8px;
      font-size: 11.5px; font-weight: 600; color: var(--ov-accent); cursor: pointer;
    }
    .ov-gen-row:hover { background: var(--ov-surface-hover); }

    /* OTP insertion row */
    .ov-otp-item {
      width: 100%; border: 0; text-align: left; cursor: pointer;
      background: var(--ov-accent-soft); border-radius: 12px; padding: 8px 10px;
      display: flex; align-items: center; justify-content: space-between; gap: 8px;
      color: var(--ov-text); transition: filter 110ms ease;
    }
    .ov-otp-item:hover { filter: brightness(0.98); }
    :host([data-theme="dark"]) .ov-otp-item { background: var(--ov-surface-subtle); }
    .ov-otp-code {
      font-family: ui-monospace, "Cascadia Code", Menlo, Consolas, monospace;
      font-size: 15px; font-weight: 700; letter-spacing: 0.08em; color: var(--ov-accent);
    }
    .ov-otp-insert {
      padding: 5px 10px; border-radius: 999px; background: var(--ov-accent-solid);
      color: #fff; font-size: 10.5px; font-weight: 700; flex-shrink: 0;
    }

    /* Locked panel: PIN/master fields live only in the trusted
       extension-origin iframe below, never in the page DOM (H-EX-1). */
    .ov-inline-unlock-wrap { padding: 0; }
    .ov-inline-unlock-frame {
      width: 100%; height: 292px; border: 0; display: block;
      background: transparent; border-radius: 14px;
    }
    .ov-inline-unlock-loading {
      padding: 14px; font-size: 12px; color: var(--ov-text-2); text-align: center;
    }
    .ov-open-popup-box { padding: 8px 8px 6px; display: flex; flex-direction: column; gap: 10px; }
    .ov-open-popup-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; }
    .ov-open-popup-head-left { display: flex; align-items: center; gap: 8px; min-width: 0; }
    .ov-open-popup-logo {
      width: 28px; height: 28px; border-radius: 9px; background: var(--ov-accent-soft);
      color: var(--ov-accent); display: flex; align-items: center; justify-content: center; flex-shrink: 0;
    }
    .ov-open-popup-title { font-size: 12.5px; font-weight: 700; color: var(--ov-text); line-height: 1.25; }
    .ov-open-popup-email { font-size: 10.5px; color: var(--ov-text-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .ov-pin-pill {
      padding: 3px 8px; border-radius: 999px; background: var(--ov-warning-soft);
      color: var(--ov-warning); font-size: 9.5px; font-weight: 700; flex-shrink: 0;
      font-family: ui-monospace, Menlo, Consolas, monospace;
    }
    .ov-open-popup-btn {
      width: 100%; height: 34px; border: 0; border-radius: 999px;
      background: var(--ov-accent-solid); color: #fff; font-size: 12px; font-weight: 700;
      cursor: pointer; display: flex; align-items: center; justify-content: center; gap: 6px;
    }
    .ov-open-popup-btn:hover:not(:disabled) { filter: brightness(1.08); }
    .ov-open-popup-btn:disabled { opacity: 0.55; cursor: not-allowed; }
    .ov-open-popup-foot {
      display: flex; align-items: center; justify-content: space-between; gap: 8px;
      padding-top: 8px; border-top: 1px solid var(--ov-divider); font-size: 10.5px;
    }
    .ov-open-popup-link {
      border: 0; background: transparent; padding: 0; cursor: pointer;
      font-size: 10.5px; font-weight: 700; color: var(--ov-accent);
    }
    .ov-open-popup-link:hover { text-decoration: underline; }
    .ov-open-popup-note { font-size: 10.5px; color: var(--ov-text-2); line-height: 1.45; }
    .ov-open-popup-err { font-size: 11.5px; color: var(--ov-danger); line-height: 1.4; }

    /* Save / update banner */
    .ov-banner {
      position: fixed; top: 14px; right: 14px; width: 288px; max-width: calc(100vw - 24px);
      pointer-events: auto; background: var(--ov-surface); color: var(--ov-text);
      border: 0; border-radius: 16px; padding: 14px; box-shadow: var(--ov-shadow);
      animation: ovPop 170ms cubic-bezier(0.16,1,0.3,1);
      display: flex; flex-direction: column; gap: 10px;
    }
    .ov-banner-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 8px; }
    .ov-banner-brand { display: flex; align-items: center; gap: 8px; min-width: 0; }
    .ov-banner-logo {
      width: 32px; height: 32px; border-radius: 11px; background: var(--ov-accent-solid);
      color: #fff; display: flex; align-items: center; justify-content: center; flex-shrink: 0;
    }
    .ov-banner-title { font-size: 13px; font-weight: 700; line-height: 1.25; }
    .ov-banner-sub { font-size: 10.5px; color: var(--ov-text-2); margin-top: 1px; word-break: break-all; }
    .ov-banner-close {
      border: 0; background: transparent; color: var(--ov-text-2); cursor: pointer;
      width: 24px; height: 24px; border-radius: 8px; font-size: 15px; line-height: 1; flex-shrink: 0;
    }
    .ov-banner-close:hover { background: var(--ov-surface-subtle); color: var(--ov-text); }
    .ov-banner-info {
      background: var(--ov-surface-subtle); border-radius: 12px; padding: 9px 10px;
      display: flex; flex-direction: column; gap: 5px; font-size: 11px;
    }
    .ov-banner-row { display: flex; align-items: center; justify-content: space-between; gap: 10px; }
    .ov-banner-row span:first-child { color: var(--ov-text-2); flex-shrink: 0; }
    .ov-banner-row span:last-child { font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .ov-banner-row .ov-mono { font-family: ui-monospace, Menlo, Consolas, monospace; }
    .ov-actions { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
    .ov-btn { border: 0; border-radius: 999px; height: 33px; padding: 0 12px; font-size: 11.5px; font-weight: 700; cursor: pointer; }
    .ov-btn-primary { background: var(--ov-accent-solid); color: #ffffff; }
    .ov-btn-primary:hover:not(:disabled) { filter: brightness(1.08); }
    .ov-btn-primary:disabled { opacity: 0.6; cursor: not-allowed; }
    .ov-btn-ghost { background: var(--ov-surface-subtle); color: var(--ov-text-2); }
    .ov-btn-ghost:hover { color: var(--ov-text); }
    .ov-dot { width: 9px; height: 9px; border-radius: 999px; background: var(--ov-accent); box-shadow: 0 0 0 3px var(--ov-accent-soft); flex-shrink: 0; }

    .ov-toast {
      position: fixed; bottom: 20px; left: 50%; transform: translateX(-50%);
      pointer-events: auto; background: #191B24; color: #ffffff; padding: 8px 14px;
      border-radius: 999px; font-size: 11.5px; font-weight: 600;
      box-shadow: 0 12px 28px rgba(10,26,51,0.35); animation: ovPop 140ms ease;
      max-width: calc(100vw - 32px); text-align: center;
    }

    /* Passkey prompt card */
    .ov-pk-card {
      position: fixed; top: 14px; right: 14px; width: 320px; max-width: calc(100vw - 24px);
      pointer-events: auto; background: var(--ov-surface); color: var(--ov-text);
      border: 0; border-radius: 16px; padding: 14px; box-shadow: var(--ov-shadow);
      animation: ovPop 160ms cubic-bezier(0.16,1,0.3,1);
      display: flex; flex-direction: column; gap: 10px;
    }
    .ov-pk-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; }
    .ov-pk-brand { display: flex; align-items: center; gap: 8px; min-width: 0; }
    .ov-pk-logo {
      width: 28px; height: 28px; border-radius: 9px; background: var(--ov-accent-soft);
      color: var(--ov-accent); display: flex; align-items: center; justify-content: center; flex-shrink: 0;
    }
    .ov-pk-title { font-size: 12.5px; font-weight: 700; line-height: 1.25; }
    .ov-pk-subtitle { font-size: 10.5px; color: var(--ov-text-2); }
    .ov-pk-pill {
      padding: 3px 8px; border-radius: 999px; background: var(--ov-accent-soft);
      color: var(--ov-accent); font-size: 9.5px; font-weight: 700; flex-shrink: 0;
      font-family: ui-monospace, Menlo, Consolas, monospace;
    }
    .ov-pk-head-actions { display: flex; align-items: center; gap: 3px; flex-shrink: 0; }
    .ov-pk-icon-btn {
      width: 26px; height: 26px; border: 0; border-radius: 8px; background: transparent;
      color: var(--ov-text-2); cursor: pointer; display: flex; align-items: center;
      justify-content: center; font-size: 15px; line-height: 1;
    }
    .ov-pk-icon-btn:hover { background: var(--ov-surface-subtle); color: var(--ov-text); }
    .ov-pk-list { display: flex; flex-direction: column; gap: 7px; max-height: 230px; overflow-y: auto; }
    .ov-pk-row {
      display: flex; align-items: center; gap: 9px; padding: 9px 10px;
      border-radius: 12px; background: var(--ov-surface-subtle); border: 0;
    }
    .ov-pk-site-icon {
      width: 28px; height: 28px; border-radius: 8px; background: var(--ov-chip-bg);
      color: var(--ov-chip-fg); font-size: 12px; font-weight: 700;
      display: flex; align-items: center; justify-content: center; flex-shrink: 0;
    }
    .ov-pk-meta { min-width: 0; flex: 1; }
    .ov-pk-rp { font-size: 12px; font-weight: 700; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .ov-pk-user { font-size: 10.5px; color: var(--ov-text-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 1px; }
    .ov-pk-finger { color: var(--ov-accent); display: flex; flex-shrink: 0; }
    .ov-pk-btn {
      border: 0; border-radius: 999px; height: 33px; padding: 0 14px;
      background: var(--ov-accent-solid); color: #ffffff; font-size: 11.5px; font-weight: 700;
      cursor: pointer; display: inline-flex; align-items: center; justify-content: center; gap: 6px;
      flex-shrink: 0; transition: filter 110ms ease, transform 80ms ease;
    }
    .ov-pk-btn:hover:not(:disabled) { filter: brightness(1.08); }
    .ov-pk-btn:active:not(:disabled) { transform: scale(0.98); }
    .ov-pk-btn:disabled { opacity: 0.6; cursor: not-allowed; }
    .ov-pk-btn-block { width: 100%; }
    .ov-pk-warn {
      font-size: 11px; color: var(--ov-warning); background: var(--ov-warning-soft);
      border: 0; border-radius: 10px; padding: 7px 10px; line-height: 1.4;
    }
    .ov-pk-target-select {
      width: 100%; height: 34px; padding: 0 10px; border-radius: 10px; border: 0;
      background: var(--ov-surface-subtle); color: var(--ov-text);
      font-size: 12px; font-weight: 500; outline: none; font-family: inherit;
    }
    .ov-pk-err {
      font-size: 11px; color: var(--ov-danger); background: var(--ov-danger-soft);
      border: 0; border-radius: 10px; padding: 7px 10px; line-height: 1.4;
    }
    .ov-pk-footer {
      display: flex; align-items: center; justify-content: space-between; gap: 8px; padding-top: 2px;
    }
    .ov-pk-domain { font-size: 10.5px; color: var(--ov-text-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .ov-pk-fallback-link {
      border: 0; background: transparent; color: var(--ov-accent); font-size: 10.5px;
      font-weight: 700; cursor: pointer; padding: 3px 6px; border-radius: 6px; flex-shrink: 0;
    }
    .ov-pk-fallback-link:hover { text-decoration: underline; }

    @keyframes ovPop {
      from { opacity: 0; transform: translateY(-3px) scale(0.985); }
      to { opacity: 1; transform: translateY(0) scale(1); }
    }
    .ov-toast { animation: ovToastIn 160ms ease; }
    @keyframes ovToastIn {
      from { opacity: 0; transform: translate(-50%, 4px); }
      to { opacity: 1; transform: translate(-50%, 0); }
    }
    @keyframes ovShake {
      0%, 100% { transform: translateX(0); }
      20% { transform: translateX(-6px); }
      40% { transform: translateX(6px); }
      60% { transform: translateX(-4px); }
      80% { transform: translateX(3px); }
    }
`;

  const container = document.createElement("div");
  shadow.appendChild(style);
  shadow.appendChild(container);
  document.documentElement.appendChild(host);
  applyUiPrefs(host);

  overlayRef = { host, shadow, container };
  return overlayRef;
}

function hideDropdown(): void {
  if (otpCountdownTimer !== null) {
    window.clearInterval(otpCountdownTimer);
    otpCountdownTimer = null;
  }
  dropdownOpen = false;
  interactingWithOverlay = false;
  if (!overlayRef) return;
  overlayRef.container.querySelector(".ov-dropdown")?.remove();
}

// Logo 1A: royal-blue rounded square, white split-O arcs + centre dot.
// `onAccent` renders the white mark only (parent supplies the accent tile).
function createLogoSvg(size = 14, onAccent = true): SVGSVGElement {
  const svgNS = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(svgNS, "svg");
  svg.setAttribute("width", String(size));
  svg.setAttribute("height", String(size));
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("fill", "none");
  if (!onAccent) {
    const bg = document.createElementNS(svgNS, "rect");
    bg.setAttribute("x", "1");
    bg.setAttribute("y", "1");
    bg.setAttribute("width", "22");
    bg.setAttribute("height", "22");
    bg.setAttribute("rx", "6");
    bg.setAttribute("fill", "currentColor");
    svg.appendChild(bg);
  }
  const mark = onAccent ? "#ffffff" : "#ffffff";
  for (const d of [
    "M9.6 5.2A6.9 6.9 0 1 0 9.6 18.8",
    "M14.4 5.2A6.9 6.9 0 1 1 14.4 18.8",
  ]) {
    const arc = document.createElementNS(svgNS, "path");
    arc.setAttribute("d", d);
    arc.setAttribute("stroke", mark);
    arc.setAttribute("stroke-width", "3.1");
    arc.setAttribute("stroke-linecap", "round");
    svg.appendChild(arc);
  }
  const dot = document.createElementNS(svgNS, "circle");
  dot.setAttribute("cx", "12");
  dot.setAttribute("cy", "12");
  dot.setAttribute("r", "1.7");
  dot.setAttribute("fill", mark);
  svg.appendChild(dot);
  return svg;
}

function createKeyholeSvg(size = 14): SVGSVGElement {
  return createLogoSvg(size, true);
}

// Twotone glyphs (Iconsax/Vuesax, see extension/ATTRIBUTION.txt) — same paths
// as src/ui/components/twotone.tsx, rendered without React for the page.
const TWOTONE_PATHS: Record<string, { d: string; opacity: number; fill: boolean }[]> =
  {"Lock": [{"d": "M6 10V8C6 4.69 7 2 12 2C17 2 18 4.69 18 8V10", "opacity": 0.4, "fill": false}, {"d": "M14.5 16C14.5 17.3807 13.3807 18.5 12 18.5C10.6193 18.5 9.5 17.3807 9.5 16C9.5 14.6193 10.6193 13.5 12 13.5C13.3807 13.5 14.5 14.6193 14.5 16Z", "opacity": 0.4, "fill": false}, {"d": "M17 22H7C3 22 2 21 2 17V15C2 11 3 10 7 10H17C21 10 22 11 22 15V17C22 21 21 22 17 22Z", "opacity": 1, "fill": false}], "KeyRound": [{"d": "M19.7901 14.9301C17.7301 16.9801 14.7801 17.6101 12.1901 16.8001L7.48015 21.5001C7.14015 21.8501 6.47015 22.0601 5.99015 21.9901L3.81015 21.6901C3.09015 21.5901 2.42015 20.9101 2.31015 20.1901L2.01015 18.0101C1.94015 17.5301 2.17015 16.8601 2.50015 16.5201L7.20015 11.8201C6.40015 9.22007 7.02015 6.27007 9.08015 4.22007C12.0301 1.27007 16.8201 1.27007 19.7801 4.22007C22.7401 7.17007 22.7401 11.9801 19.7901 14.9301Z", "opacity": 1, "fill": false}, {"d": "M6.89014 17.49L9.19014 19.79", "opacity": 0.4, "fill": false}, {"d": "M16 9.5C16 10.3284 15.3284 11 14.5 11C13.6716 11 13 10.3284 13 9.5C13 8.67157 13.6716 8 14.5 8C15.3284 8 16 8.67157 16 9.5Z", "opacity": 0.4, "fill": false}], "ShieldCheck": [{"d": "M10.4902 2.23006L5.50016 4.11006C4.35016 4.54006 3.41016 5.90006 3.41016 7.12006V14.5501C3.41016 15.7301 4.19016 17.2801 5.14016 17.9901L9.44016 21.2001C10.8502 22.2601 13.1702 22.2601 14.5802 21.2001L18.8802 17.9901C19.8302 17.2801 20.6102 15.7301 20.6102 14.5501V7.12006C20.6102 5.89006 19.6702 4.53006 18.5202 4.10006L13.5302 2.23006C12.6802 1.92006 11.3202 1.92006 10.4902 2.23006Z", "opacity": 1, "fill": false}, {"d": "M9.0498 11.8699L10.6598 13.4799L14.9598 9.17993", "opacity": 0.4, "fill": false}], "Fingerprint": [{"d": "M12.0001 14.8799C11.0901 14.8799 10.3501 14.1399 10.3501 13.2299V10.7599C10.3501 9.84989 11.0901 9.10986 12.0001 9.10986C12.9101 9.10986 13.6501 9.84989 13.6501 10.7599V13.2299C13.6501 14.1399 12.9101 14.8799 12.0001 14.8799Z", "opacity": 0.4, "fill": false}, {"d": "M16.98 13.4699C16.78 16.0499 14.62 18.0699 12 18.0699C9.24 18.0699 7 15.8299 7 13.0699V10.9299C7 8.16993 9.24 5.92993 12 5.92993C14.59 5.92993 16.72 7.89992 16.97 10.4199", "opacity": 0.4, "fill": false}, {"d": "M15 2H17C20 2 22 4 22 7V9", "opacity": 1, "fill": false}, {"d": "M2 9V7C2 4 4 2 7 2H9", "opacity": 1, "fill": false}, {"d": "M15 22H17C20 22 22 20 22 17V15", "opacity": 1, "fill": false}, {"d": "M2 15V17C2 20 4 22 7 22H9", "opacity": 1, "fill": false}], "RefreshCw": [{"d": "M14.55 21.67C18.84 20.54 22 16.64 22 12C22 6.48 17.56 2 12 2C5.33 2 2 7.56 2 7.56M6.44 7.56H4.01H2V3", "opacity": 1, "fill": false}, {"d": "M2 12C2 12.4426 2.0288 12.8785 2.08463 13.306M12 22C11.5574 22 11.1215 21.9712 10.694 21.9154M2.75949 15.8274C3.09677 16.6401 3.5382 17.3988 4.06708 18.0869M5.9131 19.9329C6.60116 20.4618 7.35989 20.9032 8.17261 21.2405", "opacity": 0.4, "fill": false}], "Sparkles": [{"d": "M17.29 4.13999L17.22 7.92997C17.21 8.44997 17.54 9.13999 17.96 9.44999L20.44 11.33C22.03 12.53 21.77 14 19.87 14.6L16.64 15.61C16.1 15.78 15.53 16.37 15.39 16.92L14.62 19.86C14.01 22.18 12.49 22.41 11.23 20.37L9.46999 17.52C9.14999 17 8.39 16.61 7.79 16.64L4.45003 16.81C2.06003 16.93 1.38002 15.55 2.94002 13.73L4.92 11.43C5.29 11 5.46 10.2 5.29 9.65998L4.28005 6.42997C3.69005 4.52997 4.75004 3.47999 6.64004 4.09999L9.59005 5.06999C10.09 5.22999 10.84 5.11998 11.26 4.80998L14.34 2.58998C16 1.38998 17.33 2.08999 17.29 4.13999Z", "opacity": 1, "fill": false}, {"d": "M21.91 22L18.88 18.97", "opacity": 0.4, "fill": false}], "CreditCard": [{"d": "M2 8.50488H22", "opacity": 1, "fill": false}, {"d": "M6 16.5049H8", "opacity": 1, "fill": false}, {"d": "M10.5 16.5049H14.5", "opacity": 1, "fill": false}, {"d": "M6.44 3.505H17.55C21.11 3.505 22 4.385 22 7.895V16.105C22 19.615 21.11 20.495 17.56 20.495H6.44C2.89 20.505 2 19.625 2 16.115V7.895C2 4.385 2.89 3.505 6.44 3.505Z", "opacity": 1, "fill": false}]};

function createTwotoneSvg(name: string, size = 15): SVGSVGElement {
  const svgNS = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(svgNS, "svg");
  svg.setAttribute("width", String(size));
  svg.setAttribute("height", String(size));
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("fill", "none");
  for (const part of TWOTONE_PATHS[name] ?? []) {
    const path = document.createElementNS(svgNS, "path");
    path.setAttribute("d", part.d);
    path.setAttribute("opacity", String(part.opacity));
    path.setAttribute("stroke", "currentColor");
    path.setAttribute("stroke-width", "1.5");
    path.setAttribute("stroke-linecap", "round");
    path.setAttribute("stroke-linejoin", "round");
    path.setAttribute("fill", part.fill ? "currentColor" : "none");
    svg.appendChild(path);
  }
  return svg;
}

function createEyeSvg(size = 14): SVGSVGElement {
  const svgNS = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(svgNS, "svg");
  svg.setAttribute("width", String(size));
  svg.setAttribute("height", String(size));
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("fill", "none");
  svg.setAttribute("stroke", "currentColor");
  svg.setAttribute("stroke-width", "2");
  svg.setAttribute("stroke-linecap", "round");
  svg.setAttribute("stroke-linejoin", "round");
  const outline = document.createElementNS(svgNS, "path");
  outline.setAttribute("d", "M2 12s3.5-6 10-6 10 6 10 6-3.5 6-10 6-10-6-10-6z");
  const pupil = document.createElementNS(svgNS, "circle");
  pupil.setAttribute("cx", "12");
  pupil.setAttribute("cy", "12");
  pupil.setAttribute("r", "3");
  svg.appendChild(outline);
  svg.appendChild(pupil);
  return svg;
}

function createSparkleSvg(size = 15): SVGSVGElement {
  return createTwotoneSvg("Sparkles", size);
}

function createRefreshSvg(size = 14): SVGSVGElement {
  return createTwotoneSvg("RefreshCw", size);
}

function createCreditCardSvg(size = 15): SVGSVGElement {
  return createTwotoneSvg("CreditCard", size);
}

/**
 * H-EX-1 (revised): when the vault is locked, show a small unlock dialog
 * anchored at the input - but the PIN / master password fields live ONLY
 * inside a trusted extension-origin iframe (inline-unlock.html), never in
 * the page DOM. A capture-phase keylogger on a hostile page therefore
 * sees nothing: keystrokes go to the cross-origin extension frame, which
 * talks straight to the background with a short-lived tab/origin-bound
 * challenge nonce. No big popup is opened.
 *
 * Anti-clickjacking: the frame shows the real hostname (from the
 * background, Chrome-attested), clears any typed secret if it loses
 * focus, and this script watches for page elements covering the frame -
 * if covered, the frame is told to clear and disable itself.
 */
function buildInlineUnlockPanel(
  ctx: AutofillContextResponse,
  opts?: {
    compact?: boolean;
    onUnlocked?: () => void;
    onClose?: () => void;
  },
): HTMLDivElement {
  const box = document.createElement("div");
  box.className = "ov-open-popup-box ov-inline-unlock-wrap";
  box.addEventListener("pointerdown", () => {
    interactingWithOverlay = true;
  });

  if (!ctx.hasAccount) {
    const empty = document.createElement("div");
    empty.className = "ov-empty";
    empty.textContent = L(
      "Chưa đăng nhập OpenVault - nhấn biểu tượng OpenVault trên thanh công cụ để đăng nhập.",
      "Not signed in to OpenVault - click the OpenVault toolbar icon to sign in.",
    );
    box.appendChild(empty);
    return box;
  }

  const loading = document.createElement("div");
  loading.className = "ov-inline-unlock-loading";
  loading.textContent = L("Đang mở OpenVault…", "Opening OpenVault…");
  box.appendChild(loading);

  const frame = document.createElement("iframe");
  frame.className = "ov-inline-unlock-frame";
  frame.title = "OpenVault";
  frame.setAttribute("referrerpolicy", "no-referrer");
  frame.style.display = "none";
  box.appendChild(frame);

  const extensionOrigin = `chrome-extension://${runtimeGuard.runtimeId() ?? ""}`;
  let nonce = "";
  let frameReady = false;
  let configSent = false;
  let finished = false;
  let obscured = false;

  const sendConfig = () => {
    if (!nonce || !frameReady || configSent || !frame.contentWindow) return;
    configSent = true;
    const host = overlayRef?.host;
    frame.contentWindow.postMessage(
      {
        type: "OV_INLINE_UNLOCK_CONFIG",
        nonce,
        theme: host?.dataset.theme ?? "light",
        accent: host?.dataset.accent ?? "royal_blue",
      },
      extensionOrigin,
    );
  };

  const cleanup = () => {
    window.removeEventListener("message", onMessage);
    window.clearInterval(watchTimer);
  };

  const fail = (message: string) => {
    if (finished) return;
    finished = true;
    cleanup();
    frame.remove();
    loading.textContent = message;
    loading.style.display = "block";
  };

  const onMessage = (event: MessageEvent) => {
    if (event.source !== frame.contentWindow) return;
    if (event.origin !== extensionOrigin) return;
    const data = event.data as
      | { type?: string; height?: number }
      | undefined;
    if (!data?.type) return;

    if (data.type === "OV_INLINE_UNLOCK_READY") {
      frameReady = true;
      sendConfig();
      return;
    }
    if (data.type === "OV_INLINE_UNLOCK_RESIZE") {
      const height = Math.min(420, Math.max(220, Number(data.height) || 292));
      frame.style.height = `${height}px`;
      if (frame.style.display === "none") {
        frame.style.display = "block";
        loading.style.display = "none";
      }
      return;
    }
    if (data.type === "OV_INLINE_UNLOCK_UNLOCKED") {
      finished = true;
      cleanup();
      if (opts?.onUnlocked) opts.onUnlocked();
      else hideDropdown();
      return;
    }
    if (data.type === "OV_INLINE_UNLOCK_CLOSE") {
      finished = true;
      cleanup();
      if (opts?.onClose) opts.onClose();
      else hideDropdown();
    }
  };
  window.addEventListener("message", onMessage);

  // Anti-clickjacking watch: if a page element covers the frame, or the
  // page hides/scales our overlay host, tell the frame to clear + disable.
  const watchTimer = window.setInterval(() => {
    if (finished) return;
    if (!contentScriptAlive()) {
      finished = true;
      cleanup();
      return;
    }
    if (!frame.isConnected) {
      finished = true;
      cleanup();
      if (nonce) {
        void runtimeGuard.sendMessage({ type: "INLINE_UNLOCK_CANCEL", nonce })
          .catch(() => undefined);
      }
      return;
    }
    if (frame.style.display === "none") return;
    const rect = frame.getBoundingClientRect();
    const host = overlayRef?.host;
    const hostStyle = host ? window.getComputedStyle(host) : null;
    let covered =
      rect.width < 240 ||
      rect.height < 200 ||
      rect.bottom < 0 ||
      rect.top > window.innerHeight ||
      rect.right < 0 ||
      rect.left > window.innerWidth ||
      hostStyle?.display === "none" ||
      hostStyle?.visibility === "hidden" ||
      hostStyle?.opacity === "0";
    if (!covered) {
      const points: Array<[number, number]> = [
        [rect.left + rect.width / 2, rect.top + rect.height / 2],
        [rect.left + 24, rect.top + 24],
        [rect.right - 24, rect.top + 24],
        [rect.left + 24, rect.bottom - 24],
        [rect.right - 24, rect.bottom - 24],
      ];
      for (const [x, y] of points) {
        if (x < 0 || y < 0 || x > window.innerWidth || y > window.innerHeight) {
          continue;
        }
        const top = document.elementFromPoint(x, y);
        if (top !== host) {
          covered = true;
          break;
        }
      }
    }
    if (covered !== obscured) {
      obscured = covered;
      frame.contentWindow?.postMessage(
        {
          type: covered
            ? "OV_INLINE_UNLOCK_OBSCURED"
            : "OV_INLINE_UNLOCK_VISIBLE",
        },
        extensionOrigin,
      );
    }
  }, 250);

  void (async () => {
    try {
      const res = (await runtimeGuard.sendMessage({
        type: "INLINE_UNLOCK_BEGIN",
        fieldKind: ctx.fieldKind,
      })) as BgResponse<{ nonce: string }>;
      if (!res?.ok || !res.data?.nonce) {
        fail(
          L(
            "Không mở được hộp mở khóa tại đây. Hãy nhấn biểu tượng OpenVault trên thanh công cụ.",
            "Could not open the unlock dialog here. Click the OpenVault toolbar icon.",
          ),
        );
        return;
      }
      nonce = res.data.nonce;
      const frameUrl = runtimeGuard.getURL("inline-unlock.html");
      if (!frameUrl) {
        fail(
          L(
            "Không mở được hộp mở khóa tại đây. Hãy nhấn biểu tượng OpenVault trên thanh công cụ.",
            "Could not open the unlock dialog here. Click the OpenVault toolbar icon.",
          ),
        );
        return;
      }
      frame.src = frameUrl;
      sendConfig();
    } catch {
      fail(
        L(
          "Không mở được hộp mở khóa tại đây. Hãy nhấn biểu tượng OpenVault trên thanh công cụ.",
          "Could not open the unlock dialog here. Click the OpenVault toolbar icon.",
        ),
      );
    }
  })();

  return box;
}

async function refreshAfterInlineUnlock(
  input: HTMLInputElement,
  fieldKind: InlineFieldKind,
): Promise<void> {
  try {
    const res = (await runtimeGuard.sendMessage({
      type: "GET_AUTOFILL_CONTEXT",
      url: window.location.href,
      fieldKind,
    })) as BgResponse<AutofillContextResponse>;
    if (!res?.ok || res.data.disabled) {
      hideDropdown();
      return;
    }
    const ctx = res.data;
    if (!ctx.unlocked) {
      showDropdownForContext(input, ctx);
      return;
    }
    // One obvious match: fill it straight away, no extra click.
    if (fieldKind === "login" && ctx.matches.length === 1) {
      const item = ctx.matches[0]!;
      lastFilledCredential = {
        origin: window.location.origin,
        username: item.username,
        cipherId: item.id,
      };
      fillLoginFields(item.username, item.password, input);
      hideDropdown();
      showToast(L(`Đã điền ${item.name}`, `Filled ${item.name}`));
      void runtimeGuard.sendMessage({ type: "NOTIFY_LOGIN_FILLED", cipherId: item.id })
        .catch(() => undefined);
      return;
    }
    if (fieldKind === "totp" && ctx.totpMatches.length === 1) {
      const item = ctx.totpMatches[0]!;
      fillTotpField(item.code, input);
      hideDropdown();
      showToast(L("Đã điền mã 2FA", "2FA code filled"));
      return;
    }
    showDropdownForContext(input, ctx);
  } catch {
    hideDropdown();
  }
}

function hideTrigger(): void {
  triggerInput = null;
  if (!overlayRef) return;
  overlayRef.container.querySelector(".ov-inline-trigger")?.remove();
}

function showToast(message: string): void {
  if (!contentScriptAlive()) return;
  const { container } = ensureOverlay();
  container.querySelector(".ov-toast")?.remove();

  const toast = document.createElement("div");
  toast.className = "ov-toast";
  toast.textContent = message;
  container.appendChild(toast);

  window.setTimeout(() => toast.remove(), 2900);
}

function positionTriggerForInput(trigger: HTMLButtonElement, input: HTMLInputElement): void {
  if (!isInputUsable(input)) {
    trigger.remove();
    if (triggerInput === input) triggerInput = null;
    return;
  }
  const rect = input.getBoundingClientRect();
  trigger.style.display = "flex";
  trigger.style.top = `${Math.round(rect.top + (rect.height - 22) / 2)}px`;
  trigger.style.left = `${Math.round(rect.right - 28)}px`;
}

function createDropdownItem(
  avatarContent: string | SVGElement,
  avatarClass: string,
  title: string,
  subtitle: string,
  badgeText?: string,
  codeLine?: string,
): HTMLButtonElement {
  const btn = document.createElement("button");
  btn.type = "button";
  btn.className = "ov-item";

  const avatar = document.createElement("div");
  avatar.className = `ov-avatar ${avatarClass}`.trim();
  if (avatarContent instanceof SVGElement) {
    avatar.appendChild(avatarContent);
  } else {
    avatar.textContent = avatarContent;
  }

  const meta = document.createElement("div");
  meta.className = "ov-meta";
  const nameEl = document.createElement("div");
  nameEl.className = "ov-name";
  nameEl.textContent = title;
  meta.appendChild(nameEl);

  if (codeLine) {
    const codeEl = document.createElement("div");
    codeEl.className = "ov-code";
    codeEl.textContent = codeLine;
    meta.appendChild(codeEl);
  } else {
    const subEl = document.createElement("div");
    subEl.className = "ov-sub";
    subEl.textContent = subtitle;
    meta.appendChild(subEl);
  }

  btn.appendChild(avatar);
  btn.appendChild(meta);

  if (badgeText) {
    const badge = document.createElement("span");
    badge.className = "ov-badge";
    if (badgeText.includes("HTTP")) {
      badge.style.background = "var(--ov-danger-soft)";
      badge.style.color = "var(--ov-danger)";
    } else if (badgeText === "Passkey" || badgeText === L("Trình duyệt", "Browser")) {
      badge.classList.add("ov-badge-accent");
    }
    badge.textContent = badgeText;
    btn.appendChild(badge);
  }

  return btn;
}

function appendLoginItems(
  list: HTMLDivElement,
  input: HTMLInputElement,
  matches: AutofillCandidate[],
): void {
  for (const item of matches) {
    // H-EX-3: warn when the item was saved from plain http:// but the page
    // is https:// (the reverse — https item on an http page — never matches).
    const badge = [item.totp ? "2FA" : "", item.schemeWarning ? "HTTP!" : ""]
      .filter(Boolean)
      .join(" · ");
    const btn = createDropdownItem(
      (item.name.trim()[0] ?? "O").toUpperCase(),
      "",
      item.name,
      item.username || L("(Không có tên đăng nhập)", "(No username)"),
      badge || undefined,
    );

    btn.addEventListener("mousedown", (e) => {
      e.preventDefault();
      lastFilledCredential = {
        origin: window.location.origin,
        username: item.username,
        cipherId: item.id,
      };
      fillLoginFields(item.username, item.password, input);
      hideDropdown();

      void (async () => {
        try {
          const notify = (await runtimeGuard.sendMessage({
            type: "NOTIFY_LOGIN_FILLED",
            cipherId: item.id,
          })) as BgResponse<{ copiedTotp: string | null }>;
          const copied = notify?.ok ? notify.data.copiedTotp : null;
          if (copied) {
            showToast(L(`Đã điền ${item.name} · Đã sao chép mã 2FA (${formatTotpCode(copied)})`, `Filled ${item.name} · 2FA code copied (${formatTotpCode(copied)})`));
          } else {
            showToast(L(`Đã điền ${item.name}`, `Filled ${item.name}`));
          }
        } catch {
          showToast(L(`Đã điền ${item.name}`, `Filled ${item.name}`));
        }
      })();
    });

    list.appendChild(btn);
  }
}

function showDropdownForContext(
  input: HTMLInputElement,
  ctx: AutofillContextResponse,
): void {
  if (!isInputUsable(input)) {
    cleanupInlineUi();
    return;
  }
  activeInput = input;
  const rect = input.getBoundingClientRect();

  const { container } = ensureOverlay();
  hideDropdown();
  dropdownOpen = true;

  const dropdown = document.createElement("div");
  dropdown.className = "ov-dropdown";
  const estimatedHeight = ctx.unlocked ? 250 : 340;
  const fitsBelow = rect.bottom + 6 + estimatedHeight <= window.innerHeight;
  const top = fitsBelow
    ? rect.bottom + 5
    : Math.max(8, rect.top - estimatedHeight - 5);
  const dropWidth = Math.max(292, Math.min(350, rect.width));
  const left = Math.min(window.innerWidth - dropWidth - 8, Math.max(8, rect.left));
  dropdown.style.top = `${Math.round(top)}px`;
  dropdown.style.left = `${Math.round(left)}px`;
  dropdown.style.width = `${Math.round(dropWidth)}px`;

  if (ctx.language === "vi" || ctx.language === "en") uiLang = ctx.language;

  const list = document.createElement("div");
  list.className = "ov-list";
  let itemCount = 0;

  const appendPopHead = (label: string, rightText?: string, rightId?: string) => {
    const head = document.createElement("div");
    head.className = "ov-pop-head";
    const left = document.createElement("span");
    left.className = "ov-pop-head-left";
    const logoTile = document.createElement("span");
    logoTile.style.cssText =
      "width:16px;height:16px;border-radius:5px;background:var(--ov-accent-solid);color:#fff;display:inline-flex;align-items:center;justify-content:center;";
    logoTile.appendChild(createLogoSvg(11, true));
    const labelEl = document.createElement("span");
    labelEl.textContent = label;
    left.appendChild(logoTile);
    left.appendChild(labelEl);
    head.appendChild(left);
    if (rightText) {
      const right = document.createElement("span");
      right.className = rightId ? "ov-badge" : "ov-pop-head-key";
      if (rightId) right.id = rightId;
      right.textContent = rightText;
      head.appendChild(right);
    }
    dropdown.appendChild(head);
  };

  const appendConditionalPasskeyFallback = (target: HTMLElement) => {
    const cond = pendingConditionalPasskey;
    if (!cond) return;
    const fallbackBtn = createDropdownItem(
      createPasskeyGlyphSvg(),
      "ov-avatar-passkey",
      L("Dùng Passkey từ thiết bị khác...", "Use a passkey from another device..."),
      cond.req.rpId,
      L("Trình duyệt", "Browser"),
    );
    fallbackBtn.addEventListener("mousedown", (e) => {
      e.preventDefault();
      const activeCond = pendingConditionalPasskey;
      pendingConditionalPasskey = null;
      hideDropdown();
      if (activeCond) {
        postWebAuthnResponse({
          requestId: activeCond.req.requestId,
          action: "fallback",
        });
      }
      input.focus();
      showToast(L("Đã chuyển sang Passkey của trình duyệt / thiết bị khác", "Switched to browser / other-device passkey"));
    });
    target.appendChild(fallbackBtn);
  };

  // 1. New-password strong autosuggest (works even if vault is locked!)
  if (ctx.fieldKind === "new-password" && ctx.suggestedPassword) {
    let currentSuggested = ctx.suggestedPassword;
    const row = document.createElement("div");
    row.className = "ov-suggest-row";

    const suggestBtn = createDropdownItem(
      createSparkleSvg(15),
      "ov-avatar-emerald",
      L("Dùng mật khẩu mạnh đề xuất", "Use suggested strong password"),
      "",
      L("Mạnh", "Strong"),
      currentSuggested,
    );
    const codeDisplay = suggestBtn.querySelector<HTMLDivElement>(".ov-code");

    suggestBtn.addEventListener("mousedown", (e) => {
      e.preventDefault();
      fillNewPasswordFields(currentSuggested, input);
      hideDropdown();
      if (ctx.autoCopyGeneratedPassword) {
        void navigator.clipboard.writeText(currentSuggested).catch(() => undefined);
        void runtimeGuard.sendMessage({ type: "SCHEDULE_CLIPBOARD_CLEAR", copyText: currentSuggested })
          .catch(() => undefined);
        showToast(L("Đã điền & sao chép mật khẩu mạnh vào bảng tạm", "Strong password filled & copied"));
      } else {
        showToast(L("Đã điền mật khẩu mạnh vào biểu mẫu", "Strong password filled"));
      }
    });

    const refreshBtn = document.createElement("button");
    refreshBtn.type = "button";
    refreshBtn.className = "ov-refresh-btn";
    refreshBtn.title = L("Tạo mật khẩu khác", "Generate another password");
    refreshBtn.appendChild(createRefreshSvg(14));
    refreshBtn.addEventListener("mousedown", (e) => {
      e.preventDefault();
      void (async () => {
        const res = (await runtimeGuard.sendMessage({
          type: "GENERATE_INLINE_PASSWORD",
        })) as BgResponse<{ password: string }>;
        if (res?.ok && res.data.password) {
          currentSuggested = res.data.password;
          if (codeDisplay) codeDisplay.textContent = currentSuggested;
        }
      })();
    });

    row.appendChild(suggestBtn);
    row.appendChild(refreshBtn);
    list.appendChild(row);
    itemCount++;

    if (!ctx.unlocked || ctx.matches.length > 0) {
      const divider = document.createElement("div");
      divider.className = "ov-divider";
      list.appendChild(divider);
    }
  }

  if (!ctx.unlocked) {
    if (itemCount > 0) {
      dropdown.appendChild(list);
    }
    dropdown.appendChild(
      buildInlineUnlockPanel(ctx, {
        onUnlocked: () => void refreshAfterInlineUnlock(input, ctx.fieldKind),
      }),
    );
    if (ctx.fieldKind === "login" && pendingConditionalPasskey) {
      const divider = document.createElement("div");
      divider.className = "ov-divider";
      dropdown.appendChild(divider);
      const fallbackList = document.createElement("div");
      fallbackList.className = "ov-list";
      appendConditionalPasskeyFallback(fallbackList);
      dropdown.appendChild(fallbackList);
    }
    container.appendChild(dropdown);
    return;
  } else {
    // 2. Login matches (for login or change-password forms)
    if ((ctx.fieldKind === "login" || ctx.fieldKind === "new-password") && ctx.matches.length > 0) {
      appendLoginItems(list, input, ctx.matches);
      itemCount += ctx.matches.length;
    }

    if (ctx.fieldKind === "login" && pendingConditionalPasskey) {
      const cond = pendingConditionalPasskey;
      if (cond.prep.unlocked && cond.prep.matches.length > 0) {
        const pkHeader = document.createElement("div");
        pkHeader.className = "ov-header";
        pkHeader.textContent = "Passkey";
        list.appendChild(pkHeader);

        for (const match of cond.prep.matches) {
          const pkBtn = createDropdownItem(
            createPasskeyGlyphSvg(),
            "ov-avatar-passkey",
            match.cipherName || match.rpName || match.rpId,
            match.userName || match.userDisplayName || match.rpId,
            "Passkey",
          );
          pkBtn.addEventListener("mousedown", (e) => {
            e.preventDefault();
            void (async () => {
              const execRes = (await runtimeGuard.sendMessage({
                  type: "PASSKEY_EXECUTE_GET",
                  origin: cond.req.origin,
                  rpId: cond.req.rpId,
                  challengeB64Url: cond.req.challengeB64Url,
                  cipherId: match.cipherId,
                  credentialId: match.credentialId,
                  crossOrigin: cond.req.crossOrigin,
                })
                .catch(() => null)) as BgResponse<SerializedGetResponseData> | null;

              if (execRes?.ok) {
                pendingConditionalPasskey = null;
                hideDropdown();
                hideTrigger();
                showToast(
              L(
                `Đã xác thực Passkey cho ${match.cipherName || match.rpId}`,
                `Passkey verified for ${match.cipherName || match.rpId}`,
              ),
            );
                postWebAuthnResponse({
                  requestId: cond.req.requestId,
                  action: "ok",
                  kind: "get",
                  data: execRes.data,
                });
                return;
              }
              showToast(execRes?.error || L("Không thể ký xác thực Passkey.", "Could not sign the Passkey assertion."));
            })();
          });
          list.appendChild(pkBtn);
          itemCount++;
        }
      }

      if (itemCount > 0) {
        const divider = document.createElement("div");
        divider.className = "ov-divider";
        list.appendChild(divider);
      }
      appendConditionalPasskeyFallback(list);
      itemCount++;
    }

    // 3. 2FA / TOTP matches — OTP insertion popover with live countdown.
    if (ctx.fieldKind === "totp" && ctx.totpMatches.length > 0) {
      const first = ctx.totpMatches[0]!;
      appendPopHead(
        L("OpenVault · Mã OTP", "OpenVault · One-time code"),
        `${first.remainingSeconds}s`,
        "ov-otp-countdown",
      );
      // Tick the countdown; at rollover re-request the context so the code
      // shown is always the current one, never a stale sample.
      let remaining = first.remainingSeconds;
      if (otpCountdownTimer !== null) window.clearInterval(otpCountdownTimer);
      otpCountdownTimer = window.setInterval(() => {
        remaining -= 1;
        const badge = overlayRef?.shadow.getElementById("ov-otp-countdown");
        if (!badge || !dropdownOpen) {
          if (otpCountdownTimer !== null) window.clearInterval(otpCountdownTimer);
          otpCountdownTimer = null;
          return;
        }
        if (remaining > 0) {
          badge.textContent = `${remaining}s`;
          return;
        }
        if (otpCountdownTimer !== null) window.clearInterval(otpCountdownTimer);
        otpCountdownTimer = null;
        void handleInputFocus(input);
      }, 1000);

      for (const totpItem of ctx.totpMatches) {
        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = "ov-otp-item";
        const meta = document.createElement("span");
        meta.className = "ov-meta";
        const nameEl = document.createElement("span");
        nameEl.className = "ov-name";
        nameEl.style.display = "block";
        nameEl.style.fontSize = "11.5px";
        nameEl.textContent = totpItem.username
          ? `${totpItem.name} · ${totpItem.username}`
          : totpItem.name;
        const codeEl = document.createElement("span");
        codeEl.className = "ov-otp-code";
        codeEl.style.display = "block";
        codeEl.textContent = formatTotpCode(totpItem.code);
        meta.appendChild(nameEl);
        meta.appendChild(codeEl);
        const insert = document.createElement("span");
        insert.className = "ov-otp-insert";
        insert.textContent = L("Chèn mã", "Insert code");
        btn.appendChild(meta);
        btn.appendChild(insert);
        btn.addEventListener("mousedown", (e) => {
          e.preventDefault();
          fillTotpField(totpItem.code, input);
          hideDropdown();
          showToast(
            L(
              `Đã điền mã 2FA (${formatTotpCode(totpItem.code)})`,
              `2FA code filled (${formatTotpCode(totpItem.code)})`,
            ),
          );
        });
        list.appendChild(btn);
        itemCount++;
      }
    }

    // 4. Credit cards
    if (ctx.fieldKind === "card" && ctx.cards.length > 0) {
      const header = document.createElement("div");
      header.className = "ov-header";
      header.textContent = L("Thẻ thanh toán đã lưu", "Saved payment cards");
      list.appendChild(header);

      for (const card of ctx.cards) {
        const exp = card.expMonth && card.expYear ? `${card.expMonth}/${card.expYear.slice(-2)}` : "";
        const sub = [card.brand, card.last4 ? `•••• ${card.last4}` : "", exp]
          .filter(Boolean)
          .join(" · ");
        const btn = createDropdownItem(
          createCreditCardSvg(15),
          "ov-avatar-amber",
          card.name,
          sub || card.cardholderName || L("Thẻ thanh toán", "Payment card"),
          card.brand || L("Thẻ", "Card"),
        );
        btn.addEventListener("mousedown", (e) => {
          e.preventDefault();
          // H-EX-4: the list only carries metadata — the full number/CVV is
          // fetched from the background only after the user picks this card.
          void (async () => {
            const res = (await runtimeGuard.sendMessage({ type: "GET_CARD_FULL", id: card.id })
              .catch(() => null)) as BgResponse<CardAutofillCandidate> | null;
            if (!res?.ok) {
              showToast(res?.error || L("Không thể lấy thông tin thẻ.", "Could not load card details."));
              return;
            }
            fillCardFields(res.data, input);
            hideDropdown();
            showToast(L(`Đã điền thẻ ${card.name}`, `Card ${card.name} filled`));
          })();
        });
        list.appendChild(btn);
        itemCount++;
      }
    }

    // 5. Identities
    if (ctx.fieldKind === "identity" && ctx.identities.length > 0) {
      const header = document.createElement("div");
      header.className = "ov-header";
      header.textContent = L("Danh tính đã lưu", "Saved identities");
      list.appendChild(header);

      for (const idn of ctx.identities) {
        const sub = [idn.fullName, idn.email || idn.phone].filter(Boolean).join(" · ");
        const btn = createDropdownItem(
          (idn.fullName[0] ?? "D").toUpperCase(),
          "ov-avatar-violet",
          idn.name,
          sub || idn.fullName || L("Danh tính cá nhân", "Personal identity"),
          L("Danh tính", "Identity"),
        );
        btn.addEventListener("mousedown", (e) => {
          e.preventDefault();
          // H-EX-4: the list only carries name/fullName — full details are
          // fetched from the background only after the user picks this item.
          void (async () => {
            const res = (await runtimeGuard.sendMessage({ type: "GET_IDENTITY_FULL", id: idn.id })
              .catch(() => null)) as BgResponse<IdentityAutofillCandidate> | null;
            if (!res?.ok) {
              showToast(res?.error || L("Không thể lấy thông tin danh tính.", "Could not load identity details."));
              return;
            }
            fillIdentityFields(res.data, input);
            hideDropdown();
            showToast(L(`Đã điền danh tính ${idn.name}`, `Identity ${idn.name} filled`));
          })();
        });
        list.appendChild(btn);
        itemCount++;
      }
    }
  }

  if (
    ctx.unlocked &&
    (ctx.fieldKind === "login" || ctx.fieldKind === "new-password") &&
    itemCount > 0
  ) {
    appendPopHead(L("OpenVault gợi ý", "OpenVault suggestions"), "Ctrl+Shift+L");
  }

  if (itemCount === 0) {
    const empty = document.createElement("div");
    empty.className = "ov-empty";
    empty.textContent =
      ctx.fieldKind === "totp"
        ? L("Chưa có mã 2FA nào khớp với trang này.", "No 2FA code matches this site.")
        : ctx.fieldKind === "card"
          ? L("Chưa có thẻ thanh toán nào trong OpenVault.", "No payment cards in OpenVault yet.")
          : ctx.fieldKind === "identity"
            ? L("Chưa có danh tính nào trong OpenVault.", "No identities in OpenVault yet.")
            : L(
                "Chưa có tài khoản OpenVault nào khớp với trang này.",
                "No OpenVault account matches this site.",
              );
    dropdown.appendChild(empty);
  } else {
    dropdown.appendChild(list);
    if (ctx.unlocked && ctx.fieldKind === "login" && ctx.matches.length > 0) {
      const divider = document.createElement("div");
      divider.className = "ov-divider";
      dropdown.appendChild(divider);
      const genRow = document.createElement("button");
      genRow.type = "button";
      genRow.className = "ov-gen-row";
      genRow.appendChild(createTwotoneSvg("KeyRound", 14));
      const genLabel = document.createElement("span");
      genLabel.textContent = L(
        "Tạo mật khẩu ngẫu nhiên mạnh",
        "Generate a strong random password",
      );
      genRow.appendChild(genLabel);
      genRow.addEventListener("mousedown", (e) => {
        e.preventDefault();
        void (async () => {
          const res = (await runtimeGuard.sendMessage({ type: "GENERATE_INLINE_PASSWORD" })
            .catch(() => null)) as BgResponse<{ password: string }> | null;
          if (!res?.ok || !res.data.password) {
            showToast(L("Không thể tạo mật khẩu.", "Could not generate a password."));
            return;
          }
          const generated = res.data.password;
          await navigator.clipboard.writeText(generated).catch(() => undefined);
          void runtimeGuard.sendMessage({ type: "SCHEDULE_CLIPBOARD_CLEAR", copyText: generated })
            .catch(() => undefined);
          hideDropdown();
          showToast(
            L(
              "Đã sao chép mật khẩu mạnh vào bảng tạm",
              "Strong password copied to clipboard",
            ),
          );
        })();
      });
      dropdown.appendChild(genRow);
    }
  }

  container.appendChild(dropdown);
}

function showInlineTriggerForContext(
  input: HTMLInputElement,
  ctx: AutofillContextResponse,
): void {
  if (!isInputUsable(input)) {
    cleanupInlineUi();
    return;
  }
  const { container } = ensureOverlay();
  hideTrigger();
  triggerInput = input;
  activeInput = input;

  const trigger = document.createElement("button");
  trigger.type = "button";
  trigger.className = "ov-inline-trigger";
  const tipText =
    ctx.fieldKind === "totp"
      ? L("Điền mã 2FA OpenVault", "Fill OpenVault 2FA code")
      : ctx.fieldKind === "card"
        ? L("Điền thẻ OpenVault", "Fill OpenVault card")
        : ctx.fieldKind === "identity"
          ? L("Điền danh tính OpenVault", "Fill OpenVault identity")
          : ctx.fieldKind === "new-password"
            ? L("Tạo mật khẩu OpenVault", "Generate OpenVault password")
            : L("Dùng OpenVault", "Use OpenVault");
  trigger.setAttribute("aria-label", tipText);

  const svg = createKeyholeSvg(13);

  const tip = document.createElement("span");
  tip.className = "ov-tip";
  tip.textContent = tipText;

  trigger.appendChild(svg);
  trigger.appendChild(tip);
  positionTriggerForInput(trigger, input);

  trigger.addEventListener("pointerdown", () => {
    interactingWithOverlay = true;
  });

  trigger.addEventListener("click", (e) => {
    e.stopPropagation();
    interactingWithOverlay = true;
    if (dropdownOpen) {
      hideDropdown();
    } else {
      showDropdownForContext(input, ctx);
    }
  });

  container.appendChild(trigger);
}

function showSaveBanner(pending: PendingSaveCredential): void {
  const { container } = ensureOverlay();
  container.querySelector(".ov-banner")?.remove();

  const banner = document.createElement("div");
  banner.className = "ov-banner";
  banner.setAttribute("role", "dialog");
  banner.setAttribute(
    "aria-label",
    pending.existingCipherId
      ? L("Cập nhật mật khẩu", "Update password")
      : L("Lưu mật khẩu", "Save password"),
  );

  const dismiss = () => {
    banner.remove();
    void runtimeGuard.sendMessage({ type: "DISMISS_PENDING_SAVE" }).catch(() => undefined);
  };

  const head = document.createElement("div");
  head.className = "ov-banner-head";
  const brand = document.createElement("div");
  brand.className = "ov-banner-brand";
  const logo = document.createElement("div");
  logo.className = "ov-banner-logo";
  logo.appendChild(createLogoSvg(19, true));
  const titleWrap = document.createElement("div");
  titleWrap.style.minWidth = "0";
  const title = document.createElement("div");
  title.className = "ov-banner-title";
  title.textContent = pending.existingCipherId
    ? L(
        `Cập nhật mật khẩu cho "${pending.existingCipherName || pending.title}"?`,
        `Update password for "${pending.existingCipherName || pending.title}"?`,
      )
    : L("Lưu mật khẩu này?", "Save this password?");
  const sub = document.createElement("div");
  sub.className = "ov-banner-sub";
  let host = pending.origin;
  try {
    host = new URL(pending.url || pending.origin).hostname || pending.origin;
  } catch {
    host = pending.origin;
  }
  sub.textContent = `${host} · ${L("Tự động đồng bộ", "Auto-sync")}`;
  titleWrap.appendChild(title);
  titleWrap.appendChild(sub);
  brand.appendChild(logo);
  brand.appendChild(titleWrap);
  const closeBtn = document.createElement("button");
  closeBtn.type = "button";
  closeBtn.className = "ov-banner-close";
  closeBtn.textContent = "×";
  closeBtn.setAttribute("aria-label", L("Đóng", "Close"));
  closeBtn.addEventListener("click", dismiss);
  head.appendChild(brand);
  head.appendChild(closeBtn);

  const info = document.createElement("div");
  info.className = "ov-banner-info";
  const accountRow = document.createElement("div");
  accountRow.className = "ov-banner-row";
  const accountLabel = document.createElement("span");
  accountLabel.textContent = L("Tài khoản", "Account");
  const accountValue = document.createElement("span");
  accountValue.textContent = pending.username || L("(Chưa rõ tài khoản)", "(Unknown account)");
  accountRow.appendChild(accountLabel);
  accountRow.appendChild(accountValue);
  const passwordRow = document.createElement("div");
  passwordRow.className = "ov-banner-row";
  const passwordLabel = document.createElement("span");
  passwordLabel.textContent = L("Mật khẩu", "Password");
  const passwordValue = document.createElement("span");
  passwordValue.className = "ov-mono";
  passwordValue.textContent = "••••••••••••";
  passwordRow.appendChild(passwordLabel);
  passwordRow.appendChild(passwordValue);
  info.appendChild(accountRow);
  info.appendChild(passwordRow);

  const actions = document.createElement("div");
  actions.className = "ov-actions";

  const dismissBtn = document.createElement("button");
  dismissBtn.type = "button";
  dismissBtn.className = "ov-btn ov-btn-ghost";
  dismissBtn.textContent = L("Lúc khác", "Not now");
  dismissBtn.addEventListener("click", dismiss);

  const saveBtn = document.createElement("button");
  saveBtn.type = "button";
  saveBtn.className = "ov-btn ov-btn-primary";
  saveBtn.textContent = pending.existingCipherId
    ? L("Cập nhật", "Update")
    : L("Lưu vào kho", "Save to vault");
  saveBtn.addEventListener("click", async () => {
    saveBtn.disabled = true;
    saveBtn.textContent = L("Đang lưu...", "Saving...");
    try {
      const res = (await runtimeGuard.sendMessage({
        type: "SAVE_PENDING_CREDENTIAL",
      })) as BgResponse;
      banner.remove();
      showToast(
        res?.ok
          ? pending.existingCipherId
            ? L("Đã cập nhật mật khẩu trong OpenVault", "Password updated in OpenVault")
            : L("Đã lưu vào OpenVault", "Saved to OpenVault")
          : L("Không thể lưu tài khoản", "Could not save the account"),
      );
    } catch {
      banner.remove();
    }
  });

  actions.appendChild(dismissBtn);
  actions.appendChild(saveBtn);
  banner.appendChild(head);
  banner.appendChild(info);
  banner.appendChild(actions);
  container.appendChild(banner);
}

/**
 * H-EX-3: first-contact Basic Auth confirmation. When the browser asks for
 * HTTP Basic Auth on a host the user never approved, the background refuses
 * to send credentials and asks the content script to show this banner.
 * Approving stores the host (revocable in Settings); the current request
 * still goes through Chrome's native prompt — only later 401s auto-fill.
 */
function showBasicAuthConfirmBanner(host: string): void {
  const { container } = ensureOverlay();
  container.querySelector(".ov-banner")?.remove();

  const banner = document.createElement("div");
  banner.className = "ov-banner";

  const title = document.createElement("div");
  title.className = "ov-banner-title";
  const dot = document.createElement("span");
  dot.className = "ov-dot";
  const text = document.createElement("span");
  text.textContent = L(
    `Cho phép OpenVault tự điền Basic Auth cho "${host}"?`,
    `Allow OpenVault to autofill Basic Auth for "${host}"?`,
  );
  title.appendChild(dot);
  title.appendChild(text);

  const sub = document.createElement("div");
  sub.className = "ov-banner-sub";
  sub.textContent = L(
    "Trang này đang yêu cầu xác thực HTTP Basic. OpenVault chỉ tự gửi mật khẩu sau khi bạn đồng ý cho host này.",
    "This page requests HTTP Basic authentication. OpenVault only sends your password after you approve this host.",
  );

  const actions = document.createElement("div");
  actions.className = "ov-actions";

  const dismissBtn = document.createElement("button");
  dismissBtn.type = "button";
  dismissBtn.className = "ov-btn ov-btn-ghost";
  dismissBtn.textContent = L("Không, hỏi lại sau", "No, ask again later");
  dismissBtn.addEventListener("click", () => banner.remove());

  const allowBtn = document.createElement("button");
  allowBtn.type = "button";
  allowBtn.className = "ov-btn ov-btn-primary";
  allowBtn.textContent = L("Cho phép host này", "Allow this host");
  allowBtn.addEventListener("click", async () => {
    allowBtn.disabled = true;
    try {
      const res = (await runtimeGuard.sendMessage({
        type: "BASIC_AUTH_CONFIRM_HOST",
        host,
      })) as BgResponse;
      banner.remove();
      showToast(
        res?.ok
          ? L(
              `Đã cho phép tự điền Basic Auth cho ${host}`,
              `Basic Auth autofill allowed for ${host}`,
            )
          : L("Không thể lưu lựa chọn", "Could not save your choice"),
      );
    } catch {
      banner.remove();
    }
  });

  actions.appendChild(dismissBtn);
  actions.appendChild(allowBtn);
  banner.appendChild(title);
  banner.appendChild(sub);
  banner.appendChild(actions);
  container.appendChild(banner);
}

// --- Input Binding & Submission Capture ---

async function handleInputFocus(input: HTMLInputElement): Promise<void> {
  if (!contentScriptAlive()) return;
  const fieldKind = detectFieldKind(input);
  if (!fieldKind) return;

  activeInput = input;
  interactingWithOverlay = false;
  try {
    const res = (await runtimeGuard.sendMessage({
      type: "GET_AUTOFILL_CONTEXT",
      url: window.location.href,
      fieldKind,
    })) as BgResponse<AutofillContextResponse>;

    if (!res?.ok || res.data.disabled) return;
    if (activeInput !== input || !isInputUsable(input)) {
      if (activeInput === input) cleanupInlineUi();
      return;
    }
    const ctx = res.data;

    // After unlocking in the extension popup, a held conditional-passkey
    // preparation is stale (unlocked=false) — refresh it so passkeys show
    // again without the user having to reload the page.
    if (pendingConditionalPasskey && !pendingConditionalPasskey.prep.unlocked) {
      try {
        const pkPrep = (await runtimeGuard.sendMessage({
          type: "PASSKEY_PREPARE_GET",
          origin: pendingConditionalPasskey.req.origin,
          rpId: pendingConditionalPasskey.req.rpId,
          allowCredentialIds: pendingConditionalPasskey.req.allowCredentialIds,
        })) as BgResponse<PasskeyPrepareGetResponse> | null;
        if (pkPrep?.ok) {
          pendingConditionalPasskey = {
            req: pendingConditionalPasskey.req,
            prep: pkPrep.data,
          };
        }
      } catch {
        // Keep the stale preparation; the dropdown still works for logins.
      }
    }

    // By default show ONLY the subtle corner icon trigger; clicking the icon opens the unlock PIN or autofill list.
    // Exception: tiny split 1-char OTP boxes (<input maxLength=1>) open directly ONLY when already unlocked with TOTP matches.
    if (input.maxLength !== 1) {
      showInlineTriggerForContext(input, ctx);
    } else if (ctx.unlocked && ctx.totpMatches.length > 0) {
      showDropdownForContext(input, ctx);
    }
  } catch {
    // Extension reloaded
  }
}

function attachInputListeners(input: HTMLInputElement): void {
  if (!contentScriptAlive() || input.hasAttribute(HOST_ATTR)) return;
  input.setAttribute(HOST_ATTR, "1");
  input.addEventListener("focus", () => {
    if (contentScriptAlive()) void handleInputFocus(input);
  });
  input.addEventListener("blur", () => {
    window.setTimeout(() => {
      const active = getDeepActiveElement();
      const hasShadowFocus =
        overlayRef?.shadow.activeElement !== null &&
        overlayRef?.shadow.activeElement !== undefined;
      const insideOverlay =
        interactingWithOverlay ||
        hasShadowFocus ||
        (overlayRef !== null && active === overlayRef.host);
      if (active !== input && !insideOverlay) {
        hideDropdown();
        hideTrigger();
      }
    }, 180);
  });
}

function bindCandidateInputs(): void {
  if (!contentScriptAlive()) return;
  handlePossibleRouteChange();
  validateActiveInput();
  const inputs = queryInputsDeep(document);
  const targets = inputs.filter(
    (el) => !el.hasAttribute(HOST_ATTR) && isVisibleInput(el) && detectFieldKind(el) !== null,
  );

  const checkFocusedInput = () => {
    const focused = getDeepActiveElement();
    if (
      focused instanceof HTMLInputElement &&
      isVisibleInput(focused) &&
      detectFieldKind(focused) !== null
    ) {
      const hasTrigger = Boolean(overlayRef?.container.querySelector(".ov-inline-trigger"));
      if (focused !== activeInput || !hasTrigger) {
        void handleInputFocus(focused);
      }
    }
  };

  if (targets.length === 0) {
    checkFocusedInput();
    return;
  }

  window.requestAnimationFrame(() => {
    for (const input of targets) {
      attachInputListeners(input);
    }
    checkFocusedInput();
  });
}

function scheduleScan(): void {
  if (!contentScriptAlive() || scanQueued) return;
  scanQueued = true;
  window.requestAnimationFrame(() => {
    scanQueued = false;
    bindCandidateInputs();
  });
}

function captureFormSubmission(form: HTMLFormElement): void {
  if (!contentScriptAlive()) return;
  const inputs = Array.from(form.querySelectorAll<HTMLInputElement>("input")).filter(
    isVisibleInput,
  );
  const passwordInputs = inputs.filter((i) => i.type === "password" && i.value.length >= 4);
  if (passwordInputs.length === 0) return;

  // On password-change forms (Current + New + Confirm), capture the NEW password, not the old one
  const newPasswordInput =
    passwordInputs.find((i) => (i.autocomplete || "").toLowerCase().includes("new-password")) ??
    passwordInputs.find((i) =>
      /(new.?pass|new_pass|new-pass|mật khẩu mới)/.test(fieldHintText(i)),
    ) ??
    (passwordInputs.length >= 2 ? passwordInputs[1]! : passwordInputs[0]!);

  const { usernameInput } = findCompanionLoginFields(newPasswordInput);
  const sameOriginFill =
    lastFilledCredential && lastFilledCredential.origin === window.location.origin
      ? lastFilledCredential
      : null;
  const username = usernameInput?.value.trim() || sameOriginFill?.username || "";
  const password = newPasswordInput.value;

  void runtimeGuard.sendMessage({
      type: "CAPTURE_LOGIN_SUBMIT",
      payload: {
        url: window.location.href,
        origin: window.location.origin,
        title: document.title || window.location.hostname.replace(/^www\./, ""),
        username,
        password,
        preferredCipherId: sameOriginFill?.cipherId ?? null,
      },
    })
    .catch(() => undefined);
}

// --- WebAuthn / Passkeys Bridge (ISOLATED <-> MAIN) & 1Password Slide-3 Prompt ---

function postWebAuthnResponse(payload: SerializedWebAuthnResponse): void {
  // M-EX-7 / L-EX-4: never postMessage("*"). On opaque origins ("null" —
  // sandboxed iframes, file: pages) there is no safe target origin, so the
  // response is dropped and the MAIN-world side falls back natively.
  if (window.location.origin === "null") return;
  const envelope: WebAuthnBridgeResponseEnvelope = {
    channel: WEBAUTHN_BRIDGE_CHANNEL,
    direction: "isolated-to-main",
    payload,
  };
  window.postMessage(envelope, window.location.origin);
}

function createPasskeyGlyphSvg(): SVGSVGElement {
  return createTwotoneSvg("Fingerprint", 16);
}

function createHardwareKeySvg(): SVGSVGElement {
  const svgNS = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(svgNS, "svg");
  svg.setAttribute("width", "15");
  svg.setAttribute("height", "15");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("fill", "none");
  svg.setAttribute("stroke", "currentColor");
  svg.setAttribute("stroke-width", "2");
  svg.setAttribute("stroke-linecap", "round");
  svg.setAttribute("stroke-linejoin", "round");

  const rect = document.createElementNS(svgNS, "rect");
  rect.setAttribute("x", "6");
  rect.setAttribute("y", "8");
  rect.setAttribute("width", "12");
  rect.setAttribute("height", "12");
  rect.setAttribute("rx", "2.5");
  const usb = document.createElementNS(svgNS, "path");
  usb.setAttribute("d", "M9 8V4h6v4");
  const dot = document.createElementNS(svgNS, "circle");
  dot.setAttribute("cx", "12");
  dot.setAttribute("cy", "14");
  dot.setAttribute("r", "1.5");

  svg.appendChild(rect);
  svg.appendChild(usb);
  svg.appendChild(dot);
  return svg;
}

function removePasskeyPrompt(): void {
  overlayRef?.container.querySelector(".ov-pk-card")?.remove();
}

function buildPasskeyCardShell(
  titleText: string,
  rpId: string,
  onFallback: () => void,
  onCancel: () => void,
): { card: HTMLDivElement; body: HTMLDivElement; errBox: HTMLDivElement } {
  const { container } = ensureOverlay();
  removePasskeyPrompt();

  const card = document.createElement("div");
  card.className = "ov-pk-card";
  card.setAttribute("role", "dialog");
  card.setAttribute("aria-label", titleText);

  const head = document.createElement("div");
  head.className = "ov-pk-head";

  const brand = document.createElement("div");
  brand.className = "ov-pk-brand";
  const logo = document.createElement("div");
  logo.className = "ov-pk-logo";
  logo.appendChild(createTwotoneSvg("Fingerprint", 16));
  const titleWrap = document.createElement("div");
  titleWrap.style.minWidth = "0";
  const title = document.createElement("div");
  title.className = "ov-pk-title";
  title.textContent = titleText;
  const subtitle = document.createElement("div");
  subtitle.className = "ov-pk-subtitle";
  subtitle.textContent = L("Không cần mật khẩu · Passkey", "No password needed · Passkey");
  titleWrap.appendChild(title);
  titleWrap.appendChild(subtitle);
  brand.appendChild(logo);
  brand.appendChild(titleWrap);

  const actions = document.createElement("div");
  actions.className = "ov-pk-head-actions";
  const pill = document.createElement("span");
  pill.className = "ov-pk-pill";
  pill.textContent = "WebAuthn";
  const closeBtn = document.createElement("button");
  closeBtn.type = "button";
  closeBtn.className = "ov-pk-icon-btn";
  closeBtn.title = L("Hủy", "Cancel");
  closeBtn.setAttribute("aria-label", L("Hủy", "Cancel"));
  closeBtn.textContent = "×";
  closeBtn.addEventListener("click", onCancel);
  actions.appendChild(pill);
  actions.appendChild(closeBtn);
  head.appendChild(brand);
  head.appendChild(actions);

  const body = document.createElement("div");
  body.style.cssText = "display:flex;flex-direction:column;gap:8px;";

  const errBox = document.createElement("div");
  errBox.className = "ov-pk-err";
  errBox.style.display = "none";

  const footer = document.createElement("div");
  footer.className = "ov-pk-footer";
  const domainEl = document.createElement("span");
  domainEl.className = "ov-pk-domain";
  domainEl.textContent = rpId;
  const fallbackLink = document.createElement("button");
  fallbackLink.type = "button";
  fallbackLink.className = "ov-pk-fallback-link";
  fallbackLink.textContent = L(
    "Hoặc dùng trình duyệt / thiết bị khác",
    "Or use your browser / another device",
  );
  fallbackLink.addEventListener("click", onFallback);
  footer.appendChild(domainEl);
  footer.appendChild(fallbackLink);

  card.appendChild(head);
  card.appendChild(body);
  card.appendChild(errBox);
  card.appendChild(footer);
  container.appendChild(card);

  return { card, body, errBox };
}

/**
 * H-EX-1 for Passkeys: when the vault is locked, the passkey card shows
 * the same trusted inline-unlock frame (PIN/master fields only inside
 * the extension-origin iframe). After unlock it re-prepares once and
 * re-renders. Returns a stop function for flow cancellation.
 */
function appendPasskeyInlineUnlock<T>(
  body: HTMLDivElement,
  ctx: { hasAccount: boolean; email: string | null },
  rePrepare: () => Promise<BgResponse<T> | null>,
  isUnlocked: (prep: T) => boolean,
  onUnlocked: (prep: T) => void,
  onGiveUp: () => void,
): () => void {
  let stopped = false;
  const stop = () => {
    stopped = true;
  };
  const panel = buildInlineUnlockPanel(
    {
      hasAccount: ctx.hasAccount,
      email: ctx.email,
      unlocked: false,
      disabled: false,
      pinAvailableNow: false,
      pinLength: 6,
      pinRemainingAttempts: 0,
      pinMaxAttempts: 5,
      fieldKind: "login",
      matches: [],
      totpMatches: [],
      cards: [],
      identities: [],
      suggestedPassword: null,
      autoCopyGeneratedPassword: false,
      autoCopyTotp: false,
      language: uiLang,
    },
    {
      compact: true,
      onUnlocked: () => {
        void (async () => {
          const next = await rePrepare().catch(() => null);
          if (stopped) return;
          if (next?.ok && isUnlocked(next.data)) {
            onUnlocked(next.data);
          } else {
            onGiveUp();
          }
        })();
      },
      onClose: () => {
        if (!stopped) onGiveUp();
      },
    },
  );
  body.appendChild(panel);
  return stop;
}

async function handleWebAuthnCreate(req: SerializedCreateRequest): Promise<void> {
  if (!contentScriptAlive()) {
    postWebAuthnResponse({ requestId: req.requestId, action: "fallback" });
    return;
  }
  const prepareRes = (await runtimeGuard.sendMessage({
      type: "PASSKEY_PREPARE_CREATE",
      origin: req.origin,
      rpId: req.rpId,
      userName: req.userName,
      userDisplayName: req.userDisplayName,
      excludeCredentialIds: req.excludeCredentialIds,
    })
    .catch(() => null)) as BgResponse<PasskeyPrepareCreateResponse> | null;

  if (
    !prepareRes?.ok ||
    !prepareRes.data.enabled ||
    !prepareRes.data.validOrigin ||
    !prepareRes.data.hasAccount
  ) {
    postWebAuthnResponse({ requestId: req.requestId, action: "fallback" });
    return;
  }

  let settled = false;
  let stopUnlockPoll: (() => void) | null = null;
  const finish = (response: SerializedWebAuthnResponse) => {
    if (settled) return;
    settled = true;
    stopUnlockPoll?.();
    if (activeModalPasskey?.requestId === req.requestId) {
      activeModalPasskey = null;
    }
    removePasskeyPrompt();
    postWebAuthnResponse(response);
  };
  // A new modal supersedes any previous one so its promise settles too.
  if (activeModalPasskey && activeModalPasskey.requestId !== req.requestId) {
    activeModalPasskey.cancel();
  }
  activeModalPasskey = {
    requestId: req.requestId,
    cancel: () => finish({ requestId: req.requestId, action: "cancel", reason: "Aborted" }),
  };

  const renderState = (prep: PasskeyPrepareCreateResponse) => {
    const { body, errBox } = buildPasskeyCardShell(
      L("Lưu Passkey", "Save passkey"),
      req.rpId,
      () => finish({ requestId: req.requestId, action: "fallback" }),
      () => finish({ requestId: req.requestId, action: "cancel", reason: "Người dùng đã hủy" }),
    );

    if (!prep.unlocked) {
      // H-EX-1: unlock happens in the trusted inline frame, never in page DOM.
      stopUnlockPoll = appendPasskeyInlineUnlock(
        body,
        prep,
        () =>
          runtimeGuard.sendMessage({
              type: "PASSKEY_PREPARE_CREATE",
              origin: req.origin,
              rpId: req.rpId,
              userName: req.userName,
              userDisplayName: req.userDisplayName,
              excludeCredentialIds: req.excludeCredentialIds,
            })
            .catch(() => null) as Promise<BgResponse<PasskeyPrepareCreateResponse> | null>,
        (next) => next.unlocked,
        (next) => {
          showToast(L("Đã mở khóa OpenVault", "OpenVault unlocked"));
          renderState(next);
        },
        () => finish({ requestId: req.requestId, action: "fallback" }),
      );
      return;
    }

    if (prep.alreadyExcluded) {
      const warn = document.createElement("div");
      warn.className = "ov-pk-warn";
      warn.textContent = L(
        "Trang web báo đã có Passkey tương tự trong OpenVault. Bạn vẫn có thể lưu Passkey mới hoặc chuyển sang thiết bị khác.",
        "The site reports a similar passkey already exists in OpenVault. You can still save a new one or use another device.",
      );
      body.appendChild(warn);
    }

    let selectedTargetId: string | null =
      prep.recommendedCipherId ?? prep.existingCiphers[0]?.id ?? "__new__";

    if (prep.existingCiphers.length > 0) {
      const select = document.createElement("select");
      select.className = "ov-pk-target-select";
      select.setAttribute("aria-label", L("Chọn tài khoản để cập nhật Passkey", "Choose an account to update with this passkey"));

      for (const cand of prep.existingCiphers) {
        const opt = document.createElement("option");
        opt.value = cand.id;
        opt.textContent = `${L("Cập nhật", "Update")}: ${cand.name}${cand.username ? ` (${cand.username})` : ""}`;
        select.appendChild(opt);
      }
      const newOpt = document.createElement("option");
      newOpt.value = "__new__";
      newOpt.textContent = `+ ${L("Tạo mục mới cho", "Create a new item for")} ${req.rpName || req.rpId}`;
      select.appendChild(newOpt);

      select.value = selectedTargetId ?? "__new__";
      select.addEventListener("change", () => {
        selectedTargetId = select.value;
      });
      body.appendChild(select);
    }

    const row = document.createElement("div");
    row.className = "ov-pk-row";

    const siteIcon = document.createElement("div");
    siteIcon.className = "ov-pk-site-icon";
    siteIcon.textContent = (req.rpName.trim()[0] || req.rpId[0] || "P").toUpperCase();

    const meta = document.createElement("div");
    meta.className = "ov-pk-meta";
    const rpEl = document.createElement("div");
    rpEl.className = "ov-pk-rp";
    rpEl.textContent = req.rpName || req.rpId;
    const userEl = document.createElement("div");
    userEl.className = "ov-pk-user";
    userEl.textContent = req.userName || req.userDisplayName || req.rpId;
    meta.appendChild(rpEl);
    meta.appendChild(userEl);

    const saveBtn = document.createElement("button");
    saveBtn.type = "button";
    saveBtn.className = "ov-pk-btn ov-pk-btn-block";
    saveBtn.appendChild(createTwotoneSvg("ShieldCheck", 15));
    const btnText = document.createElement("span");
    btnText.textContent = L("Lưu Passkey", "Save passkey");
    saveBtn.appendChild(btnText);

    saveBtn.addEventListener("click", () => {
      saveBtn.disabled = true;
      btnText.textContent = L("Đang tạo...", "Creating...");
      errBox.style.display = "none";

      void (async () => {
        const execRes = (await runtimeGuard.sendMessage({
            type: "PASSKEY_EXECUTE_CREATE",
            origin: req.origin,
            rpId: req.rpId,
            rpName: req.rpName,
            challengeB64Url: req.challengeB64Url,
            userIdB64Url: req.userIdB64Url,
            userName: req.userName,
            userDisplayName: req.userDisplayName,
            discoverable: req.discoverable,
            crossOrigin: window.top !== window.self,
            targetCipherId: selectedTargetId === "__new__" ? null : selectedTargetId,
          })
          .catch(() => null)) as BgResponse<SerializedCreateResponseData> | null;

        if (execRes?.ok) {
          showToast(L(`Đã lưu Passkey cho ${req.rpName || req.rpId}`, `Passkey saved for ${req.rpName || req.rpId}`));
          finish({
            requestId: req.requestId,
            action: "ok",
            kind: "create",
            data: execRes.data,
          });
          return;
        }
        saveBtn.disabled = false;
        btnText.textContent = L("Lưu Passkey", "Save passkey");
        errBox.textContent =
          execRes?.error || L("Không thể tạo Passkey.", "Could not create the passkey.");
        errBox.style.display = "block";
      })();
    });

    row.appendChild(siteIcon);
    row.appendChild(meta);
    const finger = document.createElement("span");
    finger.className = "ov-pk-finger";
    finger.appendChild(createTwotoneSvg("Fingerprint", 18));
    row.appendChild(finger);
    body.appendChild(row);
    body.appendChild(saveBtn);
  };

  renderState(prepareRes.data);
}

async function handleWebAuthnGet(req: SerializedGetRequest): Promise<void> {
  if (!contentScriptAlive()) {
    postWebAuthnResponse({ requestId: req.requestId, action: "fallback" });
    return;
  }
  const prepareRes = (await runtimeGuard.sendMessage({
      type: "PASSKEY_PREPARE_GET",
      origin: req.origin,
      rpId: req.rpId,
      allowCredentialIds: req.allowCredentialIds,
    })
    .catch(() => null)) as BgResponse<PasskeyPrepareGetResponse> | null;

  if (
    !prepareRes?.ok ||
    !prepareRes.data.enabled ||
    !prepareRes.data.validOrigin ||
    !prepareRes.data.hasAccount
  ) {
    postWebAuthnResponse({ requestId: req.requestId, action: "fallback" });
    return;
  }

  if (req.mediation === "conditional") {
    const shouldHold =
      Boolean(prepareRes.data.defaultBrowserPasswordManager) ||
      !prepareRes.data.unlocked ||
      prepareRes.data.matches.length > 0;
    if (!shouldHold) {
      postWebAuthnResponse({ requestId: req.requestId, action: "fallback" });
      return;
    }
    if (pendingConditionalPasskey && pendingConditionalPasskey.req.requestId !== req.requestId) {
      postWebAuthnResponse({
        requestId: pendingConditionalPasskey.req.requestId,
        action: "cancel",
        reason: "Superseded",
      });
    }
    pendingConditionalPasskey = { req, prep: prepareRes.data };
    return;
  }

  // Zero interruption when vault is already unlocked and no passkey matches this RP ID
  if (prepareRes.data.unlocked && prepareRes.data.matches.length === 0) {
    postWebAuthnResponse({ requestId: req.requestId, action: "fallback" });
    return;
  }

  let settled = false;
  let stopUnlockPoll: (() => void) | null = null;
  const finish = (response: SerializedWebAuthnResponse) => {
    if (settled) return;
    settled = true;
    stopUnlockPoll?.();
    if (activeModalPasskey?.requestId === req.requestId) {
      activeModalPasskey = null;
    }
    removePasskeyPrompt();
    postWebAuthnResponse(response);
  };
  if (activeModalPasskey && activeModalPasskey.requestId !== req.requestId) {
    activeModalPasskey.cancel();
  }
  activeModalPasskey = {
    requestId: req.requestId,
    cancel: () => finish({ requestId: req.requestId, action: "cancel", reason: "Aborted" }),
  };

  const renderState = (prep: PasskeyPrepareGetResponse) => {
    if (prep.unlocked && prep.matches.length === 0) {
      finish({ requestId: req.requestId, action: "fallback" });
      return;
    }

    const { body, errBox } = buildPasskeyCardShell(
      L("Đăng nhập bằng Passkey", "Sign in with a passkey"),
      req.rpId,
      () => finish({ requestId: req.requestId, action: "fallback" }),
      () => finish({ requestId: req.requestId, action: "cancel", reason: "Người dùng đã hủy" }),
    );

    if (!prep.unlocked) {
      // H-EX-1: unlock happens in the trusted inline frame, never in page DOM.
      stopUnlockPoll = appendPasskeyInlineUnlock(
        body,
        prep,
        () =>
          runtimeGuard.sendMessage({
              type: "PASSKEY_PREPARE_GET",
              origin: req.origin,
              rpId: req.rpId,
              allowCredentialIds: req.allowCredentialIds,
            })
            .catch(() => null) as Promise<BgResponse<PasskeyPrepareGetResponse> | null>,
        (next) => next.unlocked && next.matches.length > 0,
        (next) => {
          showToast(L("Đã mở khóa OpenVault", "OpenVault unlocked"));
          renderState(next);
        },
        () => finish({ requestId: req.requestId, action: "fallback" }),
      );
      return;
    }

    const list = document.createElement("div");
    list.className = "ov-pk-list";

    for (const match of prep.matches) {
      const row = document.createElement("div");
      row.className = "ov-pk-row";

      const siteIcon = document.createElement("div");
      siteIcon.className = "ov-pk-site-icon";
      siteIcon.textContent = (match.cipherName.trim()[0] || match.rpId[0] || "P").toUpperCase();

      const meta = document.createElement("div");
      meta.className = "ov-pk-meta";
      const rpEl = document.createElement("div");
      rpEl.className = "ov-pk-rp";
      rpEl.textContent = match.userName || match.userDisplayName || match.rpId;
      const userEl = document.createElement("div");
      userEl.className = "ov-pk-user";
      userEl.textContent = `${match.cipherName || match.rpName || match.rpId} · ${match.rpId}`;
      meta.appendChild(rpEl);
      meta.appendChild(userEl);
      const finger = document.createElement("span");
      finger.className = "ov-pk-finger";
      finger.appendChild(createTwotoneSvg("Fingerprint", 18));

      const signInBtn = document.createElement("button");
      signInBtn.type = "button";
      signInBtn.className = "ov-pk-btn ov-pk-btn-block";
      signInBtn.appendChild(createTwotoneSvg("ShieldCheck", 15));
      const btnText = document.createElement("span");
      btnText.textContent = L("Xác thực & đăng nhập ngay", "Verify & sign in");
      signInBtn.appendChild(btnText);

      signInBtn.addEventListener("click", () => {
        signInBtn.disabled = true;
        btnText.textContent = L("Đang xác thực...", "Verifying...");
        errBox.style.display = "none";

        void (async () => {
          const execRes = (await runtimeGuard.sendMessage({
              type: "PASSKEY_EXECUTE_GET",
              origin: req.origin,
              rpId: req.rpId,
              challengeB64Url: req.challengeB64Url,
              cipherId: match.cipherId,
              credentialId: match.credentialId,
              crossOrigin: window.top !== window.self,
            })
            .catch(() => null)) as BgResponse<SerializedGetResponseData> | null;

          if (execRes?.ok) {
            showToast(L(`Đã xác thực Passkey cho ${match.cipherName || match.rpId}`, `Passkey verified for ${match.cipherName || match.rpId}`));
            finish({
              requestId: req.requestId,
              action: "ok",
              kind: "get",
              data: execRes.data,
            });
            return;
          }
          signInBtn.disabled = false;
          btnText.textContent = L("Xác thực & đăng nhập ngay", "Verify & sign in");
          errBox.textContent =
            execRes?.error ||
            L("Không thể ký xác thực Passkey.", "Could not sign the Passkey assertion.");
          errBox.style.display = "block";
        })();
      });

      row.appendChild(siteIcon);
      row.appendChild(meta);
      row.appendChild(finger);
      const block = document.createElement("div");
      block.style.cssText = "display:flex;flex-direction:column;gap:8px;";
      block.appendChild(row);
      block.appendChild(signInBtn);
      list.appendChild(block);
    }

    body.appendChild(list);
  };

  renderState(prepareRes.data);
}

// Register WebAuthn bridge synchronously at document_start before page scripts run
window.addEventListener("message", (event: MessageEvent) => {
  if (contextInvalidated || event.source !== window) return;
  // M-EX-7: only accept bridge messages from our own origin. Opaque origins
  // ("null") are dropped entirely, and the claimed request origin must match
  // this page — otherwise a page could forge an `{kind:"abort"}` to cancel a
  // real flow or trigger a prompt for another site.
  if (window.location.origin === "null" || event.origin !== window.location.origin) return;
  const msg = event.data as Partial<WebAuthnBridgeRequestEnvelope> | null | undefined;
  if (
    !msg ||
    msg.channel !== WEBAUTHN_BRIDGE_CHANNEL ||
    msg.direction !== "main-to-isolated" ||
    !msg.payload
  ) {
    return;
  }
  const req = msg.payload as SerializedWebAuthnRequest;
  // Strict requestId: only IDs the MAIN-world script generated (ov-pk-c-… /
  // ov-pk-g-…) are honored; anything else is dropped.
  if (typeof req.requestId !== "string" || !/^ov-pk-[cg]-/.test(req.requestId)) return;
  if (req.kind !== "abort" && req.origin !== window.location.origin) return;
  if (req.kind === "create") {
    void handleWebAuthnCreate(req);
  } else if (req.kind === "get") {
    void handleWebAuthnGet(req);
  } else if (req.kind === "abort") {
    if (pendingConditionalPasskey?.req.requestId === req.requestId) {
      pendingConditionalPasskey = null;
    }
    if (activeModalPasskey?.requestId === req.requestId) {
      activeModalPasskey.cancel();
    }
  }
});

// --- Initialization & Listeners ---

function initDomAutofillObservers(): void {
  if (!contentScriptAlive()) return;
  bindCandidateInputs();
  if (document.documentElement && !domObserver) {
    domObserver = new MutationObserver(() => {
      if (!contentScriptAlive()) return;
      queueValidateActiveInput();
      scheduleScan();
    });
    domObserver.observe(document.documentElement, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: [
        "class",
        "style",
        "hidden",
        "aria-hidden",
        "disabled",
        "readonly",
        "type",
        "autocomplete",
      ],
    });
    validateTimer = window.setInterval(() => {
      // This also detects an extension reload promptly: runtime.id
      // disappears in the orphaned script, triggering full shutdown.
      if (!contentScriptAlive()) return;
      handlePossibleRouteChange();
      validateActiveInput();
    }, 300);
  }
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", initDomAutofillObservers, { once: true });
} else {
  initDomAutofillObservers();
}

document.addEventListener(
  "focusin",
  (event) => {
    if (!contentScriptAlive()) return;
    const rawTarget = event.composedPath()[0] ?? event.target;
    if (!(rawTarget instanceof HTMLInputElement)) {
      if (!overlayRef || !event.composedPath().includes(overlayRef.host)) {
        window.setTimeout(validateActiveInput, 0);
      }
      return;
    }
    if (!isVisibleInput(rawTarget) || detectFieldKind(rawTarget) === null) return;
    if (!rawTarget.hasAttribute(HOST_ATTR)) {
      attachInputListeners(rawTarget);
      void handleInputFocus(rawTarget);
    }
  },
  true,
);

const repositionActiveOverlay = () => {
  if (!contentScriptAlive() || !validateActiveInput()) return;
  if (activeInput && overlayRef) {
    const trigger = overlayRef.container.querySelector<HTMLButtonElement>(".ov-inline-trigger");
    if (trigger) positionTriggerForInput(trigger, activeInput);
    if (dropdownOpen) hideDropdown();
  }
};
window.addEventListener("popstate", handlePossibleRouteChange);
window.addEventListener("hashchange", handlePossibleRouteChange);
window.addEventListener("pagehide", () => cleanupInlineUi(true, true));
document.addEventListener("visibilitychange", () => {
  if (!contentScriptAlive()) return;
  if (document.visibilityState !== "visible") cleanupInlineUi();
  else scheduleScan();
});

window.addEventListener("scroll", repositionActiveOverlay, true);
window.addEventListener("resize", repositionActiveOverlay);

document.addEventListener(
  "submit",
  (event) => {
    if (!contentScriptAlive()) return;
    if (event.target instanceof HTMLFormElement) {
      captureFormSubmission(event.target);
      for (const delay of [0, 150, 500, 1200]) {
        window.setTimeout(() => {
          handlePossibleRouteChange();
          validateActiveInput();
        }, delay);
      }
    }
  },
  true,
);

document.addEventListener(
  "pointerdown",
  (event) => {
    if (contextInvalidated || !dropdownOpen) return;
    const path = event.composedPath();
    if (overlayRef && path.includes(overlayRef.host)) {
      interactingWithOverlay = true;
      return;
    }
    if (activeInput && path.includes(activeInput)) return;
    interactingWithOverlay = false;
    hideDropdown();
    if (getDeepActiveElement() !== activeInput) {
      hideTrigger();
    }
  },
  true,
);

document.addEventListener("keydown", (event) => {
  if (contextInvalidated) return;
  if (event.key === "Escape") {
    hideDropdown();
  }
});

runtimeGuard.addRuntimeMessageListener((rawMessage, _sender, sendResponse) => {
  const message = rawMessage as {
    type?: string;
    username?: string;
    password?: string;
    itemName?: string;
    copiedTotpCode?: unknown;
    card?: CardAutofillCandidate;
    identity?: IdentityAutofillCandidate;
    host?: string;
    pending?: PendingSaveCredential;
    message?: string;
    text?: string;
  } | null;
  void (async () => {
    if (!contentScriptAlive()) return;
    if (message?.type === "OV_FILL_CREDENTIALS") {
      if (message.username) {
        lastFilledCredential = {
          origin: window.location.origin,
          username: String(message.username),
        };
      }
      const ok = fillLoginFields(message.username ?? "", message.password ?? "", activeInput);
      if (ok && message.itemName) {
        if (typeof message.copiedTotpCode === "string" && message.copiedTotpCode) {
          showToast(
            `Đã điền ${message.itemName} · Đã sao chép mã 2FA (${formatTotpCode(message.copiedTotpCode)})`,
          );
        } else {
          showToast(`Đã điền ${message.itemName}`);
        }
      }
      sendResponse({ ok });
      return;
    }

    if (message?.type === "OV_FILL_CARD" && message.card) {
      const card = message.card as CardAutofillCandidate;
      const ok = fillCardFields(card, activeInput);
      if (ok) showToast(L(`Đã điền thẻ ${card.name}`, `Card ${card.name} filled`));
      sendResponse({ ok });
      return;
    }

    if (message?.type === "OV_FILL_IDENTITY" && message.identity) {
      const identity = message.identity as IdentityAutofillCandidate;
      const ok = fillIdentityFields(identity, activeInput);
      if (ok) showToast(`Đã điền danh tính ${identity.name}`);
      sendResponse({ ok });
      return;
    }

    if (message?.type === "OV_BASIC_AUTH_CONFIRM_REQUEST" && typeof message.host === "string") {
      showBasicAuthConfirmBanner(message.host);
      sendResponse({ ok: true });
      return;
    }

    if (message?.type === "OV_SHOW_SAVE_BANNER" && message.pending) {
      showSaveBanner(message.pending as PendingSaveCredential);
      sendResponse({ ok: true });
      return;
    }

    if (message?.type === "OV_SHOW_TOAST" && typeof message.message === "string") {
      showToast(message.message);
      sendResponse({ ok: true });
      return;
    }

    if (message?.type === "OV_COPY_AND_TOAST" && typeof message.text === "string") {
      try {
        await navigator.clipboard.writeText(message.text);
        showToast(message.message ?? "Đã sao chép");
      } catch {
        showToast("Không thể truy cập clipboard trên trang này");
      }
      sendResponse({ ok: true });
      return;
    }

    sendResponse({ ok: false });
  })();
  return true;
});
