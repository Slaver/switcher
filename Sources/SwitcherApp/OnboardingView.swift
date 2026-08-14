import SwiftUI
import SwitcherAccessibility

/// First-run privacy onboarding. Switcher needs two separate permissions:
/// Input Monitoring (so the global hotkeys receive key events) and Accessibility
/// (so text can be replaced in the focused app). Both are user-granted in System
/// Settings and are re-checked live while this window is open.
@MainActor
final class OnboardingViewModel: ObservableObject {
    @Published var inputMonitoringGranted: Bool
    @Published var accessibilityGranted: Bool

    init() {
        self.inputMonitoringGranted = InputMonitoring.isGranted
        self.accessibilityGranted = AccessibilityPermission.isTrusted
    }

    func refresh() {
        inputMonitoringGranted = InputMonitoring.isGranted
        accessibilityGranted = AccessibilityPermission.isTrusted
    }

    func requestInputMonitoring() {
        InputMonitoring.request()
        InputMonitoring.openSystemSettings()
    }

    func requestAccessibility() {
        AccessibilityPermission.request()
    }
}

struct OnboardingView: View {
    @ObservedObject var model: OnboardingViewModel
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(String(localized: "onboarding.title", defaultValue: "Welcome to Switcher"))
                    .font(.title2.bold())
                Text(String(localized: "onboarding.subtitle", defaultValue: "Two permissions are needed for Switcher to do its job. You can change them at any time in System Settings."))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            permissionRow(
                title: String(localized: "diag.inputMonitoring", defaultValue: "Input Monitoring"),
                detail: String(localized: "onboarding.inputMonitoringDetail", defaultValue: "Lets the global hotkeys listen for key presses. Without it, keyboard shortcuts will not fire."),
                granted: model.inputMonitoringGranted
            ) {
                model.requestInputMonitoring()
            }

            permissionRow(
                title: String(localized: "diag.accessibility", defaultValue: "Accessibility"),
                detail: String(localized: "onboarding.accessibilityDetail", defaultValue: "Lets Switcher replace the text you just typed or selected in the frontmost app."),
                granted: model.accessibilityGranted
            ) {
                model.requestAccessibility()
            }

            HStack {
                Button(String(localized: "onboarding.refresh", defaultValue: "Refresh Status")) { model.refresh() }
                Spacer()
                Button(String(localized: "onboarding.done", defaultValue: "Done")) { onDone() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .padding(24)
        .frame(width: 460)
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification),
            perform: { _ in model.refresh() }
        )
    }

    private func permissionRow(
        title: String,
        detail: String,
        granted: Bool,
        request: @escaping () -> Void
    ) -> some View {
        let status = granted
            ? String(localized: "diag.granted", defaultValue: "granted")
            : String(localized: "diag.required", defaultValue: "required")

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(granted ? .green : .secondary)
                .font(.title3)
                .accessibilityLabel("\(title): \(status)")

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if !granted {
                Button(String(localized: "onboarding.enable", defaultValue: "Enable"), action: request)
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}
