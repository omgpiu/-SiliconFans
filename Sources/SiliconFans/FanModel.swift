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
        _ = Self.runFanctl(fanctlPath, ["auto"])
    }

    private func runPrivileged(_ arguments: [String]) {
        isBusy = true
        errorMessage = nil
        let path = fanctlPath
        Task {
            errorMessage = await Task.detached { Self.runFanctl(path, arguments) }.value
            isBusy = false
            refresh()
        }
    }

    nonisolated private static let installedFanctl = "/usr/local/libexec/siliconfans/fanctl"
    nonisolated private static let sudoersFile = "/etc/sudoers.d/siliconfans"

    nonisolated private static func runFanctl(_ bundledFanctl: String, _ arguments: [String]) -> String? {
        let fileManager = FileManager.default
        let isInstalled = fileManager.fileExists(atPath: sudoersFile)
            && fileManager.contentsEqual(atPath: bundledFanctl, andPath: installedFanctl)
        if isInstalled {
            return run("/usr/bin/sudo", ["-n", installedFanctl] + arguments)
        }

        let directory = (installedFanctl as NSString).deletingLastPathComponent
        let rule = "\(NSUserName()) ALL=(root) NOPASSWD: \(installedFanctl)"
        let install = [
            "install -d -o root -g wheel -m 755 \(shellQuoted(directory))",
            "install -o root -g wheel -m 755 \(shellQuoted(bundledFanctl)) \(shellQuoted(installedFanctl))",
            "printf '%s\\n' \(shellQuoted(rule)) > \(sudoersFile).tmp",
            "chmod 440 \(sudoersFile).tmp",
            "visudo -cf \(sudoersFile).tmp",
            "mv \(sudoersFile).tmp \(sudoersFile)",
            ([installedFanctl] + arguments).map(shellQuoted).joined(separator: " "),
        ].joined(separator: " && ")
        let prompt = "SiliconFans needs your password once to control fans without asking again."
        return run("/usr/bin/osascript", [
            "-e",
            "do shell script \(appleScriptQuoted(install)) with prompt \(appleScriptQuoted(prompt)) with administrator privileges",
        ])
    }

    nonisolated private static func run(_ executable: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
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
