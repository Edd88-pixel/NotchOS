import AppKit
import Observation
import OSLog
@preconcurrency import ScreenCaptureKit

@Observable
final class VideoRecorder: NSObject, SCRecordingOutputDelegate, SCStreamDelegate {
    enum Phase: Equatable {
        case idle, preparing, recording(Date), finishing
    }

    private(set) var phase = Phase.idle
    private(set) var library = VideoLibrary()
    var clip: VideoClip? { library.selected }
    private(set) var message: String?
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var destination: VideoClip?
    private let log = Logger(subsystem: "com.eddy.NotchOS", category: "Video")
    var onCompletion: (() -> Void)?

    func start(_ mode: CaptureService.Mode, frame: CGRect) async {
        guard phase == .idle else { return }
        phase = .preparing
        message = nil
        do {
            guard let source = try await VideoSource.select(mode, frame: frame) else {
                phase = .idle
                return
            }
            let config = try source.configuration()
            try FileManager.default.createDirectory(at: VideoLibrary.folder, withIntermediateDirectories: true)
            let recordingFile = VideoLibrary.recording(at: .now)
            let options = SCRecordingOutputConfiguration()
            options.outputURL = recordingFile.url
            options.outputFileType = .mp4
            options.videoCodecType = .h264
            let recording = SCRecordingOutput(configuration: options, delegate: self)
            let session = SCStream(filter: source.filter, configuration: config, delegate: self)
            try session.addRecordingOutput(recording)
            destination = recordingFile
            output = recording
            stream = session
            try await session.startCapture()
        } catch {
            fail(error)
        }
    }

    func stop() {
        guard case .recording = phase, let stream else { return }
        phase = .finishing
        Task {
            do { try await stream.stopCapture() }
            catch {
                guard self.stream === stream else { return }
                self.fail(error)
            }
        }
    }

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            guard self.output === recordingOutput, self.phase == .preparing else { return }
            self.phase = .recording(.now)
        }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            guard self.output === recordingOutput, let file = self.destination else { return }
            self.phase = .finishing
            do {
                // recordedFileSize can still be zero for a valid sub-second clip.
                _ = try await file.duration()
                guard self.output === recordingOutput else { return }
                self.library.insert(file)
                self.reset()
            } catch {
                guard self.output === recordingOutput else { return }
                self.fail(error)
            }
        }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in
            guard self.output === recordingOutput else { return }
            self.fail(error)
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            guard self.stream === stream else { return }
            if (error as? SCStreamError)?.code == .userStopped {
                self.phase = .finishing
                return
            }
            self.fail(error)
        }
    }

    private func fail(_ error: Error) {
        log.error("Video failed: \(error.localizedDescription)")
        message = error.localizedDescription
        if let stream {
            stream.stopCapture { [log] error in
                if let error { log.error("Stream cleanup: \(error.localizedDescription)") }
            }
        }
        reset()
    }

    private func reset() {
        stream = nil
        output = nil
        destination = nil
        phase = .idle
        onCompletion?()
    }

    func refreshLibrary() {
        guard phase == .idle else { return }
        do {
            try library.refresh()
        } catch {
            message = error.localizedDescription
        }
    }

    func move(by step: Int) {
        guard phase == .idle else { return }
        library.move(by: step)
        message = nil
    }

    func open(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            library.remove(url)
            message = "Vidéo introuvable."
            return
        }
        message = NSWorkspace.shared.open(url) ? nil : "Impossible d’ouvrir la vidéo."
    }

    func copy(_ url: URL, to board: NSPasteboard = .general) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else {
            library.remove(url)
            message = "Vidéo introuvable."
            return false
        }
        board.clearContents()
        guard board.writeObjects([url as NSURL]) else {
            message = "Copie impossible."
            return false
        }
        message = nil
        return true
    }

    func discard(_ url: URL) {
        guard clip?.url == url else { return }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            library.remove(url)
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}
