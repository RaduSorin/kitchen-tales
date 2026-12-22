import AVFoundation
import SwiftUI

/// Records the parent reading a book: AAC in an .m4a file, with the sound level for the wave.
/// Keeps recording with the screen off (iOS shows the red recording pill).
@MainActor @Observable
final class StoryRecorder {
    enum State: Equatable { case idle, recording, paused, denied, failed }

    private(set) var state: State = .idle
    private(set) var elapsed: Double = 0
    /// The last levels, 0...1, newest last.
    private(set) var levels: [Double] = Array(repeating: 0.05, count: 44)

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var interruptions: NSObjectProtocol?
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("recording-\(UUID().uuidString).m4a")

    var hasAudio: Bool { elapsed >= 1 }

    func start() async {
        guard await AVAudioApplication.requestRecordPermission() else { state = .denied; return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let recorder = try AVAudioRecorder(url: file, settings: settings)
            recorder.isMeteringEnabled = true
            guard recorder.record() else { state = .failed; return }
            self.recorder = recorder
            state = .recording
            startTimer()
            watchInterruptions()
            // The parent reads from a book: keep the screen (and the wave) on while recording.
            UIApplication.shared.isIdleTimerDisabled = true
        } catch {
            state = .failed
        }
    }

    func togglePause() {
        guard let recorder else { return }
        if state == .recording {
            recorder.pause()
            state = .paused
        } else if state == .paused {
            recorder.record()
            state = .recording
        }
        Haptics.tap()
    }

    /// Stops and returns the file (nil when nothing was said).
    func finish() -> URL? {
        guard let recorder else { return nil }
        elapsed = recorder.currentTime > 0 ? recorder.currentTime : elapsed
        recorder.stop()
        stopTimer()
        state = .idle
        endSession()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio, options: [])
        return hasAudio ? file : nil
    }

    func discard() {
        recorder?.stop()
        recorder = nil
        stopTimer()
        try? FileManager.default.removeItem(at: file)
        state = .idle
        endSession()
    }

    /// A phone call, FaceTime or an alarm pauses the recorder: show it as paused so the parent
    /// sees it and taps to go on in the same file (nothing is lost).
    private func watchInterruptions() {
        if let interruptions { NotificationCenter.default.removeObserver(interruptions) }
        interruptions = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                                               object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            let began = StoryRecorder.interruptionBegan(note.userInfo)
            MainActor.assumeIsolated { self?.interrupted(began: began) }
        }
    }

    private func interrupted(began: Bool) {
        guard began, state == .recording, let recorder else { return }
        recorder.pause()
        elapsed = recorder.currentTime
        state = .paused
        Haptics.tap()
    }

    nonisolated static func interruptionBegan(_ info: [AnyHashable: Any]?) -> Bool {
        guard let raw = info?[AVAudioSessionInterruptionTypeKey] as? UInt else { return false }
        return AVAudioSession.InterruptionType(rawValue: raw) == .began
    }

    private func endSession() {
        if let interruptions { NotificationCenter.default.removeObserver(interruptions) }
        interruptions = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let recorder, state == .recording else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        // -50 dB (quiet room) ... 0 dB (loud), eased so speech fills the wave.
        let db = Double(recorder.averagePower(forChannel: 0))
        let level = max(0.04, min(1, pow(10, db / 40)))
        levels.removeFirst()
        levels.append(level)
    }
}

