<div align="center">

<img src="../../docs/screenshots/banner.png" alt="OpenVault — Làm chủ mật khẩu của bạn. Mã hóa mọi nơi." width="860" />

<br/>

<img src="../../docs/screenshots/icon.png" width="94" alt="OpenVault" />

# OpenVault

Trình quản lý mật khẩu mã nguồn mở, Zero-Knowledge miễn phí cho Android và Chrome.<br/>
Tự host kho dữ liệu trên Cloudflare Workers, mở khóa bằng sinh trắc học hoặc PIN, và tự động điền mật khẩu, 2FA &amp; Passkey mọi nơi.

<br/>

<p>
  <img alt="Android 9.0+" src="https://img.shields.io/badge/Android-9.0%2B-3DDC84?style=flat&logo=android&logoColor=white" />
  <img alt="Chrome MV3" src="https://img.shields.io/badge/Chrome-MV3-4285F4?style=flat&logo=googlechrome&logoColor=white" />
  <img alt="Cloudflare Workers" src="https://img.shields.io/badge/Cloudflare-Workers%20%2B%20D1%20%2B%20R2-F38020?style=flat&logo=cloudflare&logoColor=white" />
  <a href="../../LICENSE"><img alt="License MIT" src="https://img.shields.io/badge/License-MIT-0C74F2?style=flat" /></a>
  <a href="https://github.com/bryant-bui/OpenVault/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/bryant-bui/OpenVault?style=flat&color=60A5FA&labelColor=181717&logo=github" /></a>
</p>

<p>
  <a href="https://deploy.workers.cloudflare.com/?url=https://github.com/bryant-bui/OpenVault/tree/main/backend"><img src="https://deploy.workers.cloudflare.com/button" alt="Deploy to Cloudflare" height="34" /></a>
  &nbsp;
  <a href="https://ko-fi.com/bryantbui"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Ủng hộ tôi trên Ko-fi" height="34" /></a>
</p>

<sub><a href="../../README.md">English</a> · <b>Tiếng Việt</b></sub>

<br/>
<br/>

<img src="../../docs/screenshots/showcase/android-01-home.png" width="196" alt="Kho mật khẩu sẵn sàng mọi lúc" />
<img src="../../docs/screenshots/showcase/android-02-detail.png" width="196" alt="Mật khẩu, 2FA và Passkey" />
<img src="../../docs/screenshots/showcase/android-03-watchtower.png" width="196" alt="Điểm sức khỏe bảo mật Watchtower" />
<img src="../../docs/screenshots/showcase/android-04-unlock.png" width="196" alt="Mở khóa cửa kho bằng PIN và vân tay" />

<br/>

<img src="../../docs/screenshots/showcase/ext-01-vault.png" width="400" alt="Giao diện Master-Detail và tự động điền tức thì" />
<img src="../../docs/screenshots/showcase/ext-02-generator.png" width="400" alt="Trình tạo mật khẩu trượt ngang và mã 2FA trực tiếp" />

<br/>

<details>
<summary><sub><b>Ảnh chụp màn hình gốc</b> trực tiếp từ ứng dụng Android &amp; tiện ích Chrome</sub></summary>
<br/>

<img src="../../docs/screenshots/android/01-home.png" width="196" alt="Trang chủ Android" />
<img src="../../docs/screenshots/android/02-detail.png" width="196" alt="Chi tiết mục Android" />
<img src="../../docs/screenshots/android/03-watchtower.png" width="196" alt="Watchtower Android" />
<img src="../../docs/screenshots/android/04-unlock.png" width="196" alt="Màn hình mở khóa cửa kho Android" />

<sub><b>Trang chủ</b> &nbsp;·&nbsp; <b>Chi tiết tài khoản</b> &nbsp;·&nbsp; <b>Watchtower</b> &nbsp;·&nbsp; <b>Mở khóa cửa kho</b></sub>

<br/>
<br/>

<img src="../../docs/screenshots/android/05-items.png" width="196" alt="Danh mục và thư mục Android" />
<img src="../../docs/screenshots/android/06-generator.png" width="196" alt="Trình tạo mật khẩu Android" />
<img src="../../docs/screenshots/android/07-onboarding.png" width="196" alt="Giới thiệu ban đầu Android" />
<img src="../../docs/screenshots/android/08-home-light.png" width="196" alt="Giao diện Sáng Android" />

