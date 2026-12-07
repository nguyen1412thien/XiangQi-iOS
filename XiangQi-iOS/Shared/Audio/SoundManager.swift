import Foundation
import AVFoundation
import UIKit

@MainActor
final class SoundManager {
    static let shared = SoundManager()

    var isEnabled = true {
        didSet {
            if !isEnabled {
                playback.enqueue { $0.stop() }
            } else {
                prepareThemeClips()
            }
        }
    }

    var isHapticsEnabled = true
    var theme: VisualTheme = .classic {
        didSet { prepareThemeClips() }
    }
    var checkVoice: CheckVoice = .male {
        didSet {
            guard isEnabled else { return }
            let name = checkVoice.rawValue
            playback.enqueue { $0.prepare([name]) }
        }
    }

    private let playback = AudioPlayback()

    private init() {}

    func selectionChanged() {
        guard isHapticsEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func playSelect() {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        playThemed("select")
    }

    func playMove(isCheck: Bool = false) {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        playThemed("move", stopsSelection: true, isCheckImpact: isCheck)
    }

    func playSoftMove() {
        playThemed("move", volume: 0.35)
    }

    func playCapture(isCheck: Bool = false) {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        let event = theme == .woodGrain && isCheck ? "capture_check" : "capture"
        playThemed(event, stopsSelection: true, isCheckImpact: isCheck)
    }

    func playInvalidMove() {
        guard theme == .woodGrain else { return }
        playThemed("invalid", interrupts: true)
    }

    func playCheck() {
        if isHapticsEnabled { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        play(checkVoice.rawValue)
    }

    func playGameStart() {
        playThemed("start", interrupts: true)
    }

    func playGameOver(win: Bool?) {
        if isHapticsEnabled {
            let feedback: UINotificationFeedbackGenerator.FeedbackType = win == true ? .success : .error
            UINotificationFeedbackGenerator().notificationOccurred(feedback)
        }
        if win == nil, theme == .woodGrain {
            playThemed("draw")
        } else {
            playThemed(win == true ? "win" : "loss")
        }
    }

    func playChatSend() {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        play("chat_send", volume: 0.75)
    }

    func playChatReceive() {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
        play("chat_receive", volume: 0.85)
    }

    func playCoachReply() {
        if isHapticsEnabled { UISelectionFeedbackGenerator().selectionChanged() }
        play("coach_reply", volume: 0.8)
    }

    private func playThemed(
        _ event: String,
        interrupts: Bool = false,
        stopsSelection: Bool = false,
        isCheckImpact: Bool = false,
        volume: Float = 1
    ) {
        play("\(theme.rawValue)_\(event)", interrupts: interrupts,
             stopsSelection: stopsSelection, isCheckImpact: isCheckImpact, volume: volume)
    }

    private func prepareThemeClips() {
        guard isEnabled else { return }
        let themeName = theme.rawValue
        let names = [
            "\(themeName)_select",
            "\(themeName)_move",
            "\(themeName)_capture",
            "\(themeName)_capture_check",
            "\(themeName)_start",
            checkVoice.rawValue,
            "chat_send",
            "chat_receive",
            "coach_reply"
        ]
        playback.enqueue { $0.prepare(names) }
    }

    private func play(
        _ name: String,
        interrupts: Bool = false,
        stopsSelection: Bool = false,
        isCheckImpact: Bool = false,
        volume: Float = 1
    ) {
        guard isEnabled else { return }
        playback.enqueue {
            $0.play(
                name,
                interrupts: interrupts,
                stopsSelection: stopsSelection,
                isCheckImpact: isCheckImpact,
                volume: volume
            )
        }
    }
}

