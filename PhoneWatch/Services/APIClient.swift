//
//  APIClient.swift
//  PhoneWatch
//

import Foundation

enum APIError: LocalizedError {
    case invalidCode
    case invalidResponse
    case deviceStopped
    case server(String)
    case network(String)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .invalidCode:
            return "Enter the full 8-character pairing code."
        case .invalidResponse:
            return "PhoneWatch returned an unexpected response. Try again."
        case .deviceStopped:
            return "Sharing was stopped from the web dashboard."
        case .server(let message), .network(let message), .message(let message):
            return message
        }
    }
}

struct PhotoUploadItem: Encodable {
    let id: String
    let createdAt: Date
    let width: Int
    let height: Int
    let latitude: Double?
    let longitude: Double?
    let dataUrl: String
}

private struct PhotoUploadRequest: Encodable {
    let capturedAt: Date
    let photos: [PhotoUploadItem]
}

struct PushSnapshotResult {
    let connection: ConnectionState?
    let woke: Bool
    let blockedDomains: [String]?
    let commands: [DeviceCommand]
    let screenState: RemoteScreenState?
}

private struct PushSnapshotResponse: Decodable {
    let ok: Bool?
    let woke: Bool?
    let connection: ConnectionState?
    let blockedDomains: [String]?
    let commands: [DeviceCommand]?
    let screenState: RemoteScreenState?
}

private struct ConnectionResponse: Decodable {
    let ok: Bool?
    let connection: ConnectionState?
}

private struct BlockedDomainsResponse: Decodable {
    let blockedDomains: [String]?
}

private struct ScreenStateResponse: Decodable {
    let ok: Bool?
    let screenState: RemoteScreenState?
}

private struct ViewerAlertSettingsResponse: Decodable {
    let alerts: ViewerAlerts?
}

private struct RemoteScreenResponse: Decodable {
    let screen: ScreenFrame?
    let screenState: RemoteScreenState?
}

struct APIClient {
    static let shared = APIClient()
    static let baseURL = URL(string: "https://phonewatch-api.phonewatch-rio.workers.dev")!

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    // MARK: - Helpers

    static func normalizeCode(_ raw: String) -> String {
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        return String(raw.uppercased().filter { allowed.contains($0) }.prefix(8))
    }

