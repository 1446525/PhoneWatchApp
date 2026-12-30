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

// MARK: - Local persistence

struct StoredMonitorData: Codable {
    var registration: DeviceRegistration?
    var deviceLabel: String?
    var browsing: [BrowsingVisit] = []
    var sessions: [ActivitySession] = []
    var heartbeats: [Heartbeat] = []
    var location: LocationInfo?
}

struct StoredViewerData: Codable {
    var code: String
    var payload: ViewerPayload?
}
