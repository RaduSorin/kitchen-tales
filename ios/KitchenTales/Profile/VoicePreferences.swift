import Accessibility
import AVFoundation
import SwiftUI

struct VoicePreferences: View {
    let preview: VoicePreview
    @Environment(ProfileStore.self) private var profile
    @Environment(\.profileNight) private var night
    private var palette: FamilyPalette { night ? .stories : .kitchen }

    var body: some View {
        Section {
            choice(nil, name: "Carmen", detail: "Vocea implicită")
            if profile.voiceState != .ready {
                FamilyLoadNotice(state: profile.voiceState, subject: "vocile", palette: palette) {
                    await profile.loadVoices()
                }
                .listRowBackground(Color.clear)
            }
            ForEach(profile.voices) { voice in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        sample(voice)
                        choice(voice, name: voice.name, detail: voice.description)
                    }
                    if case .failed(let id, let message) = preview.state, id == voice.id {
                        Text(message).font(.ktFootnote).foregroundStyle(Theme.danger)
                        Button("Reîncearcă mostra") { play(voice) }
                            .frame(minHeight: FamilyLayout.target)
                            .buttonStyle(.borderless)
                            .accessibilityHint(voice.name)
                    }
                }
            }
        } header: {
            Label("Vocea poveștilor", systemImage: "waveform")
                .textCase(nil).font(.headline).foregroundStyle(palette.ink)
        } footer: {
            Text("Vocea pentru poveștile noi este \(profile.settings.voiceName). Ascultarea unei mostre nu schimbă alegerea.")
                .foregroundStyle(palette.muted)
        }
        .profileRows(night)
    }

    private func choice(_ voice: NarratorVoice?, name: String, detail: String?) -> some View {
        let chosen = (voice?.id ?? "") == profile.settings.narrator
        return Button {
            profile.chooseVoice(voice)
            Haptics.select()
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.ktBodyEmphasis).foregroundStyle(palette.ink)
                    if let detail { Text(detail).font(.ktFootnote).foregroundStyle(palette.muted) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if chosen {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: FamilyLayout.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityHint("Alege vocea pentru poveștile noi")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func sample(_ voice: NarratorVoice) -> some View {
        let loading = preview.state == .loading(voice.id)
        let playing = preview.state == .playing(voice.id)
        return Button { play(voice) } label: {
            ZStack {
                Circle().fill(palette.secondarySurface)
                if loading {
                    ProgressView().controlSize(.small).tint(palette.accent)
                } else {
                    Image(systemName: playing ? "stop.fill" : "play.fill")
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.accent)
                }
            }
            .frame(width: FamilyLayout.target, height: FamilyLayout.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(loading ? "Anulează încărcarea mostrei pentru \(voice.name)" :
                            playing ? "Oprește mostra pentru \(voice.name)" : "Ascultă \(voice.name)")
    }

    private func play(_ voice: NarratorVoice) {
        preview.play(voice.id) { try await profile.preview(voice.id) }
    }
}

/// A cancelled download or timer must never reset a newer sample, even
/// when two successive requests use the same voice.
@MainActor @Observable
final class VoicePreview {
    enum State: Equatable {
        case idle, loading(String), playing(String), failed(String, String)
    }

    private(set) var state: State = .idle
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var samples: [String: Data] = [:]
    @ObservationIgnored private var request: Task<Void, Never>?

    @discardableResult
    func play(_ id: String, load: @escaping @MainActor () async throws -> Data) -> Task<Void, Never>? {
        let toggleOff = state == .loading(id) || state == .playing(id)
        stop()
        guard !toggleOff else { return nil }
        state = .loading(id)
        let work = Task {
            do {
                try Task.checkCancellation()
                let data: Data
                if let cached = samples[id] { data = cached } else { data = try await load() }
                try Task.checkCancellation()
                let audio = try AVAudioPlayer(data: data)
                guard audio.prepareToPlay() else { throw BackendError.server("Mostra nu poate fi redată.") }
                guard audio.play() else { throw BackendError.server("Mostra nu poate fi redată.") }
                StoryPlayer.shared.pause()
                samples[id] = data
                player = audio
                state = .playing(id)
                try await Task.sleep(for: .seconds(audio.duration + 0.2))
                try Task.checkCancellation()
                player = nil
                state = .idle
            } catch {
                guard !Task.isCancelled else { return }
                let message = error.localizedDescription
                state = .failed(id, message)
                AccessibilityNotification.Announcement(message).post()
            }
        }
        request = work
        return work
    }

    func stop() {
        request?.cancel()
        request = nil
        player?.stop()
        player = nil
        state = .idle
    }
}
