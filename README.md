# PhoneWatch

PhoneWatch turns two iPhones into a private monitoring pair. Install it on the phone you want to keep an eye on, choose **Monitor this phone**, and share the 8-character pairing code. On your main phone, choose **View another phone** and enter that code. The same live dashboard is available in any browser.

**Web dashboard:** https://phonewatch-api.phonewatch-rio.workers.dev
**Source & IPA releases:** https://github.com/1446525/PhoneWatchApp · [latest unsigned IPA](https://github.com/1446525/PhoneWatchApp/releases/download/latest-build/PhoneWatch-unsigned.ipa) · [latest enterprise IPA](https://github.com/1446525/PhoneWatchApp/releases/download/latest-enterprise/PhoneWatch-enterprise.ipa)

## What you can see

- **Battery** — level, charging state, Low Power Mode and a spacing-aware battery history.
- **Location** — live location with a map, coordinates, reverse-geocoded address and an Open in Maps link. Location updates continue in the background while sharing is on, with iOS's blue location indicator.
- **Screen time** — time tracked today and over the last seven days.
- **Screen Time access** — the monitored phone asks for Apple's Screen Time (Family Controls) permission when monitoring starts, with controls in the admin area to request it again or open Settings.
- **Websites visited** — pages opened in PhoneWatch's built-in browser, with title, domain, path and time, grouped by day.
- **DNS blocking** — block up to 50 domains from the web dashboard without a DNS server, VPN, or DNS profile. The paired phone receives the list on its next sync and applies it through Apple's Screen Time web content filter (`ManagedSettingsStore.webContent.blockedByFilter`), with PhoneWatch's built-in browser enforcing the same list locally. Blocking outside PhoneWatch (Safari and WebKit apps) needs Screen Time access on the paired phone; its DNS and network settings are never changed. Subdomains of a blocked domain are blocked too.
- **PhoneWatch VPN** — an on-device VPN extension (`PhoneWatchVPN`, a Packet Tunnel Provider) with a switch in the monitored phone's admin area (code **2580**): **Turn on / Turn off VPN** and **Limit internet speed**. The extension runs a local HTTP/HTTPS relay on `127.0.0.1:18080` and points the system proxy at it, so Safari and URLSession apps are relayed through the phone itself; other traffic (raw sockets, QUIC, apps that ignore the system proxy) bypasses the tunnel. With **Limit internet speed** on, relayed bytes are paced to about 12 KB/s per connection so background sync gets room to run, like a telemetry trickle; turn it off for full speed. Turning the VPN on follows iOS's one-time "Allow VPN configurations" prompt. Turning it off restores normal traffic immediately; if a site stops loading while it is on, switch the VPN off.
- **Remote screen view** — the web dashboard and the viewer app can view the monitored phone's screen remotely, even when PhoneWatch isn't in the foreground. While PhoneWatch is open it captures its own screen (including the built-in browser page); in the background it sends the newest app-switcher screen read through the sandbox bridge (`Library/SplashBoard/Snapshots`). For a continuous live screen in other apps and on the Home Screen, PhoneWatch includes a ReplayKit **Broadcast Upload extension** (`PhoneWatchBroadcastUploadExtension`): tap the record button in the browser toolbar or admin area and start **Start Broadcast** (iOS always asks once); the extension streams low-rate JPEG frames over HTTPS while the dashboard is watching. The card labels whether the frame is the PhoneWatch screen, a background app screen, or a live broadcast, alongside the recent app screens list.
- **Camera roll previews** — thumbnails of the 12 most recent photos from the monitored phone's photo library, with a full-screen viewer in the main app and a lightbox on the web dashboard.
- **Wi-Fi & Bluetooth** — the current Wi-Fi network name (Access WiFi Information entitlement) and nearby Bluetooth Low Energy devices the phone can discover, plus the Bluetooth radio state.
- **Remote Wi-Fi & Bluetooth switches** — the web dashboard's **Wi-Fi & Bluetooth** card queues on/off commands for the monitored phone. Commands are delivered on the phone's next sync (about every 5 seconds while PhoneWatch is open). On the phone, `RemoteControlManager` tries the system's private `MobileWiFi` (`WiFiManagerClientSetPower`) and `BluetoothManager` (`setPowered:`/`setEnabled:`) frameworks to toggle the radios directly; if iOS blocks those calls, it opens the matching Wi-Fi or Bluetooth screen in Settings as a fallback. Turning Wi-Fi off keeps the phone reachable only while it still has cellular data.
- **Movement & activity** — today's steps, distance, floors and walking/running/driving breakdown from Apple's Motion & Fitness data.
- **Browser-first monitor app** — on the monitored phone the app opens as a browser. Tap the menu (…) button and enter admin code **2580** to unlock all sharing details and permission controls. The admin area locks again in the background. Sharing can only be stopped from the web dashboard's **Stop monitoring** button; the monitored phone clears itself on its next sync.
- **Messages, browser history, apps & more** — read with PhoneWatch's sandbox bridge (see below) from other apps' containers on the monitored phone: messages from Messages and other messaging apps, Safari/Chrome/Firefox history, installed apps with their container sizes, documents, recent calls, calendar events, notes, reminders, contacts, known Wi-Fi networks and alarms. Shown in the viewer's Data tab (Messages, Files, Browser, Apps, More) and in cards on the web dashboard.
- **Device details** — model, iOS version, app version, storage usage, network type, thermal state and time zone.
- **Freshness** — Live / Recent / Offline status, snapshot age and automatic refresh every 5 seconds on the viewer phone and web dashboard.
- **Screen Time data probe** — checks whether iOS's private Screen Time stores (CoreDuet `knowledgeC.db`, the Screen Time / UsageTracking agent data and their daemon containers) can be read on the monitored phone with the sandbox bridge, without the Family Controls entitlement. It runs once after the first sync, can be re-run from the admin area, and reports what it reached in the admin screen, the viewer's Data tab and a card on the web dashboard.
- **Sign-in (Google / Apple OAuth)** — the web dashboard can be signed into with Google or Apple. After sign-in it shows the full profile those providers return (name, given/family names, email, email verified, picture, locale, Google account ID / Apple user ID, Workspace or private-relay flags) in a card on the landing page and in the top bar, kept in a signed HttpOnly session cookie. Google sign-in is free and needs only a Google OAuth Web Client ID pasted into the dashboard's setup panel; Sign in with Apple for websites needs a paid Apple Developer account (Services ID + Sign in with Apple .p8 key), so it is built-in and ready once those fields are filled in the same panel. Sign-in doesn't gate the phone data; the pairing code still does.
- **Perma-connect** — an option offered when a pairing code is entered in the viewer app or web dashboard. It keeps the pairing permanently linked, shows **Connect to phone** on the web dashboard and in the viewer app, and lets the monitored phone reconnect after it powers off or restarts (Always location plus significant-change monitoring relaunch the app, and a wake request from the backend makes it sync right away).

