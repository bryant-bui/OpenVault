# Security Policy

## Reporting a Vulnerability

If you find a security vulnerability in OpenVault, please report it privately — do not open a public issue.

- Use GitHub's private vulnerability reporting: https://github.com/bryant-bui/OpenVault/security/advisories/new
- Or email: hoangphi.csu@gmail.com

Please include:

- A description of the vulnerability
- Steps to reproduce it
- The affected component (Android app, Chrome extension, Cloudflare Workers backend, cryptography)
- Your assessment of the impact, if any

Reports in English or Vietnamese are both welcome.

## What to Expect

- I will acknowledge your report as soon as I can.
- I will keep you updated while a fix is prepared.
- Please do not disclose the vulnerability publicly until a fix is released (coordinated disclosure).

## Supported Versions

| Version | Supported |
| ------- | --------- |
| Latest release | ✅ |
| Older releases | ❌ Please upgrade to the latest release. |

## Scope

OpenVault is a self-hosted, zero-knowledge password manager. The server only ever sees encrypted blobs — the master password, recovery key and Vault+ PIN never leave your device. Reports about the cryptography, authentication, sync, autofill and backup flows are especially welcome.

Thank you for helping keep OpenVault safe.
