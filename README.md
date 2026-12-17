<p align="center">
  <img src="assets/icon_mac.png" width="160" height="160" alt="Adobe Downloader Icon" />
</p>

<h1 align="center">Adobe Downloader</h1>

<p align="center">
  Native macOS app to download, install, and manage official Adobe Creative Cloud applications.
</p>

<p align="center">
  <a href="https://github.com/passs0/Adobe-Downloader/releases/latest"><img src="https://img.shields.io/github/v/release/passs0/Adobe-Downloader?label=Latest%20Release&color=007AFF" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/macOS-13.0%2B%20%7C%20Apple%20Silicon-black?logo=apple" alt="macOS 13.0+" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-green" alt="GPL-3.0 License" /></a>
</p>

<p align="center">
  <img src="assets/preview.png" width="680" alt="Adobe Downloader" />
</p>

---

## What it does

- **Official Adobe catalog:** Browse and download official Adobe Creative Cloud apps, versions, and language packs across API v4, v5, and v6.
- **Concurrent downloads & resume:** Download multiple products in parallel with pause, resume, integrity verification, and persistent task history.
- **Native HDPIM installer & rollback:** Install, update, and uninstall packages directly with automatic rollback and orphaned rollback artifact cleanup.
- **Single-prompt administrator fallback:** Runs privileged installs and cleanups via a session-scoped administrator prompt on ad-hoc builds without requiring background daemon registration.
- **Streamlined permissions:** No Full Disk Access probing, no `/etc/hosts` edits, and native macOS window chrome.

## Install

Download **`Adobe-Downloader-v3.2.14.dmg`** from [Releases](https://github.com/passs0/Adobe-Downloader/releases/latest) and drag `Adobe Downloader.app` to `/Applications`.

Or build from source:
```zsh
git clone https://github.com/passs0/Adobe-Downloader.git && cd Adobe-Downloader
xcodebuild -project "Adobe Downloader.xcodeproj" -scheme "Adobe Downloader" -configuration Release build
```

## Credits

Upstream project by [X1a0He/Adobe-Downloader](https://github.com/X1a0He/Adobe-Downloader).

Built with [Google Antigravity](https://antigravity.google) — English localization, HDPIM rollback & stale-state fixes, macOS HIG refresh, administrator fallback, and GitHub Actions packaging on top of upstream Adobe-Downloader, steered and tested by hand.

## License

[GPL-3.0](LICENSE)
