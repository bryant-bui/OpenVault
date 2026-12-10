# Stitch Prompt — OpenVault Liquid Glass System

Copy and paste the prompt below into Stitch when designing or refining OpenVault screens:

```text
Apply a refined, restrained Liquid Glass design system (inspired by iOS 26 Liquid Glass & OpenVault):

1. STRICT USAGE RULE — DO NOT OVERUSE GLASS:
- ONLY apply Liquid Glass to floating chrome/overlay controls that sit above scrolling content: the floating bottom navigation pill, the detached circular '+' button, floating search pills, and bottom sheets/modals.
- Keep ALL content cards, Bento tiles, item rows, and forms as clean, high-contrast MATTE surfaces (solid or very subtle flat cards with crisp 1px borders) so passwords, 2FA codes, and text remain razor-sharp and effortless to read.

2. EXACT LIQUID GLASS MATERIAL (Crystal-Clear Lens, NOT Milky Frosted Glass):
- Make the floating nav bar and '+' button visibly transparent like clear water/glass over the background, never solid white, milky frosted, or solid blue.
- Do NOT use heavy opaque white backgrounds (like 80% white) or heavy blur (backdrop-blur-xl).
- Use crystal-clear translucent glass: background rgba(255, 255, 255, 0.45) in Light Mode (or rgba(32, 36, 47, 0.35) in Dark Mode) with light refraction blur: backdrop-filter: blur(4px) saturate(1.45).
- Directional -45° specular rim: crisp 1px gradient border transitioning from bright white rgba(255, 255, 255, 0.92) at the top-left edge to a subtle Royal Blue tint rgba(65, 105, 225, 0.35) at the bottom-right edge.
- Lens depth: subtle inner top highlight (inset 0 1px 0 rgba(255, 255, 255, 0.92), inset 0 2px 8px rgba(255, 255, 255, 0.25)) and a soft diffused drop shadow (0 8px 20px rgba(0, 0, 0, 0.16)).

3. FLOATING BOTTOM NAV BAR & DETACHED '+' BUTTON:
- Outer nav pill (height ~58px, rounded-full) and detached circular '+' button (58x58px, 15px gap) BOTH use the exact crystal-clear Liquid Glass material above.
- Active tab inside the nav pill: do NOT use solid dark blue with white text. Use a nested soft Royal Blue glass pill (rgba(220, 228, 253, 0.90) in Light Mode, with #3559C6 icon and label; inactive icons #6B778C).
- Detached '+' button: clear Liquid Glass circle with a #4169E1 '+' icon (NOT a solid blue circle).

4. TACTILE & INTERACTIVE WIDGETS (NOT STATIC CARDS):
- Design Bento widgets to be directly interactive right on the surface: tap to copy/toggle, horizontal swipe/drag card stacks or pagers (e.g. Favorites pager), scrubbing on security wave charts, sliding segmented controls, and instant one-tap actions (e.g. Quick Password Generator copy & refresh).
- Dark Mode uses deep dark matte cards with ultra-thin 1px specular borders, reserving luminous Liquid Glass refraction strictly for interactive pills, segmented controls, search/command bars, and floating action buttons.

5. CHROME EXTENSION ADAPTATION (760x580 POPUP & SIDE PANEL):
- For Extension screens, design a crisp 760x580 Master-Detail layout (plus a fluid narrow Side Panel variant) with clear mouse hover states, keyboard-friendly focus rings, and the same selective Liquid Glass + interactive widget language.
```

---

## Định hướng Thiết kế & Quy trình Làm việc (OpenVault UI Direction)

### 1. Triết lý Selective Liquid Glass (Không lạm dụng kính)
- **Light Mode:** Nền sáng thoáng, toàn bộ thẻ nội dung (Bento cards, danh sách tài khoản, 2FA, biểu mẫu) dùng bề mặt **Matte trắng mềm** tương phản cao để mật khẩu và mã 2FA luôn sắc nét, dễ đọc. Chỉ dùng **Liquid Glass** cho lớp điều khiển nổi (*Nav Bar, nút `+`, Search pill nổi, Bottom Sheet/Modal*) và điểm nhấn Hero Card.
- **Dark Mode:** Nền tối sâu gọn gàng, thẻ nội dung tối phẳng có **viền sáng siêu mảnh `1px`**, còn hiệu ứng **Liquid Glass** phát sáng/khúc xạ chỉ tập trung vào các cụm điều khiển tương tác (*segmented pill, thanh command/search, nút tròn hành động, Nav Dock*).

### 2. Widget tương tác trực tiếp (Tactile & Interactive)
- Widget không chỉ để hiển thị tĩnh mà cho phép **chạm, kéo, trượt** trực tiếp ngay trên bề mặt:
  - Vuốt ngang / kéo chồng thẻ (ví dụ: Favorites pager).
  - Scrub trực tiếp trên biểu đồ sóng bảo mật.
  - Kéo trượt segmented control / bộ lọc ngữ cảnh.
  - Chạm 1 lần để dùng ngay (copy TOTP live, tạo & copy mật khẩu nhanh trên Quick Generator).

### 3. Hệ thống Font & Icon đồng bộ (Android + Chrome Extension)
- **Typography:** `Wix Madefor Display` (Display/Headline) + `Instrument Sans` (Title/Body/Label) + `Red Hat Mono` (Passwords, TOTP, số liệu `tabular-nums`).
- **Icon Library:** Dùng thống nhất **Google Material Symbols Outlined** (`FILL 0` trạng thái thường, `FILL 1` trạng thái active) — không tự vẽ tay icon UI.

### 4. Luồng triển khai: Stitch → Antigravity
1. **Stitch:** Hoàn thiện 100% bố cục, luồng màn hình (Android & Chrome Extension) và cơ chế tương tác widget.
2. **Antigravity:** Đọc trực tiếp qua `StitchMCP`, giữ nguyên 100% lõi bảo mật/crypto, xây dựng lại đồng bộ lớp UI bằng Design System thật (`AGSL Liquid Glass` trên Android, `backdrop-filter` + hover/keyboard trên Extension), kiểm chứng trực tiếp trên **Android Compose Preview** và máy ảo SSD **`Medium_Phone_API_35`**.
