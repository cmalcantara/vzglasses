import SwiftUI
import AppKit
import Charts

struct StatusColumn: View {
    @EnvironmentObject var vm: AppViewModel
    @ObservedObject var logger = Logger.shared

    private let brightnessLadder: [Int] = [0, 1, 2, 3, 5, 7, 10, 15, 20, 25, 30, 40, 50]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("STATUS").font(.headline)
            connectionSection
            Divider()
            brightnessSection
            Divider()
            BatterySection(monitor: vm.battery, glasses: vm.glasses)
            Divider()
            statsSection
            Divider()
            logSection
        }
        .padding(10)
        .frame(minWidth: 300, idealWidth: 340)
    }

    private var brightnessSection: some View {
        let current = vm.glasses.brightness
        let idx = brightnessLadder.firstIndex(of: current) ?? closestIndex(current)
        let binding = Binding<Double>(
            get: { Double(idx) },
            set: { newVal in
                let i = max(0, min(brightnessLadder.count - 1, Int(newVal.rounded())))
                let value = brightnessLadder[i]
                vm.glasses.setBrightness(value)
                AppStore.shared.mutate { $0.lastBrightness = value }
            }
        )
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Brightness").font(.subheadline).bold()
                Spacer()
                Text("\(current)").monospacedDigit().foregroundColor(.secondary)
            }
            Slider(value: binding, in: 0...Double(brightnessLadder.count - 1), step: 1)
            HStack {
                Text("0").font(.caption2).foregroundColor(.secondary)
                Spacer()
                Text("50").font(.caption2).foregroundColor(.secondary)
            }
        }
    }

    private func closestIndex(_ value: Int) -> Int {
        var best = 0; var bestDist = Int.max
        for (i, v) in brightnessLadder.enumerated() {
            let d = abs(v - value)
            if d < bestDist { bestDist = d; best = i }
        }
        return best
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Bluetooth").font(.subheadline).bold()
            HStack {
                Circle()
                    .fill(vm.glasses.isConnected ? Color.green : Color.red)
                    .frame(width: 10, height: 10)
                Text(vm.glasses.isConnected
                     ? "Connected: \(vm.glasses.connectedDeviceName)"
                     : (vm.glasses.isScanning ? "Scanning…" : "Not connected"))
                    .font(.system(size: 12))
                Spacer()
            }
            HStack {
                Button(vm.glasses.isScanning ? "Stop scan" : "Scan") {
                    vm.glasses.isScanning ? vm.glasses.stopScan() : vm.glasses.startScan()
                }
                .keyboardShortcut("k", modifiers: [.command])
                Button("Disconnect") { vm.glasses.disconnect() }
                    .disabled(!vm.glasses.isConnected)
            }
            if !vm.glasses.scannedPeripherals.isEmpty && !vm.glasses.isConnected {
                Text("Discovered").font(.caption).foregroundColor(.secondary)
                VStack(spacing: 2) {
                    ForEach(vm.glasses.scannedPeripherals) { p in
                        HStack {
                            Image(systemName: "eyeglasses")
                            Text(p.name).font(.system(size: 12))
                            Spacer()
                            Button("Connect") { vm.glasses.connect(to: p) }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 4)
                        .background(Color.black.opacity(0.05))
                        .cornerRadius(4)
                    }
                }
            }
        }
    }

    private var statsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            row("Connected", vm.glasses.isConnected ? "Yes" : "No",
                color: vm.glasses.isConnected ? .green : .red)
            row("Device", vm.glasses.connectedDeviceName.isEmpty ? "—" : vm.glasses.connectedDeviceName)
            row("Firmware", vm.glasses.firmwareVersion.isEmpty ? "—" : vm.glasses.firmwareVersion)
            row("Status bar", vm.glasses.statusBarHidden ? "Hidden" : "Visible")
            row("Has control", vm.glasses.hasControl ? "Yes" : "No")
            if let err = vm.glasses.lastError {
                Text(err).foregroundColor(.red).font(.caption)
            }
        }
        .font(.system(size: 12))
    }

    private func row(_ label: String, _ value: String, color: Color = .primary) -> some View {
        HStack {
            Text(label).foregroundColor(.secondary)
            Spacer()
            Text(value).foregroundColor(color)
        }
    }

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("LOGS").font(.subheadline).bold()
                Spacer()
                Button("Clear") { logger.clear() }
                Button("Show file") { showLogFile() }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(logger.entries) { entry in
                            LogRow(entry: entry).id(entry.id)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color.black.opacity(0.05))
                .cornerRadius(4)
                .frame(minHeight: 200)
                .onChange(of: logger.entries.count) { _ in
                    if let last = logger.entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            Text(logger.logFileURL.path)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func showLogFile() {
        NSWorkspace.shared.activateFileViewerSelecting([logger.logFileURL])
    }
}

private struct BatterySection: View {
    @ObservedObject var monitor: BatteryMonitor
    @ObservedObject var glasses: GlassesController

    private var selectedID: String {
        monitor.selectedDeviceID
            ?? (glasses.connectedDeviceName.isEmpty ? "" : glasses.connectedDeviceName)
    }

