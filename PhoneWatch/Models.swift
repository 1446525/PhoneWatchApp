//
//  Models.swift
//  PhoneWatch
//

import Foundation

// MARK: - Roles

enum DeviceRole: String, Codable {
    case monitor
    case viewer
}

/// Mirrors Apple's FamilyControls authorization without leaking that framework into views.
enum ScreenTimeAccessState: String {
    case notDetermined
    case approved
    case denied
}

enum PhotoAccessState: String {
    case notDetermined
    case authorized
    case limited
    case denied
    case restricted
}

enum MotionAccessState: String {
    case notDetermined
    case authorized
    case denied
    case restricted
}

// MARK: - API payloads

struct DeviceRegistration: Codable, Equatable {
    let deviceId: String
    let deviceSecret: String
    let pairingCode: String
}

struct RemoteDevice: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let model: String?
    let platform: String?
    let appVersion: String?
    let createdAt: Date
    let lastSeenAt: Date?
}

struct ViewerPayload: Codable, Equatable {
    let device: RemoteDevice
    let snapshot: Snapshot?
    var connection: ConnectionState? = nil
    var alerts: ViewerAlerts? = nil
}

/// Perma-connect state kept by the backend for a pairing code.
struct ConnectionState: Codable, Equatable {
    var permaConnect: Bool = false
    var wakeRequestedAt: Date?
    var wakeAckAt: Date?
    var wakePending: Bool?
}

struct AlertSettings: Codable, Equatable {
    var batteryThreshold: Int
    var staleMinutes: Int

    static let defaults = AlertSettings(batteryThreshold: 20, staleMinutes: 30)
}

struct DeviceAlert: Codable, Equatable, Identifiable {
    var id: String
    var type: String
    var value: Int?
    var threshold: Int?
    var occurredAt: Date
    var resolvedAt: Date?
}

struct ViewerAlerts: Codable, Equatable {
    var settings: AlertSettings
    var history: [DeviceAlert]

    static let defaults = ViewerAlerts(settings: .defaults, history: [])
}

/// A remote control action queued from the dashboard and delivered to the monitored phone.
struct DeviceCommand: Codable, Equatable, Identifiable {
    let id: String
    let kind: String
    let action: String
    var status: String?
    var createdAt: Date?
    var deliveredAt: Date?
    var completedAt: Date?
    var result: String?
}

// MARK: - Snapshot

struct Snapshot: Codable, Equatable {
    var schemaVersion: Int = 1
    var capturedAt: Date
    var device: DeviceMetrics
    var battery: BatteryInfo
    var network: NetworkInfo
    var screenTime: ScreenTimeData
    var browsing: [BrowsingVisit]
    var location: LocationInfo?
    var heartbeats: [Heartbeat]
    var bluetooth: BluetoothInfo? = nil
    var motion: MotionInfo? = nil
    var sandbox: SandboxData? = nil
    var blocking: DomainBlockingStatus? = nil
    var screenTimeProbe: ScreenTimeProbeData? = nil
    /// True when both-off was blocked and PhoneWatch is sending only lightweight telemetry.
    var telemetryOnly: Bool? = nil
}

/// The paired phone's report about the dashboard's domain block list.
struct DomainBlockingStatus: Codable, Equatable {
    /// "approved", "denied" or "notDetermined".
    var screenTimeAccess: String
    /// True when iOS Screen Time web filtering is active with `appliedDomains`.
    var systemFilterActive: Bool
    var appliedDomains: [String]
}

struct DeviceMetrics: Codable, Equatable {
    var name: String
    var model: String
    var systemName: String
    var systemVersion: String
    var storageTotalBytes: Int64?
    var storageFreeBytes: Int64?
    var lowPowerMode: Bool
    var thermalState: String
    var timeZone: String
    var locale: String
}

struct BatteryInfo: Codable, Equatable {
    /// Fraction from 0 to 1, or nil when the device does not report it.
    var level: Double?
    /// "charging", "full", "unplugged" or "unknown".
    var state: String
    var isLowPowerMode: Bool
}

