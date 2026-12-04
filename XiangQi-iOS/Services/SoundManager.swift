import Foundation
import AVFoundation
import UIKit

@MainActor
final class SoundManager {
    static let shared = SoundManager()

    var isEnabled: Bool = true
    var isHapticsEnabled: Bool = true
    var profile: SoundProfile = .wood

    private let playback = AudioPlayback()

    private init() {}

    func selectionChanged() {
        guard isHapticsEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func playSelect() {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        guard isEnabled else { return }
        playTone(freq: profile == .stone ? 680 : 520, duration: 0.04, gain: 0.14)
    }

    func playMove() {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        guard isEnabled else { return }
        if profile == .stone {
            playClack(baseFreq: 420, clickFreq: 1100, duration: 0.08, gain: 0.32)
        } else {
            playClack(baseFreq: 260, clickFreq: 780, duration: 0.07, gain: 0.34)
        }
    }

    func playCapture() {
        if isHapticsEnabled { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        guard isEnabled else { return }
        if profile == .stone {
            playClack(baseFreq: 310, clickFreq: 1350, duration: 0.11, gain: 0.45)
        } else {
            playClack(baseFreq: 190, clickFreq: 920, duration: 0.10, gain: 0.48)
        }
    }

    func playCheck() {
        if isHapticsEnabled { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        guard isEnabled else { return }
        playTone(freq: 660, duration: 0.12, gain: 0.25)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            self.playTone(freq: 880, duration: 0.18, gain: 0.28)
        }
    }

    func playGameOver(win: Bool) {
        if isHapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(win ? .success : .error)
        }
        guard isEnabled else { return }
        let notes: [Double] = win ? [523.25, 659.25, 783.99, 1046.5] : [392.0, 349.23, 311.13]
        for (i, f) in notes.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.11) {
                self.playTone(freq: f, duration: 0.22, gain: 0.24)
            }
        }
    }

    private func playTone(freq: Double, duration: Double, gain: Float) {
        guard isEnabled else { return }
        playback.enqueue { $0.playTone(freq: freq, duration: duration, gain: gain) }
    }

    private func playClack(baseFreq: Double, clickFreq: Double, duration: Double, gain: Float) {
        playback.enqueue { $0.playClack(baseFreq: baseFreq, clickFreq: clickFreq, duration: duration, gain: gain) }
    }
}

// The engine and player are accessed exclusively on this serial queue.
private final class AudioPlayback: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.xiangqi.audio", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var isConnected = false

    func enqueue(_ action: @escaping @Sendable (AudioPlayback) -> Void) {
        queue.async { action(self) }
    }

    private func startEngineIfNeeded() -> Bool {
        if !isConnected {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
            engine.attach(playerNode)
            engine.connect(playerNode, to: engine.mainMixerNode, format: format)
            isConnected = true
        }

        if !engine.isRunning { try? engine.start() }
        return engine.isRunning
    }

    func playTone(freq: Double, duration: Double, gain: Float) {
        guard startEngineIfNeeded() else { return }

        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        if let data = buffer.floatChannelData?[0] {
            for i in 0..<Int(frameCount) {
                let t = Double(i) / sampleRate
                let env = Float(exp(-t * (6.0 / duration)))
                data[i] = sin(Float(2.0 * .pi * freq * t)) * env * gain
            }
        }
        playerNode.scheduleBuffer(buffer, completionHandler: nil)
        if !playerNode.isPlaying { playerNode.play() }
    }

    func playClack(baseFreq: Double, clickFreq: Double, duration: Double, gain: Float) {
        guard startEngineIfNeeded() else { return }

        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        if let data = buffer.floatChannelData?[0] {
            for i in 0..<Int(frameCount) {
                let t = Double(i) / sampleRate
                let envBody = Float(exp(-t * 38.0))
                let envClick = Float(exp(-t * 140.0))
                let body = sin(Float(2.0 * .pi * baseFreq * t)) * envBody
                let click = sin(Float(2.0 * .pi * clickFreq * t)) * envClick * 0.6
                let noise = Float.random(in: -0.15...0.15) * envClick
                data[i] = (body + click + noise) * gain
            }
        }
        playerNode.scheduleBuffer(buffer, completionHandler: nil)
        if !playerNode.isPlaying { playerNode.play() }
    }
}
