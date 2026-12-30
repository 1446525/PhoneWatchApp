//
//  BackgroundRefresh.swift
//  PhoneWatch
//

import Foundation
import BackgroundTasks

@MainActor
final class BackgroundRefresh {
    static let shared = BackgroundRefresh()

    private var isRegistered = false

    private var taskIdentifier: String {
        if let identifiers = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
           let first = identifiers.first,
           !first.isEmpty {
            return first
        }
        return "com.phonewatch.monitor.refresh"
    }

    /// Call from application(_:didFinishLaunchingWithOptions:) before launch completes.
    func register() {
        guard !isRegistered else { return }
        isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                await BackgroundRefresh.perform(refreshTask)
            }
        }
    }

    func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Background refresh is best effort; the system may decline a request.
            print("PhoneWatch background refresh could not be scheduled: \(error.localizedDescription)")
        }
    }

    private static func perform(_ task: BGAppRefreshTask) async {
        task.expirationHandler = {
            // The sync finishes quickly; if the system expires the task first, the next launch syncs again.
        }
        await AppModel.shared.monitor.performBackgroundRefresh()
        task.setTaskCompleted(success: true)
        BackgroundRefresh.shared.schedule()
    }
}
