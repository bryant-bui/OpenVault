# SQLCipher + EncryptedSharedPreferences — thiết kế, migration, checklist phát hành

> Trạng thái (follow-up 29/11/2026): đã implement trong code. **Chưa build,
> chưa chạy trên thiết bị** (môi trường agent không có JDK/Android SDK).
> Bắt buộc chạy checklist mục 5 trước khi phát hành.

## 1. Thay đổi

| Hạng mục | Trước | Sau |
|---|---|---|
| Room DB (`openvault_encrypted.db`) | SQLite plaintext (chỉ nội dung cipher là E2EE, metadata plaintext) | SQLCipher 4.5.4 (`net.zetetic:android-database-sqlcipher`), passphrase 32 byte random |
| Khóa DB | — | Keystore alias `openvault_db_key_v1`, AES-256-GCM, StrongBox-ưu-tiên, fallback TEE; **không** `setInvalidatedByBiometricEnrollment` (mất key = mất bản local của dữ liệu chưa sync — xem `BiometricKeyManager`) |
| Lưu passphrase | — | Base64 → seal bằng DB Keystore key → lưu trong EncryptedSharedPreferences (`DatabaseKeyManager`, `commit()` đồng bộ trước khi tạo DB) |
| SharedPreferences (`openvault_prefs_v1`) | Plaintext XML (email, server URL, PII profile/avatar, lockout state…) | EncryptedSharedPreferences (`androidx.security:security-crypto:1.0.0`, AES-256-SIV keys / AES-256-GCM values, master key `openvault_master_key_v1`); file plaintext cũ được migrate rồi xóa |
| Migration DB | `fallbackToDestructiveMigration` đã bỏ ở PR #1 (fail loudly) | Giữ nguyên: không destructive migration; thêm migration plaintext → mã hóa, giữ nguyên schema version 2 |

## 2. Migration plaintext → mã hóa (lần mở app đầu tiên sau cập nhật)

`OpenVaultDatabase.create()`:

1. Khôi phục migration bị gián đoạn trước đó (nếu có).
2. Lấy/tạo passphrase (`DatabaseKeyManager`).
3. Nếu file DB hiện tại là plaintext (header `SQLite format 3\0`):
   mở bằng Room thường → đọc toàn bộ folders/ciphers/Safe config/items →
   đóng → đổi tên file sang `*.plaintext-backup` (đặt cờ pending trước
   khi đổi tên để crash giữa chừng vẫn khôi phục được).
4. Tạo DB mã hóa bằng `SupportFactory(passphrase)` (schema v2, giữ nguyên).
5. Ghi snapshot vào DB mã hóa, **verify số dòng khớp** rồi mới shred bản
   backup plaintext (ghi đè 0 → fsync → xóa) và xóa cờ pending. Số dòng
   lệch → throw, giữ bản backup.

Không mất dữ liệu user cũ nếu làm đúng quy trình: bản plaintext chỉ bị xóa
sau khi bản mã hóa đã verify khớp.

## 3. Migration prefs plaintext → mã hóa

`AppPreferences` khởi tạo `EncryptedPrefs` rồi chạy
`LegacyPrefsMigration.migrateIfNeeded()`:

- Chỉ copy key **chưa có** trong file mã hóa (chạy lại sau khi gián đoạn
  không ghi đè giá trị mới bằng giá trị cũ).
- `commit()` đồng bộ + verify mọi key đọc lại được → mới xóa file plaintext
  bằng `deleteSharedPreferences`. Thất bại ở bước nào thì giữ file cũ và
  thử lại lần mở app sau.
- Giá trị đã seal `ks1:` (token, PIN record, avatar/profile) copy nguyên
  văn, code unseal cũ vẫn chạy.

## 4. Đường khôi phục khi hỏng

| Tình huống | Hành vi |
|---|---|
| Keystore mất key DB (sealed passphrase không giải được) | File DB mã hóa được quarantine sang `*.unreadable-<epochMs>` (không xóa), tạo passphrase mới + DB trống; user đăng nhập lại, sync từ server |
| Migration DB gián đoạn (crash giữa chừng) | Lần mở sau restore bản `*.plaintext-backup` về tên chính, migrate lại từ đầu |
| File prefs mã hóa / master key hỏng | Xóa cả hai, thử tạo lại một lần; mất toàn bộ prefs (đăng nhập lại, sync lại). Vẫn throw nếu Keystore hỏng hẳn — không fallback về plaintext |
| Schema đổi sau này mà thiếu `Migration` | Room throw (fail loudly), không xóa dữ liệu |

## 5. Checklist bắt buộc trước phát hành (chưa làm được ở đây)

- [ ] `./gradlew assembleDebug` pass (kiểm tra SQLCipher 4.5.4 + Room 2.7.1
  + security-crypto 1.0.0 tương thích, ProGuard rules đủ).
- [ ] `./gradlew testDebugUnitTest` pass (test mới: `DigitalAssetLinksVerifierTest`,
  `CertificatePinningTest`, `PasskeyCryptoEngineTest` mở rộng).
- [ ] Cài đè lên bản 0.8.0 **có dữ liệu thật** (vault + Vault+ items): mở
  app, kiểm tra số item/folder khớp, đăng nhập lại không cần thiết, file
  `openvault_encrypted.db` không còn đọc được bằng `sqlite3` thường,
  file `openvault_prefs_v1.xml` đã biến mất, không còn file
  `*.plaintext-backup`.
- [ ] Test trên máy **không có StrongBox** (fallback TEE) và máy đã bật
  khóa màn hình; test kill app giữa lúc migrate (khó ép — ít nhất kiểm tra
  cờ pending khôi phục được).
- [ ] Test đăng xuất → đăng nhập lại, đổi PIN, biometric sau khi thêm vân
  tay mới (token key bị vô hiệu → đăng nhập lại; DB key không bị vô hiệu).
- [ ] Kiểm tra dung lượng/tốc độ: SQLCipher overhead trên DB lớn, lần mở
  đầu sau migrate.

## 6. Giới hạn đã biết

- Ghi đè 0 trước khi xóa file plaintext là best-effort trên flash
  (wear-levelling có thể giữ block cũ). Xóa file thì chắc chắn, không khôi
  phục được bằng cách thường.
- Nếu user chưa từng sync lên server (chỉ có dữ liệu local) mà mất key DB
  thì dữ liệu local mất theo — chấp nhận được vì OpenVault là self-hosted
  có server, nhưng nên nhắc user backup trước khi cập nhật bản này.
