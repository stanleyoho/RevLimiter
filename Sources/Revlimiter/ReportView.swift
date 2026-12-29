import SwiftUI
import UsageCore

struct ReportView: View {
    let model: AppModel
    let maxHeight: CGFloat
    let back: () -> Void
    @State private var contentHeight: CGFloat = 0
    @State private var report: ProblemReport?
    @State private var copied = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Report a problem").font(.headline)
                Spacer()
                Button("Back", action: back)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Open on GitHub fills in a new issue with this report. You can edit it before submitting it publicly.")
                        .font(.caption).foregroundStyle(.secondary)
                    if let report {
                        Text(verbatim: report.text)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                    } else {
                        ProgressView("Preparing report…")
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack { actions }
                        VStack(alignment: .leading) { actions }
                    }
                    .disabled(report == nil)
                    if failed {
                        Text("Could not open the browser. Please copy the report instead.")
                            .foregroundStyle(Color(hex: 0xE5484D)).font(.caption)
                    }
                    Text("You need a GitHub account to submit an issue.").font(.caption).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                .padding(.trailing, contentHeight > maxHeight - 60 ? 16 : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: max(0, maxHeight - 60))
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .task {
            let bundle = Bundle.main
            let version = model.runningVersion ?? "dev"
            let crashVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
            let crash = await CrashReport.read(directory: directory, bundle: bundle.bundleIdentifier ?? "", version: crashVersion)
            guard !Task.isCancelled else { return }
            let os = ProcessInfo.processInfo.operatingSystemVersion
            #if arch(arm64)
            let arch = "arm64"
            #else
            let arch = "x86_64"
            #endif
            report = ProblemReport(version: version, build: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "dev",
                                   system: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion), \(arch)",
                                   chinese: bundle.preferredLocalizations.first == "zh-Hant", now: Date(),
                                   claudeEnabled: model.settings.claudeUsageEnabled, states: model.store.states,
                                   errors: model.store.recentErrors, crash: crash)
        }
    }

    @ViewBuilder private var actions: some View {
        Button {
            guard let report else { return }
            NSPasteboard.general.clearContents()
            copied = NSPasteboard.general.setString(report.text, forType: .string)
        } label: {
            Text(copied ? "Copied" : "Copy")
        }
        Spacer()
        Button("Open on GitHub") {
            guard let report else { return }
            failed = !NSWorkspace.shared.open(report.url)
        }
        .buttonStyle(.borderedProminent)
    }
}
