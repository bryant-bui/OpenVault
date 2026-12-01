# Safe PIN verifier — trạng thái đồng bộ Android ↔ Backend ↔ Extension

> Trạng thái (cập nhật 01/12/2026): **đã đồng bộ đầy đủ** trên cả 3 thành phần (`backend`, `extension`, `android`) theo thiết kế HMAC-SHA256 verifier trong `spec/crypto-spec.md` §9.6, kèm fallback tương thích cho config legacy chưa có `pin_verifier_hash`.

## 1. Contract hiện tại (đã đồng bộ)

| Endpoint | Client (Android + Extension) | Backend (`backend/src/routes/safe.ts`, `schemas/safe.ts`) |
|---|---|---|
| `GET /api/openvault/safe/config` | Đọc `pinVerifierEnabled`, `passcodeSalt`, lockout state; không lưu `passcodeEncryptedSafeKey` khi `pinVerifierEnabled == true` | Trả `pinVerifierEnabled: true`, giữ `passcodeSalt` (khi chưa cooldown/lockout) để client tính verifier, và ẩn `passcodeEncryptedSafeKey = null` |
| `POST /api/openvault/safe/setup` | Gửi kèm `pinVerifierHash` (SHA-256 hex của `deriveSafePinVerifier`) | Lưu `pin_verifier_hash` |
| `POST /api/openvault/safe/unlock-attempt` | Khi `pinVerifierEnabled`: gửi `{ verifier }` và nhận `passcodeEncryptedSafeKey` nếu đúng; khi legacy: gửi `{ success }` | Verifier mode: verify SHA-256 constant-time, khóa 5 lần sai / 15 phút, 15 lần sai bắt recovery; Legacy mode: đếm theo `{ success }` |
| `PUT /api/openvault/safe/passcode` | Yêu cầu `masterPasswordHash` và gửi `pinVerifierHash` mới | Verify `masterPasswordHash`, cập nhật `pin_verifier_hash`, không tự xóa lockout |
| `POST /api/openvault/safe/recover` | Yêu cầu `masterPasswordHash` và gửi `pinVerifierHash` mới | Endpoint duy nhất được xóa lockout, sau khi re-auth bằng master password |

## 2. Giới hạn đã biết (xem `spec/crypto-spec.md` §9.6)

- Đây là verifier HMAC-SHA256 gửi qua HTTPS, **không phải OPAQUE/SRP**:
  - Trong verifier mode, server thực sự kiểm tra PIN (qua SHA-256 của verifier) và giữ `passcodeEncryptedSafeKey` cho tới khi xác thực đúng — chặn bypass lockout qua JWT hoặc cache local.
  - Tuy nhiên verifier là bearer proof cho đến lần đổi PIN tiếp theo, nên chỉ gửi qua HTTPS và **tuyệt đối không log**.
  - PIN 6 số vẫn chỉ có ~20-bit entropy khi tấn công offline vào hash DB (`Argon2id` làm chậm chứ không loại bỏ brute-force nếu lộ DB).
- Các config cũ có `pin_verifier_hash IS NULL` tiếp tục hoạt động ở legacy mode cho tới lần đổi PIN / recovery tiếp theo.

## 3. Checklist đồng bộ đã hoàn thành

- [x] Backend `GET /api/openvault/safe/config` trả `passcodeSalt` (khi không bị lockout) để thiết bị mới tính được verifier, đồng thời giữ `passcodeEncryptedSafeKey = null`.
- [x] `SafeDtos.kt`, `SafeApiClient.kt`, `SafeCrypto.kt`, `OpenVaultDatabase.kt` (`MIGRATION_2_3`), và `SafeRepository.kt` hỗ trợ đầy đủ cả verifier mode và legacy fallback.
- [x] Extension (`safe-types.ts`, `safe-api.ts`, `safe-handler.ts`) hỗ trợ đầy đủ cả verifier mode và legacy fallback.
- [x] Cross-platform test vectors trong `spec/test-vectors.json` được kiểm chứng bởi cả Vitest và Android JUnit.
