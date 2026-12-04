import Foundation
import AVFoundation
import UIKit

// The engine, player, and decoded clips are accessed exclusively on this serial queue.
final class AudioPlayback: @unchecked Sendable {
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