struct NetworkInfo: Codable, Equatable {
    /// "wifi", "cellular", "wired", "other" or "none".
    var interface: String
    var isConnected: Bool
    var isExpensive: Bool
    var isConstrained: Bool
    /// Wi-Fi network name when iOS makes it available to the app.
    var wifiSSID: String? = nil
}

struct BluetoothPeripheral: Codable, Equatable, Identifiable {
    var identifier: String
    var name: String
    var rssi: Int?
    var isConnectable: Bool?
    var id: String { identifier }
}

struct BluetoothInfo: Codable, Equatable {
    /// "poweredOn", "poweredOff", "unauthorized", "unsupported" or "unknown".
    var state: String
    var authorization: String
    var devices: [BluetoothPeripheral]
    var scannedAt: Date?
}

struct ActivityBreakdownItem: Codable, Equatable, Identifiable {
    /// "stationary", "walking", "running", "automotive", "cycling" or "unknown".
    var type: String
    var minutes: Double
    var id: String { type }
}

struct MotionInfo: Codable, Equatable {
    var steps: Int?
    var distanceMeters: Double?
    var floorsAscended: Int?
    var floorsDescended: Int?
    /// Most recent CoreMotion activity classification.
    var currentActivity: String?
    var activityBreakdown: [ActivityBreakdownItem]
    var authorization: String
    var available: Bool
    var updatedAt: Date?
}

struct RemotePhoto: Codable, Equatable, Identifiable {
    let id: String
    let createdAt: Date
    let width: Int?
    let height: Int?
    let latitude: Double?
    let longitude: Double?
    let dataUrl: String
}

struct PhotoLibraryPayload: Codable, Equatable {
    let photos: [RemotePhoto]
}

struct ScreenTimeData: Codable, Equatable {
    var todaySeconds: Double
    var daily: [DailyUsage]
    var sessions: [ActivitySession]
}

struct DailyUsage: Codable, Equatable, Identifiable {
    /// Local calendar day in yyyy-MM-dd format.
    var date: String
    var seconds: Double
    var id: String { date }
}

struct ActivitySession: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var start: Date
    var end: Date
    var seconds: Double
}

struct BrowsingVisit: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var domain: String
    var url: String
    var title: String?
    var visitedAt: Date
}

struct LocationInfo: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var accuracy: Double?
    var altitude: Double?
    var placeName: String?
    var updatedAt: Date
}

struct Heartbeat: Codable, Equatable, Identifiable {
    var timestamp: Date
    var batteryLevel: Double?
    var isCharging: Bool
    var id: Date { timestamp }
}

// MARK: - Remote screen

/// What the monitored phone is asked to do with its screen, kept by the backend.
struct RemoteScreenState: Codable, Equatable {
    var live: Bool = false
    var requestedAt: Date?
    var ackAt: Date?
    var pending: Bool = false
}

/// A saved app-switcher snapshot from another app on the monitored phone, read through the sandbox bridge.
struct AppScreenSnapshot: Codable, Equatable, Identifiable {
    var id: String
    var appName: String
    var bundleID: String?
    var capturedAt: Date
    var width: Int?
    var height: Int?
    var dataUrl: String
}

/// The latest screenshot of the monitored phone's PhoneWatch screen.
struct ScreenFrame: Codable, Equatable {
    var capturedAt: Date
    var width: Int?
    var height: Int?
    var dataUrl: String
    var appScreens: [AppScreenSnapshot]? = nil
}

struct RemoteScreenPayload: Codable, Equatable {
    var screen: ScreenFrame?
    var screenState: RemoteScreenState
}

struct ScreenUploadItem: Encodable {
    let capturedAt: Date
    let width: Int
    let height: Int
    let dataUrl: String
    let appScreens: [AppScreenSnapshot]?
}

// MARK: - Sandbox bridge (messages & files)

struct SandboxData: Codable, Equatable {
    /// "ok", "unavailable" or "error".
    var status: String
    var message: String?
    var scannedAt: Date?
    var containersTotal: Int
    var containersReached: Int
    var messages: [SandboxMessage]
    var files: [SandboxFile]
    var browser: [SandboxBrowserVisit]? = nil
    var apps: [SandboxApp]? = nil
    var extras: SandboxExtras? = nil
}

