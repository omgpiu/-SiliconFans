import SMCKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: FanModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if model.fans.isEmpty {
                Text("No fans found. This Mac may be fanless (MacBook Air).")
                    .foregroundStyle(.secondary)
            }

            ForEach(model.fans) { fan in
                FanRow(fan: fan)
            }

            if !model.fans.isEmpty {
                Divider()
                controls
            }

            if let error = model.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            }

            Text("Changing fan speed asks for an administrator password. On quit the app offers to return control to macOS; a restart always does.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(20)
        .frame(width: 420)
    }

    private var header: some View {
        HStack(spacing: 24) {
            TemperatureView(title: "CPU", value: model.temperatures.cpu)
            TemperatureView(title: "GPU", value: model.temperatures.gpu)
            Spacer()
            Label(
                model.isManual ? "Manual" : "Automatic",
                systemImage: model.isManual ? "hand.raised.fill" : "checkmark.circle.fill"
            )
            .font(.headline)
            .foregroundStyle(model.isManual ? .orange : .green)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("All fans: \(Int(model.requestedRPM)) rpm").monospacedDigit()
            Slider(value: $model.requestedRPM, in: model.range, step: 100)
            HStack {
                Button("Apply") { model.apply() }
                    .keyboardShortcut(.defaultAction)
                Button("Automatic") { model.restoreAutomatic() }
                Spacer()
                if model.isBusy { ProgressView().controlSize(.small) }
            }
            .disabled(model.isBusy)
        }
    }
}

private struct FanRow: View {
    let fan: Fan

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Fan \(fan.number)").font(.headline)
                Spacer()
                Text("\(Int(fan.actual)) rpm").monospacedDigit()
            }
            ProgressView(
                value: min(max(fan.actual, fan.minimum), fan.maximum) - fan.minimum,
                total: max(fan.maximum - fan.minimum, 1)
            )
            Text("min \(Int(fan.minimum)) · max \(Int(fan.maximum)) · target \(Int(fan.target))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

private struct TemperatureView: View {
    let title: String
    let value: Double?

    var body: some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.map { String(format: "%.0f °C", $0) } ?? "—").font(.title2).monospacedDigit()
        }
    }
}