<sub><b>Danh mục &amp; thư mục</b> &nbsp;·&nbsp; <b>Tạo mật khẩu</b> &nbsp;·&nbsp; <b>Chào mừng</b> &nbsp;·&nbsp; <b>Chế độ sáng</b></sub>

<br/>
<br/>

<img src="../../docs/screenshots/extension/01-vault-dark.png" width="390" alt="Tiện ích Chrome chế độ tối" />
<img src="../../docs/screenshots/extension/02-generator-dark.png" width="390" alt="Trình tạo mật khẩu trượt ngang trên Chrome" />

<sub><b>Kho mật khẩu &amp; 2FA (Tối)</b> &nbsp;·&nbsp; <b>Trình tạo mật khẩu trượt ngang</b></sub>

<br/>
<br/>

<img src="../../docs/screenshots/extension/03-watchtower-dark.png" width="390" alt="Watchtower trên Chrome" />
<img src="../../docs/screenshots/extension/04-unlock-dark.png" width="390" alt="Mở khóa PIN 3+3 trên Chrome" />

<sub><b>Kiểm tra Watchtower</b> &nbsp;·&nbsp; <b>Mở khóa PIN 3+3</b></sub>

<br/>
<br/>

<img src="../../docs/screenshots/extension/05-vault-light.png" width="430" alt="Tiện ích Chrome chế độ sáng" />
&nbsp;
<img src="../../docs/screenshots/extension/06-sidepanel-dark.png" width="202" alt="Bảng điều khiển Side Panel" />

<sub><b>Popup chế độ sáng</b> &nbsp;·&nbsp; <b>Chrome Side Panel cố định</b></sub>

</details>

</div>

## Bắt đầu trong 5 phút (không cần viết code)

Bạn **không** cần mở terminal, không cần cài Node.js và không cần kinh nghiệm lập trình để tự chạy máy chủ OpenVault. Mọi thao tác đều thực hiện trên trình duyệt với tài khoản GitHub và Cloudflare miễn phí.

> **Lưu ý trước khi bấm:** **Workers** và cơ sở dữ liệu **D1** trên Cloudflare hoàn toàn miễn phí và không cần thẻ. **R2** (lưu tệp mã hóa Vault+ và bản sao lưu hằng ngày) miễn phí 10 GB/tháng, nhưng Cloudflare yêu cầu bạn thêm phương thức thanh toán một lần trong mục **R2 Object Storage** để kích hoạt trước khi tạo bucket lần đầu.

