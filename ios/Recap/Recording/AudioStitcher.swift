import AVFoundation

/// Joins the 30-second chunks into the one `audio.m4a` without re-encoding.
nonisolated enum AudioStitcher {
    enum Error: Swift.Error { case nothingReadable, exportFailed }

    /// Returns the length of the joined sound. A chunk with no readable audio is dropped, never fatal.
    /// `@concurrent`: with approachable concurrency a plain `nonisolated async` runs on the caller's actor,
    /// and the re-encode fallback would then hold the main actor for the length of the meeting.
    @concurrent static func stitch(chunks: [URL], to output: URL) async throws -> TimeInterval {
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw Error.exportFailed
        }
        var cursor = CMTime.zero
        for url in chunks {
            let asset = AVURLAsset(url: url)
            do {
                guard let source = try await asset.loadTracks(withMediaType: .audio).first else { continue }
                let duration = try await asset.load(.duration)
                guard duration.isValid, duration > .zero else { continue }
                try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: source, at: cursor)
                cursor = cursor + duration
            } catch {
                continue
            }
        }
        guard cursor > .zero else { throw Error.nothingReadable }

        try? FileManager.default.removeItem(at: output)
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) {
            do {
                try await session.export(to: output, as: .m4a)
                return cursor.seconds
            } catch {
                // Some media (the simulator's AAC) refuses a passthrough join; re-encode at the same format instead.
                try? FileManager.default.removeItem(at: output)
            }
        }
        return try reencode(chunks: chunks, to: output)
    }

    /// Reads each readable chunk and writes one file at `AudioFormat.current`.
    private static func reencode(chunks: [URL], to output: URL) throws -> TimeInterval {
        let format = AudioFormat.current
        let target = try AVAudioFile(
            forWriting: output,
            settings: format.fileSettings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        var frames: Int64 = 0
        for url in chunks {
            guard let source = try? AVAudioFile(forReading: url), source.length > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: 16_384) else { continue }
            while source.framePosition < source.length {
                do {
                    try source.read(into: buffer)
                } catch {
                    break
                }
                if buffer.frameLength == 0 { break }
                try target.write(from: buffer)
                frames += Int64(buffer.frameLength)
            }
        }
        guard frames > 0 else { throw Error.nothingReadable }
        return TimeInterval(frames) / TimeInterval(format.sampleRate)
    }
}
