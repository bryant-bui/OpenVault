# OpenVault roadmap

## Current status

Wave 1 is implemented:

- Flutter Android app (the approved reference implementation), with Kotlin only for Android system bridges such as Autofill, Credential Manager passkeys, biometrics, share and print.
- Cloudflare Workers + D1 + R2 backend storing encrypted data only.
- Shared Rust cryptography core used by the Flutter app, with TypeScript implementations for the backend/extension and shared test vectors in `spec/test-vectors.json`.
- Chrome MV3 extension aligned with the Android design and behaviour.

Current design and behaviour rules live in [android-reference.md](android-reference.md). Cryptography and backup formats live in [crypto-spec.md](crypto-spec.md) and [backup-encryption.md](backup-encryption.md).

## On hold: Wave 2

iOS and Desktop are intentionally on hold until Wave 1 has been verified in real use and a new release is published. Do not start these as drive-by work:

- iOS app build through a macOS CI runner, Swift AutoFill credential provider, App Group and Keychain sharing.
- Desktop apps for Windows, macOS and Linux, including system tray, global quick access, OS keychain integration and Chrome Native Messaging.
- Extension unlock through Windows Hello / Touch ID via the desktop app.

When Wave 2 resumes, keep the existing invariants: Bitwarden-compatible encryption, on-device decryption, no plaintext secrets on the server, fingerprint-only biometric unlock where the platform supports restricting it, and the Android app as the design reference.
