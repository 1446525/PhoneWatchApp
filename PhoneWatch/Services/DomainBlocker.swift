//
//  DomainBlocker.swift
//  PhoneWatch
//

import Foundation
import FamilyControls
import ManagedSettings

/// Applies the dashboard's block list with Apple's Screen Time web content filter.
/// It uses no DNS server or VPN profile, so the phone's DNS and connections are untouched.
@MainActor
final class DomainBlocker {
    static let shared = DomainBlocker()

    private let store = ManagedSettingsStore()
    private let ownsFilterKey = "phonewatch.webContentFilterApplied"
    private var ownsFilter: Bool
    private var appliedDomains: [String] = []
    private var appliedWhileAuthorized = false

    private init() {
        ownsFilter = UserDefaults.standard.bool(forKey: ownsFilterKey)
    }

    /// Applies the domain list through Screen Time. Returns true when the system filter is active.
    @discardableResult
    func apply(_ rawDomains: [String]) -> Bool {
        let domains = DomainBlocking.normalizeList(rawDomains)
        guard AuthorizationCenter.shared.authorizationStatus == .approved else {
            appliedWhileAuthorized = false
            return false
        }
        if domains.isEmpty {
            clear()
            return false
        }
        if appliedWhileAuthorized, ownsFilter, domains == appliedDomains {
            return true
        }

        let webDomains = Set(domains.map { WebDomain(domain: $0) })
        store.webContent.blockedByFilter = .specific(webDomains)
        ownsFilter = true
        appliedDomains = domains
        appliedWhileAuthorized = true
        UserDefaults.standard.set(true, forKey: ownsFilterKey)
        return true
    }

    /// Removes only the restriction PhoneWatch added. It leaves an unrelated user setup alone.
    func clear() {
        appliedWhileAuthorized = false
        guard ownsFilter, AuthorizationCenter.shared.authorizationStatus == .approved else {
            return
        }
        store.webContent.blockedByFilter = WebContentSettings.FilterPolicy.none
        ownsFilter = false
        appliedDomains = []
        UserDefaults.standard.set(false, forKey: ownsFilterKey)
    }
}
