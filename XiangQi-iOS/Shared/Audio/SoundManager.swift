import Foundation
import AVFoundation
import UIKit

enum CheckVoice: String, CaseIterable, Identifiable {
    case male = "check_zh_cn"
    case female = "check_zh_cn_alt"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .male: "Nam"
        case .female: "Nữ"
        }
    }
}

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
            checkVoice.rawValue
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

// The engine, player, and decoded clips are accessed exclusively on this serial queue.
private final class AudioPlayback: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.xiangqi.audio", qos: .userInteractive)
    private let engine = AVAudioEngine()
    private let effectNodes = (0..<4).map { _ in AVAudioPlayerNode() }
    private let selectionNode = AVAudioPlayerNode()
    private let startNode = AVAudioPlayerNode()
    private let checkNode = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var isConnected = false
    private var clips: [String: AVAudioPCMBuffer] = [:]
    private var nextEffectNodeIndex = 0

    func enqueue(_ action: @escaping @Sendable (AudioPlayback) -> Void) {
        queue.async { action(self) }
    }

    func stop() {
        if isConnected {
            for node in effectNodes + [selectionNode, startNode, checkNode] {
                node.stop()
            }
        }
    }

    func prepare(_ names: [String]) {
        for name in names {
            _ = clip(named: name)
        }
    }

    func play(_ name: String, interrupts: Bool, stopsSelection: Bool, isCheckImpact: Bool, volume: Float) {
        guard let buffer = clip(named: name) else { return }
        guard startEngineIfNeeded() else { return }

        let isSelection = name.hasSuffix("_select")
        let isStart = name.hasSuffix("_start")
        let isCheckVoice = CheckVoice.allCases.contains { $0.rawValue == name }
        let node: AVAudioPlayerNode
        if isStart {
            node = startNode
        } else if isCheckVoice {
            node = checkNode
        } else if isSelection {
            node = selectionNode
        } else {
            let index = effectNodes.firstIndex(where: { !$0.isPlaying }) ?? nextEffectNodeIndex
            node = effectNodes[index]
            nextEffectNodeIndex = (index + 1) % effectNodes.count
        }
        if isStart { stop() }
        else if stopsSelection { selectionNode.stop() }
        let options: AVAudioPlayerNodeBufferOptions = interrupts || isSelection ? .interrupts : []
        node.volume = min(max(volume, 0), 1) * (isCheckImpact ? 0.85 : 1)
        node.scheduleBuffer(buffer, at: nil, options: options, completionHandler: nil)
        if !node.isPlaying { node.play() }
    }

    private func clip(named name: String) -> AVAudioPCMBuffer? {
        if let cached = clips[name] { return cached }

        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              file.processingFormat.sampleRate == format.sampleRate,
              file.processingFormat.channelCount == format.channelCount,
              file.length > 0,
              let buffer = AVAudioPCMBuffer(
                  pcmFormat: file.processingFormat,
                  frameCapacity: AVAudioFrameCount(file.length)
              )
        else { return nil }

        do {
            try file.read(into: buffer)
            clips[name] = buffer
            return buffer
        } catch {
            return nil
        }
    }

    private func startEngineIfNeeded() -> Bool {
        if !isConnected {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
            for node in effectNodes + [selectionNode, startNode, checkNode] {
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
            }
            isConnected = true
        }

        if !engine.isRunning { try? engine.start() }
        return engine.isRunning
    }
}
