import Foundation
import SMCKit

@MainActor
final class FanModel: ObservableObject {
    @Published private(set) var fans: [Fan] = []
    @Published private(set) var temperatures = Temperatures.unknown
    @Published private(set) var errorMessage: String?
    @Published private(set) var isBusy = false
    @Published var requestedRPM: Double = 0

    private let smc: SMC?
    private let sensors: SensorKeys?
    private let fanctlPath = Bundle.main.path(forAuxiliaryExecutable: "fanctl") ?? ""
    private var timer: Timer?

    var isManual: Bool { fans.contains(where: \.isManual) }

    var range: ClosedRange<Double> {
        let minimum = fans.map(\.minimum).max() ?? 0
        let maximum = fans.map(\.maximum).min() ?? 0
        return minimum < maximum ? minimum...maximum : 0...1
    }

    init() {
        do {
            let smc = try SMC()
            self.smc = smc
            sensors = smc.discoverSensors()
        } catch {
            smc = nil
            sensors = nil
            errorMessage = "\(error)"
        }
        refresh()
        requestedRPM = range.lowerBound
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        guard let smc, let sensors else { return }
        fans = smc.fans()
        temperatures = smc.temperatures(sensors)
    }

    func apply() {
        runPrivileged(["set", "all", String(Int(requestedRPM))])
    }

    func restoreAutomatic() {
        runPrivileged(["auto"])
    }

    func restoreAutomaticBeforeQuit() {
        refresh()
        guard isManual else { return }
        _ = Self.runAsAdministrator(fanctlPath, ["auto"])
    }

    private func runPrivileged(_ arguments: [String]) {
        isBusy = true
        errorMessage = nil
        let path = fanctlPath
        Task {
            errorMessage = await Task.detached { Self.runAsAdministrator(path, arguments) }.value
            isBusy = false
            refresh()
        }
    }

    nonisolated private static func runAsAdministrator(_ path: String, _ arguments: [String]) -> String? {
        let command = ([path] + arguments).map(shellQuoted).joined(separator: " ")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        let prompt = "SiliconFans wants to change fan speed."
        process.arguments = [
            "-e",
            "do shell script \(appleScriptQuoted(command)) with prompt \(appleScriptQuoted(prompt)) with administrator privileges",
        ]
        let errors = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        do {
            try process.run()
        } catch {
            return error.localizedDescription
        }
        let data = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus != 0 else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        if text.contains("(-128)") { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated private static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    nonisolated private static func appleScriptQuoted(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