    private var samples: [BatterySample] {
        monitor.samples(for: selectedID)
    }

    private var currentLevel: Int {
        if selectedID == glasses.connectedDeviceName && glasses.isConnected {
            return glasses.batteryLevel
        }
        return samples.last?.level ?? glasses.batteryLevel
    }

    private var currentMAh: Double {
        BatteryMonitor.mAh(from: currentLevel)
    }

    private var prediction: (minutes: Int, slopePctPerHour: Double)? {
        monitor.prediction(for: selectedID, currentLevel: currentLevel)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Battery").font(.subheadline).bold()
                Spacer()
                deviceMenu
            }

            headlineRow
            ProgressView(value: Double(currentLevel), total: 100)

            predictionRow

            chart

            HStack {
                Button("Reset") { monitor.reset(deviceID: selectedID.isEmpty ? nil : selectedID) }
                    .disabled(samples.isEmpty)
                Spacer()
                Button("Export…") {
                    if let url = monitor.exportSnapshot() {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
                .disabled(monitor.histories.isEmpty)
            }
            .font(.caption)
        }
        .font(.system(size: 12))
    }

    // MARK: Subviews

    @ViewBuilder
    private var deviceMenu: some View {
        let ids = allDeviceIDs()
        if ids.count > 1 {
            Picker("", selection: Binding(
                get: { selectedID },
                set: { monitor.selectedDeviceID = $0 }
            )) {
                ForEach(ids, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: 140)
        } else if !selectedID.isEmpty {
            Text(selectedID).foregroundColor(.secondary).font(.caption)
        }
    }

    private func allDeviceIDs() -> [String] {
        var set = Set(monitor.deviceIDs())
        if !glasses.connectedDeviceName.isEmpty {
            set.insert(glasses.connectedDeviceName)
        }
        return set.sorted()
    }

    private var headlineRow: some View {
        HStack {
            Text("\(currentLevel)%")
                .font(.title2).monospacedDigit()
                .foregroundColor(levelColor(currentLevel))
            Text(String(format: "· %.0f mAh", currentMAh))
                .font(.system(.callout, design: .monospaced))
                .foregroundColor(.secondary)
            Spacer()
            if glasses.isCharging {
                Label("Charging", systemImage: "bolt.fill").foregroundColor(.yellow)
            }
        }
    }

    private var predictionRow: some View {
        HStack(spacing: 10) {
            if let p = prediction {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Time remaining").font(.caption2).foregroundColor(.secondary)
                    Text(BatteryMonitor.formatDuration(minutes: p.minutes))
                        .font(.system(.callout, design: .monospaced))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Drain rate").font(.caption2).foregroundColor(.secondary)
                    Text(String(format: "%.1f %%/h", p.slopePctPerHour))
                        .font(.system(.callout, design: .monospaced))
                        .foregroundColor(.orange)
                }
            } else {
                Text("Need more samples to predict runtime.")
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
            }
        }
    }

    @ViewBuilder
    private var chart: some View {
        if samples.count >= 2 {
            Chart(samples) { s in
                AreaMark(
                    x: .value("t", s.date),
                    yStart: .value("min", 0.0),
                    yEnd:   .value("mAh", BatteryMonitor.mAh(from: s.level))
                )
                .foregroundStyle(.green.opacity(0.18))
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("t", s.date),
                    y: .value("mAh", BatteryMonitor.mAh(from: s.level))
                )
                .foregroundStyle(.green)
                .interpolationMethod(.monotone)

                if s.charging {
                    PointMark(
                        x: .value("t", s.date),
                        y: .value("mAh", BatteryMonitor.mAh(from: s.level))
                    )
                    .foregroundStyle(.yellow)
                    .symbolSize(10)
                }
            }
            .chartYScale(domain: 0...BatteryMonitor.nominalCapacity_mAh)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 60, 120]) { v in
                    AxisGridLine()
                    AxisValueLabel {
                        if let d = v.as(Double.self) {
                            Text("\(Int(d))").font(.caption2)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .frame(height: 110)
        } else {
            Text("Chart appears once 2+ battery samples are recorded.")
                .font(.caption).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .center)
                .background(Color.black.opacity(0.04))
                .cornerRadius(4)
        }
    }

    private func levelColor(_ l: Int) -> Color {
        switch l {
        case ..<10:  return .red
        case ..<25:  return .orange
        default:     return .primary
        }
    }
}

private struct LogRow: View {
    let entry: LogEntry
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Text(formatter.string(from: entry.timestamp))
                .foregroundColor(.secondary)
            Text(entry.level.rawValue)
                .foregroundColor(color(entry.level))
                .frame(width: 40, alignment: .leading)
            Text(entry.category)
                .foregroundColor(.blue)
                .frame(width: 80, alignment: .leading)
            Text(entry.message)
                .foregroundColor(.primary)
            Spacer(minLength: 0)
        }
        .font(.system(size: 10, design: .monospaced))
        .padding(.horizontal, 4)
    }
    private func color(_ l: LogLevel) -> Color {
        switch l {
        case .debug: return .gray
        case .info:  return .green
        case .warn:  return .orange
        case .error: return .red
        }
    }
}
