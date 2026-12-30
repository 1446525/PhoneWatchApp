//
//  PhoneDataTab.swift
//  PhoneWatch
//

import SwiftUI

private enum PhoneDataSegment: String, CaseIterable, Identifiable {
    case messages = "Messages"
    case files = "Files"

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
            summaryStat(value: "\(conversationCount)", label: "Conversations")
            verticalDivider
            summaryStat(value: "\(files.count)", label: "Files")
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
        HStack(spacing: 4) {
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
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(selected ? Color.pwCardHighlight : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.pwCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.pwStroke, lineWidth: 1)
        )
    }

    // MARK: - Messages

    @ViewBuilder
    private var messagesContent: some View {
        if messages.isEmpty {
            PWEmptyState(
                icon: "message",
                title: "No messages found",
                message: "PhoneWatch looked inside the Messages container on the monitored phone and didn't find recent messages yet."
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

    // MARK: - Empty and footer

    private var unavailableCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            PWSectionHeader(
                kicker: "Other apps",
                title: "Messages & files",
                trailingText: sandbox == nil ? "Waiting" : "Unavailable"
            )
            PWEmptyState(
                icon: "tray.full",
                title: sandbox == nil ? "Nothing from other apps yet" : "Messages & files aren't available yet",
                message: unavailableMessage
            )
        }
        .pwCard()
    }

    private var unavailableMessage: String {
        guard let sandbox else {
            return "Update PhoneWatch on the monitored phone and keep it syncing. Messages and documents read from other apps show up here."
        }
        return sandbox.message?.pwNilIfEmpty ?? "The sandbox bridge couldn't read other apps' containers on the monitored phone."
    }

    private func footnote(_ sandbox: SandboxData) -> some View {
        var parts: [String] = []
        if let scannedAt = sandbox.scannedAt {
            parts.append("Scanned \(PWFormatter.relative(scannedAt))")
        }
        parts.append("\(sandbox.containersReached) of \(sandbox.containersTotal) app containers reached")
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
                Text(message.service.uppercased())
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
