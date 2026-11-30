import AVFoundation

/// Little piezo-speaker beeps, generated in code like a real camera's.
final class Sound {
    static let shared = Sound()

    enum Name: String { case boot, off, key, focus, click }

    private var players: [Name: AVAudioPlayer] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        // (frequency in Hz, seconds). 0 = silence, -1 = noise burst.
        add(.boot, [(1319, 0.07), (0, 0.02), (1568, 0.07), (0, 0.02), (2093, 0.14)])
        add(.off, [(2093, 0.07), (0, 0.02), (1319, 0.12)])
        add(.key, [(2400, 0.035)])
        add(.focus, [(2800, 0.055), (0, 0.045), (2800, 0.055)])
        add(.click, [(-1, 0.018), (0, 0.06), (-1, 0.03)])
    }

    func play(_ name: Name) {
        guard let p = players[name] else { return }
        p.currentTime = 0
        p.play()
    }

    private func add(_ name: Name, _ notes: [(Double, Double)]) {
        guard let p = try? AVAudioPlayer(data: Self.wav(notes)) else { return }
        p.volume = 0.5
        p.prepareToPlay()
        players[name] = p
    }

    private static func wav(_ notes: [(Double, Double)]) -> Data {
        let rate = 44100.0
        var samples: [Int16] = []
        for (freq, seconds) in notes {
            let n = Int(seconds * rate)
            for i in 0..<n {
                var v = 0.0
                if freq > 0 {
                    v = sin(2 * .pi * freq * Double(i) / rate) > 0 ? 0.22 : -0.22   // square wave
                } else if freq < 0 {
                    v = Double.random(in: -0.35...0.35)
                }
                let edge = min(1.0, Double(min(i, n - i)) / 60)                   // no pops
                samples.append(Int16(v * edge * 32767))
            }
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(bytes)
        for s in samples { put(s) }
        return data
    }
}
