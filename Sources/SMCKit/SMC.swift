import Foundation
import IOKit

struct SMCKeyData {
    struct Version {
        var major: UInt8 = 0
        var minor: UInt8 = 0
        var build: UInt8 = 0
        var reserved: UInt8 = 0
        var release: UInt16 = 0
    }

    struct PowerLimit {
        var version: UInt16 = 0
        var length: UInt16 = 0
        var cpuLimit: UInt32 = 0
        var gpuLimit: UInt32 = 0
        var memLimit: UInt32 = 0
    }

    struct KeyInfo {
        var dataSize: UInt32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
    }

    typealias Bytes = (
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
    )

    var key: UInt32 = 0
    var version = Version()
    var powerLimit = PowerLimit()
    var keyInfo = KeyInfo()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var command: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: Bytes = (
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    )
}

public struct SMCValue {
    public let key: String
    public var type: String
    public var bytes: [UInt8]

    public var number: Double? {
        switch type {
        case "ui8 " where bytes.count >= 1:
            return Double(bytes[0])
        case "ui32" where bytes.count >= 4:
            return Double(bytes.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
        case "flt " where bytes.count >= 4:
            return Double(bytes.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
        case "fpe2" where bytes.count >= 2:
            return Double((Int(bytes[0]) << 6) + (Int(bytes[1]) >> 2))
        default:
            return nil
        }
    }
}

public enum SMCError: Error, CustomStringConvertible {
    case serviceNotFound
    case openFailed(kern_return_t)
    case keyNotFound(String)
    case callFailed(String, kern_return_t)
    case smcRejected(String, UInt8)
    case invalidValue(String)

    public var description: String {
        switch self {
        case .serviceNotFound: "AppleSMC service not found"
        case .openFailed(let code): "Cannot open SMC: \(String(cString: mach_error_string(code)))"
        case .keyNotFound(let key): "SMC key \(key) not found"
        case .callFailed(let key, let code): "[\(key)] IOKit error: \(String(cString: mach_error_string(code)))"
        case .smcRejected(let key, let code): "[\(key)] rejected by SMC (code 0x\(String(code, radix: 16)))"
        case .invalidValue(let value): "Invalid value: \(value)"
        }
    }
}

public final class SMC {
    private enum Command: UInt8 {
        case readBytes = 5
        case writeBytes = 6
        case readIndex = 8
        case readKeyInfo = 9
    }

    private static let kernelIndex: UInt32 = 2
    private static let keyNotFound: UInt8 = 0x84

    private var connection: io_connect_t = 0
    lazy var usesLowercaseModeKey = (try? read("F0md")) != nil

    public init() throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { throw SMCError.serviceNotFound }
        defer { IOObjectRelease(service) }
        let result = IOServiceOpen(service, mach_task_self_, 0, &connection)
        guard result == kIOReturnSuccess else { throw SMCError.openFailed(result) }
    }

    deinit {
        IOServiceClose(connection)
    }

    public func read(_ key: String) throws -> SMCValue {
        var input = SMCKeyData()
        input.key = Self.fourCharCode(key)
        input.command = Command.readKeyInfo.rawValue
        let info = try call(key, &input).keyInfo

        input.keyInfo.dataSize = info.dataSize
        input.command = Command.readBytes.rawValue
        let output = try call(key, &input)

        let all = withUnsafeBytes(of: output.bytes) { Array($0) }
        return SMCValue(key: key, type: Self.string(info.dataType), bytes: Array(all.prefix(Int(info.dataSize))))
    }

    public func number(_ key: String) -> Double? {
        try? read(key).number
    }

    public func allKeys() -> [String] {
        let count = UInt32(number("#KEY") ?? 0)
        return (0..<count).compactMap { index in
            var input = SMCKeyData()
            input.command = Command.readIndex.rawValue
            input.data32 = index
            return (try? call("#KEY", &input)).map { Self.string($0.key) }
        }
    }

    public func write(_ value: SMCValue) throws {
        var input = SMCKeyData()
        input.key = Self.fourCharCode(value.key)
        input.command = Command.writeBytes.rawValue
        input.keyInfo.dataSize = UInt32(value.bytes.count)
        withUnsafeMutableBytes(of: &input.bytes) { buffer in
            for (index, byte) in value.bytes.prefix(32).enumerated() { buffer[index] = byte }
        }
        _ = try call(value.key, &input)
    }

    private func call(_ key: String, _ input: inout SMCKeyData) throws -> SMCKeyData {
        var output = SMCKeyData()
        var outputSize = MemoryLayout<SMCKeyData>.stride
        let result = IOConnectCallStructMethod(
            connection, Self.kernelIndex, &input, MemoryLayout<SMCKeyData>.stride, &output, &outputSize
        )
        guard result == kIOReturnSuccess else { throw SMCError.callFailed(key, result) }
        if output.result == Self.keyNotFound { throw SMCError.keyNotFound(key) }
        guard output.result == 0 else { throw SMCError.smcRejected(key, output.result) }
        return output
    }

    private static func fourCharCode(_ key: String) -> UInt32 {
        key.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    private static func string(_ code: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8(code >> $0 & 0xff) }, encoding: .ascii) ?? "????"
    }
}
