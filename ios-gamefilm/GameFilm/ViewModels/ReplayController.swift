import AVFoundation
import Foundation
import Observation

/// Drives replay time for a play — from an AVPlayer when video exists, otherwise from a frame clock.
@Observable
final class ReplayController {
    private(set) var player: AVPlayer?
    var currentTime: Double = 0
    var duration: Double = 1
    var isPlaying = false

    private var timeObserver: Any?
    private var clockTask: Task<Void, Never>?
    private var endObserver: NSObjectProtocol?

    func load(play: Play, videoURL: URL?) {
        tearDown()
        currentTime = 0
        duration = max(play.duration, play.samples.last?.t ?? 1, 0.5)
        if let videoURL {
            let player = AVPlayer(url: videoURL)
            player.actionAtItemEnd = .pause
            self.player = player
            timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
                MainActor.assumeIsolated {
                    self?.currentTime = time.seconds
                }
            }
            endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isPlaying = false
                }
            }
        }
    }

    func togglePlay() {
        isPlaying ? pause() : play()
    }

    func play() {
        if currentTime >= duration - 0.05 { seek(to: 0) }
        isPlaying = true
        if let player {
            player.play()
        } else {
            clockTask?.cancel()
            clockTask = Task { [weak self] in
                var last = Date()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(33))
                    guard let self else { return }
                    let now = Date()
                    self.currentTime = min(self.currentTime + now.timeIntervalSince(last), self.duration)
                    last = now
                    if self.currentTime >= self.duration {
                        self.isPlaying = false
                        return
                    }
                }
            }
        }
    }

    func pause() {
        isPlaying = false
        player?.pause()
        clockTask?.cancel()
    }

    func seek(to time: Double) {
        let clamped = min(max(time, 0), duration)
        currentTime = clamped
        player?.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func tearDown() {
        pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        player = nil
    }
}
