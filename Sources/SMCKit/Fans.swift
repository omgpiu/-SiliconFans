import Foundation

public struct Fan: Identifiable, Sendable {
    public let id: Int
    public let actual: Double
    public let minimum: Double
    public let maximum: Double
    public let target: Double
    public let isManual: Bool

    public var number: Int { id + 1 }
}

extension SMC {
    public var fanCount: Int {
        Int(number("FNum") ?? 0)
    }

    public func fans() -> [Fan] {
        (0..<fanCount).map { index in
            Fan(
                id: index,
                actual: number("F\(index)Ac") ?? 0,
                minimum: number("F\(index)Mn") ?? 0,
                maximum: number("F\(index)Mx") ?? 0,
                target: number("F\(index)Tg") ?? 0,
                isManual: (number(modeKey(index)) ?? 0) == 1
            )
        }
    }

    public func setSpeed(fan: Int, rpm: Double) throws -> Double {
        guard rpm.isFinite else { throw SMCError.invalidValue("\(rpm)") }
        let minimum = number("F\(fan)Mn") ?? 0
        let maximum = number("F\(fan)Mx") ?? 0
        guard maximum > 0 else { throw SMCError.keyNotFound("F\(fan)Mx") }
        let clamped = min(max(rpm, minimum), maximum)

        var target = try read("F\(fan)Tg")
        switch target.type {
        case "flt ":
            target.bytes = withUnsafeBytes(of: Float(clamped)) { Array($0) }
        case "fpe2":
            let value = Int(clamped)
            target.bytes = [UInt8(value >> 6), UInt8((value << 2) & 0xff)]
        default:
            throw SMCError.invalidValue("F\(fan)Tg type \(target.type)")
        }

        try enableManualMode(fan: fan)
        do {
            try writeRetrying(target, attempts: 10, delay: 50_000)
        } catch {
            try? restoreAutomatic()
            throw error
        }
        return clamped
    }

    public func restoreAutomatic() throws {
        var modeError: Error?
        for fan in 0..<fanCount {
            do {
                try setByte(modeKey(fan), 0)
            } catch {
                modeError = modeError ?? error
            }
        }
        if (try? read("Ftst")) != nil {
            try setByte("Ftst", 0)
        } else if let modeError {
            throw modeError
        }
    }

    func modeKey(_ fan: Int) -> String {
        usesLowercaseModeKey ? "F\(fan)md" : "F\(fan)Md"
    }

    private func enableManualMode(fan: Int) throws {
        let key = modeKey(fan)
        if (try? setByte(key, 1, attempts: 1)) != nil { return }

        guard (try? read("Ftst")) != nil else { throw SMCError.keyNotFound("Ftst") }
        try setByte("Ftst", 1, attempts: 100)
        sleep(3)
        try setByte(key, 1, attempts: 300, delay: 100_000)
    }

    private func setByte(_ key: String, _ byte: UInt8, attempts: Int = 10, delay: useconds_t = 50_000) throws {
        var value = try read(key)
        guard value.bytes.first != byte else { return }
        value.bytes[0] = byte
        try writeRetrying(value, attempts: attempts, delay: delay)
    }

    private func writeRetrying(_ value: SMCValue, attempts: Int, delay: useconds_t) throws {
        var lastError: Error = SMCError.smcRejected(value.key, 0)
        for attempt in 0..<attempts {
            do {
                return try write(value)
            } catch {
                lastError = error
                if attempt < attempts - 1 { usleep(delay) }
            }
        }
        throw lastError
    }
}
