# PoC / kiểm chứng động — H-AN-1 (Digital Asset Links) và H-AN-2 (PendingIntent)

> Trạng thái: **CHƯA CHẠY**. Tài liệu này là kịch bản kiểm chứng tay trên
> thiết bị thật + những gì unit test đã chứng minh. Không claim "đã chặn
> được" cho tới khi có người chạy các bước dưới đây và ghi kết quả.

## Đã chứng minh bằng unit test (không cần thiết bị)

| Kiểm chứng | Test | Kết quả kỳ vọng |
|---|---|---|
| `isValidRpIdForOrigin` nhánh web: đúng host/subdomain, chặn http, public suffix, host lạ | `PasskeyCryptoEngineTest.rpIdValidationMatchesWebAuthnSecurityRules` | pass (có từ PR #1) |
| Nhánh native chỉ là check cú pháp (RP ID có dạng domain), KHÔNG chứng minh liên kết app↔RP | `PasskeyCryptoEngineTest.rpIdValidationForNativeAppOriginsIsSyntacticOnly` (mới) | pass |
| `DigitalAssetLinksVerifier.parseAndCheck`: verified khi đúng package + fingerprint + relation `get_login_creds`/`handle_all_urls`; NotVerified khi sai fingerprint/package/relation/namespace, JSON hỏng, mảng rỗng | `DigitalAssetLinksVerifierTest` (mới, 11 test) | pass |
| Parse/validate pin: `CertificatePinningTest` (mới) | — | pass |

Chạy: `./gradlew testDebugUnitTest` (cần JDK + Android SDK — **không chạy
được trong môi trường agent**, chưa build ở đây).

## H-AN-1 — PoC: app native lạ xin passkey của RP khác

Mục tiêu: chứng minh app đã chặn/cảnh báo khi một app native **không** có
trong `assetlinks.json` của RP xin tạo/ký passkey cho RP đó.

### Chuẩn bị

1. Máy Android 14+ (API 34+), cài OpenVault bản follow-up, đăng nhập, tạo
   sẵn một passkey cho `rpId = github.com` (hoặc domain test do Bùi chọn).
2. Một app test (tự ký, package vd `com.evil.test`) gọi Credential Manager
   `GetCredentialRequest` với `GetPublicKeyCredentialOption` có
   `rpId = "github.com"`. App test này **không** có trong
   `https://github.com/.well-known/assetlinks.json` (GitHub không liệt kê
   app lạ — đúng ý đồ test).
3. (Tùy chọn, để test nhánh Verified) Một domain Bùi kiểm soát
   (vd `vault.bryantbui.xyz`) có `/.well-known/assetlinks.json` liệt kê đúng
   package + fingerprint của app test, rồi xin passkey cho RP đó.

### Các bước

1. Từ app test, gọi Credential Manager xin passkey `github.com`.
2. Quan sát:
   - **Kỳ vọng A (hệ thống chặn trước):** Credential Manager không hiện
     OpenVault trong danh sách provider → hệ thống Android đã chặn app
     không liên kết. Ghi nhận: đây là lớp bảo vệ của hệ thống, không phải
     của app.
   - **Kỳ vọng B (tới được OpenVault):** OpenVault hiện entry, bấm vào →
     app phải hiện dialog cảnh báo "Ứng dụng này chưa được RP xác minh"
     kèm RP ID `github.com` + package `com.evil.test` → bấm Hủy thì KHÔNG
     có chữ ký nào được trả; bấm xác nhận thì mới ký (hành vi có chủ đích,
     user tự chịu trách nhiệm).
3. Lặp lại với domain Bùi kiểm soát (mục 3 chuẩn bị): kỳ vọng **không** có
   cảnh báo, ký bình thường (Verified).
4. Test offline: tắt mạng rồi xin passkey từ app lạ → kỳ vọng dialog cảnh
   báo "không tải được assetlinks.json" (Unavailable) + yêu cầu xác nhận.

### Ghi kết quả

Ghi lại: thiết bị + Android version, tới được bước nào (A hay B), dialog
có hiện đúng RP ID + package không, Hủy có chặn được không. Nếu Credential
Manager chặn từ hệ thống (A) thì H-AN-1 coi như được bảo vệ 2 lớp; nếu B
mà dialog không hiện thì đó là bug phải sửa ngay.

## H-AN-2 — PoC: sửa extras của PendingIntent mutable / lấy password sai origin

Mục tiêu: chứng minh nhánh `ACTION_GET_PASSWORD` đã re-check origin (PR #1)
và `FLAG_MUTABLE` không còn khai thác được để lấy password của item khác.

### Chuẩn bị

1. Máy Android 14+, OpenVault đã unlock, có ít nhất 2 login item:
   - Item A cho `github.com` (username `alice`, password `pw-A`).
   - Item B cho `example.com` (password `pw-B`).
2. Một app test gọi Credential Manager xin password cho `github.com`.

### Các bước

1. Từ app test xin password `github.com` → Credential Manager hiện entry
   của Item A. Bấm vào → kỳ vọng nhận đúng `pw-A`.
2. **Thử sửa `EXTRA_CIPHER_ID`:** vì `PasskeyAuthActivity` là
   `exported=false`, app ngoài không gọi trực tiếp được. Cách kiểm chứng
   thực tế:
   - Build debug: sửa tạm `createPasswordGetIntent` để gắn cipherId của
     Item B trong khi request xin cho `github.com`, chạy lại → kỳ vọng
     `PasskeyAuthActivity` trả `NoCredentialException` ("Tài khoản không
     khớp với ứng dụng/trang web đang yêu cầu") thay vì `pw-B`, vì
     `findAutofillMatches(webDomain = "https://github.com")` không chứa
     Item B. Hoàn tác thay đổi debug sau khi test.
   - Hoặc kiểm tra bằng code review: `ACTION_GET_PASSWORD` trong
     `PasskeyAuthActivity.kt` resolve origin từ
     `PendingIntentHandler.retrieveProviderGetCredentialRequest(intent)` rồi
     kiểm tra `cipherId` có trong `findAutofillMatches(...)` của origin đó
     trước khi trả password.
3. **FLAG_IMMUTABLE:** đã kiểm tra lại bằng code trong follow-up này
   (xem comment ở `VaultCredentialProviderService.createPendingIntent`):
   androidx.credentials 1.5.0 bắt buộc fill-in extras qua PendingIntent
   mutable — đổi sang immutable làm `retrieveProviderGetCredentialRequest`
   trả null và mọi flow Credential Manager hỏng. Không có cách dùng
   `FLAG_IMMUTABLE` an toàn trên API 34+ với API này. Giữ `FLAG_MUTABLE`
   + mitigation: activity `exported=false`, intent explicit, request code
   duy nhất, cipherId là UUID không đoán được, re-validate origin trước
   khi trả secret.

### Ghi kết quả

Ghi lại: test (2) có trả lỗi thay vì password sai origin không; sau khi
hoàn tác build debug, flow password bình thường có còn chạy không.
