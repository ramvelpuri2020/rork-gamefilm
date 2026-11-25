import Foundation
import Observation

enum StepState: Equatable {
    case waiting
    case active(Double?)
    case done
}

@Observable
final class UploadViewModel {
    enum AIStep: Equatable {
        case idle
        case active(String)
        case done
        case failed(String)
    }

    var isProcessing = false
    var clipName = ""
    var isolation: StepState = .waiting
    var calibration: StepState = .waiting
    var rendering: StepState = .waiting
    var errorMessage: String?
    var completedPlay: Play?
    var aiStep: AIStep = .idle

    private var task: Task<Void, Never>?
    private var aiTask: Task<Void, Never>?

    func start(movie: PickedMovie, position: PlayerPosition, store: PlayStore) {
        task?.cancel()
        isProcessing = true
        completedPlay = nil
        clipName = "\(position.rawValue) clip"
        isolation = .active(0)
        calibration = .waiting
        rendering = .waiting

        task = Task {
            do {
                let clip = try await ClipProcessor.process(url: movie.url) { [weak self] fraction in
                    Task { @MainActor in self?.isolation = .active(fraction) }
                }
                isolation = .done
                calibration = .active(nil)
                try await Task.sleep(for: .milliseconds(500))
                let cal = store.calibration
                let geometry = TelemetryEngine.Geometry(
                    yardsAcross: cal.yardsAcross,
                    aspect: clip.displaySize.height / max(clip.displaySize.width, 1),
                    downfieldSign: cal.downfieldSign
                )
                calibration = .done
                rendering = .active(nil)
                let (metrics, insights) = TelemetryEngine.analyze(samples: clip.samples, geometry: geometry, position: position)
                try await Task.sleep(for: .milliseconds(450))
                let play = Play(
                    title: "\(position.rawValue) film · \(Date.now.formatted(.dateTime.month(.abbreviated).day()))",
                    position: position,
                    date: .now,
                    source: .uploaded,
                    videoFileName: movie.url.lastPathComponent,
                    duration: clip.duration,
                    frameWidth: clip.displaySize.width,
                    frameHeight: clip.displaySize.height,
                    yardsAcross: cal.yardsAcross,
                    downfieldSign: cal.downfieldSign,
                    samples: clip.samples,
                    metrics: metrics,
                    insights: insights
                )
                rendering = .done
                store.add(play)
                completedPlay = play
                isProcessing = false
                startAI(play: play, store: store)
            } catch is CancellationError {
                isProcessing = false
                try? FileManager.default.removeItem(at: movie.url)
            } catch {
                isProcessing = false
                isolation = .waiting
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "Processing failed. Try another clip."
                try? FileManager.default.removeItem(at: movie.url)
            }
        }
    }

    func cancel() {
        task?.cancel()
        isProcessing = false
        isolation = .waiting
        calibration = .waiting
        rendering = .waiting
    }

    /// Runs the AI insight pipeline in the background once tracking finished.
    func startAI(play: Play, store: PlayStore) {
        aiTask?.cancel()
        guard AuthManager.shared.user != nil else { return }
        guard let source = store.videoURL(for: play) else { return }
        aiStep = .active("Compressing film")
        aiTask = Task { [weak self] in
            do {
                let result = try await AIInsightService.run(for: play, sourceURL: source) { step in
                    Task { @MainActor in self?.aiStep = .active(step) }
                }
                store.updateAIInsights(playID: play.id, result: result)
                self?.aiStep = .done
            } catch is CancellationError {
                self?.aiStep = .idle
            } catch {
                self?.aiStep = .failed(error.localizedDescription)
            }
        }
    }

    func reset() {
        completedPlay = nil
        isolation = .waiting
        calibration = .waiting
        rendering = .waiting
        aiStep = .idle
    }
}
