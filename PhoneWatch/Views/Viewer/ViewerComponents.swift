//
//  ViewerComponents.swift
//  PhoneWatch
//

import SwiftUI
import MapKit

// MARK: - Map

struct PlaceMapView: View {
    let latitude: Double
    let longitude: Double
    let title: String
    var height: CGFloat = 170

    var body: some View {
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
        )
        Map(initialPosition: .region(region)) {
            Annotation(title, coordinate: coordinate) {
                ZStack {
                    Circle()
                        .fill(Color.pwMint.opacity(0.24))
                        .frame(width: 46, height: 46)
                    Circle()
                        .fill(Color.pwMint)
                        .frame(width: 18, height: 18)
                        .overlay(
                            Circle().strokeBorder(Color.pwBackground, lineWidth: 3)
                        )
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.pwStroke, lineWidth: 1)
        )
        .allowsHitTesting(false)
        .id("\(latitude),\(longitude)")
        .accessibilityLabel("Map showing \(title)")
    }
}

// MARK: - Battery sparkline

struct BatterySparklineView: View {
    let heartbeats: [Heartbeat]

    private struct Point {
        let date: Date
        let percent: Double
    }

    private var points: [Point] {
        heartbeats
            .compactMap { heartbeat -> Point? in
                guard let level = heartbeat.batteryLevel, level.isFinite else { return nil }
                return Point(date: heartbeat.timestamp, percent: max(0, min(100, level * 100)))
            }
            .sorted { $0.date < $1.date }
    }

    var body: some View {
        let data = points
        if data.count < 2 {
            PWEmptyState(
                icon: "waveform.path.ecg",
                title: "Building a battery history",
                message: "Samples appear here as the monitored phone syncs in the background."
            )
        } else {
            VStack(alignment: .leading, spacing: 10) {
                GeometryReader { geometry in
                    plot(data: data, size: geometry.size)
                }
                .frame(height: 138)

                HStack {
                    Text(PWFormatter.clockTime(data[0].date))
                    Spacer()
                    Text(PWFormatter.dayHeading(data[data.count - 1].date) + " · " + PWFormatter.clockTime(data[data.count - 1].date))
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.pwTertiary)

                HStack(spacing: 8) {
                    let low = Int((data.map(\.percent).min() ?? 0).rounded())
                    let high = Int((data.map(\.percent).max() ?? 0).rounded())
                    let now = Int((data[data.count - 1].percent).rounded())
                    sparkChip("Low \(low)%")
                    sparkChip("High \(high)%")
                    sparkChip("Latest \(now)%")
                }
                .padding(.top, 2)
            }
        }
    }

    private func sparkChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Color.pwSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.pwCardRaised)
            )
    }

    private func plot(data: [Point], size: CGSize) -> some View {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let insetX: CGFloat = 5
        let insetY: CGFloat = 8
        let start = data[0].date.timeIntervalSince1970
        let end = data[data.count - 1].date.timeIntervalSince1970
        let span = max(end - start, 1)

        let coords: [CGPoint] = data.map { point in
            let xRatio = (point.date.timeIntervalSince1970 - start) / span
            let x = insetX + CGFloat(xRatio) * (width - insetX * 2)
            let y = insetY + (1 - CGFloat(point.percent / 100)) * (height - insetY * 2)
            return CGPoint(x: x, y: y)
        }

        return ZStack {
            ForEach(0..<3, id: \.self) { index in
                Path { path in
                    let y = insetY + CGFloat(index) * (height - insetY * 2) / 2
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: width, y: y))
                }
                .stroke(Color.pwStroke, style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
            }

            Path { path in
                guard let first = coords.first, let last = coords.last else { return }
                path.move(to: CGPoint(x: first.x, y: height - 2))
                for coord in coords {
                    path.addLine(to: coord)
                }
                path.addLine(to: CGPoint(x: last.x, y: height - 2))
                path.closeSubpath()
            }
            .fill(Color.pwMint.opacity(0.1))

            Path { path in
                guard let first = coords.first else { return }
                path.move(to: first)
                for coord in coords.dropFirst() {
                    path.addLine(to: coord)
                }
            }
            .stroke(Color.pwMint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

            ForEach(Array(coords.enumerated()), id: \.offset) { _, coord in
                Circle()
                    .fill(Color.pwMint)
                    .frame(width: 6, height: 6)
                    .position(coord)
            }
        }
    }
}

// MARK: - Error banner

struct RefreshErrorBanner: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.pwAmber)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Color(hex: 0xFFE1B5))
                .lineLimit(2)
            Spacer(minLength: 6)
            Button("Retry") {
                onRetry()
            }
            .font(.system(size: 12.5, weight: .bold))
            .foregroundStyle(Color.pwMint)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.pwAmber.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.pwAmber.opacity(0.24), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

// MARK: - Compact info chip

struct PWInfoChip: View {
    let text: String
    var tint: Color = .pwSecondary

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.1))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(tint.opacity(0.22), lineWidth: 1)
            )
    }
}
