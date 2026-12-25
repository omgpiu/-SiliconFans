import Foundation
import SMCKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let usage = """
    Usage:
      fanctl status                  fan speeds, modes and temperatures
      sudo fanctl set <fan|all> <rpm> pin fan speed (fans are numbered from 1; clamped to min…max)
      sudo fanctl auto               hand fan control back to macOS
    """

func printStatus(_ smc: SMC) {
    for fan in smc.fans() {
        print(
            "Fan \(fan.number): \(Int(fan.actual)) rpm (min \(Int(fan.minimum)), max \(Int(fan.maximum)), "
                + "target \(Int(fan.target)), \(fan.isManual ? "manual" : "auto"))"
        )
    }
    let temperatures = smc.temperatures(smc.discoverSensors())
    for (name, value) in [("CPU", temperatures.cpu), ("GPU", temperatures.gpu)] {
        print("\(name): \(value.map { String(format: "%.1f °C", $0) } ?? "n/a")")
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
let smc: SMC
do { smc = try SMC() } catch { fail("\(error)") }

if ["set", "auto"].contains(arguments.first ?? ""), geteuid() != 0 {
    fail("'\(arguments[0])' needs root: run it with sudo")
}

do {
    switch arguments.first {
    case "status", nil:
        printStatus(smc)
    case "set":
        guard arguments.count == 3, let rpm = Double(arguments[2]), rpm.isFinite else { fail(usage) }
        let fans: [Int]
        if arguments[1] == "all" {
            fans = Array(0..<smc.fanCount)
        } else if let fan = Int(arguments[1]), fan >= 1, fan <= smc.fanCount {
            fans = [fan - 1]
        } else {
            fail("No fan '\(arguments[1])'. This Mac has \(smc.fanCount) fan(s).")
        }
        for fan in fans {
            print("Fan \(fan + 1): \(Int(try smc.setSpeed(fan: fan, rpm: rpm))) rpm")
        }
    case "auto":
        try smc.restoreAutomatic()
        print("Fan control returned to macOS")
    default:
        fail(usage)
    }
} catch {
    fail("\(error)")
}
