//
//  SampleData.swift
//  PhoneWatch
//

import Foundation

enum SampleData {
    static var payload: ViewerPayload {
        let now = Date()
        let calendar = Calendar.current
        let deviceName = "Sam's iPhone"

        let visitSeeds: [(domain: String, url: String, title: String, minutesAgo: Int)] = [
            ("github.com", "https://github.com/trending", "Trending repositories on GitHub", 6),
            ("news.ycombinator.com", "https://news.ycombinator.com/", "Hacker News", 19),
            ("wikipedia.org", "https://en.wikipedia.org/wiki/Photosynthesis", "Photosynthesis - Wikipedia", 42),
            ("apple.com", "https://www.apple.com/iphone/", "iPhone - Apple", 78),
            ("youtube.com", "https://www.youtube.com/watch?v=dQw4w9WgXcQ", "How screen time affects sleep - YouTube", 126),
            ("nytimes.com", "https://www.nytimes.com/section/technology", "Technology - The New York Times", 310),
            ("reddit.com", "https://www.reddit.com/r/iosprogramming/", "iOS Programming - Reddit", 640),
            ("stackoverflow.com", "https://stackoverflow.com/questions/tagged/swiftui", "SwiftUI questions - Stack Overflow", 1510),
            ("spotify.com", "https://open.spotify.com/", "Spotify - Web Player", 1760),
            ("maps.google.com", "https://maps.google.com/", "Google Maps", 2920)
        ]

        let browsing: [BrowsingVisit] = visitSeeds.map { seed in
            BrowsingVisit(
                domain: seed.domain,
                url: seed.url,
                title: seed.title,
                visitedAt: now.addingTimeInterval(-Double(seed.minutesAgo * 60))
            )
        }

        // Build seven days of tracked screen time. Today's total matches the sessions below.
        let todayTracked: Double = 8040
        let pastDaySeconds: [Double] = [5760, 7320, 6900, 9480, 6120, 3960]
        var daily: [DailyUsage] = []
        for offset in (0..<7).reversed() {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now)) ?? now
            let seconds: Double
            if offset == 0 {
                seconds = todayTracked
            } else {
                seconds = pastDaySeconds[min(offset - 1, pastDaySeconds.count - 1)]
            }
            daily.append(DailyUsage(date: PWFormatter.dayKey(from: day), seconds: seconds))
        }

        let today = calendar.startOfDay(for: now)
        let sessionSeeds: [(startOffset: TimeInterval, duration: TimeInterval)] = [
            (8 * 3600 + 12 * 60, 1320),
            (10 * 3600 + 5 * 60, 2460),
            (13 * 3600 + 40 * 60, 1080),
            (16 * 3600 + 15 * 60, 1980),
            (19 * 3600 + 2 * 60, 1200)
        ]
        let sessions: [ActivitySession] = sessionSeeds.compactMap { seed in
            guard let start = calendar.date(byAdding: .second, value: Int(seed.startOffset), to: today) else { return nil }
            return ActivitySession(start: start, end: start.addingTimeInterval(seed.duration), seconds: seed.duration)
        }

        let heartbeatLevels: [Double] = [0.96, 0.95, 0.94, 0.92, 0.90, 0.89, 0.86, 0.84, 0.82, 0.80, 0.78, 0.77, 0.74, 0.72]
        let heartbeats: [Heartbeat] = heartbeatLevels.enumerated().map { index, level in
            Heartbeat(
                timestamp: now.addingTimeInterval(-Double(heartbeatLevels.count - index) * 3000),
                batteryLevel: level,
                isCharging: false
            )
        }

        let device = RemoteDevice(
            id: "demo",
            name: deviceName,
            model: "iPhone 16 Pro",
            platform: "iOS",
            appVersion: "1.0",
            createdAt: now.addingTimeInterval(-60 * 60 * 24 * 30),
            lastSeenAt: now.addingTimeInterval(-90)
        )

        let snapshot = Snapshot(
            capturedAt: now.addingTimeInterval(-90),
            device: DeviceMetrics(
                name: deviceName,
                model: "iPhone 16 Pro",
                systemName: "iOS",
                systemVersion: "26.1",
                storageTotalBytes: 256_000_000_000,
                storageFreeBytes: 118_400_000_000,
                lowPowerMode: false,
                thermalState: "nominal",
                timeZone: "America/Los_Angeles",
                locale: "en_US"
            ),
            battery: BatteryInfo(level: 0.72, state: "unplugged", isLowPowerMode: false),
            network: NetworkInfo(interface: "wifi", isConnected: true, isExpensive: false, isConstrained: false),
            screenTime: ScreenTimeData(todaySeconds: todayTracked, daily: daily, sessions: sessions),
            browsing: browsing,
            location: LocationInfo(
                latitude: 37.7749,
                longitude: -122.4194,
                accuracy: 18,
                altitude: 16,
                placeName: "San Francisco, CA",
                updatedAt: now.addingTimeInterval(-180)
            ),
            heartbeats: heartbeats
        )

        return ViewerPayload(device: device, snapshot: snapshot)
    }
}
