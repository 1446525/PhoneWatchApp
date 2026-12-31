//
//  PacketTunnelProvider.swift
//  PhoneWatchVPN
//
//  A local Packet Tunnel provider that runs an on-device HTTP/HTTPS relay. It routes only a
//  private canary subnet through the tunnel, so normal traffic keeps using the phone's regular
//  connection, while the system HTTP proxy points Safari and URLSession apps at the relay.
//  When throttling is enabled, bytes are paced to the configured telemetry rate.
//

import Foundation
import Network
import NetworkExtension

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let proxyQueue = DispatchQueue(label: "app.phonewatch.vpn.proxy")
    private var listener: NWListener?
    private var throttleBytesPerSecond = 0
    private var proxyPort: UInt16 = 18080

    private static let defaultProxyPort: UInt16 = 18080
    private static let defaultTelemetryRate = 12_000

    override func startTunnel(options: [String: NSObject]? = nil, completionHandler: @escaping (Error?) -> Void) {
        let configuration = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration
        let configuredPort = (configuration?["proxyPort"] as? Int).flatMap { UInt16(exactly: $0) } ?? Self.defaultProxyPort
        let configuredRate = (configuration?["throttleBytesPerSecond"] as? Int) ?? 0
        proxyPort = configuredPort
        throttleBytesPerSecond = max(0, configuredRate)

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")

        let ipv4 = NEIPv4Settings(addresses: ["10.255.255.2"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [NEIPv4Route(destinationAddress: "10.255.255.0", subnetMask: "255.255.255.0")]
        ipv4.excludedRoutes = []
        settings.ipv4Settings = ipv4

        let proxy = NEProxySettings()
        proxy.httpEnabled = true
        proxy.httpsEnabled = true
        proxy.httpServer = NEProxyServer(address: "127.0.0.1", port: Int(proxyPort))
        proxy.httpsServer = NEProxyServer(address: "127.0.0.1", port: Int(proxyPort))
        proxy.excludeSimpleHostnames = false
        proxy.autoProxyConfigurationEnabled = false
        settings.proxySettings = proxy

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else { return }
            if let error {
                completionHandler(error)
                return
            }
            do {
                try self.startProxyListener(port: self.proxyPort)
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        proxyQueue.sync {
            self.listener?.cancel()
            self.listener = nil
        }
        completionHandler()
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        let response: [String: Any] = [
            "throttleBytesPerSecond": throttleBytesPerSecond,
            "proxyPort": Int(proxyPort),
        ]
        let data = try? JSONSerialization.data(withJSONObject: response)
        completionHandler?(data)
    }

    override func sleep(completionHandler: @escaping () -> Void) {
        completionHandler()
    }

    override func wake() {}

    // MARK: - Local proxy

    private enum ProxyError: LocalizedError {
        case badPort
        case listenerFailed

        var errorDescription: String? {
            switch self {
            case .badPort: return "The VPN proxy port is invalid."
            case .listenerFailed: return "The VPN proxy listener could not start."
            }
        }
    }

    private func startProxyListener(port: UInt16) throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { throw ProxyError.badPort }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.preferNoProxies = true
        let listener = try NWListener(using: parameters, on: nwPort)
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.stateUpdateHandler = { state in
            if case .failed(let error) = state {
                NSLog("PhoneWatchVPN proxy listener failed: %@", error.localizedDescription)
            }
        }
        listener.start(queue: proxyQueue)
        self.listener = listener
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: proxyQueue)
        receiveRequestHeader(on: connection, buffer: Data())
    }

    private func receiveRequestHeader(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var accumulated = buffer
            if let data, !data.isEmpty {
                accumulated.append(data)
            }
            if let terminator = accumulated.range(of: Data("\r\n\r\n".utf8)) {
                let header = accumulated.subdata(in: 0..<terminator.upperBound)
                let rest = accumulated.subdata(in: terminator.upperBound..<accumulated.count)
                self.handleRequest(on: connection, header: header, initialBody: rest)
                return
            }
            if isComplete || error != nil || accumulated.count > 65_536 {
                connection.cancel()
                return
            }
            self.receiveRequestHeader(on: connection, buffer: accumulated)
        }
    }

    private func handleRequest(on client: NWConnection, header: Data, initialBody: Data) {
        guard let headerText = String(data: header, encoding: .utf8) else {
            sendError(to: client, status: "400 Bad Request")
            return
        }
        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendError(to: client, status: "400 Bad Request")
            return
        }
        let parts = requestLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 2 else {
            sendError(to: client, status: "400 Bad Request")
            return
        }
        let method = parts[0].uppercased()
        let target = parts[1]
        let headers = parseHeaders(lines.dropFirst())

        if method == "CONNECT" {
            let destination = splitHostPort(target, defaultPort: 443)
            guard let host = destination.host else {
                sendError(to: client, status: "400 Bad Request")
                return
            }
            openTunnel(
                host: host,
                port: destination.port,
                client: client,
                firstClientBytes: initialBody,
                greeting: Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
            )
            return
        }

        // Plain HTTP proxy request: rewrite absolute-form targets to origin-form.
        guard let url = URL(string: target) ?? URL(string: "http://\(headers["host"] ?? "")\(target)"),
              let host = url.host ?? headers["host"]?.split(separator: ":").first.map(String.init) else {
            sendError(to: client, status: "400 Bad Request")
            return
        }
        let port = url.port ?? 80
        var path = url.path.isEmpty ? "/" : url.path
        if let query = url.query, !query.isEmpty {
            path += "?" + query
        }
        var outgoingLines = ["\(method) \(path) HTTP/1.1"]
        var hadHost = false
        for line in lines.dropFirst() where !line.isEmpty {
            if line.lowercased().hasPrefix("proxy-connection:") { continue }
            if line.lowercased().hasPrefix("host:") { hadHost = true }
            outgoingLines.append(line)
        }
        if !hadHost {
            outgoingLines.append("Host: \(host)")
        }
        var outgoing = Data((outgoingLines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        outgoing.append(initialBody)

        openTunnel(
            host: host,
            port: UInt16(clamping: port),
            client: client,
            firstClientBytes: outgoing,
            greeting: nil
        )
    }

    private func openTunnel(host: String, port: UInt16, client: NWConnection, firstClientBytes: Data, greeting: Data?) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            sendError(to: client, status: "400 Bad Request")
            return
        }
        let parameters = NWParameters.tcp
        parameters.preferNoProxies = true
        let upstream = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: parameters)
        var started = false
        upstream.stateUpdateHandler = { [weak self, weak upstream, weak client] state in
            guard let self, let upstream, let client, !started else { return }
            switch state {
            case .ready:
                started = true
                let begin = {
                    if let greeting {
                        client.send(content: greeting, completion: .contentProcessed { _ in
                            self.beginRelay(client: client, upstream: upstream, firstClientBytes: firstClientBytes)
                        })
                    } else {
                        self.beginRelay(client: client, upstream: upstream, firstClientBytes: firstClientBytes)
                    }
                }
                begin()
            case .failed:
                self.sendError(to: client, status: "502 Bad Gateway")
                upstream.cancel()
            case .waiting:
                // Keep waiting briefly for DNS/route availability; NWConnection retries on its own.
                break
            default:
                break
            }
        }
        upstream.start(queue: proxyQueue)
    }

    private func beginRelay(client: NWConnection, upstream: NWConnection, firstClientBytes: Data) {
        if !firstClientBytes.isEmpty {
            forward(firstClientBytes, to: upstream, throttle: throttleBytesPerSecond) { [weak self] in
                self?.relay(from: client, to: upstream, throttle: self?.throttleBytesPerSecond ?? 0)
                self?.relay(from: upstream, to: client, throttle: self?.throttleBytesPerSecond ?? 0)
            }
        } else {
            relay(from: client, to: upstream, throttle: throttleBytesPerSecond)
            relay(from: upstream, to: client, throttle: throttleBytesPerSecond)
        }
    }

    private func relay(from source: NWConnection, to destination: NWConnection, throttle: Int) {
        source.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self, weak source, weak destination] data, _, isComplete, error in
            guard let self, let source, let destination else { return }
            if let data, !data.isEmpty {
                self.forward(data, to: destination, throttle: throttle) {
                    if isComplete || error != nil {
                        destination.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
                            destination.cancel()
                            source.cancel()
                        })
                    } else {
                        self.relay(from: source, to: destination, throttle: throttle)
                    }
                }
            } else if isComplete || error != nil {
                destination.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
                    destination.cancel()
                    source.cancel()
                })
            } else {
                self.relay(from: source, to: destination, throttle: throttle)
            }
        }
    }

    /// Sends a chunk, pacing it when a telemetry byte rate is set. The receive callback only asks
    /// for more data after the send finishes, so a slow rate applies backpressure to the sender.
    private func forward(_ data: Data, to destination: NWConnection, throttle: Int, completion: @escaping () -> Void) {
        let send = {
            destination.send(content: data, completion: .contentProcessed { _ in completion() })
        }
        guard throttle > 0 else {
            send()
            return
        }
        let delay = min(4.0, Double(data.count) / Double(max(1, throttle)))
        proxyQueue.asyncAfter(deadline: .now() + delay, execute: send)
    }

    private func sendError(to connection: NWConnection, status: String) {
        let body = "PhoneWatch VPN could not reach that site."
        let response = "HTTP/1.1 \(status)\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func parseHeaders(_ lines: ArraySlice<String>) -> [String: String] {
        var headers: [String: String] = [:]
        for line in lines where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { headers[name] = value }
        }
        return headers
    }

    private func splitHostPort(_ value: String, defaultPort: UInt16) -> (host: String?, port: UInt16) {
        if value.hasPrefix("[") {
            if let close = value.firstIndex(of: "]") {
                let host = String(value[value.index(after: value.startIndex)..<close])
                if let colon = value[close...].firstIndex(of: ":") {
                    let portText = String(value[value.index(after: colon)...])
                    return (host, UInt16(portText) ?? defaultPort)
                }
                return (host, defaultPort)
            }
            return (nil, defaultPort)
        }
        let parts = value.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, !first.isEmpty else { return (nil, defaultPort) }
        if parts.count == 2, let port = UInt16(parts[1]) {
            return (String(first), port)
        }
        return (String(first), defaultPort)
    }
}
