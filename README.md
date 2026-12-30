# PhoneWatch

PhoneWatch turns two iPhones into a private monitoring pair. Install it on the phone you want to keep an eye on, choose **Monitor this phone**, and share the 8-character pairing code. On your main phone, choose **View another phone** and enter that code. The same live dashboard is available in any browser.

**Web dashboard:** https://phonewatch-api.phonewatch-rio.workers.dev
**Source & IPA releases:** https://github.com/1446525/PhoneWatchApp · [latest unsigned IPA](https://github.com/1446525/PhoneWatchApp/releases/download/latest-build/PhoneWatch-unsigned.ipa)

## What you can see

- **Battery** — level, charging state, Low Power Mode and a spacing-aware battery history.
- **Location** — live location with a map, coordinates, reverse-geocoded address and an Open in Maps link. Location updates continue in the background while sharing is on, with iOS's blue location indicator.
- **Screen time** — time tracked today and over the last seven days.
- **Screen Time access** — the monitored phone asks for Apple's Screen Time (Family Controls) permission when monitoring starts, with controls in the admin area to request it again or open Settings.
- **Websites visited** — pages opened in PhoneWatch's built-in browser, with title, domain, path and time, grouped by day.
- **DNS blocking** — block up to 50 domains from the web dashboard without a DNS server, VPN, or DNS profile. The paired phone receives the list on its next sync and applies it through Apple's Screen Time web content filter (`ManagedSettingsStore.webContent.blockedByFilter`), with PhoneWatch's built-in browser enforcing the same list locally. Blocking outside PhoneWatch (Safari and WebKit apps) needs Screen Time access on the paired phone; its DNS and network settings are never changed. Subdomains of a blocked domain are blocked too.
- **Camera roll previews** — thumbnails of the 12 most recent photos from the monitored phone's photo library, with a full-screen viewer in the main app and a lightbox on the web dashboard.
- **Wi-Fi & Bluetooth** — the current Wi-Fi network name (Access WiFi Information entitlement) and nearby Bluetooth Low Energy devices the phone can discover, plus the Bluetooth radio state.
- **Remote Wi-Fi & Bluetooth switches** — the web dashboard's **Wi-Fi & Bluetooth** card queues on/off commands for the monitored phone. Commands are delivered on the phone's next sync (about every 10 seconds while PhoneWatch is open). On the phone, `RemoteControlManager` tries the system's private `MobileWiFi` (`WiFiManagerClientSetPower`) and `BluetoothManager` (`setPowered:`/`setEnabled:`) frameworks to toggle the radios directly; if iOS blocks those calls, it opens the matching Wi-Fi or Bluetooth screen in Settings as a fallback. Turning Wi-Fi off keeps the phone reachable only while it still has cellular data.
- **Movement & activity** — today's steps, distance, floors and walking/running/driving breakdown from Apple's Motion & Fitness data.
- **Browser-first monitor app** — on the monitored phone the app opens as a browser. Tap the menu (…) button and enter admin code **2580** to unlock all sharing details and permission controls. The admin area locks again in the background. Sharing can only be stopped from the web dashboard's **Stop monitoring** button; the monitored phone clears itself on its next sync.
- **Messages, browser history, apps & more** — read with an App Group sandbox bridge (see below) from other apps' containers on the monitored phone: messages from Messages and other messaging apps, Safari/Chrome/Firefox history, installed apps with their container sizes, documents, recent calls, calendar events, notes, reminders, contacts, known Wi-Fi networks and alarms. Shown in the viewer's Data tab (Messages, Files, Browser, Apps, More) and in cards on the web dashboard.
- **Device details** — model, iOS version, app version, storage usage, network type, thermal state and time zone.
- **Freshness** — Live / Recent / Offline status, snapshot age and automatic refresh every 20 seconds on the viewer phone and web dashboard.
- **Screen Time data probe** — checks whether iOS's private Screen Time stores (CoreDuet `knowledgeC.db`, the Screen Time / UsageTracking agent data and their daemon containers) can be read on the monitored phone with the sandbox bridge, without the Family Controls entitlement. It runs once after the first sync, can be re-run from the admin area, and reports what it reached in the admin screen, the viewer's Data tab and a card on the web dashboard.
- **Perma-connect** — an option offered when a pairing code is entered in the viewer app or web dashboard. It keeps the pairing permanently linked, shows **Connect to phone** on the web dashboard and in the viewer app, and lets the monitored phone reconnect after it powers off or restarts (Always location plus significant-change monitoring relaunch the app, and a wake request from the backend makes it sync right away).

