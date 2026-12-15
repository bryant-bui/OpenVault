# Kế Hoạch Kiến Trúc & Lộ Trình Chuyển Đổi OpenVault Sang Flutter (Android · iOS · Desktop · Extension · Backend)

> **Đã đối chiếu mã nguồn thực tế tại:** `D:\Antigravity\Open Vault` (`package.json`, `AGENTS.md`, `spec/crypto-spec.md`, `backend/src/{index,routes/vault,routes/safe,routes/identity,schemas/bitwarden}.ts`, `packages/crypto-core/src/{types,vault}.ts`, `extension/package.json`, `android/app/src/main/AndroidManifest.xml`, `OnePassComponents.kt`, `LiquidGlass.kt`) và **151 màn hình + Design System** trên Stitch (`Open Vault UI`, `projects/1073151830652562855`, cập nhật `2026-12-13`: **130 Mobile + 21 Extension** sau khi bỏ bản trùng Extension Vault+ Light cũ).

---

## Mục Tiêu Tổng Thể

Tái cấu trúc **OpenVault** thành một hệ sinh thái quản lý mật khẩu **Zero-Knowledge** thống nhất, bảo trì 1 lần ăn đa nền tảng:

1. **1 Codebase App Đa Nền Tảng bằng Flutter (`apps/openvault_app/`):** chạy trên **Android**, **iOS**, và sẵn sàng mở rộng **Desktop (Windows, macOS, Linux)** với giao diện thích ứng theo kích thước màn hình (Mobile Floating Liquid Glass Dock → Foldable/Tablet 2-Pane → Desktop 3-Pane + Global Quick Access).
2. **Bảo toàn 100% nền tảng bảo mật đã được kiểm toán:** giữ nguyên chuẩn `spec/crypto-spec.md` & `spec/test-vectors.json` (Argon2id + random `kdf_salt`, raw HKDF-Expand, Type 2 / Type 7 AAD CipherString, P-256 Passkey, Vault+ SafeKey Passphrase + Verifier §9.6, `OVSF v1` & `OVBK v1`), giữ Backend Cloudflare Workers/D1/R2 (`cf` CLI + Hono + Zod), giữ Chrome Extension MV3 (React + TS), và **tái sử dụng thẳng các Kotlin Native Services** (`VaultAutofillService`, `VaultCredentialProviderService`, `ClipboardClearReceiver`) cho Android host của Flutter.
3. **Đồng bộ 100% thiết kế Hybrid Stitch + Figma/Codebase:** dựng 1:1 theo **151 màn hình Stitch** (130 mobile `390×884` + 21 extension), **ghi đè thanh điều hướng dưới + nút `+` bằng phiên bản chuẩn Figma đang có sẵn trong codebase** (`OpenVaultFloatingPillNavBar` + `AddItemsRadialMenuOverlay` + shader `LiquidGlass.kt`), bỏ nhãn `Pro`, song ngữ **Việt / Anh** (`Trang chủ · Vault+ · Kho` / `Home · Vault+ · Items`), chuẩn icon **Google Material Symbols Outlined** (`FILL 0/1`) và bộ 3 font (`Wix Madefor Display`, `Instrument Sans`, `Red Hat Mono`). **Wave 1 tập trung hoàn thiện Light Mode** (tạm hold Dark Mode chờ chốt bảng màu, nhưng giữ kiến trúc token sạch để bật Dark Mode bất cứ lúc nào).
4. **Hoàn thiện trọn bộ nâng cấp lớn (`AGENTS.md` Mục 5) + xử lý dứt điểm các audit follow-up còn mở trong `spec/crypto-spec.md`:**
   - Bỏ hoàn toàn mã PIN trên app di động (Main Vault & Vault+ dùng Master Password / Passphrase + Sinh trắc học + Server-Verified Verifier §9.6 + Fetch-on-demand §9.5).
   - Tích hợp **Watchtower `2fa.directory` + `passkeys.directory`** (zero-knowledge client-side matching) + HIBP k-anonymity.
   - Quét QR TOTP → **Liên kết trực tiếp vào tài khoản đã có sẵn** (Stitch màn #56).
   - Chuẩn hóa **15+ loại mục lưu trữ** (kèm thẻ 3D Depth) nhưng vẫn **giữ tương thích Bitwarden + ẩn metadata phân loại nhạy cảm** bằng trường mã hóa `_ov_kind`.
   - Áp dụng thống nhất **EFF Large Wordlist (7,776 từ)** (§10.2) trên cả Mobile/Desktop và Extension.

---

## Các Quyết Định Đã Chốt (Locked Decisions — Cập nhật 2026-12-13)

> [!TIP]
> Toàn bộ 13 quyết định kiến trúc, giao diện & phạm vi dưới đây đã được bạn xác nhận — sẵn sàng triển khai ngay khi mở lại workspace `D:\Antigravity\Open Vault` sau khi reset quota:
>
> 1. **Lõi Mã Hóa Dùng Chung:** **CHỐT Phương án A — Rust Shared Core (`crates/openvault-core/`) qua `flutter_rust_bridge` v2** (xóa sạch khóa RAM `zeroize`, SIMD Argon2id/AES-256, chia sẻ trực tiếp cho Android/iOS/Desktop & native extensions).
> 2. **Chính Sách Mã PIN:**
>    - **Mobile App (Flutter — Android & sau này iOS):** **Bỏ hoàn toàn 100% mã PIN** (cả Main Vault lẫn Vault+, chỉ dùng Master Password / Passphrase + Sinh trắc học).
>    - **Chrome Extension (`extension/`):** **Giữ nguyên mở khóa mã PIN tùy chọn** (khớp Stitch, dùng Argon2id v2 theo `spec §10.1`). Giữ kiến trúc **React + TypeScript MV3** cho Extension (không dùng Flutter Web để đảm bảo bật popup <100ms, inject autofill trực tiếp vào trang web và tuân thủ CSP Chrome Web Store).
> 3. **Phạm Vi & Thứ Tự Triển Khai (Wave 1 vs. Wave 2):**
>    - **Wave 1 (Ưu tiên hiện tại):** Phase 0 (Audit Design System Stitch + Figma) → Phase 1 (Backend v2) → Phase 2 (Rust Core + Design Tokens) → Phase 3–5 (**Flutter dựng sẵn nền móng sạch đa nền tảng, chạy thật hoàn chỉnh trên Android** kèm tái sử dụng & nâng cấp Kotlin Autofill/Passkey/`FLAG_SECURE`) → Phase 6 (**Chrome Extension v2** — 21 màn hình Stitch).
>    - **Wave 2 (Chưa vội — làm sau khi Wave 1 ổn định):** iOS build qua **GitHub Actions (macOS runner)** + Swift `AutoFillExtension`, Desktop (**Windows / macOS / Linux** + Global Quick Access + Native Messaging), kích hoạt **Dark Mode** sau khi chốt bảng màu, và dọn bỏ thư mục `android/` Compose cũ.
> 4. **Build iOS/macOS:** Chưa cần máy Mac ở hiện tại; khi sang Wave 2 sẽ cấu hình **GitHub Actions macOS runner** để build & kiểm thử tự động.
> 5. **Kiểm Tra Lộ Mật Khẩu (HIBP Breach Check):** **Đi qua Cloudflare Worker Privacy Proxy** (`GET /api/watchtower/pwned-range/:prefix5`) — client chỉ gửi **5 ký tự đầu của mã băm SHA-1** (k-anonymity, không bao giờ gửi mật khẩu), còn Worker đóng vai trò lá chắn **ẩn hoàn toàn địa chỉ IP người dùng** trước HIBP và cache kết quả ở Edge.
> 6. **Chuẩn Mã Hóa CipherString (Bảo Mật Tối Đa & Tương Thích Ngược):** Giữ **Type 2** làm mặc định khi chuyển tiếp để không làm hỏng dữ liệu hiện có / tương thích Bitwarden; đồng thời mở sẵn `backend/src/schemas/bitwarden.ts` chấp nhận cả **Type 7 AAD-bound (`spec §6.1`)** (chống tráo đổi trường giữa các mục) và triển khai sẵn trong cả Rust Core + `packages/crypto-core` để bật mặc định ngay khi cả Flutter Android và Extension v2 đều phát hành xong!
> 7. **Ưu Tiên Cao — Sửa Triệt Để Autofill Android & Passkey (Android + Chrome Extension):** Viết lại bộ phân loại Autofill thông minh (chặn gợi ý nhầm trên ô văn bản thường, bắt chuẩn ô đăng nhập/mật khẩu + chống tên miền giả mạo Anti-Phishing) và **đại tu toàn bộ luồng Passkey WebAuthn/FIDO2** trên cả Android lẫn Chrome Extension (chi tiết nguyên nhân gốc ở Mục 3.6).
> 8. **Thanh Điều Hướng Dưới & Nút `+` (Mobile):** Sử dụng **phiên bản chuẩn Figma đang có sẵn trong codebase** (`OpenVaultFloatingPillNavBar` + `AddItemsRadialMenuOverlay` + shader `OnePassGlassSurface` trong `OnePassComponents.kt` / `LiquidGlass.kt`) để port 1:1 sang Flutter, **ghi đè lên thanh điều hướng của Stitch** trên toàn bộ màn Mobile (bao gồm cả màn *Trạng Thái Trống*).
> 9. **Nhãn Tab, Ngôn Ngữ & Xóa Nhãn `Pro` (Wave 1):**
>    - Bộ 3 tab đồng bộ: **`Trang chủ · Vault+ · Kho`** (Tiếng Việt) và **`Home · Vault+ · Items`** (Tiếng Anh).
>    - Phạm vi ngôn ngữ Wave 1 chỉ làm **2 ngôn ngữ Tiếng Việt & Tiếng Anh** (ẩn các ngôn ngữ khác trên UI).
>    - **Xóa bỏ hoàn toàn nhãn/badge `Pro`** trên tất cả màn hình (OpenVault 100% miễn phí / mã nguồn mở).
> 10. **Dark Mode — Tạm Hold Ở Wave 1:** Tạm thời chỉ triển khai **Light Mode** cho tới khi bạn chốt xong bảng màu tối phù hợp. Toàn bộ màu sắc vẫn đi qua hệ thống `OpenVaultThemeTokens` / CSS variables (tuyệt đối không hard-code hex) để khi có bảng màu Dark chỉ cần điền 1 file là toàn bộ app tự ăn Dark Mode.
> 11. **Extension Vault+ & Kích Thước Chuẩn:** Dùng bản **`Extension · Thêm Tài Liệu Vault+ (Tối Ưu)`** làm bản chính (bản Light trùng đã xóa trên Stitch). Chốt kích thước Popup chuẩn **`760 × 580 px`** (tự động co về 1 cột responsive khi mở Chrome Side Panel — không cần vẽ bộ màn riêng).
> 12. **Khóa Khôi Phục Duy Nhất (Unified Emergency Kit — Phương Án A) & Các Hạng Mục Mới Từ Stitch (+25 màn):**
>     - **1 Bộ Khóa Cứu Hộ Duy Nhất (`OVRK-...` 32 ký tự):** Gộp thành **đúng 1 mã khôi phục duy nhất** cho cả tài khoản (khôi phục được cả Kho chính lẫn két sắt Vault+) → người dùng chỉ cần cất đúng 1 mã, không bị nhầm giữa 2 khóa riêng, đồng thời dùng trọn vẹn màn hình *Quên Mật Khẩu Chính* trên Stitch. Backend bổ sung `recovery_encrypted_key` + `POST /api/accounts/recover` (zero-knowledge).
>     - **Phát hiện & Giải quyết Xung đột Đồng bộ (`409 Conflict`):** Backend kiểm tra version mục sửa đổi để app hiển thị màn hình so sánh 2 thiết bị (*Áp dụng bản đã chọn* hoặc *Giữ cả hai thành 2 mục riêng*).
>     - **Cảnh báo Tên miền Giả mạo (Anti-Phishing):** So khớp phát hiện tên miền nhái (như `githuh-login.com` vs `github.com`) trên cả Android Autofill & Extension.
>     - **Tiện ích Hệ thống & Trải nghiệm Mới:** Hộp lưu mật khẩu nhanh có chọn thư mục + danh sách *"Không bao giờ lưu"*, thông báo đếm ngược tự xóa Clipboard, nền động **Sóng hạt 3D / Lưới chấm tương tác** (bật/tắt trong Cài đặt), **6 màu nhấn + 3 biểu tượng ứng dụng** (Android `activity-alias`), **ngăn kéo Tạo mật khẩu trượt phải** trên Extension (4 chế độ), và **Hệ thống Tour hướng dẫn tương tác** (9 Mobile + 4 Vault+ + 3 Extension).
> 13. **Triển Khai Trước Theo Stitch + Nav Bar Codebase, Tinh Chỉnh Figma Bổ Sung Sau:** Wave 1 dựng 100% theo **151 màn Stitch** + **Nav Bar & Liquid Glass shader chuẩn Figma đang có sẵn trong codebase** (`OpenVaultFloatingPillNavBar` + `LiquidGlass.kt`), **không cần chờ làm xong Figma mới code**. Vì toàn bộ màu sắc, bo góc, nút/thẻ, hiệu ứng và hình minh họa Onboarding đều được tách thành biến/component/asset dùng chung một chỗ, mọi chỉnh sửa Figma sau này (hình minh họa Onboarding, tinh chỉnh Liquid Glass, bảng màu Dark Mode) chỉ cần cập nhật một lần là tự động áp dụng cho toàn bộ app.

> [!IMPORTANT]
> **Sẵn sàng bàn giao sang hội thoại mới:** Tài liệu này đã được lưu tại `docs/flutter-migration-plan.md` và toàn bộ 13 quyết định đã chốt cũng đã được đồng bộ vào `AGENTS.md` Mục 5. Chỉ cần mở workspace Antigravity tại **`D:\Antigravity\Open Vault`** (nhánh `wip/ui-overhaul`) và bắt đầu Phase 0.

---

## 1. Kiến Trúc Tổng Thể: Hiện Tại vs. Đích Đến

```mermaid
flowchart TD
    subgraph Design["Nguồn Thiết Kế (Hybrid Figma/Codebase Overrides Stitch)"]
        Figma["Figma + Codebase Nav Bar (Ưu tiên cao nhất)\nFloating Pill Nav Bar & nút '+' · Liquid Glass Shader · Onboarding SVG"]
        Stitch["Stitch (151 màn hình)\n130 Mobile + 21 Extension · Layout · Flow · Tour · 3D Depth"]
    end

    subgraph Tokens["Single Token Pipeline"]
        DesignTokens["packages/design-tokens/tokens.json\nColors Light/Dark · 3 Fonts · Spacing · Radius · Motion"]
    end

    subgraph Clients["Tầng Ứng Dụng (Zero-Knowledge Clients)"]
        Flutter["Flutter App (apps/openvault_app)\nAndroid · iOS · Windows · macOS · Linux\nImpeller Liquid Glass Shader + Material Symbols Outlined"]
        Ext["Chrome Extension (extension/)\nReact 19 + TS + Tailwind v4 + MV3 (760x580 & Side Panel)"]
    end

    subgraph Native["Native Platform Services (Pigeon / App Group / Native Messaging)"]
        AndNative["Android Kotlin (Tái sử dụng từ android/)\nVaultAutofillService · VaultCredentialProviderService\nClipboardClearReceiver · BiometricPrompt · FLAG_SECURE"]
        IosNative["iOS Swift Extension (Viết mới gọn nhẹ)\nASCredentialProviderViewController\nApp Group SQLCipher + Keychain Access Group"]
        DeskNative["Desktop Native Layer (Wave 2)\nSystem Tray · Global Quick Access Hotkey\nOS Keychain · Chrome Native Messaging Host"]
    end

    subgraph Crypto["Tầng Mật Mã (Khớp 100% spec/test-vectors.json)"]
        Spec["spec/crypto-spec.md & spec/test-vectors.json\nArgon2id/PBKDF2 · Raw HKDF-Expand · Type 2/7 · TOTP · P-256 · OVSF/OVBK"]
        CoreNative["Native Crypto Core\n(Rust FRB v2 hoặc Dart/FFI)"]
        CoreTS["packages/crypto-core (TypeScript WebCrypto + hash-wasm)"]
    end

    subgraph Edge["Cloudflare Edge Backend (backend/ — cf CLI + Hono + Zod)"]
        Worker["Cloudflare Workers API"]
        Cron["Cron 03:00 UTC (index.ts)\nBackup R2 + Prune Trash/Logs + Sync 2fa/passkeys"]
        D1["Cloudflare D1\nusers · ciphers · folders · refresh_tokens · personal_safe_*"]
        R2["Cloudflare R2\nBACKUPS · SAFE_FILES · Directory Snapshots"]
    end

    Figma --> DesignTokens
    Stitch --> DesignTokens
    DesignTokens --> Flutter
    DesignTokens --> Ext

    Flutter --> AndNative
    Flutter --> IosNative
    Flutter --> DeskNative
    Flutter --> CoreNative
    Ext --> CoreTS
    Ext -. "Native Messaging (Wave 2)" .-> DeskNative

    Spec -. "CI Parity Vectors" .-> CoreNative
    Spec -. "CI Parity Vectors" .-> CoreTS

    Flutter --> Worker
    Ext --> Worker
    Worker --> D1
    Worker --> R2
    Cron --> D1
    Cron --> R2
```

### 4 Quyết Định Kỹ Thuật Cốt Lõi (Tránh Bẫy Kiến Trúc)

1. **Giữ Chrome Extension bằng React + TypeScript (`extension/`), KHÔNG dùng Flutter Web:** MV3 Popup cần mở tức thì `<100ms` và phải inject content scripts (`vite.content.config.ts`, `vite.webauthn.config.ts`) vào DOM trang web. Flutter Web (CanvasKit/WASM 2–5 MB) không phù hợp và sẽ phá vỡ kiến trúc autofill hiện đang chạy tốt.
2. **Tách riêng iOS AutoFill Extension bằng Swift gọn nhẹ:** iOS giới hạn bộ nhớ cho `ASCredentialProviderViewController` cực chặt (~30–120 MB). Không bao giờ boot Flutter Engine trong AutoFill Extension — Flutter app ghi cache mã hóa vào **App Group**, còn Swift Extension giải mã trực tiếp bằng lõi Rust/Swift + Keychain Access Group.
3. **15+ Loại Mục Mà Vẫn Giữ 100% Bitwarden Compatibility & Tăng Quyền Riêng Tư:** Thay vì phá vỡ `cipherInputSchema` (`type: 1 | 2 | 3 | 4` trong `backend/src/schemas/bitwarden.ts`), ta ánh xạ 15+ danh mục Stitch vào 4 `CipherType` chuẩn kèm custom field mã hóa `_ov_kind` (giống cách `_ov_icon` đang dùng!). Lợi ích kép: không phá đồng bộ Bitwarden cũ, đồng thời **ngay cả D1 / server cũng không biết** mục SecureNote của bạn là Ví Crypto, SSH Key hay Hồ sơ Y tế!
4. **Zero-Knowledge Tuyệt Đối Cho `2fa.directory` & `passkeys.directory`:** Tuyệt đối không gửi danh sách domain người dùng lên Worker để kiểm tra. Cron `03:00 UTC` sẵn có trong `backend/src/index.ts` tự tải & nén danh bạ công khai vào R2/KV, còn client tải snapshot 1 lần/ngày (dùng `ETag` / `304 Not Modified`) và đối chiếu **100% trên thiết bị**.

---

## 2. Ma Trận Phân Loại Chi Tiết: Giữ · Tái Sử Dụng · Nâng Cấp · Viết Mới · Loại Bỏ

| Khu vực / Module hiện có | Hành động | Chi tiết cụ thể |
|---|---|---|
| `spec/crypto-spec.md`, `spec/test-vectors.json` | **GIỮ 100%** | Hợp đồng mật mã duy nhất cho mọi nền tảng. Bổ sung thêm `spec/vault-item-schema-v2.json` quy định ánh xạ `_ov_kind` cho 15+ loại mục. |
| `packages/crypto-core/` | **GIỮ & CẬP NHẬT NHẸ** | Giữ nguyên WebCrypto + `hash-wasm` cho `extension/`. Bổ sung helper chuẩn hóa `_ov_kind` (15+ loại mục) và local Watchtower matcher (dùng chung logic/test vectors với Flutter). |
| `backend/` (Workers, Hono, Zod, D1, R2, `cf` CLI) | **GIỮ LÕI & TỐI ƯU** | Giữ toàn bộ auth, rate-limit, CORS allowlist, Vault+ verifier §9.6, R2 backup `OVBK v1`. Bổ sung: (1) Cron sync `2fa.directory` + `passkeys.directory` + endpoint `GET /api/directories/security-index`, (2) Delta Sync `GET /api/sync?since=`, (3) `GET/DELETE /api/accounts/devices` từ `refresh_tokens`, (4) tự dọn `ciphers.deleted_at` > 30 ngày trong Cron, (5) routes `/.well-known/assetlinks.json` & `apple-app-site-association`. |
| `android/.../service/autofill/` (`VaultAutofillService`, `AutofillAuthActivity`) | **TÁI SỬ DỤNG** | Di chuyển vào `apps/openvault_app/android/` và nối với Flutter qua **Pigeon** (type-safe bridge) + shared SQLCipher DB. |
| `android/.../service/passkey/` (`VaultCredentialProviderService`, `PasskeyAuthActivity`) | **TÁI SỬ DỤNG** | Di chuyển vào `apps/openvault_app/android/` để hỗ trợ Passkey Android 14+ nguyên bản, giữ nguyên tăng `counter` bắt buộc (`spec §8`). |
| `android/.../core/security/` (`ClipboardClearReceiver`, `FLAG_SECURE`, Biometric) | **TÁI SỬ DỤNG** | Gắn vào `MainActivity` của Flutter host Android (giữ `!BuildConfig.DEBUG` bypass cho Device Hub mirroring như đã cấu hình). |
| `android/.../ui/components/LiquidGlass.kt` & `OpenVaultFloatingPillNavBar` | **PORT 1:1 SANG FLUTTER** | Port trực tiếp thuật toán SDF khúc xạ + dispersion + specular rim `-45°` sang `apps/openvault_app/shaders/liquid_glass.frag`, cùng trọn bộ **thanh điều hướng 3 tab dạng viên thuốc nổi + nút `+` tách rời + Radial Quick Menu** đang dùng trong codebase (`OnePassComponents.kt`). |
| `android/.../ui/` (Compose UI cũ & toàn bộ luồng PIN Android) | **LOẠI BỎ Ở PHASE 7** | Giữ tạm thư mục `android/` làm tham chiếu logic cho tới khi bản Flutter đạt 100% parity và pass toàn bộ test, sau đó **xóa hoàn toàn** (không giữ lại bất kỳ mã PIN nào trên Android). |
| `apps/openvault_app/` (Flutter App) | **VIẾT MỚI HOÀN TOÀN** | 1 codebase Flutter 3.x cho **Android, iOS, Windows, macOS, Linux**: **130 màn Mobile** theo Stitch + ghi đè Nav Bar chuẩn Figma/codebase, Light Mode trước (Dark Mode chờ chốt bảng màu), 6 màu nhấn, 3 icon app, nền Sóng/Lưới 3D, 3D Membership Cards, Vault+ Passphrase & Camera RAM, QR TOTP linking, Watchtower offline, Giải quyết xung đột đồng bộ, Tour hướng dẫn (9+4 bước), EFF 7,776-word generator. |
| `apps/openvault_app/ios/AutoFillExtension/` | **VIẾT MỚI (SWIFT — Wave 2)** | Native iOS `ASCredentialProviderViewController` gọn nhẹ chia sẻ App Group + Keychain với Flutter app. |
| `extension/` (Chrome Extension MV3) | **GIỮ LÕI, ĐẠI TU UI** | Giữ Service Worker, content scripts, `webauthn`, `bridge.ts`, `safe-api.ts`. Dựng lại **21 màn Extension** (gồm bản Vault+ Tối Ưu + 3 bước Tour + ngăn kéo Tạo mật khẩu trượt phải) theo Stitch + Liquid Glass tokens, thay `lucide-react` bằng **Material Symbols Outlined**, gỡ `@fontsource/inter` & `@fontsource/jetbrains-mono` cũ, tích hợp Watchtower + Anti-Phishing + 15+ loại mục + Vault+ fetch-on-demand (§9.5) + **sửa triệt để Passkey Web**. |

---

## 3. Thiết Kế Chi Tiết Từng Thành Phần (Proposed Changes)

### 3.1. Design Tokens & Hybrid Design System (`packages/design-tokens/`)

#### [NEW] `packages/design-tokens/tokens.json` & generator script
- Đóng gói 100% token từ **Stitch `DESIGN.md`** + **Figma Overrides** (sau bước Audit ở Phase 0):
  - **Colors (Light & Dark — tuyệt đối không dùng `#000000`):** `royal-blue: #2454E8`, Light canvas `#FBF8FF` / `#F3F2FF`, Dark obsidian-navy `#11131B` / `#0C0E16`, Status (`success`, `warning`, `error`), Password syntax colors (`pwDigit`, `pwSymbol`).
  - **Typography (3 Fonts):** `Wix Madefor Display` (600/700), `Instrument Sans` (400/500/600/700), `Red Hat Mono` (500/600 + `tabular-nums`).
  - **Spacing:** `4 / 8 / 12 / 16 / 24 / 32 / 20` (`page-margin`), dock scroll clearance `104`.
  - **Radius:** `8 / 12 / 16 / 20 / 24 / 9999`.
  - **Motion:** `state-change: 150ms`, `surface-enter: 260ms`, `surface-exit: 180ms`.
- Sinh tự động ra 2 đích:
  1. `apps/openvault_app/lib/core/theme/ov_tokens.g.dart` (`ThemeExtension<OpenVaultThemeTokens>`)
  2. `extension/src/ui/tokens.generated.css` (`light-dark(...)` variables)
- **Icon thống nhất:** `material_symbols_icons` (`Symbols.*`, `fill: 0.0 / 1.0`) trên Flutter và `Material Symbols Outlined` font trên Chrome Extension.

---

### 3.2. Backend Cloudflare Workers (`backend/`)

#### [NEW] `backend/src/services/directories.ts` & `backend/src/routes/directories.ts`
- Chạy định kỳ trong `runMaintenanceAndBackup(env)` (`backend/src/index.ts`, Cron `03:00 UTC` mỗi ngày, kèm endpoint admin/cron trigger để làm mới khi cần):
  - Tải song song:
    - `https://api.2fa.directory/v4/totp.json`
    - `https://api.2fa.directory/v4/all.json`
    - `https://passkeys-api.2fa.directory/v1/supported.json`
  - Chuẩn hóa domain về `registrableDomain` (lower-case), giữ lại payload tối giản (~80–150 KB sau gzip):
    ```json
    {
      "schemaVersion": 1,
      "updatedAt": "2026-12-10T03:00:00Z",
      "attribution": "Data sourced from 2FA Directory and Passkeys Directory by 2factorauth (MIT License).",
      "twoFa": {
        "github.com": { "methods": ["totp", "u2f", "sms"], "doc": "https://docs.github.com/..." }
      },
      "passkeys": {
        "github.com": { "passwordless": "allowed", "mfa": "allowed", "doc": "https://..." }
      }
    }
    ```
  - Lưu vào R2 (hoặc KV namespace `DIRECTORIES_KV` khai báo mới trong `wrangler.jsonc`) kèm SHA-256 `ETag`.
- Route `GET /api/directories/security-index` (yêu cầu Bearer JWT hợp lệ):
  - Kiểm tra `If-None-Match` → trả `304 Not Modified` nếu khớp `ETag`.
  - Ghi đè header `Cache-Control: private, max-age=86400` riêng cho endpoint catalog công khai này (vẫn giữ `no-store` cho mọi endpoint vault/auth khác).
- Route `GET /api/watchtower/pwned-range/:prefix5` (**HIBP Privacy Proxy**, yêu cầu Bearer JWT):
  - Client băm mật khẩu cục bộ bằng SHA-1 và chỉ gửi đúng **5 ký tự hex đầu** (`prefix5`, chuẩn k-anonymity).
  - Worker chuyển tiếp lên `https://api.pwnedpasswords.com/range/:prefix5` kèm header `Add-Padding: true`, **tước bỏ hoàn toàn IP và User-Agent của người dùng**, cache kết quả 24h ở Edge → vừa ẩn danh tuyệt đối vừa cực nhanh.

#### [MODIFY] `backend/src/routes/vault.ts` & `backend/src/index.ts`
- **Delta Sync (`GET /api/sync?since=<isoTimestamp>`) & Phát Hiện Xung Đột (`409 Conflict`):**
  - Nếu không truyền `since`: giữ nguyên behavior full sync (tương thích ngược 100% với client cũ).
  - Nếu có `since`: chỉ query `ciphers` và `folders` có `revision_date > ?`, kèm danh sách `hardDeletedIds` (từ bảng tombstone nhẹ `deleted_entities` giữ 30 ngày) và `serverRevisionDate` mới → giảm 80–95% dung lượng mạng khi sync thường xuyên.
  - Khi client `PUT /api/ciphers/:id` gửi kèm `expectedRevisionDate` mà bản trên server đã mới hơn → trả **`409 Conflict`** kèm bản ghi server hiện tại để Flutter mở màn hình **`Đồng Bộ · Giải Quyết Xung Đột`** (*Áp dụng phiên bản đã chọn* hoặc *Giữ cả hai thành 2 mục riêng*).
- **Tự động dọn Thùng Rác Vault chính (`ciphers.deleted_at`):**
  - Bổ sung vào `runMaintenanceAndBackup()` trong `backend/src/index.ts`: xóa vĩnh viễn các `ciphers` có `deleted_at < now - 30 days` (khớp màn hình Stitch #100 *Mục Đã Xóa Gần Đây*).
- **Quản lý Thiết Bị (`GET /api/accounts/devices`, `DELETE /api/accounts/devices/:sessionId`):**
  - Đọc các phiên đang hoạt động từ `refresh_tokens` (`device_name`, `device_type`, `last_used_at`, `created_at`), cho phép thu hồi từng thiết bị cụ thể (khớp màn hình Stitch #6 *Tài Khoản — Khóa Khôi Phục & Thiết Bị*).

#### [NEW] `backend/migrations/000N_v2_delta_sync_and_devices.sql`
- Tạo bảng `deleted_entities (user_id, entity_type, entity_id, deleted_at)` kèm index `(user_id, deleted_at)` để hỗ trợ Delta Sync chuẩn xác khi có xóa vĩnh viễn.
- Bổ sung index `(user_id, revision_date)` trên `ciphers` và `folders` để tăng tốc query Delta Sync trên D1.
- Bổ sung cột `last_used_at` / `device_label` trên `refresh_tokens` nếu chưa có (tương thích ngược qua `ALTER TABLE ... ADD COLUMN`).

#### [NEW] `backend/src/routes/well-known.ts` & [MODIFY] `backend/src/schemas/bitwarden.ts`
- Serve `GET /.well-known/assetlinks.json` và `GET /.well-known/apple-app-site-association` từ cấu hình env (`ANDROID_APP_SHA256`, `APPLE_TEAM_ID`, `APPLE_BUNDLE_ID`) với status `200`, `Content-Type: application/json`, không redirect.
- (Đã chốt — Quyết định #6): Mở rộng `cipherStringSchema` chấp nhận `^[27]\.` để sẵn sàng bật Type 7 AAD-bound, nhưng mặc định vẫn giữ Type 2 trong giai đoạn chuyển tiếp để bảo toàn Bitwarden compatibility.

---

### 3.3. Schema Lưu Trữ 15+ Loại Mục (`spec/vault-item-schema-v2.json`)

Toàn bộ 15+ loại mục thiết kế trên Stitch đều lưu an toàn bên trong cấu trúc Bitwarden Cipher hiện tại thông qua trường custom field mã hóa `_ov_kind` (ẩn hoàn toàn trước server):

| Nhóm Stitch | Loại mục (`_ov_kind`) | Bitwarden Base `type` | Trường đặc thù (mã hóa trong `fields` hoặc sub-object) |
|---|---|---|---|
| **Đăng nhập** | `login` *(mặc định)* | `1` (Login) | `uris`, `username`, `password`, `totp`, `fido2Credentials` |
| **Tài chính** | `payment_card` | `3` (Card) | `card` chuẩn + `_ov_card_theme`, `_ov_pin` |
| | `bank_account` | `2` (SecureNote) | Ngân hàng, số tài khoản, tên chủ TK, chi nhánh, SWIFT/IBAN, mã PIN |
| | `crypto_wallet` | `2` (SecureNote) | Chuỗi/Mạng, Seed phrase (hidden), Private key (hidden), địa chỉ ví |
| | `membership_card` | `2` (SecureNote) | Mã thành viên, hạng thẻ, ngày hết hạn, mã vạch/QR, `_ov_icon` + màu chủ đạo cho **3D Depth** |
| **Giấy tờ & Cá nhân** | `identity` | `4` (Identity) | `identity` chuẩn Bitwarden |
| | `passport` | `2` (SecureNote) | Số hộ chiếu, quốc tịch, nơi cấp, ngày cấp/hết hạn, MRZ |
| | `id_card` | `2` (SecureNote) | Số CCCD, ngày sinh, quê quán, ngày cấp/hết hạn |
| | `driver_license` | `2` (SecureNote) | Số GPLX, hạng bằng, ngày cấp/hết hạn, nơi cấp |
| | `medical_record` | `2` (SecureNote) | Nhóm máu, dị ứng, số BHYT, bác sĩ, liên hệ khẩn cấp |
| | `secure_note` | `2` (SecureNote) | Nội dung Markdown/Text mã hóa trong `notes` |
| **Kỹ thuật & Dev** | `software_license` | `2` (SecureNote) | License key (hidden), phiên bản, email đăng ký, ngày gia hạn |
| | `ssh_key` | `2` (SecureNote) | Public key, Private key (hidden), Passphrase (hidden), Fingerprint |
| | `api_credential` | `2` (SecureNote) | API Key / Secret (hidden), Base URL, Scope, ngày hết hạn |
| | `server` | `2` (SecureNote) | Hostname/IP, Port, Username, Password/SSH ref, OS |
| | `wifi` | `2` (SecureNote) | SSID, Mật khẩu (hidden), Chuẩn bảo mật (WPA3/WPA2), tạo QR chia sẻ Wi-Fi |

---

### 3.4. Flutter Unified App (`apps/openvault_app/`)

#### Stack Thư Viện Đề Xuất (Ổn định & Production-ready)
- **State Management & Routing:** `flutter_riverpod` (v2/v3 codegen) + `go_router` (hỗ trợ deep link, adaptive shell routes cho Mobile Bottom Dock / Tablet Rail / Desktop Sidebar).
- **Local Encrypted Database:** `drift` + `sqlcipher_flutter_libs` (SQLCipher mã hóa toàn bộ bảng cache local, khóa SQLCipher sinh từ OS Keystore/Keychain; tuyệt đối tuân thủ `spec §9.5` **không lưu `passcodeEncryptedSafeKey` xuống đĩa**).
- **UI & Hiệu ứng:**
  - `shaders/liquid_glass.frag` (port từ `LiquidGlass.kt`) dùng `BackdropFilter` + `ui.ImageFilter.shader` trên Impeller, tự động fallback về `ImageFilter.blur` nếu thiết bị không hỗ trợ runtime shader.
  - `material_symbols_icons` (`Symbols.*`, trục `fill: 0.0 / 1.0` 100% đồng bộ Stitch).
  - `mobile_scanner` (quét QR TOTP siêu nhanh trên Android & iOS) + `qr_flutter` (hiển thị mã vạch/QR Thẻ Thành Viên & Wi-Fi).
  - `flutter_localizations` + `intl` (song ngữ `app_vi.arb` & `app_en.arb`, cấm hard-code chuỗi).
- **Platform & Security:**
  - `pigeon` (sinh code type-safe Dart ↔ Kotlin / Swift cho Autofill, Passkey, `FLAG_SECURE`, Sensitive Clipboard auto-clear).
  - `local_auth` + `flutter_secure_storage` (Android Keystore / iOS Keychain / Windows DPAPI / macOS Keychain).
  - Desktop (Wave 2): `window_manager`, `tray_manager`, `hotkey_manager`, `screen_retriever`.

#### Cấu Trúc Feature Modules Khớp 130 Màn Hình Mobile Stitch
1. **`features/onboarding/` & `features/tour/`:** Splash + 5 màn Onboarding (dùng hình minh họa tinh chỉnh từ **Figma**) + **Hệ thống Tour hướng dẫn tương tác** (`9 bước Mobile` + `4 bước Vault+`, lưu trạng thái đã xem & cho phép xem lại trong Cài đặt).
2. **`features/auth/`:** Đăng nhập, Tạo tài khoản (dùng per-account random `kdf_salt` §2.5 + Argon2id `t=3/m=64MiB/p=4`), Mở khóa kho (Master Password + Vân tay/Face ID — **0% PIN**), và luồng **Quên Mật Khẩu Chính** dùng **1 Bộ Khóa Cứu Hộ Duy Nhất (`OVRK-...`)** chung cho cả Kho chính & Vault+.
3. **`features/home/`:** Trang chủ Bento (biểu đồ sóng an toàn kéo xem theo tháng, thẻ Yêu thích vuốt ngang 2 trang, cử chỉ vuốt phải Tìm kiếm / vuốt trái Tài khoản & Autofill) + **`OpenVaultFloatingPillNavBar` + nút `+` chuẩn Figma/codebase** + Tùy chỉnh Trang chủ + Tìm kiếm + Yêu thích.
4. **`features/vault/` & `features/items/`:** Kho lưu trữ Bento bất đối xứng + Trạng Thái Trống + Giải Quyết Xung Đột Đồng Bộ + Tùy chỉnh mục ghim + Tất cả loại mục + Thư mục + Mục Đã Xóa Gần Đây + **đủ 3 màn (Danh sách / Tạo / Chi tiết)** cho cả 15+ loại mục + `MembershipCard3D` (`Matrix4.perspective`, lật 180°, `List ↔ Wallet Stack`, trích màu logo).
5. **`features/totp/`:** 2FA Thẻ ghim & Danh sách (đồng hồ đếm ngược 30s `tabular-nums`), Quét Mã QR 2FA, và màn hình **Liên Kết Mã 2FA Sau Khi Quét** (tự match tài khoản có sẵn theo issuer/domain/email → cập nhật trường `totp` hoặc tạo mục mới).
6. **`features/watchtower/`:** Điểm bảo mật + Hành Động Ngay + **Watchtower · Xử Lý Cảnh Báo** (tạo mật khẩu mới 16 ký tự ngay tại chỗ + mở web đi đổi) — chạy local hoàn toàn kết hợp:
   - Mật khẩu yếu (`zxcvbn` / entropy check) & mật khẩu dùng lại.
   - Tài khoản **chưa bật 2FA** nhưng domain có trong `2fa.directory` snapshot (kèm nút mở link hướng dẫn chính thức).
   - Tài khoản **chưa dùng Passkey** nhưng domain có trong `passkeys.directory` snapshot.
   - Kiểm tra lộ mật khẩu HIBP k-anonymity qua Cloudflare Worker Privacy Proxy.
7. **`features/generator/`:** Trình tạo mật khẩu Bento dùng **EFF Large Wordlist 7,776 từ** (`spec §10.2`, mặc định 5 từ ≈ 64.6 bits).
8. **`features/vault_plus/`:** 4 màn Onboarding + 4 bước Tour Vault+ + Thiết lập Mật khẩu chính (Passphrase ≥ 8 ký tự, khuyến nghị ≥ 20, dùng Server Verifier §9.6 + Fetch-on-demand §9.5 — **bỏ hoàn toàn PIN 6 số trên mobile**) + Mở khóa Mật khẩu & Vân tay/Face ID + Khóa khôi phục `OVRK-...` + Không gian lưu trữ + **Camera RAM bảo mật** (chụp vào `Uint8List` trong RAM, không ghi file ảnh thô ra bộ nhớ ngoài, mã hóa `OVSF v1` trước khi upload R2) + Chọn ảnh/PDF + Ghi chú nhanh mã hóa + Thư mục + Cài đặt Vault+.
9. **`features/settings/`:** Cài đặt chính (không có nhãn `Pro`) + đủ 9 màn con: Tài khoản / Thiết bị, Bảo mật (kèm thông báo đếm ngược tự xóa Clipboard), Quyền riêng tư, **Chung & Giao diện** (Light Mode Wave 1, song ngữ **VI/EN**, **6 màu nhấn**, **3 biểu tượng app** qua `activity-alias`, bật/tắt **nền Sóng hạt 3D / Lưới chấm tương tác**), Tự động điền & Passkey (kèm danh sách *"Không bao giờ lưu"*), Nhắc nhở & Thông báo, Sao lưu `OVBK v1` & Nhập/Xuất, Nâng cao, Giới thiệu.
10. **5 Màn Hệ Thống Android Autofill & Passkey (`android/` host):** Gợi ý điền nổi & Gboard inline, Mở khóa nhanh Autofill (không PIN), Lưu mật khẩu mới (có chọn thư mục & *"Không bao giờ lưu"*), Credential Manager Passkey (kèm lưu ý OS vẽ bảng chọn trên Android 14+), và **Cảnh Báo Tên Miền Lạ (Anti-Phishing)**.

---

### 3.5. Chrome Extension v2 (`extension/`)

- **Giữ nguyên 100% tầng lõi hoạt động ổn định:** `service-worker.ts`, `content` scripts autofill, `webauthn` MAIN-world passkey bridge, `bridge.ts`, `safe-api.ts`, `packages/crypto-core`.
- **Nâng cấp UI & Tính năng:**
  - Dựng lại **21 màn Extension** (khung Popup chuẩn **`760×580`** + Side Panel responsive 1 cột, dùng bản **`Thêm Tài Liệu Vault+ (Tối Ưu)`**, xóa nhãn `Pro`, song ngữ **VI/EN**, Light Mode Wave 1 + token sẵn cho Dark Mode) theo Stitch + Liquid Glass tokens (`tokens.generated.css`).
  - Bổ sung **Ngăn kéo Tạo mật khẩu trượt phải (`464px`)** với 4 chế độ (*Ngẫu nhiên, Cụm từ, Dễ đọc, Mã PIN*), **Tour hướng dẫn 3 bước**, **Cảnh báo tên miền giả mạo (Anti-Phishing)**, và nút mở cài đặt phím tắt Chrome (`chrome://extensions/shortcuts`).
  - Thay `lucide-react` bằng **Google Material Symbols Outlined** (`FILL 0/1`); gỡ bỏ `@fontsource/inter`, `@fontsource/jetbrains-mono` thừa trong `extension/package.json`.
  - Bổ sung hỗ trợ hiển thị/tạo/sửa **15+ loại mục (`_ov_kind`)**, **Watchtower offline** (`GET /api/directories/security-index`), và hoàn tất **Vault+ fetch-on-demand (§9.5)** trong `safe-handler.ts`.
  - **Sửa triệt để lỗi Passkey trên Extension** (chi tiết ở Mục 3.6).
  - *(Wave 2):* Thêm kết nối `chrome.runtime.connectNative("io.openvault.desktop")` để Extension mở khóa qua Windows Hello / Touch ID của Desktop App.

---

### 3.6. Chẩn Đoán & Khắc Phục Triệt Để Lỗi Autofill (Android) và Passkey (Android + Extension)

Qua kiểm tra trực tiếp mã nguồn hiện tại, đã xác định rõ các **nguyên nhân gốc** gây lỗi để xử lý triệt để ở **Phase 5 (Android)** và **Phase 6 (Extension)**:

#### A. Android Autofill — Bắt Nhầm Ô Văn Bản Thường & Lúc Hiện Lúc Không Ở Ô Đăng Nhập
- **Nguyên nhân đã phát hiện trong code cũ:**
  1. **Nhận diện nhầm ô thường (False Positives — `AutofillStructureParser.kt` L345–350):** Khi không tìm thấy ô login rõ ràng, code có nhánh fallback biến **mọi ô `<input>` đang focus trên web** (`focusedCandidate.isWebInput`) thành ô đăng nhập ngay cả khi người dùng không gọi manual autofill → hiện gợi ý đăng nhập tràn lan trên ô tìm kiếm, khung chat, bình luận, form nhập liệu.
  2. **So khớp chuỗi con quá lỏng (`AutofillStructureParser.kt` L46–64, L157–159):** Dùng `.contains()` không có ranh giới từ khiến `"tel"` khớp nhầm `"hotel" / "title" / "tell"`, `"mail"` khớp `"thumbnail"`, `"member"` khớp `"remember"`, `"phone"` khớp `"microphone"`; thiếu bộ lọc chặn `<textarea>`, `TYPE_TEXT_FLAG_MULTI_LINE`, ô chat/ghi chú/địa chỉ/số tiền/mã giảm giá.
  3. **Ô đăng nhập/mật khẩu lúc hiện lúc không (False Negatives — `AutofillStructureParser.kt` L214–321 & `AutofillDatasetBuilder.kt`):** Lấy `webDomain` từ cửa sổ đầu tiên thay vì **cửa sổ đang focus**; thiếu nhận diện nhãn kế cận cho app Compose/Flutter/React Native/Chrome Compatibility Mode; và `AutofillDatasetBuilder.kt` dùng `Dataset.Builder(RemoteViews)` đời cũ kèm attribution `Intent()` rỗng + không kiểm tra `UiVersions` nên Gboard / Samsung Keyboard trên Android 14–16 **âm thầm ẩn** chip gợi ý inline.
- **Giải pháp viết lại trong Phase 5:**
  - Xây lại **`SmartAutofillClassifier` v2** (chấm điểm theo tầng: ưu tiên tuyệt đối W3C/Android `autofillHints`, `autocomplete`, `InputType` password/email; regex **có ranh giới từ `\b`**; chặn cứng `multiline`/`textarea`/chat/search/note/address; **bỏ hoàn toàn fallback tự đoán trên web** — chỉ fallback khi `FLAG_MANUAL_REQUEST`).
  - Ưu tiên parse đúng **cửa sổ đang focus** (`isFocused`) và hỗ trợ tốt **form đăng nhập 2 bước** (Bước 1 chỉ có email/username → Bước 2 chỉ có password) lẫn app Compose/Flutter/WebView.
  - Nâng cấp `AutofillDatasetBuilder` lên chuẩn **Android 13+ (`Dataset.Builder(Presentations)` + `Field.Builder`)**, kiểm tra hợp lệ `UiVersions` / `InlinePresentationSpec` để chip gợi ý luôn hiện ổn định trên Gboard, Samsung Keyboard, SwiftKey; bổ sung **Anti-Phishing Lookalike Domain Detector** (cảnh báo khi tên miền na ná web đã lưu) và **Hộp Lưu nhanh có chọn thư mục + danh sách "Không bao giờ lưu"**.

#### B. Passkey Lỗi Toàn Bộ Trên Cả Android & Chrome Extension
- **Nguyên nhân đã phát hiện phía Android (`VaultCredentialProviderService.kt`, `PasskeyAuthActivity.kt`, `PasskeyCryptoEngine.kt`, `PrivilegedBrowserAllowlist.kt`):**
  1. **Thiếu xử lý `clientDataHash` khi TẠO Passkey (`PasskeyAuthActivity.kt` L492–502):** Khi Chrome/trình duyệt gọi Android Credential Manager, trình duyệt tự tạo `clientDataJSON` và truyền `pkReq.clientDataHash`, nhưng `createPasskey()` hiện bỏ qua `clientDataHash` và trả về `clientDataJSON` tự dựng lệch chuẩn → trình duyệt / website từ chối ngay.
  2. **Lệch `clientDataJSON` khi ĐĂNG NHẬP có `clientDataHashOverride` (`PasskeyCryptoEngine.kt` L444):** Cần trả đúng định dạng placeholder theo chuẩn Android Credential Manager khi `clientDataHash != null` thay vì dựng chuỗi JSON khác với Chrome.
  3. **Danh sách trình duyệt tin cậy (`privileged_browsers.json`) & luồng Cold-Start:** Cập nhật `privileged_browsers.json` mới nhất (tránh trường hợp trình duyệt không khớp chữ ký bị fallback sang `android:apk-key-hash:` khiến website từ chối `origin`), đảm bảo nạp & giải mã kho SQLCipher đầy đủ khi tiến trình bị Android cold-start lúc khóa, và thêm màn hình hướng dẫn kiểm tra 1 chạm trong Cài đặt (*Android Passwords, passkeys & accounts* + *Chrome Autofill using another service*).
- **Nguyên nhân đã phát hiện phía Chrome Extension (`service-worker.ts`, `webauthn-main.ts`, `manifest.json`):**
  1. **Lỗi chí mạng — KHÔNG lưu lại `signCount` sau khi ký (`service-worker.ts` L2473):** `PASSKEY_EXECUTE_GET` gọi `signPasskeyAssertion()` tăng counter lên `1` nhưng **quên gọi `withUpdatedPasskeyCounter()` để lưu vào kho!** → Lần đăng nhập tiếp theo counter vẫn là `1`, mọi website chuẩn FIDO2 (Google, GitHub, Cloudflare, webauthn.io) chặn ngay vì lỗi *cloned credential*.
  2. **Không bắt Passkey trong iframe (`manifest.json` L32):** `webauthn-main.js` đang đặt `"all_frames": false` → toàn bộ trang đăng nhập SSO/OAuth/ngân hàng dùng iframe đều mất Passkey.
  3. **Tương thích trình duyệt & WebAuthn Level 3 (`webauthn-main.ts`):** Bổ sung chuẩn hóa `PublicKeyCredential` / `AuthenticatorAttestationResponse` / `AuthenticatorAssertionResponse` (tương thích `@simplewebauthn/browser`, `toJSON()`, `credProps`, `userHandle` rỗng/null, `excludeCredentials` / `allowCredentials` TypedArray), kiểm tra xử lý `isUserVerifyingPlatformAuthenticatorAvailable()` / `isConditionalMediationAvailable()` khi người dùng bật làm trình quản lý Passkey mặc định, và khắc phục lỗi mất user-gesture khi phải mở khóa popup Extension.
- **Thống nhất lõi ký Passkey:** Đưa toàn bộ thuật toán sinh khóa P-256, mã hóa CBOR chuẩn RFC 8949, chữ ký ASN.1 DER và quản lý `signCount` vào **Rust Core** (cho Android/iOS/Desktop) đối chiếu test-vector 1:1 với `packages/crypto-core` (cho Extension) để **tạo Passkey trên Android đăng nhập được ngay trên Chrome Extension và ngược lại**.

---

## 4. Lộ Trình Triển Khai Theo Từng Phase (Phased Execution Plan)

```mermaid
flowchart LR
    P0["Phase 0\nAudit Design System\n(Stitch + Figma) & Spec"] --> P1["Phase 1\nBackend v2\n(Directories + Delta Sync)"]
    P1 --> P2["Phase 2\nShared Crypto Core\n& Token Pipeline"]
    P2 --> P3["Phase 3\nFlutter Shell +\nImpeller Liquid Glass"]
    P3 --> P4["Phase 4\n130 Màn Mobile\n(Vault · 2FA · Watchtower · Vault+ · Tour)"]
    P4 --> P5["Phase 5\nNative Bridges\nAutofill v2 + Passkey + Anti-Phishing"]
    P5 --> P6["Phase 6\nChrome Extension v2\n(21 Màn Stitch + Passkey Fix)"]
    P6 --> P7["Phase 7 (Wave 2)\niOS · Desktop · Dark Mode\n& Xóa Legacy Android"]
```

| Phase | Trọng tâm & Đầu ra (Deliverables) | Cổng kiểm duyệt (Exit Criteria) |
|---|---|---|
| **Phase 0** | **Design System Audit (Stitch + Codebase Nav Bar/Liquid Glass — không chặn chờ Figma):** Quét toàn bộ **151 màn Stitch + `OpenVaultFloatingPillNavBar` / `LiquidGlass.kt` trong codebase** → chốt **Design System Addition List**; tạo `spec/vault-item-schema-v2.json` & `packages/design-tokens/tokens.json` (Light Mode trước, 6 accent colors, sẵn khung token Dark Mode); cài & kiểm tra Flutter SDK + Rust toolchain. *(Ghi chú: **Figma Polish Pass** — thay hình minh họa Onboarding, tinh chỉnh Liquid Glass hoặc bảng màu Dark Mode từ Figma — chạy bổ sung bất cứ lúc nào sau khi có file Figma mà không làm nghẽn tiến độ Wave 1).* | User duyệt Design System Addition List + 6-section Implementation Plan. |
| **Phase 1** | **Backend v2 (`backend/`):** Cron sync `2fa.directory` & `passkeys.directory`, `GET /api/directories/security-index` (ETag/304), HIBP Privacy Proxy (`GET /api/watchtower/pwned-range/:prefix5`), Delta Sync `GET /api/sync?since=` + `409 Conflict` giải quyết xung đột, **Unified Emergency Kit (`recovery_encrypted_key` + `POST /api/accounts/recover`)**, `GET/DELETE /api/accounts/devices`, Cron dọn Trash 30 ngày, `/.well-known/*`, chấp nhận Type 2 & Type 7. | `npm --workspace=@openvault/backend run typecheck && npm run test:backend` PASS 100%. |
| **Phase 2** | **Rust Crypto Core & Token Pipeline:** Xây dựng `crates/openvault-core` (`flutter_rust_bridge` v2) + script sinh tokens cho Flutter & Extension; cập nhật `_ov_kind` helpers + Anti-Phishing matcher trong `packages/crypto-core` & Rust. | Pass **100% `spec/test-vectors.json`** ở cả TS & Rust (cross-encrypt/decrypt khớp byte-for-byte). |
| **Phase 3** | **Flutter App Shell & Shared Components (`apps/openvault_app/`):** Khởi tạo Flutter multi-platform, 3 fonts, `material_symbols_icons`, `ov_tokens.g.dart` (Light Mode + 6 accent colors, cấu trúc sẵn cho Dark Mode), `l10n` (VI/EN, tab `Kho`/`Items`), `shaders/liquid_glass.frag`, **`OpenVaultFloatingPillNavBar` + nút `+` Radial Menu port từ codebase**, `DotWaveBackground` (Sóng 3D / Lưới tương tác), `MatteContentCard`, `BrandAvatar`, `MembershipCard3D`, `TourCoachmarkEngine`, `AdaptiveScaffold`. | `flutter analyze` (0 issues), widget/golden test Light Mode PASS; chạy mượt 60fps+ trên emulator `Medium_Phone_API_35`. |
| **Phase 4** | **130 Màn Mobile Flutter (chia 4 đợt nhỏ 4A→4D):** (4A) Onboarding + Auth + Home Bento + Search + Tour 9 bước; (4B) Vault + Trạng Thái Trống + Giải Quyết Xung Đột + 15+ loại mục + 3D Cards + Trash; (4C) 2FA + QR TOTP Link Account + Watchtower (`2fa.directory` / `passkeys.directory` / HIBP / Xử lý cảnh báo) + Generator EFF 7,776 từ; (4D) Vault+ (Passphrase + Tour 4 bước + Camera RAM + PDF) + 9 màn Cài đặt (không `Pro`, 6 màu nhấn, 3 icon app, Clipboard countdown). | Toàn bộ flow chạy thật với Backend local (`cf dev`), 0% PIN trên mobile, `flutter test` PASS. |
| **Phase 5** | **Native Platform Bridges & Sửa Triệt Để Autofill + Passkey Android:** Viết lại `SmartAutofillClassifier` v2 + `AutofillDatasetBuilder` Android 13+ + **Anti-Phishing cảnh báo tên miền lạ** + hộp Lưu nhanh (chọn thư mục & Không bao giờ lưu), sửa triệt để `VaultCredentialProviderService` / `PasskeyAuthActivity` (`clientDataHash`, `privileged_browsers.json`, cold-start unlock), giữ `ClipboardClearReceiver` + `FLAG_SECURE` + đổi 3 icon app qua Pigeon. | Unit test phân loại Autofill (20+ case thật + phishing cases) PASS; test Autofill & Passkey thực tế trên Chrome Android / `webauthn.io` / `passkeys.io` / GitHub thành công 100%. |
| **Phase 6** | **Chrome Extension v2 & Sửa Triệt Để Passkey Web (`extension/`):** Đại tu **21 màn Extension** (bản Vault+ Tối Ưu, ngăn kéo Tạo mật khẩu 4 chế độ, Tour 3 bước, giữ PIN tùy chọn, không `Pro`, VI/EN, Light Mode Wave 1), `Material Symbols Outlined`, Watchtower offline, Anti-Phishing, 15+ loại mục, Vault+ §9.5, dọn legacy fonts/icons; **sửa dứt điểm Passkey Extension** (lưu `nextCounter` sau khi ký, bật `all_frames: true` có kiểm soát origin, chuẩn WebAuthn Level 3 & conditional UI). | `npm run typecheck && npm run test:extension && npm run build:extension` PASS; tạo & đăng nhập Passkey lặp lại 3+ lần thành công trên `webauthn.io`, `passkeys.io`, GitHub và dùng chéo với Android. |
| **Phase 7** | **(Wave 2) iOS · Desktop · Dark Mode & Dọn Legacy:** Build iOS qua GitHub Actions macOS + Swift `AutoFillExtension`; bật layout 3-pane Desktop + Native Messaging Host; kích hoạt **Dark Mode** sau khi chốt bảng màu; xóa hẳn thư mục `android/` Compose cũ & cập nhật `AGENTS.md`. | `flutter build windows` & iOS CI xanh + mở khóa Extension qua Windows Hello; full monorepo CI xanh 100%. |

---

## 5. Kế Hoạch Kiểm Thử & Xác Minh (Verification Plan)

### Kiểm Thử Tự Động (Automated Tests)
- **TypeScript Monorepo (`D:\Antigravity\Open Vault`):**
  ```powershell
  npm run typecheck
  npm run test:crypto
  npm run test:backend
  npm run test:extension
  npm run build:extension
  ```
- **Rust Crypto Core (`crates/openvault-core/`):**
  ```powershell
  cargo test --manifest-path crates/openvault-core/Cargo.toml
  ```
- **Flutter Multi-Platform (`apps/openvault_app/`):**
  ```powershell
  flutter analyze
  flutter test
  flutter build apk --debug
  # Trên macOS CI:
  flutter build ios --no-codesign
  # Khi vào Phase 7 Desktop:
  flutter build windows
  ```

### Kiểm Thử Thủ Công (Manual Verification)
1. **Cross-Platform Zero-Knowledge Round-Trip:** Tạo tài khoản mới với random `kdf_salt` (Argon2id) trên Flutter Android → tạo đủ các loại mục (Login + TOTP, Passkey, Thẻ Thành Viên 3D, SSH Key, Tài liệu Vault+ PDF) → Delta Sync → đăng nhập & giải mã hoàn hảo trên Chrome Extension (và ngược lại).
2. **Xác Minh Zero-Knowledge Watchtower:** Theo dõi Network tab & Worker logs khi bấm Quét Watchtower → xác nhận chỉ có duy nhất 1 request `GET /api/directories/security-index` (hoặc `304`), **tuyệt đối không rò rỉ domain tài khoản người dùng ra khỏi thiết bị**.
3. **QR TOTP → Liên Kết Tài Khoản Có Sẵn:** Quét QR `otpauth://totp/...` → chọn tài khoản sẵn có trong danh sách gợi ý → xác nhận mã 6 số khớp chuẩn RFC 6238 và đồng bộ ngay sang Extension.
4. **Kiểm Thử Thực Chiến Autofill Android & Passkey Đa Nền Tảng (Bắt Buộc):**
   - **Autofill Android:** Mở ô tìm kiếm Google, khung chat Messenger/Zalo/Telegram, ô ghi chú, ô có chữ *"Hotel / Title"* → xác nhận **tuyệt đối KHÔNG hiện gợi ý đăng nhập nhầm**; mở các form đăng nhập 1 bước & 2 bước (Chrome, GitHub, Facebook, Shopee, app native) → xác nhận chip gợi ý inline trên bàn phím (Gboard/Samsung Keyboard) **luôn hiện ổn định 100%**.
   - **Passkey Android + Chrome Extension:** Test đầy đủ vòng đời trên `https://webauthn.io`, `https://passkeys.io`, `https://webauthn.me` và tài khoản thật (GitHub/Google): (a) Tạo Passkey trên Extension → đăng nhập lại 3 lần liên tiếp (xác nhận `signCount` tăng `1 → 2 → 3` và đồng bộ lên server), (b) Dùng chính Passkey vừa tạo trên Extension để đăng nhập trên **Android**, (c) Tạo Passkey trên **Android** → đăng nhập lại trên **Chrome Extension**.
   - **Bảo mật hệ thống:** Xác nhận `FLAG_SECURE` chặn chụp màn hình trên bản Release, Vault+ không lưu `passcodeEncryptedSafeKey` trong SQLite local (§9.5), và không còn bất kỳ luồng mã PIN nào trên Mobile.
5. **Visual QA Hybrid Figma + Stitch:** Kiểm tra đối chiếu Light & Dark mode, Liquid Glass Nav Bar + `+` FAB trên nền cuộn (không lạm dụng kính trên content cards), lật thẻ 3D mượt 60fps+, và bố cục thích ứng (narrow `<360dp`, phone `390dp`, foldable/tablet `>=600dp`, desktop `>=1024dp`).
