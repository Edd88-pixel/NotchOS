import AVFoundation

struct VideoClip: Equatable {
    let url: URL
    let date: Date

    var title: String {
        let time = date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR")))
        if Calendar.current.isDateInToday(date) { return "Vidéo à \(time)" }
        let day = date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "fr_FR")))
        return "\(day) à \(time)"
    }

    func duration() async throws -> TimeInterval {
        let seconds = try await AVURLAsset(url: url).load(.duration).seconds
        guard seconds.isFinite, seconds > 0 else { throw CocoaError(.fileReadCorruptFile) }
        return seconds
    }
}

struct VideoLibrary {
    static let folder = URL.moviesDirectory.appending(path: "NotchOS", directoryHint: .isDirectory)
    private(set) var clips: [VideoClip] = []
    private(set) var index = 0

    var selected: VideoClip? { clips.isEmpty ? nil : clips[index] }

    // The existing filenames encode the start time in UTC, including milliseconds.
    private static let timestamp: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(secondsFromGMT: 0)
        format.dateFormat = "'NotchOS 'yyyy-MM-dd'T'HH-mm-ss.SSS'.mp4'"
        return format
    }()

    static func recording(at date: Date) -> VideoClip {
        VideoClip(url: folder.appending(path: timestamp.string(from: date)), date: date)
    }

    mutating func refresh(in directory: URL = folder) throws {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys),
                                                               options: [.skipsHiddenFiles])
        } catch CocoaError.fileReadNoSuchFile {
            clips = []
            index = 0
            return
        }
        let previous = selected?.url
        clips = try urls.compactMap { url in
            let name = url.lastPathComponent
            guard let date = Self.timestamp.date(from: name), Self.timestamp.string(from: date) == name else {
                return nil
            }
            let values = try url.resourceValues(forKeys: keys)
            guard values.isRegularFile == true, values.isSymbolicLink == false,
                  let size = values.fileSize, size > 0 else { return nil }
            return VideoClip(url: directory.appending(path: name), date: date)
        }.sorted { $0.date > $1.date }
        index = clips.firstIndex { $0.url == previous } ?? min(index, max(0, clips.count - 1))
    }

    mutating func insert(_ clip: VideoClip) {
        clips.removeAll { $0.url == clip.url }
        clips.insert(clip, at: 0)
        index = 0
    }

    mutating func remove(_ url: URL) {
        guard selected?.url == url else { return }
        clips.remove(at: index)
        index = min(index, max(0, clips.count - 1))
    }

    mutating func move(by step: Int) {
        guard clips.indices.contains(index + step) else { return }
        index += step
    }
}
