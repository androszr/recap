import Testing
@testable import Recap

struct WaveformModelTests {
    @Test func startsPaddedWithZeros() {
        let model = WaveformModel()
        #expect(model.samples.count == 64)
        #expect(model.samples.allSatisfy { $0 == 0 })
    }

    @Test func ordersOldestToNewest() {
        var model = WaveformModel(capacity: 4)
        model.append(0.1); model.append(0.2)
        #expect(model.samples == [0, 0, 0.1, 0.2])
        #expect(model.latest == 0.2)
    }

    @Test func wrapKeepsNewest() {
        var model = WaveformModel(capacity: 64)
        for index in 0..<69 { model.append(Float(index) / 100) }
        #expect(model.samples.count == 64)
        #expect(model.samples.first == Float(5) / 100)
        #expect(model.latest == Float(68) / 100)
    }

    @Test func clampsAndCleans() {
        var model = WaveformModel(capacity: 4)
        model.append(3); model.append(-1); model.append(.nan); model.append(.infinity)
        #expect(model.samples == [1, 0, 0, 0])
    }

    @Test func resetEmpties() {
        var model = WaveformModel(capacity: 4)
        model.append(0.5)
        model.reset()
        #expect(model.latest == 0)
        #expect(model.samples.allSatisfy { $0 == 0 })
    }

    @Test func pausedKeepsBarsAndResumeContinues() {
        var model = WaveformModel(capacity: 4)
        model.receive(0.3, isLive: true)
        model.receive(0.4, isLive: true)
        #expect(model.samples == [0, 0, 0.3, 0.4])
        model.receive(0.9, isLive: false)
        #expect(model.samples == [0, 0, 0.3, 0.4])
        model.receive(0.5, isLive: true)
        #expect(model.samples == [0, 0.3, 0.4, 0.5])
        #expect(WaveformModel(capacity: 4).samples.allSatisfy { $0 == 0 })
    }

    @Test func reduceMotionIsStill() {
        var model = WaveformModel(capacity: 8)
        model.append(0.2)
        let before = model.displaySamples(reduceMotion: true)
        model.append(0.2)
        #expect(model.displaySamples(reduceMotion: true) == before)
        #expect(before == model.displaySamples(reduceMotion: true))
        #expect(before.count == 8)
        #expect(before.first == before.last)
        #expect(model.displaySamples(reduceMotion: false) == model.samples)
    }

    @Test func loudnessThresholds() {
        var model = WaveformModel(capacity: 2)
        #expect(model.loudness == .silent)
        model.append(0.02); #expect(model.loudness == .quiet)
        model.append(0.15); #expect(model.loudness == .speaking)
        model.append(0.6); #expect(model.loudness == .loud)
    }
}
