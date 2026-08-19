import Foundation
import SwiftUI
import SwitcherAccessibility
import SwitcherCore

@MainActor
final class SettingsViewModel: ObservableObject {
    enum HotkeySlot: String, CaseIterable, Identifiable {
        case cycleLayout
        case convertText
        case changeSelectionCase
        var id: String { rawValue }
    }

    @Published var launchAtLogin: Bool
    @Published var accessibilityGranted: Bool
    @Published var inputMonitoringGranted: Bool
    @Published var eventTapActive: Bool
    @Published var layoutNames: [String]
    @Published var hotkeys: HotkeySettings
    @Published var recordingSlot: HotkeySlot?
    @Published var errorMessage: String?

    private let settingsStore: SettingsStore
    private let commandCenter: CommandCenter?
    private let onSettingsChanged: (AppSettings) -> Void
    private let layoutOrder: [String]
    private var recorder = HotkeyRecorder()
    private var deactivateObserver: NSObjectProtocol?

    init(
        settingsStore: SettingsStore,
        commandCenter: CommandCenter?,
        onSettingsChanged: @escaping (AppSettings) -> Void
    ) {
        self.settingsStore = settingsStore
        self.commandCenter = commandCenter
        self.onSettingsChanged = onSettingsChanged

        let settings = settingsStore.load()
        self.launchAtLogin = LaunchAtLogin.isEnabled
        self.layoutOrder = settings.layoutOrder
        self.hotkeys = settings.hotkeys

        let diagnostics = commandCenter?.diagnostics
        self.inputMonitoringGranted = diagnostics?.inputMonitoringGranted ?? InputMonitoring.isGranted
        self.accessibilityGranted = diagnostics?.accessibilityGranted ?? AccessibilityPermission.isTrusted
        self.eventTapActive = diagnostics?.eventTapActive ?? false
        self.layoutNames = diagnostics?.layoutNames ?? []
    }

