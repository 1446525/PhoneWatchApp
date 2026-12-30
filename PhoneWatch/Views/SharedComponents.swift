//
//  SharedComponents.swift
//  PhoneWatch
//

import SwiftUI

// MARK: - Brand mark

struct PWLogoMark: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Image(systemName: "shield.fill")
                .font(.system(size: size * 0.92, weight: .bold))
                .foregroundStyle(Color.pwMint)
            Image(systemName: "shield.fill")
                .font(.system(size: size * 0.67, weight: .bold))
                .foregroundStyle(Color.pwBlue)
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: size * 0.27, weight: .bold))
                .foregroundStyle(Color.pwBackground)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Battery ring

struct BatteryRingView: View {
    let level: Double?
    let state: String
    var size: CGFloat = 150
    var showsStatus: Bool = true

    private var percentValue: Int? {
        PWFormatter.percent(level)
    }

    private var ringColor: Color {
        guard let percent = percentValue else { return .pwTertiary }
        let charging = ["charging", "full"].contains(state.lowercased())
        if charging { return percent >= 80 ? .pwMint : .pwBlue }
        if percent <= 20 { return .pwRed }
        if percent <= 35 { return .pwAmber }
        return .pwMint
    }

    private var statusText: String {
        PWFormatter.batteryStateLabel(state)
    }

    var body: some View {
        let fraction = CGFloat(percentValue ?? 0) / 100
        let lineWidth = max(10, size * 0.085)
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: lineWidth))
            Circle()
                .trim(from: 0, to: max(0.001, fraction))
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.7), value: fraction)
            VStack(spacing: 2) {
                Text(percentValue.map { "\($0)%" } ?? "—")
                    .font(.system(size: size * 0.27, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.pwText)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if showsStatus {
                    Text(statusText)
                        .font(.system(size: max(10, size * 0.085), weight: .semibold))
                        .foregroundStyle(Color.pwSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .padding(.horizontal, lineWidth + 8)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(percentValue.map { "Battery \($0) percent, \(statusText)" } ?? "Battery level unavailable")
    }
}

// MARK: - Weekly bars

struct WeeklyBarsView: View {
    let daily: [DailyUsage]
    var barHeight: CGFloat = 104
    var showsLabels: Bool = true

    private var maxSeconds: Double {
        max(daily.map(\.seconds).max() ?? 0, 1)
    }

    private var todayKey: String {
        PWFormatter.dayKey(from: Date())
    }

    var body: some View {
        if daily.isEmpty {
            Text("No activity yet")
                .font(.footnote)
                .foregroundStyle(Color.pwSecondary)
                .frame(maxWidth: .infinity, minHeight: barHeight, alignment: .center)
        } else {
            HStack(alignment: .bottom, spacing: showsLabels ? 9 : 6) {
                ForEach(daily) { item in
                    let isToday = item.date == todayKey
                    let ratio = min(1, max(0, item.seconds / maxSeconds))
                    VStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isToday ? Color.pwMint : Color.pwBlue.opacity(0.4))
                            .frame(height: max(5, CGFloat(ratio) * barHeight))
                            .frame(height: barHeight, alignment: .bottom)
                        if showsLabels {
                            Text(PWFormatter.shortWeekday(fromDayKey: item.date))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isToday ? Color.pwMint : Color.pwSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(PWFormatter.weekdayName(fromDayKey: item.date)): \(PWFormatter.formatDuration(item.seconds))")
                }
            }
        }
    }
}

// MARK: - Domain mark

struct DomainMonogram: View {
    let domain: String
    var size: CGFloat = 40

    private var hue: Double {
        let value = domain.lowercased().unicodeScalars.reduce(0) { partial, scalar in
            (partial &* 31 &+ Int(scalar.value)) & 0xFFFF
        }
        return Double(value % 360) / 360
    }

    private var letter: String {
        let first = domain.lowercased().first.map(String.init) ?? "?"
        return first.uppercased()
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(Color(hue: hue, saturation: 0.62, brightness: 0.9).opacity(0.22))
            .frame(width: size, height: size)
            .overlay(
                Text(letter)
                    .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hue: hue, saturation: 0.5, brightness: 1.0).opacity(0.95))
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Visit row

struct VisitRowView: View {
    let visit: BrowsingVisit
    var showsTime: Bool = true

    private var domain: String {
        PWFormatter.displayDomain(visit.domain)
    }

    private var title: String {
        visit.title?.pwNilIfEmpty ?? domain
    }

    private var meta: String {
        domain + PWFormatter.pathSuffix(for: visit.url)
    }

    private var content: some View {
        HStack(spacing: 12) {
            DomainMonogram(domain: domain, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                    .lineLimit(1)
                Text(meta)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if showsTime {
                Text(PWFormatter.clockTime(visit.visitedAt))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.pwTertiary)
                    .monospacedDigit()
            }
            Image(systemName: "arrow.up.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.pwTertiary)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    var body: some View {
        if let url = PWFormatter.safeWebURL(visit.url) {
            Link(destination: url) {
                content
            }
            .buttonStyle(PWPressButtonStyle())
        } else {
            content
        }
    }
}

// MARK: - Presence

enum PresenceState {
    case live
    case recent
    case offline
    case waiting

    init(lastSeen: Date?) {
        guard let lastSeen else {
            self = .waiting
            return
        }
        let age = Date().timeIntervalSince(lastSeen)
        if age <= 5 * 60 {
            self = .live
        } else if age <= 60 * 60 {
            self = .recent
        } else {
            self = .offline
        }
    }

    var label: String {
        switch self {
        case .live: return "Live"
        case .recent: return "Recent"
        case .offline: return "Offline"
        case .waiting: return "Waiting"
        }
    }

    var tint: Color {
        switch self {
        case .live: return .pwMint
        case .recent: return .pwAmber
        case .offline: return .pwRed
        case .waiting: return .pwSecondary
        }
    }
}

struct PresencePill: View {
    let state: PresenceState

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(state.tint)
                .frame(width: 7, height: 7)
            Text(state.label.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(state.tint)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill(state.tint.opacity(0.1))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(state.tint.opacity(0.28), lineWidth: 1)
        )
    }
}

// MARK: - Small building blocks

struct PWEmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.pwSecondary)
                .frame(width: 46, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.pwCardRaised)
                )
                .padding(.bottom, 2)
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.pwText)
            Text(message)
                .font(.system(size: 13.5))
                .foregroundStyle(Color.pwSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 12)
    }
}

struct PWDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text(label)
                .font(.system(size: 14.5))
                .foregroundStyle(Color.pwSecondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Color.pwText)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
    }
}

struct PWSectionHeader: View {
    let kicker: String
    let title: String
    var trailingText: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(kicker.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.25)
                    .foregroundStyle(Color.pwSecondary)
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.pwText)
            }
            Spacer(minLength: 8)
            if let trailingText {
                Text(trailingText)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.pwCardRaised)
                    )
            }
        }
    }
}

struct UsageMeter: View {
    let fraction: Double

    private var clamped: Double {
        max(0, min(1, fraction))
    }

    private var barColor: Color {
        if clamped >= 0.9 { return .pwRed }
        if clamped >= 0.75 { return .pwAmber }
        return .pwBlue
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.pwCardHighlight)
                Capsule(style: .continuous)
                    .fill(barColor)
                    .frame(width: max(6, geometry.size.width * clamped))
            }
        }
        .frame(height: 8)
    }
}
