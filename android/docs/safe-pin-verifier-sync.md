# Safe PIN verifier — trạng thái đồng bộ Android ↔ backend

> Trạng thái (follow-up 29/11/2026): **backend chưa đổi gì** so với PR #1.
> Android client đã khớp đúng contract hiện tại. Tài liệu này ghi lại
> contract hiện tại, thiết kế verifier tương lai, và checklist đồng bộ khi
> backend triển khai verifier thật.

## 1. Contract hiện tại (đã khớp, không đổi trong follow-up này)

| Endpoint | Android | Backend (`backend/src/routes/safe.ts`, `schemas/safe.ts` tại fda51b17) |
|---|---|---|
| `POST /api/openvault/safe/unlock-attempt` | `SafeApiClient.reportUnlockAttempt(success)` gửi `{ success: Boolean }`, nhận `{ ok, failedAttempts, lockedUntilMs, recoveryRequired }` | `safeUnlockAttemptSchema = z.object({ success: z.boolean() })`; đếm theo báo cáo của client; 423 khi `recovery_required`, 429 khi cooldown |
| `PUT /api/openvault/safe/passcode` | `SafeApiClient.updatePasscode(...)` gửi `SafePasscodeUpdateRequest` gồm `masterPasswordHash` bắt buộc | `safePasscodeUpdateSchema` yêu cầu `masterPasswordHash` (min 16, max 512); `mode: "recovery"` bị từ chối (400 `use_recovery_endpoint`); không tự xóa lockout |
| `POST /api/openvault/safe/recover` | `SafeApiClient.recoverSafe(...)` gửi `SafeRecoverRequest` | Endpoint duy nhất được xóa lockout, sau khi re-auth bằng master password |
| `GET /api/openvault/safe/config`, `POST /setup`, `PATCH /settings`, CRUD items/blob/thumbnail, `DELETE /reset` | `SafeApiClient` + `SafeDtos` | Không đổi |

Đã kiểm chứng bằng cách đọc code backend trong cùng branch: tên field,
kiểu dữ liệu và mã lỗi (400/423/429) khớp với DTO Android. Không có field
mới nào từ backend mà Android chưa xử lý.

## 2. Giới hạn đã biết — lockout Safe hiện tại chỉ là UX (H-BE-4)

Server không bao giờ thấy PIN (zero-knowledge), nên không thể tự đếm lần
sai thật:

- Client báo `success: true` thì server reset counter — client độc hại (hoặc
  JWT bị trộm) reset được lockout.
- Ai lấy được `passcodeEncryptedSafeKey` + `passcodeSalt` thì brute-force
  PIN offline, bỏ qua endpoint này hoàn toàn.
- Lớp bảo vệ thật hiện tại chỉ là: PIN tối thiểu 6 số × chi phí KDF
  (Argon2id t=3/m=64MiB/p=4 cho bản ghi v2).

Đừng giới thiệu lockout này với user như một biên an ninh phía server.

## 3. Thiết kế verifier tương lai (để backend worker triển khai)

Mục tiêu: server đếm lần sai và khóa được mà **không học PIN** — OPAQUE
hoặc SRP. Phác thảo (chưa phải spec cuối, cần backend worker chốt):

1. **Đăng ký / đổi passcode:** client chạy OPAQUE registration với server,
   server lưu `opaqueRecord` (không lưu PIN, không lưu hash có thể
   brute-force offline rẻ) thay cho — hoặc kèm theo —
   `passcodeEncryptedSafeKey` hiện tại. Safe key vẫn được bọc bằng key dẫn
   xuất từ PIN ở client như hiện tại.
2. **Mở khóa:** client xin challenge từ server → chạy OPAQUE login, gửi
   proof → server verify proof, đếm sai, trả 423/429 khi khóa. Chỉ khi
   proof đúng server mới cho phép client tự unwrap Safe key ở local
   (server không giữ Safe key, không học PIN).
3. **Tương thích:** client cũ (bản ghi PIN v2 hiện tại) phải có đường
   migrate: lần unlock thành công tiếp theo sau khi server bật verifier sẽ
   đăng ký OPAQUE record, rồi các lần sau dùng verifier. Trong lúc chuyển
   tiếp, giữ nguyên `unlock-attempt` cho client cũ.
4. **Không làm:** đừng gửi PIN / hash PIN / proof có thể replay lên server;
   đừng để endpoint mới tự xóa lockout khi chưa verify proof.

## 4. Checklist cho Android khi backend ship verifier

- [ ] Thêm DTO request/response mới (challenge + proof) vào `SafeDtos.kt`;
  giữ `SafeUnlockAttemptRequest` cho tới khi backend bỏ endpoint cũ.
- [ ] Thêm hàm vào `SafeApiClient` (vd `startPinVerification()` /
  `verifyPinProof()`), dùng chung `authedRequest` + xử lý 423/429 như
  `SafeRepository.unlockWithPin` hiện tại.
- [ ] Sửa `SafeRepository.unlockWithPin` / `unlockWithBiometricCipher`:
  proof đúng mới unwrap Safe key; proof sai thì dùng counter server trả về
  (không tự tăng counter local đè lên số server).
- [ ] Bỏ comment H-BE-4 trong `SafeApiClient`/`SafeDtos` và cập nhật tài liệu
  này + PR body; kiểm thử: sai 5 lần → server khóa 15 phút kể cả khi đổi
  client (không reset được bằng cách báo `success: true`).
- [ ] Phát hành Android + backend cùng lúc (như PIN v2 trước đây): client
  mới với server cũ phải fallback về `unlock-attempt`, và ngược lại.
