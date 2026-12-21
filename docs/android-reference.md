# OpenVault Android reference

Status: approved reference version, 2026-12-21. Android is the source of truth for Extension and future platforms. When older mockups or notes conflict with this file, this file wins.

## Brand

- Logo 1A: royal-blue `#003BC3` rounded square, white split O made from two thick C arcs separated by a vertical slit, small white centre dot.
- Launcher variants: **Mặc định** (blue background, white mark), **Tối** (dark background, white mark), **Sáng** (white background, blue mark). There is no Titan variant.
- Splash logo flies into the unlock icon; no intermediate or duplicate logo.
- Vault+ mark KÉT-3: the split arcs with exactly 8 short dial ticks close around the centre dot. No plus sign and no triangle pointer.

## Visual system

- Font: Be Vietnam Pro for UI text; monospace only for passwords, codes, TOTP and card numbers.
- Theme: System / Light / Dark, default System, persisted. Accent presets apply app-wide; accent surfaces use white foregrounds.
- Icons: Twotone glyphs (soft rounded outline plus translucent layer), consistent optical size. Decorative/settings/folder/type icons use a pale accent circular chip with an accent glyph. Real favicons, user label colours, card colours and semantic status colours keep their own colours.
- Sóng/Lưới background previews sit inside the same 40×40 circular pale-accent chip as the icons above them; dots are accent-coloured, selected stronger than unselected.
- Flat surfaces: no grey outline borders, gradients or drop shadows on ordinary cards/buttons. The Watchtower chart dropdown is the shadow exception.
- Copy is short, plain Vietnamese/English. Avoid duplicate entry points, counters and settings.

## Navigation and sheets

- Liquid Glass bottom nav is final: transparent active pill, elastic slide/stretch, adaptive foreground over changing backdrops, bold adaptive `+`, visible on Home/Vault+/Kho. Footer progressive blur stays off. Do not replace it with solid white or add opacity, outline or drop shadow.
- Home, Vault+ and Kho nav icons share the Twotone language and optical weight.
- Bottom sheets: page behind shrinks (about 0.888), blurs and dims, top edge below the status bar; title above an evenly inset inner frame; divider rows; selected state is an accent circle with a clear Twotone tick. Add sheets on Home/Vault+/Kho keep the shrink presentation without the inner frame. Back closes one step only.
- Language sheet: every language name is Regular weight, including the selected one; selection is shown only by the tick. Unavailable languages are muted with “Sắp có”.

## Key behaviours

- Username-or-email login is verified working. Existing accounts backfill username after an email/master-password unlock.
- Trash: no per-row action icons and no left type icon. Swipe right to restore (with Undo), swipe left to permanently delete (with confirmation). Titles stay readable across the full row; expiry/type are secondary. Auto-delete after 30 days.
- Ordinary actions feel instant: optimistic local UI, encrypted durable outbox, background sync and retry. Never route auth/network/unknown errors into create-new or empty states.
- Vault+ quota is 10 GB total with a 5 MB per-file cap. Vault+ stays unlocked across tab switches and locks by button, timer, sign-out or full exit. Every fingerprint tap requires a fresh fingerprint-only scan.
- Web passkey sign-in is three steps with one fingerprint in the same flow. Native in-app Android passkeys are implemented but unverified on a third-party app; testing was skipped because no supporting app was available. Do not claim native passkey support as device-verified.
- Keep Bitwarden-standard encryption exactly. Never commit private server URLs, personal email, real names, tokens or other secrets to the public repo.

## Extension parity

The Chrome Extension follows this Android reference for logo, Vault+ mark, Twotone icons, accent chips, theme, typography, plain copy, username-or-email login, PIN unlock, autofill/passkey/save flows and the Vault+ 10 GB / 5 MB limits.
