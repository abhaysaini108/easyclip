# Security Policy

Easyclip runs locally on your own computer (`127.0.0.1`). It does not upload your videos, transcripts, cookies, or personal settings anywhere.

## Repository Separation & Source Protection
- **`abhaysaini108/easyclip` (Public):** Product website (`https://abhaysaini108.github.io/easyclip/`), documentation, licenses, installer wrappers, and compiled official Windows release packages + `SHA256SUMS.txt` + `SHA256SUMS.txt.sig` + `release-manifest.json.sig` + `release-signing-public.xml`. No raw proprietary Python backend source files are published here.
- **`abhaysaini108/easyclip-core` (Private):** Complete application source code, unit/end-to-end tests, and compilation/packaging scripts.

## Official Release Verification & Updates
1. Download Easyclip only from official GitHub Releases: `https://github.com/abhaysaini108/easyclip/releases/latest`.
2. Both `install.ps1` (called by `Easyclip-Setup.bat`) and the built-in updater (`updater.py`) enforce **RSA-2048 PKCS#1 v1.5 SHA-256 cryptographic signature verification** (`SHA256SUMS.txt.sig`) using ONLY the maintainer's public verification key embedded in the installer/updater, followed by SHA-256 package hash verification (`SHA256SUMS.txt`), **before** any extracted binary or file is written to disk.
3. Manual PowerShell SHA-256 check:
   ```powershell
   Get-FileHash .\Easyclip-Portable-Windows.zip -Algorithm SHA256
   Get-Content .\SHA256SUMS.txt
   ```
4. The built-in updater (`updater.py`) checks only `https://api.github.com/repos/abhaysaini108/easyclip/releases/latest`, enforces HTTPS + official GitHub release hosts, requires a valid `SHA256SUMS.txt.sig`, backs up replaced files to `.update-backup/` for rollback, and preserves `data/`, `models/`, `ffmpeg/`, cache, and logs.

## Current Security Limitations (Transparent Disclosure)
- **Windows Code Signing (Authenticode):** `Easyclip.exe` and `Easyclip-Portable-Windows.zip` are **not** signed with a paid EV/OV Microsoft Authenticode certificate. Windows SmartScreen may display an "Unknown publisher" prompt on first run; rely on the signed manifest verification (`SHA256SUMS.txt.sig` + `SHA256SUMS.txt`) from `https://github.com/abhaysaini108/easyclip/releases/latest`.
- **Cryptographic Release Manifest Key Storage:** The RSA-2048 private signing key is kept strictly offline outside repositories, executables, and build artifacts. Only the public RSA modulus/exponent (`release-signing-public.xml`) is distributed inside official installers and `updater.py`. Notice that if a customer already trusted an untampered binary from this repository, updates signed with the offline RSA-2048 private key will verify cleanly.
- **Compiled Runtime Scope:** Proprietary Easyclip Python backend modules (`41` modules) are compiled into native C extensions (`.pyd`) via Nuitka + Zig and packaged inside the standalone runtime (`Easyclip.exe`). While raw `.py` files and proprietary `.pyc` bytecode are excluded, local binaries and third-party open-source dependencies (`yt-dlp`, `faster-whisper`, `ctranslate2`, `onnxruntime`, `ffmpeg`, UI HTML/JS/CSS) can still be inspected locally on disk or disassembled by determined reverse engineers.

## Supported Versions
Only the latest official release tag under `https://github.com/abhaysaini108/easyclip/releases` is supported.

## Reporting a Vulnerability
Please do **not** post exploit details in a public issue.
1. Open the repository's **Security** tab -> **Report a vulnerability** (GitHub private security advisory), or
2. Open a minimal issue titled `"security report"` (without exploit details) and the maintainer will arrange a private channel.

## Local Safety Guarantees
- Server binds to `127.0.0.1` only unless phone mode (`NEONCLIPPING_LAN=1`) is explicitly started (6-digit PIN + failed-attempt lockout + PC-only privileged routes).
- Optional diagnostics (*Report a problem*) redact links, Windows/macOS/Linux usernames in file paths, e-mails, IP addresses, and token strings before preview or user-initiated submission.
