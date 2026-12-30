//
//  PhoneDataTab.swift
//  PhoneWatch
//

import SwiftUI

private enum PhoneDataSegment: String, CaseIterable, Identifiable {
    case messages = "Messages"
    case files = "Files"
    case browser = "Browser"
    case apps = "Apps"
    case more = "More"

    var id: String { rawValue }
}

private struct MessageDayGroup: Identifiable {
    let day: Date
    let messages: [SandboxMessage]
    var id: Date { day }
}

private struct FileAppGroup: Identifiable {
    let appName: String
    let files: [SandboxFile]
    var id: String { appName }
}

private struct BrowserDayGroup: Identifiable {
    let day: Date
    let visits: [SandboxBrowserVisit]
    var id: Date { day }
}

struct PhoneDataTab: View {
    @EnvironmentObject private var app: AppModel
    let snapshot: Snapshot

    @State private var segment: PhoneDataSegment = .messages

    private var sandbox: SandboxData? {
        snapshot.sandbox
    }

    private var messages: [SandboxMessage] {
        (sandbox?.messages ?? []).sorted { $0.sentAt > $1.sentAt }
    }

    private var messageGroups: [MessageDayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: messages) { calendar.startOfDay(for: $0.sentAt) }
        return grouped.keys.sorted(by: >).map { day in
            MessageDayGroup(day: day, messages: grouped[day] ?? [])
        }
    }

    private var conversationCount: Int {
        Set(messages.map { message in
            message.conversation?.pwNilIfEmpty ?? (message.sender.pwNilIfEmpty ?? "unknown")
        }).count
    }

    private var files: [SandboxFile] {
        (sandbox?.files ?? []).sorted { $0.modifiedAt > $1.modifiedAt }
    }

    private var fileGroups: [FileAppGroup] {
        let grouped = Dictionary(grouping: files) { $0.appName }
        return grouped.keys.map { name in
            FileAppGroup(appName: name, files: (grouped[name] ?? []).sorted { $0.modifiedAt > $1.modifiedAt })
        }
        .sorted { ($0.files.first?.modifiedAt ?? .distantPast) > ($1.files.first?.modifiedAt ?? .distantPast) }
    }

    private var browserVisits: [SandboxBrowserVisit] {
        (sandbox?.browser ?? []).sorted { $0.visitedAt > $1.visitedAt }
    }

    private var browserGroups: [BrowserDayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: browserVisits) { calendar.startOfDay(for: $0.visitedAt) }
        return grouped.keys.sorted(by: >).map { day in
            BrowserDayGroup(day: day, visits: grouped[day] ?? [])
        }
    }

    private var apps: [SandboxApp] {
        (sandbox?.apps ?? []).sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private var extras: SandboxExtras? {
        sandbox?.extras
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if let sandbox, sandbox.status == "ok" {
                    summaryCard
                    segmentControl
                    switch segment {
                    case .messages:
                        messagesContent
                    case .files:
                        filesContent
                    case .browser:
                        browserContent
                    case .apps:
                        appsContent
                    case .more:
                        moreContent
                    }
                    footnote(sandbox)
                } else {
                    unavailableCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            if !app.isDemo {
                await app.refreshViewer(silent: false)
            }
        }
    }

    // MARK: - Summary

    private var summaryCard: some View {
        HStack(alignment: .top, spacing: 0) {
            summaryStat(value: "\(messages.count)", label: "Messages")
            verticalDivider
            summaryStat(value: "\(browserVisits.count)", label: "Web visits")
            verticalDivider
            summaryStat(value: "\(apps.count)", label: "Apps")
        }
        .pwCard(padding: 16, radius: 22)
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(Color.pwStroke)
            .frame(width: 1, height: 42)
            .padding(.horizontal, 10)
    }

    private func summaryStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 25, weight: .heavy, design: .rounded))
                .tracking(-0.5)
                .foregroundStyle(Color.pwText)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text(label.uppercased())
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(Color.pwSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var segmentControl: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(PhoneDataSegment.allCases) { option in
                    let selected = segment == option
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            segment = option
                        }
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(selected ? Color.pwText : Color.pwSecondary)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(selected ? Color.pwCardHighlight : Color.pwCard)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(selected ? Color.pwStrokeStrong : Color.pwStroke, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Messages

    @ViewBuilder
    private var messagesContent: some View {
        if messages.isEmpty {
            PWEmptyState(
                icon: "message",
                title: "No messages found",
                message: "PhoneWatch looked inside the Messages and messaging app containers on the monitored phone and didn't find recent messages yet."
            )
            .pwCard()
        } else {
            ForEach(messageGroups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(PWFormatter.dayHeading(group.day).uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(Color.pwSecondary)
                        .padding(.leading, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(group.messages.enumerated()), id: \.element.id) { index, message in
                            SandboxMessageRow(message: message)
                            if index < group.messages.count - 1 {
                                Divider().overlay(Color.pwStroke)
                            }
                        }
                    }
                    .pwCard(padding: 14, radius: 20)
                }
            }
        }
    }

    // MARK: - Files

    @ViewBuilder
    private var filesContent: some View {
        if fileGroups.isEmpty {
            PWEmptyState(
                icon: "doc",
                title: "No documents found",
                message: "Files kept in other apps' Documents folders on the monitored phone will appear here."
            )
            .pwCard()
        } else {
            ForEach(fileGroups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.appName.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(Color.pwSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text("\(group.files.count) \(group.files.count == 1 ? "file" : "files")")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.pwTertiary)
                    }
                    .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(group.files.enumerated()), id: \.element.id) { index, file in
                            SandboxFileRow(file: file)
                            if index < group.files.count - 1 {
                                Divider().overlay(Color.pwStroke)
                            }
                        }
                    }
                    .pwCard(padding: 14, radius: 20)
                }
            }
        }
    }

    // MARK: - Browser history

    @ViewBuilder
    private var browserContent: some View {
        if browserVisits.isEmpty {
            PWEmptyState(
                icon: "safari",
                title: "No browser history found",
                message: "History from Safari, Chrome and Firefox will appear here when their databases are reachable on the monitored phone."
            )
            .pwCard()
        } else {
            ForEach(browserGroups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(PWFormatter.dayHeading(group.day).uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(Color.pwSecondary)
                        .padding(.leading, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(group.visits.enumerated()), id: \.element.id) { index, visit in
                            SandboxBrowserRow(visit: visit)
                            if index < group.visits.count - 1 {
                                Divider().overlay(Color.pwStroke)
                            }
                        }
                    }
                    .pwCard(padding: 14, radius: 20)
                }
            }
        }
    }

    // MARK: - Apps

    @ViewBuilder
    private var appsContent: some View {
        if apps.isEmpty {
            PWEmptyState(
                icon: "square.grid.2x2",
                title: "No apps listed",
                message: "Apps found in their containers on the monitored phone, with the size of their containers, will appear here."
            )
            .pwCard()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(apps.count) apps · \(PWFormatter.formatBytes(apps.reduce(0) { $0 + $1.sizeBytes })) of containers")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
                    .padding(.leading, 4)

                VStack(spacing: 0) {
                    ForEach(Array(apps.enumerated()), id: \.element.id) { index, appItem in
                        SandboxAppRow(app: appItem)
                        if index < apps.count - 1 {
                            Divider().overlay(Color.pwStroke)
                        }
                    }
                }
                .pwCard(padding: 14, radius: 20)
            }
        }
    }

    // MARK: - More

    @ViewBuilder
    private var moreContent: some View {
        if let probe = snapshot.screenTimeProbe {
            screenTimeProbeSection(probe)
        }
        if let extras, hasAnyContent(extras) {
            if let calls = extras.calls, !calls.isEmpty {
                moreSection("Recent calls") {
                    ForEach(Array(calls.enumerated()), id: \.element.id) { index, call in
                        moreRow(
                            icon: call.missed ? "phone.down.fill" : (call.outgoing ? "phone.arrow.up.right.fill" : "phone.arrow.down.left.fill"),
                            tint: call.missed ? .pwRed : (call.outgoing ? .pwBlue : .pwMint),
                            title: call.number,
                            detail: callDetail(call)
                        )
                        if index < calls.count - 1 { Divider().overlay(Color.pwStroke) }
                    }
                }
            }
            if let events = extras.events, !events.isEmpty {
                moreSection("Calendar") {
                    ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                        moreRow(
                            icon: "calendar",
                            tint: .pwAmber,
                            title: event.title,
                            detail: [PWFormatter.dateTime(event.start), event.allDay ? "All day" : nil, event.location]
                                .compactMap { $0?.pwNilIfEmpty }
                                .joined(separator: " · ")
                        )
                        if index < events.count - 1 { Divider().overlay(Color.pwStroke) }
                    }
                }
            }
            if let notes = extras.notes, !notes.isEmpty {
                moreSection("Notes") {
                    ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                        moreRow(icon: "note.text", tint: .pwMint, title: note.title, detail: PWFormatter.relative(note.modifiedAt))
                        if index < notes.count - 1 { Divider().overlay(Color.pwStroke) }
                    }
                }
            }
            if let reminders = extras.reminders, !reminders.isEmpty {
                moreSection("Reminders") {
                    ForEach(Array(reminders.enumerated()), id: \.element.id) { index, reminder in
                        moreRow(
                            icon: "checklist",
                            tint: .pwBlue,
                            title: reminder.title,
                            detail: reminder.dueDate.map { PWFormatter.dateTime($0) }
                        )
                        if index < reminders.count - 1 { Divider().overlay(Color.pwStroke) }
                    }
                }
            }
            if let contacts = extras.contacts, !contacts.isEmpty {
                moreSection("Contacts") {
                    VStack(alignment: .leading, spacing: 6) {
                        if let count = extras.contactCount {
                            Text("\(count) contacts on the phone")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.pwSecondary)
                        }
                        Text(contacts.joined(separator: " · "))
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color.pwText)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                        if let count = extras.contactCount, count > contacts.count {
                            Text("…and \(count - contacts.count) more")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.pwTertiary)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            if let networks = extras.wifiNetworks, !networks.isEmpty {
                moreSection("Known Wi-Fi networks") {
                    ForEach(Array(networks.enumerated()), id: \.offset) { index, network in
                        moreRow(icon: "wifi", tint: .pwBlue, title: network, detail: nil)
                        if index < networks.count - 1 { Divider().overlay(Color.pwStroke) }
                    }
                }
            }
            if let alarms = extras.alarms, !alarms.isEmpty {
                moreSection("Alarms") {
                    ForEach(Array(alarms.enumerated()), id: \.offset) { index, alarm in
                        moreRow(icon: "alarm.fill", tint: .pwAmber, title: alarm, detail: nil)
                        if index < alarms.count - 1 { Divider().overlay(Color.pwStroke) }
                    }
                }
            }
        } else {
            PWEmptyState(
                icon: "tray.full",
                title: "Nothing else found",
                message: "Calls, calendar events, notes, reminders, contacts, Wi-Fi networks and alarms show up here when their stores are inside reachable containers on the monitored phone."
            )
            .pwCard()
        }
    }

    private func screenTimeProbeSection(_ probe: ScreenTimeProbeData) -> some View {
        moreSection("Screen Time probe") {
            moreRow(
                icon: "waveform.path.ecg",
                tint: probe.status == "ok" ? .pwMint : .pwAmber,
                title: probe.status == "ok"
                    ? "\(probe.containersReached) of \(probe.containersScanned) containers reached"
                    : "Not available",
                detail: probe.message?.pwNilIfEmpty
            )
            if let database = probe.databases.first {
                Divider().overlay(Color.pwStroke)
                moreRow(
                    icon: "internaldrive",
                    tint: .pwBlue,
                    title: database.relativePath,
                    detail: (database.usageRows ?? 0) > 0
                        ? "\(database.usageRows ?? 0) usage rows"
                        : "\(database.tableCount) tables"
                )
            }
        }
    }

    private func hasAnyContent(_ extras: SandboxExtras) -> Bool {
        [extras.calls?.isEmpty == false, extras.events?.isEmpty == false, extras.notes?.isEmpty == false,
         extras.reminders?.isEmpty == false, extras.contacts?.isEmpty == false,
         extras.wifiNetworks?.isEmpty == false, extras.alarms?.isEmpty == false].contains(true)
    }

    private func callDetail(_ call: SandboxCall) -> String {
        var parts: [String] = [call.outgoing ? "Outgoing" : (call.missed ? "Missed" : "Incoming")]
        if call.durationSeconds > 0 {
            parts.append(PWFormatter.formatDuration(Double(call.durationSeconds)))
        }
        parts.append(PWFormatter.relative(call.date))
        return parts.joined(separator: " · ")
    }

    private func moreSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Color.pwSecondary)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .pwCard(padding: 14, radius: 20)
        }
    }

    private func moreRow(icon: String, tint: Color, title: String, detail: String?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                    .lineLimit(1)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.pwSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
        }
        .padding(.vertical, 7)
    }

    // MARK: - Empty and footer

    private var unavailableCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            PWSectionHeader(
                kicker: "Other apps",
                title: "Phone data",
                trailingText: sandbox == nil ? "Waiting" : "Unavailable"
            )
            PWEmptyState(
                icon: "tray.full",
                title: sandbox == nil ? "Nothing from other apps yet" : "Phone data isn't available yet",
                message: unavailableMessage
            )
        }
        .pwCard()
    }

    private var unavailableMessage: String {
        guard let sandbox else {
            return "Update PhoneWatch on the monitored phone and keep it syncing. Messages, browser history, apps and the rest show up here."
        }
        return sandbox.message?.pwNilIfEmpty ?? "The sandbox bridge couldn't read other apps' containers on the monitored phone."
    }

    private func footnote(_ sandbox: SandboxData) -> some View {
        var parts: [String] = []
        if let scannedAt = sandbox.scannedAt {
            parts.append("Scanned \(PWFormatter.relative(scannedAt))")
        }
        parts.append("\(sandbox.containersReached) of \(sandbox.containersTotal) containers reached")
        parts.append("Read on the monitored phone with the App Group sandbox bridge.")
        return Text(parts.joined(separator: " · "))
            .font(.system(size: 12.5))
            .foregroundStyle(Color.pwTertiary)
            .lineSpacing(2)
            .padding(.horizontal, 4)
    }
}

