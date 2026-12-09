import Foundation

/// Original, deterministic alarm tones. No network, external media or volume override.
public enum AlarmTone: String, Codable, CaseIterable, Sendable {
    case dawn, pulse, chime, gentle, horizon, breeze
    public var title: String {
        switch self { case .dawn: "Рассвет"; case .pulse: "Пульс"; case .chime: "Колокольчики"; case .gentle: "Мягкое пробуждение"; case .horizon: "Горизонт"; case .breeze: "Бриз" }
    }
    public var filename: String { "g-alarm-\(rawValue).wav" }
    public var duration: Int { switch self { case .gentle: 20; case .horizon: 12; case .breeze: 8; default: 4 } }
    public func wave() -> Data {
        let rate = 22050, count = rate * duration
        var data = Data(); data.reserveCapacity(44 + count * 2)
        func ascii(_ s: String) { data.append(contentsOf: s.utf8) }
        func u16(_ n: UInt16) { data.append(UInt8(truncatingIfNeeded: n)); data.append(UInt8(truncatingIfNeeded: n >> 8)) }
        func u32(_ n: UInt32) { u16(UInt16(truncatingIfNeeded: n)); u16(UInt16(truncatingIfNeeded: n >> 16)) }
        ascii("RIFF"); u32(UInt32(36 + count * 2)); ascii("WAVEfmt "); u32(16)
        u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        ascii("data"); u32(UInt32(count * 2))
        let notes: [Double]
        switch self { case .dawn: notes = [392, 523.25, 659.25, 523.25, 392]; case .pulse: notes = [523.25, 523.25, 659.25, 523.25, 659.25]; case .chime: notes = [659.25, 783.99, 987.77, 783.99, 659.25]; case .gentle: notes = [392, 440, 523.25, 659.25, 523.25]; case .horizon: notes = [261.63, 329.63, 392, 523.25, 392]; case .breeze: notes = [440, 587.33, 659.25, 587.33, 440] }
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let slot = Int(t / 0.8), phase = t.truncatingRemainder(dividingBy: 0.8)
            let f = notes[duration > 4 ? slot % notes.count : min(slot, notes.count - 1)]
            let envelope = max(0, min(1, phase / 0.035, (0.65 - phase) / 0.20))
            let ramp: Double
            switch self {
            case .gentle: ramp = min(1, 0.15 + 0.85 * t / 14)
            case .horizon: ramp = min(1, 0.18 + 0.82 * t / 8)
            case .breeze: ramp = min(1, 0.25 + 0.75 * t / 4)
            default: ramp = min(1, t / 1.5 + 0.25)
            }
            let sample = (sin(2 * .pi * f * phase) + 0.22 * sin(4 * .pi * f * phase)) * envelope * ramp * 0.45
            u16(UInt16(bitPattern: Int16(sample * 32767)))
        }
        return data
    }
}
