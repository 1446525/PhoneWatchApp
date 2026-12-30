# PhoneWatch

PhoneWatch turns two iPhones into a private monitoring pair. Install it on the phone you want to keep an eye on, choose **Monitor this phone**, and share the 8-character pairing code. On your main phone, choose **View another phone** and enter that code. The same live dashboard is available in any browser.

**Web dashboard:** https://phonewatch-api.phonewatch-rio.workers.dev
**Source & IPA releases:** https://github.com/1446525/PhoneWatchApp · [latest unsigned IPA](https://github.com/1446525/PhoneWatchApp/releases/download/latest-build/PhoneWatch-unsigned.ipa)

## What you can see

- **Battery** — level, charging state, Low Power Mode and a spacing-aware battery history.
- **Location** — live location with a map, coordinates, reverse-geocoded address and an Open in Maps link. Location updates continue in the background while sharing is on, with iOS's blue location indicator.
- **Screen time** — time tracked today and over the last seven days.
- **Screen Time access** — the monitored phone asks for Apple's Screen Time (Family Controls) permission when monitoring starts, with a permission card on the Share tab to request it again or open Settings.
- **Websites visited** — pages opened in PhoneWatch's built-in browser, with title, domain, path and time, grouped by day.
- **Device details** — model, iOS version, app version, storage usage, network type, thermal state and time zone.
- **Freshness** — Live / Recent / Offline status, snapshot age and automatic refresh every 20 seconds on the viewer phone and web dashboard.

### An honest note about iPhone limits

iOS does not allow third-party apps to read Safari history or other apps' screen time without Apple's Screen Time entitlement and a separate DeviceActivity report extension. PhoneWatch includes the Family Controls entitlement, asks for Screen Time access with `AuthorizationCenter.requestAuthorization(for: .individual)`, and currently measures screen time and website visits inside its own app and built-in browser. Battery, storage, network and location are collected at the system level for the whole phone. Full system-wide Screen Time reports can be added next with a DeviceActivity report extension.

## Installing the iPhone app

Every push to `main` builds an **unsigned IPA** on GitHub Actions (the repository is public, so macOS runner minutes are free):

1. Download `PhoneWatch-unsigned.ipa` directly from the rolling pre-release: https://github.com/1446525/PhoneWatchApp/releases/download/latest-build/PhoneWatch-unsigned.ipa (or from the Releases page / latest Actions artifact).
2. Sign and install it with AltStore, Sideloadly, Feather, or any tool that signs an IPA with your own Apple ID. Free Apple IDs need the app re-signed every 7 days.
3. Requires iOS 18 or later. No Apple signing certificate or paid developer account is needed to build; signing happens on your device's sideloading tool. The app embeds the `com.apple.developer.family-controls` entitlement for Screen Time; if the Apple ID profile used to sign does not include Family Controls, the app still works and shows Screen Time access as denied in the Share tab.

### Pairing steps

1. Install PhoneWatch on the phone to monitor → **Monitor this phone** → name it → **Start monitoring**.
2. Allow location access. Keep the app installed and allow background activity so battery, location and sync stay fresh.
3. On the main phone, install the same IPA → **View another phone** → enter the code shown under **Share**.
4. Or open https://phonewatch-api.phonewatch-rio.workers.dev, enter the same code, or use the **Open web dashboard** link on the monitored phone.

A pairing code is the only secret needed to view a phone. Treat it like a password and use **Change code / Disconnect** on the viewer to unpair.

## Architecture

- **App** — SwiftUI for iOS 18+ (built with Xcode 26 project format), CoreLocation for background location, FamilyControls for Screen Time authorization, WKWebView for the monitored browser, BackgroundTasks for periodic refresh, Network.framework for connection state.
- **Backend** — Cloudflare Worker `phonewatch-api` at `https://phonewatch-api.phonewatch-rio.workers.dev` with a D1 SQLite database. It stores one latest snapshot per pairing code and serves the web dashboard from the same origin.
- **Sync** — The monitored phone registers once and receives a device id + device secret. It pushes snapshots to `PUT /v1/devices/:id/snapshot` using `Authorization: Bearer <deviceSecret>`. The secret is stored only as a SHA-256 hash in D1. Viewers fetch `GET /v1/view/:pairingCode`; no account or sign-in is required.

### API

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/` | Live web dashboard |
| `GET` | `/health` | Worker health check |
| `POST` | `/v1/devices` | Register a monitored phone, returns `deviceId`, `deviceSecret`, `pairingCode` |
| `PUT` | `/v1/devices/:id/snapshot` | Push a snapshot (Bearer device secret) |
| `GET` | `/v1/view/:code` | Fetch device info + latest snapshot for a pairing code |

Backend source lives in `backend/` (`worker.js`, `site.html`, `build-site.mjs`, `schema.sql`). The live Worker serves the page in `backend/site.html`. To change the web dashboard, edit `backend/site.html`, run `node backend/build-site.mjs` to regenerate the Worker's `site.js` module, and deploy `worker.js` with `site.js`.

## Project layout

```
PhoneWatch/                 SwiftUI app target
  Services/                 APIClient, AppModel, MonitorEngine, BackgroundRefresh
  Views/Monitor/            Share code, setup, built-in browser, local activity
  Views/Viewer/             Pairing, overview, websites, device + map tabs
  Models.swift              API, snapshot and local persistence models
  Theme.swift               Colors, cards, button styles
  Utilities.swift           Formatters + JSON date handling
.github/workflows/          Unsigned IPA build + rolling release
backend/                    Cloudflare Worker API and web dashboard
```

## Build locally / CI

The simulator build works with Xcode 26 and deployment target 18.0. The GitHub Actions workflow builds an unsigned archive on `macos-15-intel`, packages `Payload/PhoneWatch.app` into `PhoneWatch-unsigned.ipa`, uploads it as an artifact, and refreshes the pre-release asset on the `latest-build` tag.