// MARK: - Rows

private struct SandboxMessageRow: View {
    let message: SandboxMessage

    private var senderTitle: String {
        if message.isFromMe { return "You" }
        let sender = message.sender.pwTrimmed
        return sender.isEmpty ? "Unknown" : sender
    }

    private var conversationLabel: String? {
        guard let conversation = message.conversation?.pwTrimmed, !conversation.isEmpty else { return nil }
        guard conversation != senderTitle, conversation != message.sender.pwTrimmed else { return nil }
        return conversation
    }

    private var sourceLabel: String {
        let source = message.source?.pwTrimmed ?? ""
        let service = message.service.pwTrimmed
        if !source.isEmpty && source.lowercased() != service.lowercased() {
            return "\(source) · \(service)"
        }
        return service.isEmpty ? source : service
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DomainMonogram(domain: message.isFromMe ? "me" : senderTitle, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(senderTitle)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color.pwText)
                        .lineLimit(1)
                    if let conversationLabel {
                        Text(conversationLabel)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.pwSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(PWFormatter.clockTime(message.sentAt))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.pwTertiary)
                        .monospacedDigit()
                }
                Text(message.text)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color.pwSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text(sourceLabel.uppercased())
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.pwMint)
                    .padding(.top, 1)
            }
        }
        .padding(.vertical, 9)
    }
}

