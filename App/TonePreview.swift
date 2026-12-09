import Foundation
import AVFoundation
import Combine

@MainActor final class TonePreview: ObservableObject {
    private var player: AVAudioPlayer?
    // One cached tone at most (under 1 MB). No retained history or network requests.
    private static var cache: (tone: AlarmTone, bytes: Data)?
    private static func bytes(for tone: AlarmTone) -> Data {
        if let cache, cache.tone == tone { return cache.bytes }
        let data = tone.wave(); cache = (tone,data); return data
    }
    func play(_ tone: AlarmTone) throws {
        stop()
        player = try AVAudioPlayer(data: Self.bytes(for: tone))
        guard player?.play() == true else { throw CocoaError(.fileReadUnknown) }
    }
    func stop() { player?.stop(); player = nil }
    static func prepare(_ tone: AlarmTone) throws {
        let folder = URL.libraryDirectory.appending(path: "Sounds", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try GToneAsset.prepare(Self.bytes(for: tone), at: folder.appending(path: tone.filename))
    }
}