1. **Bấm Deploy to Cloudflare**

   [![Deploy to Cloudflare](https://deploy.workers.cloudflare.com/button)](https://deploy.workers.cloudflare.com/?url=https://github.com/bryant-bui/OpenVault/tree/main/backend)

   Đăng nhập **GitHub** và **Cloudflare** khi được yêu cầu. Cloudflare sẽ sao chép thư mục `backend/` thành một repo mới trên tài khoản GitHub của bạn, giữ nguyên lệnh deploy mặc định (`npm run deploy` — tự chạy migration tạo bảng D1 rồi triển khai máy chủ), và bật tự động deploy lại mỗi khi bạn push lên `main`. Bấm **Deploy**.

   > *Ghi chú:* Nếu màn hình cài đặt hỏi `JWT_SIGNING_SECRET` và `PASSWORD_PEPPER`, bạn có thể nhập luôn hai chuỗi ngẫu nhiên ở bước đó (xem Bước 3) hoặc thêm trong trang quản trị Cloudflare ngay sau khi deploy xong.

2. **Kiểm tra máy chủ và lưu trữ đã được tạo**

   Trong Cloudflare Dashboard, mở **Workers & Pages** và xác nhận:
   - Worker **`openvault-api`** đã xuất hiện.
   - Cơ sở dữ liệu D1 **`openvault-db`** đã có trong **Storage & Databases → D1 SQL Database** (toàn bộ 3 file migration đã được tự động áp dụng khi deploy).
   - Hai bucket R2 **`openvault-backups`** và **`openvault-safe`** đã có trong **R2 Object Storage** — mở phần **Settings** của từng bucket và đảm bảo **Public Development URL** / truy cập công khai đang **tắt** (mặc định là riêng tư).

3. **Thêm 2 secret bắt buộc (và mở đăng ký tạm thời)**

   Để đảm bảo an toàn, OpenVault **chủ động từ chối khởi động** cho đến khi bạn cấu hình hai chuỗi bí mật ngẫu nhiên độc lập (tối thiểu 32 ký tự mỗi chuỗi; khuyến nghị từ 48 ký tự trở lên):
   - **Cách tạo không cần terminal:** Mở một trình tạo mật khẩu uy tín như [Bitwarden Password Generator](https://bitwarden.com/password-generator/). Đặt độ dài từ **48** ký tự trở lên (chữ cái + số) và tạo **hai chuỗi hoàn toàn khác nhau**. Không bao giờ lưu vào Git hay chia sẻ với ai.
   - *(Dành cho người dùng kỹ thuật)* Chạy lệnh `node -e "console.log(require('node:crypto').randomBytes(48).toString('base64url'))"` hai lần trong terminal.

   Sau đó vào **Workers & Pages → `openvault-api` → Settings → Variables and Secrets** và bấm **Add**:
   - Thêm **`JWT_SIGNING_SECRET`** — chọn loại **Secret** và dán chuỗi ngẫu nhiên thứ nhất.
   - Thêm **`PASSWORD_PEPPER`** — chọn loại **Secret** và dán chuỗi ngẫu nhiên thứ hai (khác chuỗi thứ nhất).
   - Tìm biến **`ALLOW_SIGNUP`** trong cùng danh sách, sửa tạm từ `false` thành **`true`** (chỉ để bạn tạo tài khoản cá nhân của mình), rồi bấm **Save / Deploy**.

4. **Kiểm tra máy chủ đã hoạt động**

   Mở địa chỉ `https://openvault-api.<subdomain-cua-ban>.workers.dev/health` trên trình duyệt (bạn có thể sao chép đúng URL `*.workers.dev` ở trang **Overview** của Worker). Nếu thấy dòng sau là thành công:

   ```json
   {"status":"ok","service":"openvault-api"}
   ```

   *(Trước khi thêm đủ 2 secret, Worker cố tình báo lỗi khởi động thay vì chạy với cấu hình yếu.)*

5. **Kết nối ứng dụng và khóa đăng ký lại**

   Mở **ứng dụng OpenVault trên Android** hoặc **tiện ích Chrome**, chọn **Tạo tài khoản** (hoặc nhập **Địa chỉ máy chủ** trong cài đặt), dán URL `https://openvault-api.<subdomain-cua-ban>.workers.dev`, rồi đăng ký tài khoản cá nhân của bạn.

   Ngay sau khi đăng ký xong, quay lại **Workers & Pages → `openvault-api` → Settings → Variables and Secrets**, đổi **`ALLOW_SIGNUP`** về **`false`**, kiểm tra **`MAX_USERS`** đang là **`1`**, rồi lưu lại. Từ lúc này không ai khác có thể đăng ký trên máy chủ của bạn nữa.

### Nút bấm tự động làm gì — và KHÔNG làm gì

- **Tự động làm:** sao chép `backend/` về tài khoản GitHub của bạn, bật Cloudflare Workers Builds tự động deploy lại khi push lên `main`, tạo Worker `openvault-api` (kèm Cron sao lưu hằng ngày `03:00 UTC`), tạo D1 `openvault-db` + R2 `openvault-backups` & `openvault-safe`, và chạy cả 3 migration D1 một cách an toàn (`npm run deploy`).
- **KHÔNG tự làm:** tự sinh `JWT_SIGNING_SECRET` hay `PASSWORD_PEPPER` (bạn tự tạo và dán 1 lần), kích hoạt thanh toán R2 trên tài khoản Cloudflare mới tinh, tạm mở `ALLOW_SIGNUP=true` cho lần đăng ký đầu tiên, gắn tên miền riêng (tùy chọn tại **Settings → Domains & Routes**), hoặc kiểm tra quyền riêng tư của bucket R2.

## Tải về &amp; Cài đặt (người dùng kỹ thuật)

| Nền tảng | Phiên bản | Trạng thái |
|---|---|---|
| Android 9.0+ | `0.0.1-alpha` | Hỗ trợ (`io.openvault.app`) |
| Chrome / Edge / Brave (MV3) | `0.0.1` | Hỗ trợ (`extension/dist`) |
| Backend Cloudflare Workers | `0.0.1` | Hỗ trợ (`Workers + D1 + R2`) |

### Backend tự host (CLI)

Yêu cầu Node.js `>= 22.18` và tài khoản Cloudflare. [`backend/cloudflare.config.ts`](../../backend/cloudflare.config.ts) là file cấu hình chuẩn (canonical) cho thao tác `cf` cục bộ; [`backend/wrangler.toml`](../../backend/wrangler.toml) là bản sao đồng bộ dành cho nút Deploy và Workers Builds (`npm run deploy:ci`, dùng `wrangler` vì `cf d1 migrations apply` yêu cầu UUID cố định của D1 thay vì tên binding `DB`).

```bash
npm install --global cf
cf auth login

cd backend
# Tạo cơ sở dữ liệu D1 và các bucket R2 (đổi apac sang khu vực gần bạn nếu muốn)
cf d1 create --name openvault-db --primary-location-hint apac
cf r2 buckets create --name openvault-backups --location-hint apac
cf r2 buckets create --name openvault-safe --location-hint apac

# Chạy migration cho D1 bằng UUID trả về từ lệnh `cf d1 create`
cf d1 migrations apply <YOUR_D1_DATABASE_UUID> --dir ./migrations

# Tạo file secrets tạm, triển khai Worker + secrets, rồi xóa ngay file tạm
node -e "const c=require('node:crypto'),fs=require('node:fs'); fs.writeFileSync('.secrets.tmp.json', JSON.stringify({ JWT_SIGNING_SECRET: c.randomBytes(48).toString('base64url'), PASSWORD_PEPPER: c.randomBytes(48).toString('base64url') }), { mode: 0o600 });"
cf deploy --secrets-file .secrets.tmp.json
rm .secrets.tmp.json
```

> **Mẹo:** Đặt tạm `ALLOW_SIGNUP: bindings.text("true")` trong [`backend/cloudflare.config.ts`](../../backend/cloudflare.config.ts) (hoặc trên Dashboard) để đăng ký tài khoản cá nhân, sau đó đổi lại thành `"false"` và chạy `cf deploy` lần nữa. Luôn giữ `backend/wrangler.toml` đồng bộ khi sửa `backend/cloudflare.config.ts`.

### Danh sách kiểm tra secrets &amp; xoay vòng (Production)

Worker kiểm tra và dừng ngay khi khởi động nếu thiếu secret hoặc secret ngắn hơn 32 ký tự (`validateRequiredSecrets` trong [`backend/src/security/env-validation.ts`](../../backend/src/security/env-validation.ts)):

- [ ] `JWT_SIGNING_SECRET` — ≥32 ký tự ngẫu nhiên (khuyến nghị 48+). Cấu hình qua Dashboard hoặc `npx wrangler secret put JWT_SIGNING_SECRET --name openvault-api` (hoặc `cf deploy --secrets-file`).
- [ ] `PASSWORD_PEPPER` — ≥32 ký tự ngẫu nhiên, độc lập với `JWT_SIGNING_SECRET`.
- [ ] `JWT_SIGNING_SECRET_PREVIOUS` — chỉ dùng khi xoay vòng JWT: đặt bằng secret cũ (≥32 ký tự) **trước** khi deploy `JWT_SIGNING_SECRET` mới, rồi gỡ bỏ ở lần deploy tiếp theo. Đổi `PASSWORD_PEPPER` làm vô hiệu hash mật khẩu hiện có nên chỉ thực hiện cùng lúc với đổi mật khẩu chính.
- [ ] `ALLOW_SIGNUP=false` và `MAX_USERS=1` sau khi đã tạo tài khoản cá nhân.
- [ ] Các bucket R2 (`openvault-backups`, `openvault-safe`) **không công khai** trên Cloudflare Dashboard (xem [`docs/backup-encryption.md`](../../docs/backup-encryption.md)).
- [ ] Giá trị test trong [`backend/vitest.config.ts`](../../backend/vitest.config.ts) chỉ dành riêng cho Miniflare test, tuyệt đối không dùng cho production.

### Tiện ích Chrome

```bash
npm install
npm run build:extension
```

1. Mở `chrome://extensions/` trên Chrome, Edge hoặc Brave.
2. Bật **Chế độ dành cho nhà phát triển** (Developer mode) ở góc trên phải.
3. Chọn **Tải tiện ích đã giải nén** (Load unpacked) và chọn thư mục `extension/dist`.
4. Ghim **OpenVault** lên thanh công cụ và kết nối tới địa chỉ Cloudflare Worker của bạn.

### Ứng dụng Android

Mở thư mục `android/` trong Android Studio hoặc biên dịch trực tiếp bản release APK bằng Gradle (JDK 17+):

```bash
cd android
./gradlew :app:assembleRelease
```

## Tính năng nổi bật

<table>
<tr>
<td width="50%" valign="top">

### Ứng dụng Android

- Giao diện Material 3 phẳng **lấy cảm hứng từ 1Password** (đen OLED / sáng), tối ưu **màn hình gập &amp; máy tính bảng** với bố cục 2 khung
- **Mở khóa cửa kho** xoay lỗ khóa 90°, sinh trắc học Android Keystore và PIN 6 chữ số
- **`AutofillService`** toàn hệ thống, **Passkey 1 chạm Android 14+**, và **mã 2FA (TOTP)** kèm máy quét QR CameraX
- **Vault+**: két bảo mật phụ tách biệt bằng mã PIN riêng, lưu tệp, giấy tờ, PDF và ảnh mã hóa đầu cuối trên R2
- **12 loại Ghi chú bảo mật tùy biến** (API Credential, Cơ sở dữ liệu, Máy chủ, Chìa khóa SSH, Mạng WiFi, Tài khoản ngân hàng, Ví tiền điện tử, Bằng lái xe, Hồ sơ y tế, Thẻ thành viên, Chương trình thưởng, SSN — bên cạnh Ghi chú, Phần mềm, Passport, ID Card)
- Lưu đệm **Room mã hóa ngoại tuyến**, điểm sức khỏe **Watchtower**, `FLAG_SECURE`, và hỗ trợ Tiếng Việt / Tiếng Anh

</td>
<td width="50%" valign="top">

### Tiện ích Chrome

- Popup **Manifest V3** dạng Master-Detail (`Ctrl+Shift+Y`) và **Side Panel** cố định
- **Tự động điền tức thì** (`Ctrl+Shift+L`), mở khóa inline và gợi ý mật khẩu mạnh cho Đăng nhập, Thẻ, Danh tính, 2FA và Basic Auth
- Cầu nối **WebAuthn Passkey MAIN-world** đồng bộ mã hóa giữa Chrome và Android
- **Vault+** lưu trữ và xem trước phóng to ảnh/PDF/tệp mã hóa kèm khóa khôi phục, cùng đầy đủ **12 loại Ghi chú bảo mật tùy biến**
- **Trình tạo mật khẩu trượt ngang**, **Watchtower** cục bộ và màn hình **PIN 3+3**
- Nhập 1 chạm từ **Proton Pass** (ZIP / JSON / CSV) và **Bitwarden JSON**, cùng sao lưu R2 mã hóa phía client

</td>
</tr>
<tr>
<td width="50%" valign="top">

### Mã hóa Zero-Knowledge

- Xây dựng theo **Giao thức &amp; API chính thức của Bitwarden** với bộ vector kiểm thử dùng chung tại [`spec/test-vectors.json`](../../spec/test-vectors.json) cho cả TypeScript và Kotlin
- Tạo khóa phía client bằng **Argon2id** (64 MiB, 3 vòng lặp, 4 luồng) hoặc **PBKDF2-SHA256** (600.000 vòng)
- Mã hóa xác thực Type 2 **AES-256-CBC + HMAC-SHA256** theo thời gian hằng và RFC 5869 **HKDF-Expand** (`"enc"` / `"mac"`)
- **Passkey ES256 P-256**, **tự hủy PIN** sau 5 lần sai, và phong bì tệp **Vault+** AES-256-GCM (`OVSF:v1`)

</td>
<td width="50%" valign="top">

### Backend tự host

- Serverless gần như miễn phí trên **Cloudflare Workers** (Hono) + **D1** (SQLite) + **R2**
- Tự động chụp **Snapshot R2 Zero-Knowledge** hằng ngày (`03:00 UTC`) kèm SHA-256, dọn sau 30 ngày, và hỗ trợ upload bản sao lưu `.ovbk` mã hóa phía client
- Khóa cá nhân một người dùng (`MAX_USERS=1`) và chặn đăng ký công khai (`ALLOW_SIGNUP=false`)
- Lưu băm mật khẩu server với muối ngẫu nhiên **PBKDF2-SHA256** + pepper (`timingSafeEqual`), JWT gắn `security_stamp`, xoay vòng refresh token với **thu hồi chuỗi khi bị đánh cắp**, và giới hạn brute-force trên D1

</td>
</tr>
</table>

## Kiến trúc

```text
OpenVault/
├── spec/                    # Đặc tả mật mã tương thích Bitwarden & vector kiểm thử dùng chung
├── packages/crypto-core/    # Thư viện mật mã TypeScript dùng chung (Argon2id/PBKDF2, Type 2, TOTP, Passkey, Importers)
├── backend/                 # Cloudflare Workers (Hono) + D1 (SQLite) + R2 Daily Cron Backups
├── extension/               # Tiện ích Chrome (Manifest V3, React 19 + Tailwind CSS v4)
└── android/                 # Ứng dụng Android (Kotlin + Jetpack Compose + Room + Autofill + Passkeys)
```

## Bảo mật &amp; Quyền riêng tư

Mật khẩu chính (Master Password), khóa chính và dữ liệu giải mã **không bao giờ rời khỏi thiết bị của bạn**. Mọi dữ liệu kho đều được mã hóa cục bộ trước khi đồng bộ, và `backend/src/services/backup.ts` loại bỏ hoàn toàn password hash cũng như refresh token khỏi bản sao lưu R2 hằng ngày. Bộ nhớ tạm (clipboard) tự xóa sau thời gian cấu hình, và mở khóa PIN tự xóa khóa PIN cục bộ khi nhập sai quá giới hạn.

Trên Android, `allowBackup="false"` ngăn sao lưu dữ liệu qua đám mây hệ thống, `FLAG_SECURE` chặn chụp hoặc quay màn hình mặc định, `USE_BIOMETRIC` gắn chặt việc mở khóa với Android Keystore phần cứng, `CAMERA` chỉ dùng khi bạn chủ động quét mã QR 2FA, và `INTERNET` chỉ kết nối tới Cloudflare Worker do bạn làm chủ (cùng tùy chọn tải favicon trang web có thể tắt trong Cài đặt). Xem chi tiết mô hình bảo mật tại [`spec/crypto-spec.md`](../../spec/crypto-spec.md).

## Đóng góp

Mọi báo lỗi, ý tưởng cải tiến và Pull Request đều được hoan nghênh. Với các thay đổi lớn, vui lòng mở Issue thảo luận trước.

```bash
# Cài đặt thư viện và chạy toàn bộ kiểm tra TypeScript & unit test
npm install
npm run typecheck
npm test

# Chạy máy chủ Cloudflare Workers + D1 cục bộ
cp backend/.dev.vars.example backend/.dev.vars
cd backend
npx cf d1 migrations apply openvault-db --local
npx cf dev

# Chạy unit test & kiểm tra vector mật mã trên Android
cd android
./gradlew :app:testDebugUnitTest
```

## Giấy phép

OpenVault là phần mềm mã nguồn mở phát hành theo [Giấy phép MIT](../../LICENSE).

## Lịch sử Star

<a href="https://www.star-history.com/?repos=bryant-bui%2FOpenVault&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=bryant-bui/OpenVault&type=date&theme=dark&legend=top-left" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=bryant-bui/OpenVault&type=date&legend=top-left" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=bryant-bui/OpenVault&type=date&legend=top-left" />
 </picture>
</a>
