import SwiftUI
import AVFoundation

/// Setup Assistant - a live readiness checklist shown on first launch (and from
/// the menu bar) covering everything VoiceFlow needs before dictation works:
/// microphone access, Accessibility permission, and a speech provider.
/// Status rows update live as permissions are granted in System Settings.
struct SetupAssistantView: View {
    @EnvironmentObject var appState: AppState
    @State private var apiKeyInput: String = ""
    @State private var didSaveKey: Bool = false

    private let refreshTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    static let shouldCloseNotification = Notification.Name("SetupAssistantShouldClose")

    private var isProviderReady: Bool {
        switch appState.dictationProvider {
        case .auto, .online:
            return !appState.apiKey.isEmpty
        case .deepgram:
            return !appState.deepgramApiKey.isEmpty
        case .offline:
            return appState.isSpeechGranted
        }
    }

    private var completedCount: Int {
        [appState.isMicrophoneGranted, appState.isAccessibilityGranted, isProviderReady]
            .filter { $0 }.count
    }

    private var allReady: Bool { completedCount == 3 }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            VStack(spacing: 12) {
                microphoneRow
                accessibilityRow
                providerRow
                if appState.isOffline {
                    offlineNote
                }
            }
            .padding(16)

            Divider()
            footer
        }
        .frame(width: 460)
        .onAppear(perform: refreshStatus)
        .onReceive(refreshTimer) { _ in refreshStatus() }
    }

    private func refreshStatus() {
        appState.checkMicrophonePermission()
        appState.recheckAccessibilityPermission()
        appState.checkSpeechPermission()
    }

    // MARK: - Header / Footer

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: allReady ? "checkmark.seal.fill" : "waveform")
                .font(.system(size: 30))
                .foregroundColor(allReady ? .green : .accentColor)
            Text(allReady ? "VoiceFlow is Ready" : "Set Up VoiceFlow")
                .font(.title2.weight(.semibold))
            Text(allReady
                 ? "Everything is configured. Switch the microphone On and start talking."
                 : "\(completedCount) of 3 steps complete")
                .font(.callout)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack {
            Text("Reopen anytime: menu bar → Setup Assistant")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Button(allReady ? "Done" : "Close") {
                NotificationCenter.default.post(name: Self.shouldCloseNotification, object: nil)
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Step Rows

    private var microphoneRow: some View {
        SetupStepRow(
            complete: appState.isMicrophoneGranted,
            icon: "mic.fill",
            title: "Microphone Access",
            detail: appState.isMicrophoneGranted
                ? "VoiceFlow can hear you."
                : "Required to capture your speech."
        ) {
            if !appState.isMicrophoneGranted {
                if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                    Button("Allow") { appState.requestMicrophonePermission() }
                } else {
                    Button("Open System Settings") {
                        openPrivacyPane("Privacy_Microphone")
                    }
                }
            }
        }
    }

    private var accessibilityRow: some View {
        SetupStepRow(
            complete: appState.isAccessibilityGranted,
            icon: "keyboard.fill",
            title: "Accessibility Permission",
            detail: appState.isAccessibilityGranted
                ? "VoiceFlow can type into other apps."
                : "Required to type dictated text into other apps."
        ) {
            if !appState.isAccessibilityGranted {
                Button("Grant Permission") {
                    appState.checkAccessibilityPermission(silent: false)
                }
            }
        }
    }

    @ViewBuilder
    private var providerRow: some View {
        switch appState.dictationProvider {
        case .auto, .online:
            SetupStepRow(
                complete: isProviderReady,
                icon: "key.fill",
                title: "AssemblyAI API Key",
                detail: isProviderReady
                    ? "Cloud transcription is configured."
                    : "Powers real-time cloud transcription. Free keys at assemblyai.com."
            ) {
                if isProviderReady {
                    Button("Change…") { openSettings() }
                }
            }
            if !isProviderReady {
                apiKeyEntryField
            }
        case .deepgram:
            SetupStepRow(
                complete: isProviderReady,
                icon: "key.fill",
                title: "Deepgram API Key",
                detail: isProviderReady
                    ? "Cloud transcription is configured."
                    : "Powers real-time cloud transcription."
            ) {
                if isProviderReady {
                    Button("Change…") { openSettings() }
                }
            }
            if !isProviderReady {
                apiKeyEntryField
            }
        case .offline:
            SetupStepRow(
                complete: isProviderReady,
                icon: "desktopcomputer",
                title: "Speech Recognition Permission",
                detail: isProviderReady
                    ? "On-device Mac Speech is ready."
                    : "Required for offline dictation with Mac Speech."
            ) {
                if !isProviderReady {
                    Button("Allow") { appState.requestSpeechPermission() }
                }
            }
        }
    }

    private var apiKeyEntryField: some View {
        HStack(spacing: 8) {
            SecureField("Paste your API key", text: $apiKeyInput)
                .textFieldStyle(.roundedBorder)
            Button("Save") {
                let key = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty else { return }
                if appState.dictationProvider == .deepgram {
                    appState.saveDeepgramApiKey(key)
                } else {
                    appState.saveAPIKey(key)
                }
                apiKeyInput = ""
                didSaveKey = true
            }
            .disabled(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.leading, 38)
    }

    private var offlineNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
                .foregroundColor(.orange)
            Text("Network is offline — dictation will use Mac Speech until you're back online.")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(10)
        .background(Color.orange.opacity(0.1))
        .cornerRadius(8)
    }

    // MARK: - Helpers

    private func openSettings() {
        NotificationCenter.default.post(name: Notification.Name("openSettings"), object: nil)
    }

    private func openPrivacyPane(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// One checklist row: status icon, title/detail, and a trailing action.
private struct SetupStepRow<Actions: View>: View {
    let complete: Bool
    let icon: String
    let title: String
    let detail: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                Circle()
                    .fill(complete ? Color.green.opacity(0.15) : Color.secondary.opacity(0.1))
                    .frame(width: 28, height: 28)
                Image(systemName: complete ? "checkmark" : icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(complete ? .green : .secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            actions()
        }
    }
}