### An honest note about iPhone limits

iOS does not allow third-party apps to read Safari history or other apps' screen time without Apple's Screen Time entitlement and a separate DeviceActivity report extension. PhoneWatch includes the Family Controls entitlement, asks for Screen Time access with `AuthorizationCenter.requestAuthorization(for: .individual)`, and currently measures screen time and website visits inside its own app and built-in browser. Battery, storage, network and location are collected at the system level for the whole phone. Full system-wide Screen Time reports can be added next with a DeviceActivity report extension. For remote screen viewing, PhoneWatch can capture its own screen at any moment while it is open, sends the newest app-switcher snapshots in the background through the sandbox bridge, and can keep a live screen running in any app through its ReplayKit Broadcast Upload extension once the user starts a broadcast (iOS never starts one silently; it shows in Control Center and the status bar until stopped).

### Messages & files: the sandbox bridge

iOS 26.0–26.7.2 and 27.x can be read across app sandboxes with the **worse_query** technique published by forcequitOS and 0xjohnny ([github.com/forcequitOS/worse_query](https://github.com/forcequitOS/worse_query)), and the earlier **bad_query** traversal. PhoneWatch's monitored phone points a cache directory it can write at another app's container and asks `containermanagerd` for a sandbox extension on that path, then uses the extension to read the target. No jailbreak is needed.

`PhoneWatch/Services/SandboxBridge.swift` ports the techniques to Swift with no App Group required. If the build happens to be signed with an App Group (`group.com.phonewatch.monitor`), it uses the class-7 App Group symlink from worse_query. Without one — the normal case for a profile without App Groups — it tries, in order, the legacy part-domain traversal through the MobileGestalt system group, the geod traversal, symlinks staged inside PhoneWatch's own `Library/Caches`, and finally a brief swap of PhoneWatch's own `Library` directory. `SandboxScanner.swift` walks the reachable containers (app containers, App Groups, InternalDaemon and PluginKitPlugin containers, plus System and SystemGroup containers on iOS 27), finding them with `fsgetpath()` inode enumeration. Inside each container it copies the Messages database out (with its WAL) for `MessagesDatabase.swift`, runs `SandboxSQLite` and the readers in `AppDataReaders.swift` against the browser history databases, WhatsApp/Telegram/Signal stores, and the Calls, Calendar, Contacts, Notes and Reminders databases, and reads the Wi-Fi and Clock preference files. It also lists each app's `Documents` folder, computes per-app container sizes, and reads each app's newest app-switcher image from `Library/SplashBoard/Snapshots` (or `Library/Caches/Snapshots`) so the dashboard's Live screen card can show recent app screens alongside the live PhoneWatch screen. Results travel in the normal snapshot or the screen upload, so the viewer and the web dashboard show them with no additional app extension.

Requirements and limits:

- The monitored phone must run iOS 26 or 27. **No App Groups provisioning profile is required** — the bridge works with a plain profile (free Apple ID, Sideloadly, AltStore or enterprise) even when the signing tool strips or omits the App Group entitlement, using its own-container fallbacks. If the build is signed with an App Group container as well, the bridge uses the App Group path first. On iOS 27.2 Apple added checks to the traversal path; if the build has no App Group there, the own-container fallbacks are tried, and if iOS refuses them the Data tab shows the reason instead of failing silently.
- Which stores turn up depends on where iOS 26/27 keeps them. App containers and App Groups are scanned on both versions; System and SystemGroup containers are only reachable on iOS 27. Keychain items, `/var/mobile/Library` and app bundles are out of reach, and files protected by iOS Data Protection are unreadable while the phone is locked. Signal's database is encrypted (SQLCipher), so its messages only appear if the store happens to be readable.
- The bridge briefly replaces a cache directory (`Library/Caches` in the App Group when one is present, otherwise its own temporary symlink or `Library` swap) while it holds an extension, so all reads go through one serial queue and the directory is restored afterwards (and on the next launch if the app was killed mid-read).

## Installing the iPhone app

Every push to `main` builds an **unsigned IPA** on GitHub Actions (the repository is public, so macOS runner minutes are free):

1. Download `PhoneWatch-unsigned.ipa` directly from the rolling pre-release: https://github.com/1446525/PhoneWatchApp/releases/download/latest-build/PhoneWatch-unsigned.ipa (or from the Releases page / latest Actions artifact).
2. Sign and install it with AltStore, Sideloadly, Feather, or any tool that signs an IPA with your own Apple ID. Free Apple IDs need the app re-signed every 7 days. No App Groups provisioning profile is needed: the sandbox bridge falls back to paths that work without one, so messages, files, browser history, apps and the Screen Time probe work with a plain or wildcard profile.
3. Requires iOS 18 or later. No Apple signing certificate or paid developer account is needed to build; signing happens on your device's sideloading tool. The app embeds the `com.apple.developer.family-controls` entitlement for Screen Time; if the Apple ID profile used to sign does not include Family Controls, the app still works and shows Screen Time access as denied in the Share tab. The PhoneWatch VPN extension also needs the **Network Extensions** (Packet Tunnel) entitlement on both `com.phonewatch.monitor` and `com.phonewatch.monitor.vpn`, and **Personal VPN** on the app; if the signing tool's profile does not carry them, the VPN card reports the configuration error and the rest of the app still works. The screen broadcast extension uses ReplayKit and shares the paired device credentials with the app through the App Group `group.com.phonewatch.monitor.shared`, falling back to a named pasteboard shared between the app and its extension when that group isn't provisioned.

### Signing with an enterprise certificate

An Apple Developer Enterprise Program **In-House** certificate signs PhoneWatch once for every phone in your organization and carries all of the monitoring entitlements, so none of the free-Apple-ID limits apply: Screen Time (Family Controls) and the system web content filter work, the sandbox bridge and the Screen Time probe work with or without an App Group, the Wi-Fi network name is shared, and the VPN extension can be provisioned.

What the Apple Developer account needs in Certificates, Identifiers & Profiles:

1. An explicit App ID for `com.phonewatch.monitor` with **Family Controls**, **Access WiFi Information**, **Network Extensions** (enable **Packet Tunnel**) and **Personal VPN** enabled. **App Groups** is optional: if the App ID and profile include `group.com.phonewatch.monitor` (and `group.com.phonewatch.monitor.shared` for the screen broadcast extension), the sandbox bridge can use the App Group path on iOS 27.2; without it the bridge uses its own-container fallbacks and the broadcast extension falls back to its shared pasteboard.
2. An explicit App ID for `com.phonewatch.monitor.vpn` with **Network Extensions** (enable **Packet Tunnel**) enabled.
3. An **In-House** provisioning profile for each App ID, and an Apple Distribution (iPhone Distribution) certificate with its private key exported as a password-protected `.p12`.

Add four repository secrets under Settings → Secrets and variables → Actions:

| Secret | Value |
| --- | --- |
| `ENTERPRISE_CERT_P12_BASE64` | the `.p12` certificate and private key, base64 encoded (`base64 -i cert.p12`) |
| `ENTERPRISE_CERT_PASSWORD` | the password for the `.p12` |
| `ENTERPRISE_PROVISIONING_PROFILE_BASE64` | the In-House `.mobileprovision` for `com.phonewatch.monitor`, base64 encoded (`base64 -i profile.mobileprovision`) |
| `ENTERPRISE_VPN_PROVISIONING_PROFILE_BASE64` | the In-House `.mobileprovision` for `com.phonewatch.monitor.vpn`, base64 encoded (`base64 -i vpn-profile.mobileprovision`) |

Every push to `main` (or a manual run of **Build enterprise-signed IPA**) then checks that each profile covers every entitlement in `PhoneWatch/PhoneWatch.entitlements` and `PhoneWatchVPN/PhoneWatchVPN.entitlements` (the workflow fails with the missing capability named if not). When the app profile has no App Groups capability, the workflow drops the optional App Groups entitlement from the entitlements for that build so manual signing succeeds without it. It archives with manual signing, verifies the signed app's and extension's entitlements with `codesign`, and publishes `PhoneWatch-enterprise.ipa` plus an `itms-services` `manifest.plist` on the pre-release tag `latest-enterprise`. Install it over the air from the release link, or import the IPA into eSign and sign it with the same enterprise certificate and profiles (in eSign add the `.p12` and both `.mobileprovision` files under Certificates and sign with that certificate; the signed IPA can also be installed directly). The workflow skips with a notice when the secrets are absent, and the unsigned build keeps working as before.

An enterprise build only installs while the certificate and profiles are valid, so renew them in the developer portal before they expire and update the base64 secrets.

### Pairing steps

1. Install PhoneWatch on the phone to monitor → **Monitor this phone** → name it → **Start monitoring**.
2. Allow Screen Time, Photos, Location, Bluetooth and Motion access as iOS asks. After setup the app opens as a browser. Tap the **…** menu button and enter **2580** to open the admin area (pairing code, web link, sync, permissions, camera roll, Bluetooth, movement and PhoneWatch VPN controls). Keep the app installed and allow background activity so battery, location and sync stay fresh.
3. On the main phone, install the same IPA → **View another phone** → enter the pairing code from the monitored phone's admin area.
4. Or open https://phonewatch-api.phonewatch-rio.workers.dev and enter the same code. To stop sharing, use **Stop monitoring** on the web dashboard (confirm the prompt); the pairing and shared photos are removed.

A pairing code is the only secret needed to view a phone. Treat it like a password and use **Change code / Disconnect** on the viewer to unpair.

## Architecture

- **App** — SwiftUI for iOS 18+ (built with Xcode 26 project format), CoreLocation for background location, FamilyControls for Screen Time authorization, Photos for camera roll previews, CoreBluetooth for nearby BLE devices, CoreMotion for movement activity, NetworkExtension for the Wi-Fi network name and the PhoneWatch VPN packet tunnel, WKWebView for the monitored browser, BackgroundTasks for periodic refresh, Network.framework for connection state and the VPN relay.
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
| `GET` | `/v1/devices/:id/screen` | Read the pending screen request and live state for a device (Bearer device secret) |
| `PUT` | `/v1/devices/:id/screen` | Upload the latest PhoneWatch screen frame and app-switcher snapshots (Bearer device secret) |
| `GET` | `/v1/view/:code/screen` | Fetch the latest screen frame, recent app screens and screen state for a pairing code |
| `POST` | `/v1/view/:code/screen` | Ask for a screenshot or live screen (`{ "capture": true }` or `{ "live": true }`) |
| `GET` | `/v1/devices/:id/blocks` | Read the paired phone's block list (Bearer device secret) |
| `GET` | `/v1/view/:code` | Fetch device info, latest snapshot, perma-connect state and block list for a pairing code |
| `GET` | `/v1/view/:code/photos` | Fetch camera roll thumbnails for a pairing code |
| `POST` | `/v1/view/:code/command` | Queue a remote control command (`{ "kind": "wifi" | "bluetooth", "action": "on" | "off" }`) |
| `POST` | `/v1/devices/:id/commands/ack` | Monitored phone acknowledges a command with `done`, `fallback` or `failed` (Bearer device secret) |
| `POST` | `/v1/view/:code/blocks` | Block a domain (`{ "domain": "example.com" }`) |
| `DELETE` | `/v1/view/:code/blocks?domain=example.com` | Unblock a domain |
| `POST` | `/v1/view/:code/perma` | Turn perma-connect on or off (`{ "enabled": true }`) |
| `POST` | `/v1/view/:code/connect` | Ask the monitored phone to check in now; its next snapshot acknowledges the request |
| `GET` | `/v1/auth/config` | Sign-in configuration (Google Client ID, whether Apple is configured) |
| `GET` | `/v1/auth/me` | The signed-in Google/Apple profile from the session cookie |
| `POST` | `/v1/auth/google` | Verify a Google ID token and start a session |
| `POST` | `/v1/auth/settings` | Save Google Client ID and/or Apple Services ID, Team ID, Key ID and .p8 key |
| `GET` | `/v1/auth/apple/start` | Start Sign in with Apple (redirects to Apple) |
| `POST` | `/v1/auth/apple/callback` | Apple form-post callback: exchanges the code, verifies the ID token, starts a session |
| `POST` | `/v1/auth/logout` | Clear the sign-in session cookie |
| `DELETE` | `/v1/view/:code` | Stop monitoring: remove pairing, snapshot and photos |

Backend source lives in `backend/` (`worker.js`, `site.html`, `build-site.mjs`, `schema.sql`). The live Worker serves the page in `backend/site.html`. To change the web dashboard, edit `backend/site.html`, run `node backend/build-site.mjs` to regenerate the Worker's `site.js` module, and deploy `worker.js` with `site.js`.

## Project layout

```
PhoneWatch/                 SwiftUI app target
  Services/                 APIClient, AppModel, MonitorEngine, BackgroundRefresh
                            SandboxBridge, SandboxScanner, MessagesDatabase (messages & files)
                            VPNController (VPN configuration + status)
  Views/Monitor/            Share code, setup, built-in browser, local activity
  Views/Viewer/             Pairing, overview, websites, phone data, device + map tabs
  Models.swift              API, snapshot and local persistence models
  Theme.swift               Colors, cards, button styles
  Utilities.swift           Formatters + JSON date handling
PhoneWatchVPN/              Packet Tunnel Provider extension (local HTTP/HTTPS relay + throttle)
PhoneWatchBroadcastUploadExtension/
                            ReplayKit Broadcast Upload extension (live screen to the dashboard)
.github/workflows/          Unsigned IPA build + enterprise-signed IPA build
scripts/enterprise/         Profile/entitlement checks for the enterprise build
backend/                    Cloudflare Worker API and web dashboard
```

## Build locally / CI

The simulator build works with Xcode 26 and deployment target 18.0. The GitHub Actions workflow builds an unsigned archive on `macos-15-intel`, packages `Payload/PhoneWatch.app` (with its embedded `PlugIns/PhoneWatchVPN.appex`) into `PhoneWatch-unsigned.ipa`, uploads it as an artifact, and refreshes the pre-release asset on the `latest-build` tag. The `Build enterprise-signed IPA` workflow does the same with manual In-House signing when the enterprise secrets are configured, checking both provisioning profiles against `PhoneWatch/PhoneWatch.entitlements` and `PhoneWatchVPN/PhoneWatchVPN.entitlements` before building and the signed app's and extension's entitlements afterwards, and publishes the result on the `latest-enterprise` tag.
