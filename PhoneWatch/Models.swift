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
}

/// Perma-connect state kept by the backend for a pairing code.
struct ConnectionState: Codable, Equatable {
    var permaConnect: Bool = false
    var wakeRequestedAt: Date?
    var wakeAckAt: Date?
    var wakePending: Bool?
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
}

struct StoredViewerData: Codable {
    var code: String
    var payload: ViewerPayload?
}
