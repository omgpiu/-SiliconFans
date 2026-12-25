import Foundation

public struct Temperatures: Sendable {
    public let cpu: Double?
    public let gpu: Double?

    public static let unknown = Temperatures(cpu: nil, gpu: nil)
}

public struct SensorKeys: Sendable {
    let cpu: [String]
    let gpu: [String]
}

enum M3Sensors {
    static let cpu = ["Tf04", "Tf09", "Tf0A", "Tf0B", "Tf0D", "Tf0E", "Tf44", "Tf49", "Tf4A", "Tf4B", "Tf4D", "Tf4E"]
    static let gpu = ["Tf14", "Tf18", "Tf19", "Tf1A", "Tf24", "Tf28", "Tf29", "Tf2A"]
}

extension SMC {
    private static let plausibleCelsius = 10.0...130.0

    public func discoverSensors() -> SensorKeys {
        let temperatureKeys = allKeys().filter { key in
            key.hasPrefix("T") && (try? read(key))?.type == "flt "
        }
        let cpu = temperatureKeys.filter { $0.hasPrefix("Tp") || $0.hasPrefix("Te") }
        let gpu = temperatureKeys.filter { $0.hasPrefix("Tg") }
        return SensorKeys(
            cpu: cpu + M3Sensors.cpu.filter(temperatureKeys.contains),
            gpu: gpu + M3Sensors.gpu.filter(temperatureKeys.contains)
        )
    }

    public func temperatures(_ sensors: SensorKeys) -> Temperatures {
        Temperatures(cpu: average(sensors.cpu), gpu: average(sensors.gpu))
    }

    private func average(_ keys: [String]) -> Double? {
        let values = keys.compactMap(number).filter(Self.plausibleCelsius.contains)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}
