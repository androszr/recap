#if DEBUG
import AVFoundation
import Testing
@testable import Recap

struct AudioCheckTests {
    @Test(arguments: [64_000, 96_000]) func settingsCarryAACMono48kAndTheBitRate(bitRate: Int) {
        let settings = AudioCheck.settings(bitRate: bitRate)
        #expect(settings[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
        #expect(settings[AVSampleRateKey] as? Int == 48_000)
        #expect(settings[AVNumberOfChannelsKey] as? Int == 1)
        #expect(settings[AVEncoderBitRateKey] as? Int == bitRate)
    }
}
#endif