    static func webDashboardURL(for rawCode: String) -> URL? {
        let code = normalizeCode(rawCode)
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "code", value: code)]
        return components?.url
    }

    // MARK: - Endpoints

    func register(name: String, model: String, platform: String, appVersion: String) async throws -> DeviceRegistration {
        struct RequestBody: Encodable {
            let name: String
            let model: String
            let platform: String
            let appVersion: String
        }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/devices"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(
            RequestBody(name: name, model: model, platform: platform, appVersion: appVersion)
        )
        let data = try await send(request)
        do {
            return try APIJSON.decoder().decode(DeviceRegistration.self, from: data)
        } catch {
            throw APIError.invalidResponse
        }
    }

    @discardableResult
    func pushSnapshot(deviceId: String, secret: String, snapshot: Snapshot) async throws -> PushSnapshotResult {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/devices/\(deviceId)/snapshot"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.httpBody = try APIJSON.encoder().encode(snapshot)
        let data = try await send(request, treatNotFoundAsStopped: true)
        let decoded = try? APIJSON.decoder().decode(PushSnapshotResponse.self, from: data)
        return PushSnapshotResult(
            connection: decoded?.connection,
            woke: decoded?.woke ?? false,
            blockedDomains: decoded?.blockedDomains,
            commands: decoded?.commands ?? [],
            screenState: decoded?.screenState
        )
    }

    func acknowledgeCommand(deviceId: String, secret: String, commandId: String, status: String, result: String) async throws {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/devices/\(deviceId)/commands/ack"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "id": commandId,
            "status": status,
            "result": String(result.prefix(200))
        ])
        _ = try await send(request)
    }

    func queueRemoteCommand(code rawCode: String, kind: String, action: String) async throws -> DeviceCommand? {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)/command"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["kind": kind, "action": action])
        let data = try await send(request)
        struct CommandResponse: Decodable { let ok: Bool?; let command: DeviceCommand? }
        return (try? APIJSON.decoder().decode(CommandResponse.self, from: data))?.command
    }

    func fetchBlockedDomains(deviceId: String, secret: String) async throws -> [String] {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/devices/\(deviceId)/blocks"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        let data = try await send(request, treatNotFoundAsStopped: true)
        let decoded = try? APIJSON.decoder().decode(BlockedDomainsResponse.self, from: data)
        return DomainBlocking.normalizeList(decoded?.blockedDomains ?? [])
    }

    func setPermaConnect(code rawCode: String, enabled: Bool) async throws -> ConnectionState? {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)/perma"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(["enabled": enabled])
        let data = try await send(request)
        return (try? APIJSON.decoder().decode(ConnectionResponse.self, from: data))?.connection
    }

    func requestPhoneConnect(code rawCode: String) async throws -> ConnectionState? {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)/connect"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data("{}".utf8)
        let data = try await send(request)
        return (try? APIJSON.decoder().decode(ConnectionResponse.self, from: data))?.connection
    }

    func uploadPhotos(deviceId: String, secret: String, photos: [PhotoUploadItem]) async throws {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/devices/\(deviceId)/photos"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.httpBody = try APIJSON.encoder().encode(
            PhotoUploadRequest(capturedAt: Date(), photos: photos)
        )
        _ = try await send(request, treatNotFoundAsStopped: true)
    }

    func fetchPhotos(code rawCode: String) async throws -> [RemotePhoto] {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)/photos"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        do {
            return try APIJSON.decoder().decode(PhotoLibraryPayload.self, from: data).photos
        } catch {
            throw APIError.invalidResponse
        }
    }

    func fetchDashboard(code rawCode: String) async throws -> ViewerPayload {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        do {
            return try APIJSON.decoder().decode(ViewerPayload.self, from: data)
        } catch {
            throw APIError.invalidResponse
        }
    }

    func updateViewerAlertSettings(code rawCode: String, settings: AlertSettings) async throws -> ViewerAlerts {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)/alerts"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(settings)
        let data = try await send(request)
        guard let alerts = try? APIJSON.decoder().decode(ViewerAlertSettingsResponse.self, from: data).alerts else {
            throw APIError.invalidResponse
        }
        return alerts
    }

    // MARK: - Remote screen

    func fetchDeviceScreenState(deviceId: String, secret: String) async throws -> RemoteScreenState {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/devices/\(deviceId)/screen"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        let data = try await send(request, treatNotFoundAsStopped: true)
        let decoded = try? APIJSON.decoder().decode(ScreenStateResponse.self, from: data)
        return decoded?.screenState ?? RemoteScreenState()
    }

    @discardableResult
    func uploadScreen(deviceId: String, secret: String, screen: ScreenUploadItem) async throws -> RemoteScreenState? {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/devices/\(deviceId)/screen"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.httpBody = try APIJSON.encoder().encode(screen)
        let data = try await send(request, treatNotFoundAsStopped: true)
        let decoded = try? APIJSON.decoder().decode(ScreenStateResponse.self, from: data)
        return decoded?.screenState
    }

    func fetchScreen(code rawCode: String) async throws -> RemoteScreenPayload {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)/screen"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        do {
            let decoded = try APIJSON.decoder().decode(RemoteScreenResponse.self, from: data)
            return RemoteScreenPayload(
                screen: decoded.screen,
                screenState: decoded.screenState ?? RemoteScreenState()
            )
        } catch {
            throw APIError.invalidResponse
        }
    }

    @discardableResult
    func setScreenState(
        code rawCode: String,
        live: Bool? = nil,
        capture: Bool = false,
        keepalive: Bool = false
    ) async throws -> RemoteScreenState {
        let code = Self.normalizeCode(rawCode)
        guard code.count == 8 else { throw APIError.invalidCode }
        var body: [String: Any] = [:]
        if let live { body["live"] = live }
        if capture { body["capture"] = true }
        if keepalive { body["keepalive"] = true }
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("v1/view/\(code)/screen"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(request)
        let decoded = try? APIJSON.decoder().decode(ScreenStateResponse.self, from: data)
        return decoded?.screenState ?? RemoteScreenState()
    }

    // MARK: - Transport

    private func send(_ request: URLRequest, treatNotFoundAsStopped: Bool = false) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            if error.code == .timedOut {
                throw APIError.network("PhoneWatch took too long to respond. Check your connection and try again.")
            }
            throw APIError.network("Couldn't reach PhoneWatch. Check your internet connection and try again.")
        } catch {
            throw APIError.network("Couldn't reach PhoneWatch. Try again in a moment.")
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 404, treatNotFoundAsStopped {
                throw APIError.deviceStopped
            }
            let serverMessage = (try? JSONDecoder().decode(ServerError.self, from: data))?.error
            if http.statusCode == 404 {
                throw APIError.server("No phone is paired with that code. Check the code on the monitored phone.")
            }
            if http.statusCode == 400, let serverMessage {
                throw APIError.server(serverMessage)
            }
            throw APIError.server(serverMessage ?? "PhoneWatch couldn't complete that request. Try again.")
        }
        return data
    }

    private struct ServerError: Decodable {
        let error: String
    }
}
