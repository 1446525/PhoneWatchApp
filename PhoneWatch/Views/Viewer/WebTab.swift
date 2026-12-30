//
//  WebTab.swift
//  PhoneWatch
//

import SwiftUI

private enum VisitFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case today = "Today"

    var id: String { rawValue }
}

private struct VisitDayGroup: Identifiable {
    let day: Date
    let visits: [BrowsingVisit]
    var id: Date { day }
}

struct WebTab: View {
    @EnvironmentObject private var app: AppModel
    let snapshot: Snapshot

    @State private var filter: VisitFilter = .all

    private var allVisits: [BrowsingVisit] {
        snapshot.browsing.sorted { $0.visitedAt > $1.visitedAt }
    }

    private var todayVisits: [BrowsingVisit] {
        let calendar = Calendar.current
        return allVisits.filter { calendar.isDateInToday($0.visitedAt) }
    }

    private var filteredVisits: [BrowsingVisit] {
        switch filter {
        case .all: return allVisits
        case .today: return todayVisits
        }
    }

    private var groups: [VisitDayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredVisits) { visit in
            calendar.startOfDay(for: visit.visitedAt)
        }
        return grouped.keys.sorted(by: >).map { day in
            VisitDayGroup(day: day, visits: (grouped[day] ?? []).sorted { $0.visitedAt > $1.visitedAt })
        }
    }

    private var uniqueSitesToday: Int {
        Set(todayVisits.map { PWFormatter.displayDomain($0.domain) }).count
    }

    private var topSiteToday: String {
        let counts = Dictionary(grouping: todayVisits) { PWFormatter.displayDomain($0.domain) }
            .mapValues(\.count)
        return counts.max { $0.value < $1.value }?.key ?? "—"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                summaryCard
                filterControl

                if groups.isEmpty {
                    PWEmptyState(
                        icon: "globe",
                        title: filter == .today ? "No websites today" : "No websites yet",
                        message: filter == .today
                            ? "Switch to All to see earlier browsing, or open PhoneWatch's browser on the monitored phone."
                            : "Pages opened in PhoneWatch's browser on the monitored phone will appear here."
                    )
                    .pwCard()
                } else {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(PWFormatter.dayHeading(group.day).uppercased())
                                .font(.system(size: 11, weight: .bold))
                                .tracking(1.2)
                                .foregroundStyle(Color.pwSecondary)
                                .padding(.leading, 4)

                            VStack(spacing: 0) {
                                ForEach(Array(group.visits.enumerated()), id: \.element.id) { index, visit in
                                    VisitRowView(visit: visit)
                                    if index < group.visits.count - 1 {
                                        Divider().overlay(Color.pwStroke)
                                    }
                                }
                            }
                            .pwCard(padding: 14, radius: 20)
                        }
                    }
                }

                Text("Captured by PhoneWatch's built-in browser on the monitored phone. Apple does not let apps read Safari history.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwTertiary)
                    .lineSpacing(2)
                    .padding(.horizontal, 4)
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

    private var summaryCard: some View {
        HStack(alignment: .top, spacing: 0) {
            summaryStat(value: "\(todayVisits.count)", label: "Pages today")
            verticalDivider
            summaryStat(value: "\(uniqueSitesToday)", label: "Sites today")
            verticalDivider
            summaryStat(value: topSiteToday, label: "Top site today", smaller: true)
        }
        .pwCard(padding: 16, radius: 22)
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(Color.pwStroke)
            .frame(width: 1, height: 42)
            .padding(.horizontal, 10)
    }

    private func summaryStat(value: String, label: String, smaller: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: smaller ? 17 : 25, weight: .heavy, design: smaller ? .default : .rounded))
                .tracking(smaller ? -0.3 : -0.5)
                .foregroundStyle(smaller ? Color.pwMint : Color.pwText)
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

    private var filterControl: some View {
        HStack(spacing: 4) {
            ForEach(VisitFilter.allCases) { option in
                let selected = filter == option
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        filter = option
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
}
