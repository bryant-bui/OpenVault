# Certificate Pinning — hướng dẫn lấy pin thật và xoay pin

> Trạng thái (follow-up 29/11/2026): hạ tầng pinning đã hoàn thiện (OkHttp
> `CertificatePinner` theo host, UI nhập pin trong Settings → Advanced, cảnh
> báo thiếu pin dự phòng, validate pin đầy đủ). **Chưa có pin thật nào được
> cấu hình** — `DEFAULT_PINS` rỗng và chưa có pin nào nhập tay. Vì OpenVault
> là self-hosted (server URL do user tự nhập, không có domain production cố
> định trong code) nên **không được hardcode pin giả**. Khi chưa có pin cho
> host hiện tại, app dùng TLS hệ thống bình thường (pinning mặc định BẬT
> nhưng không có tác dụng cho tới khi có pin). Nội dung vault vẫn E2EE nên
> MITM bằng CA bị compromise không đọc được plaintext vault — nhưng có thể
> thấy token/hash. Người vận hành/người dùng cần tự lấy và cấu hình pin thật của domain server mình trong Settings → Advanced.

## 1. Lấy SPKI pin thật bằng openssl

Chạy trên máy tính (macOS/Linux/Windows Git Bash), thay `HOST` bằng domain
thật của server (vd `vault.example.com`):

```bash
# Pin lá (leaf) — chứng chỉ đầu tiên của server
echo | openssl s_client -connect HOST:443 -servername HOST 2>/dev/null \
  | openssl x509 -pubkey -noout \
  | openssl pkey -pubin -outform der \
  | openssl dgst -sha256 -binary | openssl enc -base64

# Pin trung gian (intermediate) — lấy toàn bộ chain, hash public key của cert thứ 2
echo | openssl s_client -connect HOST:443 -servername HOST -showcerts 2>/dev/null \
  | awk '/BEGIN CERTIFICATE/,/END CERTIFICATE/ {print} /---/ {n++} n==1' \
  > /tmp/intermediate.pem
openssl x509 -in /tmp/intermediate.pem -pubkey -noout \
  | openssl pkey -pubin -outform der \
  | openssl dgst -sha256 -binary | openssl enc -base64
```

Mỗi lệnh in ra một chuỗi base64 44 ký tự. Pin trong app có dạng
`sha256/<chuỗi đó>`. Kiểm tra nhanh: pin hợp lệ phải pass
`CertificatePinning.validatePin` (prefix `sha256/` + base64 44 ký tự giải
mã ra đúng 32 byte) — app từ chối pin sai định dạng ngay khi nhập.

Lưu ý với Cloudflare Workers: chain đằng sau custom domain có thể đổi khi
Cloudflare xoay chứng chỉ, vì vậy **luôn cấu hình cả pin lá + pin trung
gian + pin dự phòng** (mục 3), và đừng chỉ pin mỗi lá.

## 2. Nhập pin vào app

Settings → Advanced → "Pin cho máy chủ hiện tại" → nhập mỗi dòng một host:

```
vault.example.com sha256/<pin-lá>, sha256/<pin-trung-gian>, sha256/<pin-dự-phòng>
```

App báo "thiếu pin dự phòng" khi một host chỉ có 1 pin. Pin sai sẽ chặn
kết nối tới host đó cho tới khi sửa lại hoặc tắt pinning (toggle "Ghim
chứng chỉ" trong cùng màn hình, kèm cảnh báo MITM).

## 3. Xoay pin (rotation) — quy trình an toàn

1. Chuẩn bị chứng chỉ/khóa mới trên server, lấy pin mới bằng openssl (mục 1).
2. **Trước khi đổi cert trên server:** thêm pin mới vào app (giữ cả pin cũ
   + pin mới trong danh sách của host đó), phát hành bản app mới, chờ user
   cập nhật.
3. Đổi cert trên server. App chấp nhận cả pin cũ và pin mới trong giai đoạn
   chuyển tiếp.
4. Sau khi chắc chắn mọi user đã lên bản app có pin mới, gỡ pin cũ khỏi
   danh sách.
5. **Không bao giờ** chỉ có đúng 1 pin đang dùng rồi đổi cert cùng lúc —
   app sẽ từ chối kết nối và user phải tắt pinning tay mới vào lại được.

## 4. Tắt pinning khi dùng server tự host

Nếu server tự host dùng cert tự ký / cert hay đổi / pin chưa đúng: tắt toggle
"Ghim chứng chỉ" trong Settings → Advanced. App hiện cảnh báo rõ ràng rằng
kết nối lúc đó chỉ dựa vào TLS hệ thống (rủi ro MITM nếu có CA lạ được cài
trên máy). Bật lại ngay sau khi pin đã đúng.

## 5. Phạm vi

- Pinning chỉ áp dụng cho API client (`BitwardenApiClient` → `SafeApiClient`
  dùng chung client đó). Favicon loader (Google S2) và
  `DigitalAssetLinksVerifier` (fetch `assetlinks.json` từ RP bất kỳ) dùng
  TLS hệ thống — đúng thiết kế, vì không thể pin host của bên thứ ba.