struct RecordStoryView: View {
    let onClose: () -> Void
    let onReady: (URL, Double) -> Void
    @State private var recorder = StoryRecorder()
    @State private var confirmLeave = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        ScrollView {
            if recorder.state == .recording || recorder.state == .paused || recorder.hasAudio {
                recording
            } else {
                idle
            }
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .storyPaper()
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CloseButton(symbol: "chevron.left") { if recorder.hasAudio { confirmLeave = true } else { recorder.discard(); onClose() } }
            }
        }
        .confirmationDialog("Pleci fără să salvezi?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Pleacă și renunță", role: .destructive) { recorder.discard(); onClose() }
            Button("Rămân să o salvez", role: .cancel) {}
        } message: {
            Text("Înregistrarea ta nu e salvată încă. Dacă pleci acum, se pierde.")
        }
        .interactiveDismissDisabled(recorder.hasAudio)
    }

    /// Before the first word, like the web: the question, three tips, a quiet 0:00 and the gold mic.
    private var idle: some View {
        VStack(alignment: .leading, spacing: 22) {
            StoryQuestion(kicker: "Citește tu", title: "Ia cartea și citește cu glas tare", text: nil)
            VStack(alignment: .leading, spacing: 14) {
                tip("mic", "Ține telefonul la o palmă de gură")
                tip("pause", "Poți face pauză oricând și continui")
                tip("text.alignleft", "Titlul și coperta le alegi la final")
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(FamilyPalette.stories.surface))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(FamilyPalette.stories.ink.opacity(0.15)))
            Spacer(minLength: 12)
            VStack(spacing: 14) {
                Text(clockTime(0))
                    .font(.system(.largeTitle, design: .serif, weight: .semibold).monospacedDigit())
                    .foregroundStyle(FamilyPalette.stories.muted)
                Button {
                    Task { await recorder.start() }
                } label: {
                    ZStack {
                        Circle().strokeBorder(FamilyPalette.stories.accent.opacity(0.35), lineWidth: 2)
                        Circle().fill(FamilyPalette.stories.accent.opacity(0.12)).padding(12)
                        Circle().fill(FamilyPalette.stories.accent).frame(width: 64, height: 64)
                            .shadow(color: FamilyPalette.stories.accent.opacity(0.5), radius: 18)
                        Image(systemName: "mic.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(FamilyPalette.stories.onAccent)
                    }
                    .frame(width: 116, height: 116)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Începe înregistrarea")
                Text("Începe")
                    .font(.system(.callout, weight: .bold))
                    .foregroundStyle(FamilyPalette.stories.accent)
                    .accessibilityHidden(true)
                if recorder.state == .denied || recorder.state == .failed {
                    Text(status).font(.ktFootnote).foregroundStyle(Theme.danger).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 24)
        }
        .foregroundStyle(FamilyPalette.stories.ink)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(FamilyPalette.stories.accent)
                .frame(width: 22)
            Text(text).font(.ktCallout).foregroundStyle(FamilyPalette.stories.ink.opacity(0.85))
        }
    }

    private var recording: some View {
        VStack(spacing: FamilyLayout.section) {
            Text(status).font(.headline).foregroundStyle(FamilyPalette.stories.muted)
            Text(clockTime(recorder.elapsed))
                .font(.system(size: 60, weight: .medium, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.55)
                .accessibilityLabel("Durata înregistrării")
                .accessibilityValue(clockTime(recorder.elapsed))
            Wave(levels: recorder.levels, active: recorder.state == .recording)
                .frame(height: 88)
                .padding(.horizontal, FamilyLayout.gutter)
            controls
            Text("Ține telefonul aproape, pe masă sau în mână.")
                .font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, FamilyLayout.gutter)
        }
        .padding(.vertical, FamilyLayout.section)
        .foregroundStyle(FamilyPalette.stories.ink)
    }

    private var status: String {
        switch recorder.state {
        case .idle: recorder.hasAudio ? "Gata" : "Apasă butonul roșu și începe să citești"
        case .recording: "Se înregistrează"
        case .paused: "Pauză"
        case .denied: "Aplicația nu are voie la microfon. Dă-i voie din Configurări."
        case .failed: "Înregistrarea nu a pornit. Încearcă din nou."
        }
    }

    private var controls: some View {
        let started = recorder.state == .recording || recorder.state == .paused
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 20))
        return layout {
            RoundControl(symbol: recorder.state == .paused ? "play.fill" : "pause.fill", caption: recorder.state == .paused ? "Reia" : "Pauză") {
                recorder.togglePause()
            }
            .opacity(started ? 1 : 0)
            .disabled(!started)
            .accessibilityHidden(!started)
            Button {
                if started { save() } else { Task { await recorder.start() } }
                Haptics.tap()
            } label: {
                ZStack {
                    Circle().strokeBorder(FamilyPalette.stories.ink, lineWidth: 3)
                    RoundedRectangle(cornerRadius: started ? 8 : 30, style: .continuous)
                        .fill(Theme.danger)
                        .frame(width: started ? 32 : 60, height: started ? 32 : 60)
                }
                .frame(width: 84, height: 84)
                .animation(.snappy, value: started)
            }
            .accessibilityLabel(started ? "Oprește și salvează" : "Înregistrează")
            RoundControl(symbol: "checkmark", caption: "Gata", tint: FamilyPalette.stories.accent) { save() }
                .opacity(started && recorder.hasAudio ? 1 : 0)
                .disabled(!(started && recorder.hasAudio))
                .accessibilityHidden(!(started && recorder.hasAudio))
        }
    }

    private func save() {
        let seconds = recorder.elapsed
        guard let file = recorder.finish() else { return }
        Haptics.success()
        onReady(file, seconds)
    }
}

private struct RoundControl: View {
    let symbol: String
    let caption: String
    var tint: Color = FamilyPalette.stories.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(FamilyPalette.stories.ink.opacity(0.15)))
                Text(caption).font(.ktCaption).foregroundStyle(FamilyPalette.stories.muted)
            }
        }
        .buttonStyle(.plain)
    }
}

/// The sound wave: one bar per level, the newest on the right.
private struct Wave: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let levels: [Double]
    let active: Bool

    var body: some View {
        GeometryReader { geo in
            let count = CGFloat(levels.count)
            let gap = (geo.size.width - count * 5) / max(1, count - 1)
            HStack(alignment: .center, spacing: gap) {
                ForEach(levels.indices, id: \.self) { i in
                    Capsule()
                        .fill(FamilyPalette.stories.accent.opacity(active ? 0.9 : 0.4))
                        .frame(width: 5, height: max(6, geo.size.height * CGFloat(levels[i])))
                }
            }
            .frame(maxHeight: .infinity)
            .animation(reduceMotion ? nil : .linear(duration: 0.08), value: levels)
        }
        .accessibilityHidden(true)
    }
}