private struct SandboxFileRow: View {
    let file: SandboxFile

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.pwBlue)
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.pwBlue.opacity(0.14))
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(file.fileName)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                    .lineLimit(1)
                Text(file.relativePath)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.pwSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(file.sizeBytes > 0 ? PWFormatter.formatBytes(file.sizeBytes) : "—")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
                    .monospacedDigit()
                Text(PWFormatter.relative(file.modifiedAt))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.pwTertiary)
            }
        }
        .padding(.vertical, 9)
    }
}

private struct SandboxBrowserRow: View {
    let visit: SandboxBrowserVisit

    private var title: String {
        visit.title?.pwNilIfEmpty ?? visit.domain
    }

    var body: some View {
        HStack(spacing: 12) {
            DomainMonogram(domain: visit.domain, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                    .lineLimit(1)
                Text(visit.domain + PWFormatter.pathSuffix(for: visit.url))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.pwSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(visit.browser)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.pwMint)
                Text(PWFormatter.clockTime(visit.visitedAt))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.pwTertiary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 9)
    }
}

private struct SandboxAppRow: View {
    let app: SandboxApp

    var body: some View {
        HStack(spacing: 12) {
            DomainMonogram(domain: app.name, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                    .lineLimit(1)
                if let bundleID = app.bundleID?.pwNilIfEmpty, bundleID != app.name {
                    Text(bundleID)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.pwSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(app.sizeBytes > 0 ? PWFormatter.formatBytes(app.sizeBytes) : "—")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
                    .monospacedDigit()
                Text("\(app.fileCount) \(app.fileCount == 1 ? "file" : "files")")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.pwTertiary)
            }
        }
        .padding(.vertical, 9)
    }
}