### An honest note about iPhone limits

iOS does not allow third-party apps to read Safari history or other apps' screen time without Apple's Screen Time entitlement and a separate DeviceActivity report extension. PhoneWatch includes the Family Controls entitlement, asks for Screen Time access with `AuthorizationCenter.requestAuthorization(for: .individual)`, and currently measures screen time and website visits inside its own app and built-in browser. Battery, storage, network and location are collected at the system level for the whole phone. Full system-wide Screen Time reports can be added next with a DeviceActivity report extension.

### Messages & files: the App Group sandbox bridge

iOS 26.0–26.7.2 and 27.x can be read across app sandboxes with the **worse_query** technique published by forcequitOS and 0xjohnny ([github.com/forcequitOS/worse_query](https://github.com/forcequitOS/worse_query)). PhoneWatch's monitored phone swaps its own App Group's `Library/Caches` for a symlink to another app's container, asks `containermanagerd` for a sandbox extension on that path, and uses the extension to read the target. No jailbreak is needed.

`PhoneWatch/Services/SandboxBridge.swift` ports the technique to Swift, and `SandboxScanner.swift` walks the reachable containers (app containers, App Groups, InternalDaemon and PluginKitPlugin containers, plus System and SystemGroup containers on iOS 27), finding them with `fsgetpath()` inode enumeration. Inside each container it copies the Messages database out (with its WAL) for `MessagesDatabase.swift`, runs `SandboxSQLite` and the readers in `AppDataReaders.swift` against the browser history databases, WhatsApp/Telegram/Signal stores, and the Calls, Calendar, Contacts, Notes and Reminders databases, and reads the Wi-Fi and Clock preference files. It also lists each app's `Documents` folder and computes per-app container sizes. Results travel in the normal snapshot, so the viewer's Data tab and the web dashboard show them with no backend change.

Requirements and limits:

- The monitored phone must run iOS 26 or 27, and the build must carry the App Groups entitlement `group.com.phonewatch.monitor`. The IPA embeds it, but the signing tool has to provision an App Group (AltStore, SideStore and Feather do; a Sideloadly wildcard App ID does not). Without it the Data tab shows that the bridge is unavailable instead of failing silently.
- Which stores turn up depends on where iOS 26/27 keeps them. App containers and App Groups are scanned on both versions; System and SystemGroup containers are only reachable on iOS 27. Keychain items, `/var/mobile/Library` and app bundles are out of reach, and files protected by iOS Data Protection are unreadable while the phone is locked. Signal's database is encrypted (SQLCipher), so its messages only appear if the store happens to be readable.
- The bridge replaces the App Group's `Library/Caches` for the moment it holds an extension, so all reads go through one serial queue and the folder is restored afterwards (and on the next launch if the app was killed mid-read).

## Installing the iPhone app

Every push to `main` builds an **unsigned IPA** on GitHub Actions (the repository is public, so macOS runner minutes are free):

1. Download `PhoneWatch-unsigned.ipa` directly from the rolling pre-release: https://github.com/1446525/PhoneWatchApp/releases/download/latest-build/PhoneWatch-unsigned.ipa (or from the Releases page / latest Actions artifact).
2. Sign and install it with AltStore, Sideloadly, Feather, or any tool that signs an IPA with your own Apple ID. Free Apple IDs need the app re-signed every 7 days. For messages and files, sign with a tool that provisions the App Groups entitlement (AltStore, SideStore or Feather); without it PhoneWatch still works and simply reports the sandbox bridge as unavailable.
3. Requires iOS 18 or later. No Apple signing certificate or paid developer account is needed to build; signing happens on your device's sideloading tool. The app embeds the `com.apple.developer.family-controls` entitlement for Screen Time; if the Apple ID profile used to sign does not include Family Controls, the app still works and shows Screen Time access as denied in the Share tab.

### Pairing steps

1. Install PhoneWatch on the phone to monitor → **Monitor this phone** → name it → **Start monitoring**.
2. Allow Screen Time, Photos, Location, Bluetooth and Motion access as iOS asks. After setup the app opens as a browser. Tap the **…** menu button and enter **2580** to open the admin area (pairing code, web link, sync, permissions, camera roll, Bluetooth and movement controls). Keep the app installed and allow background activity so battery, location and sync stay fresh.
3. On the main phone, install the same IPA → **View another phone** → enter the pairing code from the monitored phone's admin area.
4. Or open https://phonewatch-api.phonewatch-rio.workers.dev and enter the same code. To stop sharing, use **Stop monitoring** on the web dashboard (confirm the prompt); the pairing and shared photos are removed.

A pairing code is the only secret needed to view a phone. Treat it like a password and use **Change code / Disconnect** on the viewer to unpair.

## Architecture

- **App** — SwiftUI for iOS 18+ (built with Xcode 26 project format), CoreLocation for background location, FamilyControls for Screen Time authorization, Photos for camera roll previews, CoreBluetooth for nearby BLE devices, CoreMotion for movement activity, NetworkExtension for the Wi-Fi network name, WKWebView for the monitored browser, BackgroundTasks for periodic refresh, Network.framework for connection state.
- **Backend** — Cloudflare Worker `phonewatch-api` at `https://phonewatch-api.phonewatch-rio.workers.dev` with a D1 SQLite database. It stores one latest snapshot per pairing code and serves the web dashboard from the same origin.
- **Sync** — The monitored phone registers once and receives a device id + device secret. It pushes snapshots to `PUT /v1/devices/:id/snapshot` using `Authorization: Bearer <deviceSecret>`. The secret is stored only as a SHA-256 hash in D1. Viewers fetch `GET /v1/view/:pairingCode`; no account or sign-in is required.

### API

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/` | Live web dashboard |
| `GET` | `/health` | Worker health check |
| `POST` | `/v1/devices` | Register a monitored phone, returns `deviceId`, `deviceSecret`, `pairingCode` |
| `PUT` | `/v1/devices/:id/snapshot` | Push a snapshot (Bearer device secret); acknowledges a pending connect request |
| `PUT` | `/v1/devices/:id/photos` | Replace camera roll thumbnails for a device (Bearer device secret) |
| `GET` | `/v1/devices/:id/blocks` | Read the paired phone's block list (Bearer device secret) |
| `GET` | `/v1/view/:code` | Fetch device info, latest snapshot, perma-connect state and block list for a pairing code |
| `GET` | `/v1/view/:code/photos` | Fetch camera roll thumbnails for a pairing code |
| `POST` | `/v1/view/:code/command` | Queue a remote control command (`{ "kind": "wifi" | "bluetooth", "action": "on" | "off" }`) |
| `POST` | `/v1/devices/:id/commands/ack` | Monitored phone acknowledges a command with `done`, `fallback` or `failed` (Bearer device secret) |
| `POST` | `/v1/view/:code/blocks` | Block a domain (`{ "domain": "example.com" }`) |
| `DELETE` | `/v1/view/:code/blocks?domain=example.com` | Unblock a domain |
| `POST` | `/v1/view/:code/perma` | Turn perma-connect on or off (`{ "enabled": true }`) |
| `POST` | `/v1/view/:code/connect` | Ask the monitored phone to check in now; its next snapshot acknowledges the request |
| `DELETE` | `/v1/view/:code` | Stop monitoring: remove pairing, snapshot and photos |

Backend source lives in `backend/` (`worker.js`, `site.html`, `build-site.mjs`, `schema.sql`). The live Worker serves the page in `backend/site.html`. To change the web dashboard, edit `backend/site.html`, run `node backend/build-site.mjs` to regenerate the Worker's `site.js` module, and deploy `worker.js` with `site.js`.

## Project layout

```
PhoneWatch/                 SwiftUI app target
  Services/                 APIClient, AppModel, MonitorEngine, BackgroundRefresh
                            SandboxBridge, SandboxScanner, MessagesDatabase (messages & files)
  Views/Monitor/            Share code, setup, built-in browser, local activity
  Views/Viewer/             Pairing, overview, websites, phone data, device + map tabs
  Models.swift              API, snapshot and local persistence models
  Theme.swift               Colors, cards, button styles
  Utilities.swift           Formatters + JSON date handling
.github/workflows/          Unsigned IPA build + rolling release
backend/                    Cloudflare Worker API and web dashboard
```

## Build locally / CI

The simulator build works with Xcode 26 and deployment target 18.0. The GitHub Actions workflow builds an unsigned archive on `macos-15-intel`, packages `Payload/PhoneWatch.app` into `PhoneWatch-unsigned.ipa`, uploads it as an artifact, and refreshes the pre-release asset on the `latest-build` tag.
