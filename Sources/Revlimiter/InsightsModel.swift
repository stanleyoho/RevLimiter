import os
import AppKit
import Foundation
import Observation
import SwiftUI
import UsageCore

enum InsightsTab: CaseIterable, Hashable {
    case usage, calendar, insights, fun

    var title: String {
        switch self {
        case .usage: L("Usage")
        case .calendar: L("Calendar")
        case .insights: L("Insights")
        case .fun: L("Fun stats")
        }
    }
}

/// Holds the latest scan in memory only. Scans run while the Insights window is open and the switch is on.
@MainActor @Observable
final class InsightsModel {
    private enum Update: Sendable {
        case progress(InsightsSource, Int, Int)
        case report(InsightsSource, InsightsReport)
    }

    private(set) var progress: (source: InsightsSource, completed: Int, total: Int)?
    private(set) var reports: [InsightsSource: InsightsReport] = [:]
    @ObservationIgnored private var cache = InsightsCache()
    var source: InsightsSource = .claude
    var tab: InsightsTab = .usage

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var windowOpen = false
    @ObservationIgnored static let refreshInterval: Duration = .seconds(5 * 60)

    init(settings: AppSettings) { self.settings = settings }


    func windowDidOpen() {
        windowOpen = true
        startIfNeeded()
    }

    func windowDidClose() {
        windowOpen = false
        stop()
    }

    /// Called when the Settings switch or the opt-in button changes.
    func enabledChanged() {
        if settings.insightsEnabled {
            startIfNeeded()
        } else {
            stop()
            reports = [:]
            cache = InsightsCache()
        }
    }

    private func startIfNeeded() {
        guard windowOpen, settings.insightsEnabled, task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.settings.insightsEnabled else { return }
                let cancelled = OSAllocatedUnfairLock(initialState: false)
                let (updates, continuation) = AsyncStream<Update>.makeStream()
                let cache = self.cache
                let work = Task.detached(priority: .utility) {
                    defer { continuation.finish() }
                    return InsightsScanner().scan(enabled: true, workers: 4, cache: cache, onProgress: {
                        continuation.yield(.progress($0, $1, $2))
                    }, onReport: {
                        continuation.yield(.report($0, $1))
                    }, isCancelled: { cancelled.withLock { $0 } })
                }
                await withTaskCancellationHandler {
                    for await update in updates {
                        guard !Task.isCancelled, self.settings.insightsEnabled else { break }
                        switch update {
                        case let .progress(source, completed, total):
                            self.progress = (source, completed, total)
                        case let .report(source, report):
                            self.progress = nil
                            self.reports[source] = report
                        }
                    }
                } onCancel: {
                    cancelled.withLock { $0 = true }
                    work.cancel()
                }
                _ = await work.value
                guard !Task.isCancelled, self.settings.insightsEnabled else { return }
                try? await Task.sleep(for: Self.refreshInterval)
            }
        }
    }

    private func stop() {
        progress = nil
        task?.cancel()
        task = nil
    }
}

/// One reusable "Insights" window.
@MainActor
final class InsightsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(model: AppModel) {
        if let window {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
            return
        }
        let controller = NSHostingController(rootView: InsightsView(model: model))
        let window = NSWindow(contentViewController: controller)
        window.title = L("Insights")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 680, height: 760))
        window.minSize = NSSize(width: 560, height: 520)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        model.insights.windowDidOpen()
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private var insights: InsightsModel?

    func attach(_ insights: InsightsModel) { self.insights = insights }

    func windowWillClose(_ notification: Notification) {
        window = nil
        insights?.windowDidClose()
    }
}