struct SandboxMessage: Codable, Equatable, Identifiable {
    var id: String
    /// Phone number or email of the other person. Empty when the message was sent from this phone.
    var sender: String
    var conversation: String?
    var text: String
    var service: String
    var isFromMe: Bool
    var sentAt: Date
    /// "Messages", "WhatsApp", "Telegram" or "Signal".
    var source: String? = nil
}

struct SandboxFile: Codable, Equatable, Identifiable {
    var id: String
    var appName: String
    var bundleID: String?
    var fileName: String
    var relativePath: String
    var sizeBytes: Int64
    var modifiedAt: Date
}

struct SandboxBrowserVisit: Codable, Equatable, Identifiable {
    var id: String
    /// "Safari", "Chrome", "Firefox", "Brave", "Edge" or "Opera".
    var browser: String
    var domain: String
    var url: String
    var title: String?
    var visitedAt: Date
}

struct SandboxApp: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var bundleID: String?
    var sizeBytes: Int64
    var fileCount: Int
    var modifiedAt: Date?
}

struct SandboxCall: Codable, Equatable, Identifiable {
    var id: String
    var number: String
    var durationSeconds: Int
    var date: Date
    var outgoing: Bool
    var missed: Bool
}

struct SandboxCalendarEvent: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date?
    var allDay: Bool
    var location: String?
}

struct SandboxNote: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var modifiedAt: Date
}

struct SandboxReminder: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var dueDate: Date?
}

struct SandboxExtras: Codable, Equatable {
    var calls: [SandboxCall]? = nil
    var events: [SandboxCalendarEvent]? = nil
    var notes: [SandboxNote]? = nil
    var reminders: [SandboxReminder]? = nil
    /// Up to 60 contact names.
    var contacts: [String]? = nil
    var contactCount: Int? = nil
    var wifiNetworks: [String]? = nil
    var alarms: [String]? = nil
}

// MARK: - Screen Time store probe

/// Result of probing iOS's private Screen Time stores through the App Group sandbox bridge.
struct ScreenTimeProbeData: Codable, Equatable {
    /// "ok" when the probe ran, "unavailable" when the bridge can't run on this phone.
    var status: String
    var message: String?
    var probedAt: Date?
    var osVersion: String?
    var bridgeAvailable: Bool
    var containersScanned: Int
    var containersReached: Int
    var notes: [String]
    var targets: [ScreenTimeProbeTarget]
    var databases: [ScreenTimeProbeDatabase]
}

struct ScreenTimeProbeTarget: Codable, Equatable, Identifiable {
    var path: String
    var label: String
    var kind: String
    var identifier: String?
    var accessible: Bool
    var error: String?
    var fileCount: Int
    var note: String?
    var id: String { path }
}

struct ScreenTimeProbeDatabase: Codable, Equatable, Identifiable {
    var path: String
    var relativePath: String
    var identifier: String?
    var sizeBytes: Int64
    var tableCount: Int
    var tables: [ScreenTimeProbeTable]
    var usageRows: Int?
    var apps: [String]?
    var note: String?
    var id: String { path }
}

struct ScreenTimeProbeTable: Codable, Equatable, Identifiable {
    var name: String
    var rows: Int?
    var id: String { name }
}

// MARK: - Local persistence

struct StoredMonitorData: Codable {
    var registration: DeviceRegistration?
    var deviceLabel: String?
    var browsing: [BrowsingVisit] = []
    var sessions: [ActivitySession] = []
    var heartbeats: [Heartbeat] = []
    var location: LocationInfo?
    var sandbox: SandboxData? = nil
    var permaConnect: Bool? = nil
    var screenTimeProbe: ScreenTimeProbeData? = nil
    var blockedDomains: [String]? = nil
    var telemetryOnly: Bool? = nil
}

struct StoredViewerData: Codable {
    var code: String
    var payload: ViewerPayload?
}
