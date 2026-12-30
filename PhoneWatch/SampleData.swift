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

        let sandboxMessages: [SandboxMessage] = [
            SandboxMessage(
                id: "demo-msg-1",
                sender: "+1 (415) 555-0134",
                conversation: "+1 (415) 555-0134",
                text: "Are you still coming to dinner on Friday?",
                service: "iMessage",
                isFromMe: false,
                sentAt: now.addingTimeInterval(-38 * 60)
            ),
            SandboxMessage(
                id: "demo-msg-2",
                sender: "",
                conversation: "+1 (415) 555-0134",
                text: "Yes! I'll be there around 7.",
                service: "iMessage",
                isFromMe: true,
                sentAt: now.addingTimeInterval(-30 * 60)
            ),
            SandboxMessage(
                id: "demo-msg-3",
                sender: "+1 (415) 555-0177",
                conversation: "+1 (415) 555-0177",
                text: "Can you send me the photos from the weekend?",
                service: "SMS",
                isFromMe: false,
                sentAt: now.addingTimeInterval(-26 * 60 * 60)
            ),
            SandboxMessage(
                id: "demo-msg-4",
                sender: "",
                conversation: "+1 (415) 555-0177",
                text: "Sure, I'll share them tonight.",
                service: "SMS",
                isFromMe: true,
                sentAt: now.addingTimeInterval(-25 * 60 * 60)
            ),
            SandboxMessage(
                id: "demo-msg-5",
                sender: "+1 (415) 555-0199",
                conversation: "Oakridge School",
                text: "Reminder: the permission slip is due Monday.",
                service: "SMS",
                isFromMe: false,
                sentAt: now.addingTimeInterval(-52 * 60 * 60)
            )
        ]

        let sandboxFiles: [SandboxFile] = [
            SandboxFile(
                id: "demo-file-1",
                appName: "Files",
                bundleID: "com.apple.DocumentsApp",
                fileName: "Soccer schedule.pdf",
                relativePath: "Documents/Soccer schedule.pdf",
                sizeBytes: 1_240_000,
                modifiedAt: now.addingTimeInterval(-2 * 60 * 60)
            ),
            SandboxFile(
                id: "demo-file-2",
                appName: "Numbers",
                bundleID: "com.apple.iWork.Numbers",
                fileName: "Budget 2026.numbers",
                relativePath: "Documents/Budget 2026.numbers",
                sizeBytes: 482_000,
                modifiedAt: now.addingTimeInterval(-24 * 60 * 60)
            ),
            SandboxFile(
                id: "demo-file-3",
                appName: "Notes",
                bundleID: "com.apple.mobilenotes",
                fileName: "Trip notes.md",
                relativePath: "Documents/Trip notes.md",
                sizeBytes: 4_100,
                modifiedAt: now.addingTimeInterval(-72 * 60 * 60)
            ),
            SandboxFile(
                id: "demo-file-4",
                appName: "Files",
                bundleID: "com.apple.DocumentsApp",
                fileName: "Resume.pdf",
                relativePath: "Documents/Resume.pdf",
                sizeBytes: 214_000,
                modifiedAt: now.addingTimeInterval(-5 * 24 * 60 * 60)
            )
        ]

        let sandboxBrowser: [SandboxBrowserVisit] = [
            SandboxBrowserVisit(
                id: "demo-browser-1",
                browser: "Safari",
                domain: "apple.com",
                url: "https://www.apple.com/iphone/",
                title: "iPhone - Apple",
                visitedAt: now.addingTimeInterval(-22 * 60)
            ),
            SandboxBrowserVisit(
                id: "demo-browser-2",
                browser: "Safari",
                domain: "wikipedia.org",
                url: "https://en.wikipedia.org/wiki/Photosynthesis",
                title: "Photosynthesis - Wikipedia",
                visitedAt: now.addingTimeInterval(-95 * 60)
            ),
            SandboxBrowserVisit(
                id: "demo-browser-3",
                browser: "Chrome",
                domain: "github.com",
                url: "https://github.com/trending",
                title: "Trending repositories on GitHub",
                visitedAt: now.addingTimeInterval(-6 * 60 * 60)
            ),
            SandboxBrowserVisit(
                id: "demo-browser-4",
                browser: "Safari",
                domain: "weather.com",
                url: "https://weather.com/",
                title: "Weather forecast",
                visitedAt: now.addingTimeInterval(-26 * 60 * 60)
            )
        ]

        let sandboxApps: [SandboxApp] = [
            SandboxApp(id: "demo-app-1", name: "Photos", bundleID: "com.apple.mobileslideshow", sizeBytes: 1_480_000_000, fileCount: 214, modifiedAt: now.addingTimeInterval(-3600)),
            SandboxApp(id: "demo-app-2", name: "Safari", bundleID: "com.apple.mobilesafari", sizeBytes: 42_000_000, fileCount: 96, modifiedAt: now.addingTimeInterval(-600)),
            SandboxApp(id: "demo-app-3", name: "Messages", bundleID: "com.apple.MobileSMS", sizeBytes: 18_500_000, fileCount: 31, modifiedAt: now.addingTimeInterval(-120)),
            SandboxApp(id: "demo-app-4", name: "WhatsApp", bundleID: "net.whatsapp.WhatsApp", sizeBytes: 9_800_000, fileCount: 52, modifiedAt: now.addingTimeInterval(-900)),
            SandboxApp(id: "demo-app-5", name: "Notes", bundleID: "com.apple.mobilenotes", sizeBytes: 1_900_000, fileCount: 12, modifiedAt: now.addingTimeInterval(-7200))
        ]

        let sandboxExtras = SandboxExtras(
            calls: [
                SandboxCall(id: "demo-call-1", number: "+1 (415) 555-0177", durationSeconds: 252, date: now.addingTimeInterval(-55 * 60), outgoing: false, missed: false),
                SandboxCall(id: "demo-call-2", number: "+1 (415) 555-0134", durationSeconds: 0, date: now.addingTimeInterval(-3 * 60 * 60), outgoing: false, missed: true),
                SandboxCall(id: "demo-call-3", number: "+1 (415) 555-0199", durationSeconds: 71, date: now.addingTimeInterval(-21 * 60 * 60), outgoing: true, missed: false)
            ],
            events: [
                SandboxCalendarEvent(id: "demo-event-1", title: "Dentist appointment", start: now.addingTimeInterval(20 * 60 * 60), end: now.addingTimeInterval(21 * 60 * 60), allDay: false, location: "Market Street Dental"),
                SandboxCalendarEvent(id: "demo-event-2", title: "Soccer practice", start: now.addingTimeInterval(2 * 24 * 60 * 60), end: now.addingTimeInterval(2 * 24 * 60 * 60 + 5400), allDay: false, location: "Oakridge Park")
            ],
            notes: [
                SandboxNote(id: "demo-note-1", title: "Weekend plans", modifiedAt: now.addingTimeInterval(-2 * 60 * 60)),
                SandboxNote(id: "demo-note-2", title: "Grocery list", modifiedAt: now.addingTimeInterval(-20 * 60 * 60))
            ],
            reminders: [
                SandboxReminder(id: "demo-reminder-1", title: "Return library books", dueDate: now.addingTimeInterval(2 * 24 * 60 * 60)),
                SandboxReminder(id: "demo-reminder-2", title: "Call the dentist", dueDate: nil)
            ],
            contacts: ["Maya Chen", "Mom", "Oakridge School", "Dr. Patel", "Alex Rivera"],
            contactCount: 5,
            wifiNetworks: ["Home Wi-Fi", "Oakridge-Guest", "Coffee House"],
            alarms: ["7:00 AM · Wake up", "6:30 AM"]
        )

        let sandbox = SandboxData(
            status: "ok",
            message: nil,
            scannedAt: now.addingTimeInterval(-90),
            containersTotal: 118,
            containersReached: 112,
            messages: sandboxMessages,
            files: sandboxFiles,
            browser: sandboxBrowser,
            apps: sandboxApps,
            extras: sandboxExtras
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
            network: NetworkInfo(
                interface: "wifi",
                isConnected: true,
                isExpensive: false,
                isConstrained: false,
                wifiSSID: "Home Wi-Fi"
            ),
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
            heartbeats: heartbeats,
            bluetooth: BluetoothInfo(
                state: "poweredOn",
                authorization: "allowed",
                devices: [
                    BluetoothPeripheral(identifier: "demo-airpods", name: "AirPods Pro", rssi: -48, isConnectable: true),
                    BluetoothPeripheral(identifier: "demo-watch", name: "Apple Watch", rssi: -61, isConnectable: true),
                    BluetoothPeripheral(identifier: "demo-speaker", name: "Living Room Speaker", rssi: -74, isConnectable: false)
                ],
                scannedAt: now.addingTimeInterval(-240)
            ),
            motion: MotionInfo(
                steps: 6420,
                distanceMeters: 4820,
                floorsAscended: 8,
                floorsDescended: 7,
                currentActivity: "walking",
                activityBreakdown: [
                    ActivityBreakdownItem(type: "stationary", minutes: 184),
                    ActivityBreakdownItem(type: "walking", minutes: 52),
                    ActivityBreakdownItem(type: "automotive", minutes: 26),
                    ActivityBreakdownItem(type: "running", minutes: 11)
                ],
                authorization: "authorized",
                available: true,
                updatedAt: now.addingTimeInterval(-240)
            ),
            sandbox: sandbox
        )

        return ViewerPayload(device: device, snapshot: snapshot)
    }
}