    func toggleLaunchAtLogin() {
        do {
            try LaunchAtLogin.setEnabled(!launchAtLogin)
            launchAtLogin = LaunchAtLogin.isEnabled
        } catch {
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }

    func refreshDiagnostics() {
        guard let diagnostics = commandCenter?.diagnostics else { return }
        inputMonitoringGranted = diagnostics.inputMonitoringGranted
        accessibilityGranted = diagnostics.accessibilityGranted
        eventTapActive = diagnostics.eventTapActive
        layoutNames = diagnostics.layoutNames
    }

    func enableInputMonitoring() {
        InputMonitoring.request()
        InputMonitoring.openSystemSettings()
        refreshDiagnostics()
    }

    func enableAccessibility() {
        AccessibilityPermission.request()
        AccessibilityPermission.openSystemSettings()
        refreshDiagnostics()
    }

    func hotkey(for slot: HotkeySlot) -> Hotkey {
        switch slot {
        case .cycleLayout: hotkeys.cycleLayout
        case .convertText: hotkeys.convertText
        case .changeSelectionCase: hotkeys.changeSelectionCase
        }
    }

    func label(for slot: HotkeySlot) -> String {
        switch slot {
        case .cycleLayout:
            String(localized: "settings.hotkey.cycleLayout", defaultValue: "Switch layout")
        case .convertText:
            String(localized: "settings.hotkey.convertText", defaultValue: "Convert text")
        case .changeSelectionCase:
            String(localized: "settings.hotkey.changeCase", defaultValue: "Change case")
        }
    }

    // MARK: - Recording

    /// Recording consumes events from the existing global event tap (which
    /// reliably reports flags-changed events), not from a local NSEvent monitor.
    func beginRecording(_ slot: HotkeySlot) {
        cancelRecording()
        recorder = HotkeyRecorder()
        recordingSlot = slot
        errorMessage = nil

        commandCenter?.setRecordingHandler { [weak self] event in
            self?.handleRecordingEvent(event)
        }

        // If the user clicks away from Settings, stop recording so we don't
        // capture their typing in another app.
        deactivateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.cancelRecording()
            }
        }
    }

    func cancelRecording() {
        commandCenter?.setRecordingHandler(nil)
        if let deactivateObserver {
            NotificationCenter.default.removeObserver(deactivateObserver)
            self.deactivateObserver = nil
        }
        recordingSlot = nil
    }

    private func handleRecordingEvent(_ event: KeyEvent) {
        guard let slot = recordingSlot else { return }

        // Escape with no modifiers cancels the recording.
        if event.kind == .keyDown, event.keyCode == PhysicalKeyCode(rawValue: 53), event.modifiers.isEmpty {
            cancelRecording()
            return
        }

        guard let hotkey = recorder.process(event) else { return }
        apply(hotkey, to: slot)
        cancelRecording()
    }

    private func apply(_ hotkey: Hotkey, to slot: HotkeySlot) {
        var newHotkeys = hotkeys
        switch slot {
        case .cycleLayout: newHotkeys.cycleLayout = hotkey
        case .convertText: newHotkeys.convertText = hotkey
        case .changeSelectionCase: newHotkeys.changeSelectionCase = hotkey
        }

        let newSettings = AppSettings(layoutOrder: layoutOrder, hotkeys: newHotkeys)
        do {
            try settingsStore.save(newSettings)
            hotkeys = newHotkeys
            errorMessage = nil
            onSettingsChanged(newSettings)
        } catch AppSettings.ValidationError.duplicateHotkey {
            errorMessage = String(localized: "settings.hotkeyConflict", defaultValue: "This hotkey is already in use.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsViewModel

    var body: some View {
        TabView {
            settingsTab
                .tabItem {
                    Label(String(localized: "settings.tab.settings", defaultValue: "Settings"), systemImage: "gearshape")
                }
            diagnosticsTab
                .tabItem {
                    Label(String(localized: "settings.tab.diagnostics", defaultValue: "Diagnostics"), systemImage: "stethoscope")
                }
        }
        .frame(width: 500, height: 440)
        .padding(.top, 8)
        .onAppear { model.refreshDiagnostics() }
        .onDisappear { model.cancelRecording() }
    }

    private var settingsTab: some View {
        Form {
            Section(String(localized: "settings.hotkeys", defaultValue: "Hotkeys")) {
                ForEach(SettingsViewModel.HotkeySlot.allCases) { slot in
                    hotkeyRow(slot)
                }
                if let message = model.errorMessage {
                    Text(message)
                        .foregroundStyle(.red)
                        .font(.callout)
                }
            }

            Section(String(localized: "settings.startup", defaultValue: "Startup")) {
                Toggle(String(localized: "settings.launchAtLogin", defaultValue: "Launch at login"), isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { _ in model.toggleLaunchAtLogin() }
                ))
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }

    private var diagnosticsTab: some View {
        Form {
            Section(String(localized: "diag.about", defaultValue: "About")) {
                infoRow(String(localized: "diag.version", defaultValue: "Version"), value: BuildInfo.version)
                infoRow(String(localized: "diag.buildDate", defaultValue: "Build date"), value: BuildInfo.buildDate)
            }

            Section(String(localized: "settings.permissions", defaultValue: "Permissions")) {
                grantedRow(
                    String(localized: "diag.inputMonitoring", defaultValue: "Input Monitoring"),
                    granted: model.inputMonitoringGranted,
                    enable: model.inputMonitoringGranted ? nil : { model.enableInputMonitoring() }
                )
                grantedRow(
                    String(localized: "diag.accessibility", defaultValue: "Accessibility"),
                    granted: model.accessibilityGranted,
                    enable: model.accessibilityGranted ? nil : { model.enableAccessibility() }
                )
                activeRow(
                    String(localized: "diag.eventTap", defaultValue: "Hotkeys"),
                    active: model.eventTapActive
                )
            }

            Section(String(localized: "settings.keyboardLayouts", defaultValue: "Keyboard Layouts")) {
                if model.layoutNames.isEmpty {
                    Text(String(localized: "settings.noLayouts", defaultValue: "No layouts enabled in System Settings."))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.layoutNames, id: \.self) { name in
                        Text(name)
                    }
                }
            }

            Section {
                Button(String(localized: "settings.refresh", defaultValue: "Refresh")) {
                    model.refreshDiagnostics()
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }

    private func grantedRow(_ title: String, granted: Bool, enable: (() -> Void)?) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(granted
                ? String(localized: "diag.granted", defaultValue: "granted")
                : String(localized: "diag.required", defaultValue: "required"))
                .foregroundStyle(granted ? .green : .secondary)
            if let enable {
                Button(String(localized: "onboarding.enable", defaultValue: "Enable"), action: enable)
            }
        }
    }

    private func infoRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }

    private func activeRow(_ title: String, active: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(active
                ? String(localized: "diag.active", defaultValue: "active")
                : String(localized: "diag.inactive", defaultValue: "inactive"))
                .foregroundStyle(active ? .green : .secondary)
        }
    }

    private func hotkeyRow(_ slot: SettingsViewModel.HotkeySlot) -> some View {
        let isRecording = model.recordingSlot == slot
        let anyRecording = model.recordingSlot != nil

        return HStack {
            Text(model.label(for: slot))
            Spacer()
            if isRecording {
                Text(String(localized: "settings.recording", defaultValue: "Hold 2+ modifiers or tap twice · Esc cancels"))
                    .foregroundStyle(.blue)
                    .font(.callout)
            } else {
                Text(model.hotkey(for: slot).displayString)
                    .monospaced()
                    .foregroundStyle(.secondary)
            }
            Button(isRecording
                   ? String(localized: "settings.cancel", defaultValue: "Cancel")
                   : String(localized: "settings.record", defaultValue: "Record")) {
                if isRecording {
                    model.cancelRecording()
                } else {
                    model.beginRecording(slot)
                }
            }
            .disabled(anyRecording && !isRecording)
        }
    }
}

/// Version and build timestamp shown in the Diagnostics tab so the user can
/// confirm that the installed copy is the freshly built one.
enum BuildInfo {
    static var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(short) (\(build))"
    }

    static var buildDate: String {
        guard let path = Bundle.main.executablePath,
              let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let date = attributes[.modificationDate] as? Date else {
            return "—"
        }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter.string(from: date)
    }
}
