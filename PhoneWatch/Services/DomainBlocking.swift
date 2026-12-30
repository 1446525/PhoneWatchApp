//
//  DomainBlocking.swift
//  PhoneWatch
//

import Foundation

/// Normalizing and matching rules shared by the dashboard API, the system web filter and the browser.
enum DomainBlocking {
    static let maxDomains = 50

    /// Accepts inputs such as "example.com", "https://www.example.com/path" or "news.example.com"
    /// and returns a lowercase hostname without a leading "www.".
    static func normalize(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }
        if !text.contains("://") {
            text = "http://" + text
        }
        guard let components = URLComponents(string: text),
              var host = components.host?.lowercased() else { return nil }

        if host.hasPrefix("www.") {
            host.removeFirst(4)
        }
        while host.hasSuffix(".") {
            host.removeLast()
        }
        guard !host.isEmpty, host.count <= 253 else { return nil }

        let labels = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard labels.count >= 2 else { return nil }

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        for label in labels {
            guard (1...63).contains(label.count),
                  label.unicodeScalars.allSatisfy({ allowed.contains($0) }),
                  label.first != "-",
                  label.last != "-" else { return nil }
        }

        guard let tld = labels.last else { return nil }
        let letters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz")
        let isAlphabeticTLD = (2...63).contains(tld.count) && tld.unicodeScalars.allSatisfy { letters.contains($0) }
        let isPunycodeTLD = tld.hasPrefix("xn--") && tld.count > 4
        guard isAlphabeticTLD || isPunycodeTLD else { return nil }
        return host
    }

    static func normalizeList(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            guard let domain = normalize(item), !seen.contains(domain) else { continue }
            seen.insert(domain)
            result.append(domain)
            if result.count >= maxDomains { break }
        }
        return result
    }

    /// Returns the blocked rule that matches `host`, including subdomains of that rule.
    static func match(for host: String, in blockedDomains: [String]) -> String? {
        var normalizedHost = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while normalizedHost.hasSuffix(".") {
            normalizedHost.removeLast()
        }
        guard !normalizedHost.isEmpty else { return nil }
        for domain in blockedDomains {
            if normalizedHost == domain || normalizedHost.hasSuffix("." + domain) {
                return domain
            }
        }
        return nil
    }
}
