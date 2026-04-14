import SwiftUI

struct TimersColumn: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            timerTable
            if let rt = selected {
                Divider()
                editor(for: rt)
                Divider()
                runControls(for: rt)
            } else {
                Text("Select a timer or add a new one.")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(minWidth: 320, idealWidth: 360, maxHeight: .infinity, alignment: .top)
    }

    private var selected: TimerRuntime? {
        guard let id = vm.timers.selectedID else { return nil }
        return vm.timers.find(id)
    }

    private var header: some View {
        HStack {
            Text("TIMERS").font(.headline)
            Spacer()
            Text("\(vm.budget.activeTimerCount)/\(vm.budget.budget.recommendedTimerSlots)")
                .font(.caption.monospacedDigit())
                .foregroundColor(vm.budget.isOverTimerBudget ? .red : .secondary)
                .help("Active timers / recommended cap")
            Button(action: { vm.timers.addTimer() }) { Image(systemName: "plus") }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
    }

    private var timerTable: some View {
        List(selection: Binding(
            get: { vm.timers.selectedID },
            set: { vm.timers.selectedID = $0 }
        )) {
            ForEach(vm.timers.runtimes) { rt in
                HStack {
                    Image(systemName: stateIcon(rt.state))
                        .foregroundColor(stateColor(rt.state))
                    VStack(alignment: .leading) {
                        Text(rt.config.name).font(.system(size: 13, weight: .medium))
                        Text(TimerConfig.formatRemaining(rt.remaining))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(action: { vm.timers.removeTimer(rt.id) }) {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                }
                .tag(rt.id as UUID?)
            }
        }
        .frame(minHeight: 120, maxHeight: 200)
    }

    private func stateIcon(_ s: TimerRuntime.State) -> String {
        switch s {
        case .stopped: return "stop.circle"
        case .running: return "play.circle.fill"
        case .paused:  return "pause.circle.fill"
        case .preview: return "eye.circle"
        }
    }
    private func stateColor(_ s: TimerRuntime.State) -> Color {
        switch s {
        case .stopped: return .secondary
        case .running: return .green
        case .paused:  return .orange
        case .preview: return .blue
        }
    }

    // MARK: Editor

    private func editor(for rt: TimerRuntime) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Configuration").font(.subheadline).bold()
            HStack {
                Text("Name").frame(width: 70, alignment: .leading)
                TextField("Name", text: bindingForName(rt))
                    .textFieldStyle(.roundedBorder)
            }
            Toggle("Show name beside timer", isOn: bindingForShowName(rt))
            Toggle("Sync markdown (hide during run, show on popup, stay visible at end)",
                   isOn: bindingForSyncMarkdown(rt))

            HStack {
                Text("Duration").frame(width: 70, alignment: .leading)
                DurationField(seconds: bindingForDuration(rt))
            }
            HStack {
                Text("Anchor").frame(width: 70, alignment: .leading)
                Picker("", selection: bindingForAnchor(rt)) {
                    ForEach(AnchorPoint.allCases, id: \.self) { Text($0.display).tag($0) }
                }
                .pickerStyle(.menu)
            }
            HStack {
                Text("Font").frame(width: 70, alignment: .leading)
                Picker("", selection: bindingForFontFamily(rt)) {
                    ForEach(FontCatalog.families, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
            }
            HStack {
                Text("Size").frame(width: 70, alignment: .leading)
                IntField(value: bindingForFontSize(rt), range: 8...96, width: 50)
                Stepper("", value: bindingForFontSize(rt), in: 8...96)
                    .labelsHidden()
                Text("px").foregroundColor(.secondary)
            }
            HStack {
                Text("Start overlay").frame(width: 90, alignment: .leading)
                Picker("", selection: bindingForStartOverlay(rt)) {
                    Text("2 s").tag(2)
                    Text("5 s").tag(5)
                    Text("10 s").tag(10)
                }
                .pickerStyle(.segmented)
            }
            popupSection(for: rt)
        }
    }

    private func popupSection(for rt: TimerRuntime) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Popups").font(.subheadline).bold()
                Spacer()
                Button(action: {
                    vm.timers.updateConfig(rt.id) { c in
                        c.popups.append(PopupSchedule(kind: .recurring, interval: 60, duration: 3))
                    }
                }) { Image(systemName: "plus.circle") }
                    .buttonStyle(.borderless)
            }
            ForEach(Array(rt.config.popups.enumerated()), id: \.offset) { idx, pop in
                PopupRow(
                    pop: pop,
                    onChange: { newVal in
                        vm.timers.updateConfig(rt.id) { c in
                            if idx < c.popups.count { c.popups[idx] = newVal }
                        }
                    },
                    onRemove: {
                        vm.timers.updateConfig(rt.id) { c in
                            if idx < c.popups.count { c.popups.remove(at: idx) }
                        }
                    }
                )
            }
            if rt.config.popups.isEmpty {
                Text("No popups — timer auto-hides after start overlay")
                    .font(.caption2).foregroundColor(.secondary)
            }
        }
    }

    // MARK: Run controls

    private func runControls(for rt: TimerRuntime) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Show preview") { vm.timerEngine.showPreview(rt.id) }
                Button("Hide preview") { vm.timerEngine.hidePreview(rt.id) }
                Spacer()
                Text("On Mac: \(TimerConfig.formatRemaining(rt.remaining))")
                    .font(.system(.body, design: .monospaced))
            }
            HStack(spacing: 8) {
                Button(action: {
                    if rt.state == .paused {
                        vm.timerEngine.resumeTimer(rt.id)
                    } else {
                        vm.timerEngine.startTimer(rt.id)
                    }
                }) {
                    Label(rt.state == .paused ? "Resume" : "Start",
                          systemImage: "play.fill").font(.title3)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: [.command, .shift])

                Button(action: { vm.timerEngine.pauseTimer(rt.id) }) {
                    Label("Pause", systemImage: "pause.fill").font(.title3)
                }
                .buttonStyle(.bordered)
                .disabled(rt.state != .running)

                Button(action: { vm.timerEngine.resetTimer(rt.id) }) {
                    Label("Reset", systemImage: "arrow.counterclockwise").font(.title3)
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.escape, modifiers: [])
            }
        }
    }

    // MARK: Bindings (verbose but explicit — `vm.timers.updateConfig` does the persist hop)

    private func bindingForName(_ rt: TimerRuntime) -> Binding<String> {
        Binding(get: { rt.config.name },
                set: { v in vm.timers.updateConfig(rt.id) { $0.name = v } })
    }
    private func bindingForShowName(_ rt: TimerRuntime) -> Binding<Bool> {
        Binding(get: { rt.config.showName },
                set: { v in vm.timers.updateConfig(rt.id) { $0.showName = v } })
    }
    private func bindingForDuration(_ rt: TimerRuntime) -> Binding<Int> {
        Binding(get: { rt.config.durationSeconds },
                set: { v in vm.timers.updateConfig(rt.id) { $0.durationSeconds = v } })
    }
    private func bindingForAnchor(_ rt: TimerRuntime) -> Binding<AnchorPoint> {
        Binding(get: { rt.config.anchor },
                set: { v in vm.timers.updateConfig(rt.id) { $0.anchor = v } })
    }
    private func bindingForFontFamily(_ rt: TimerRuntime) -> Binding<String> {
        Binding(get: { rt.config.fontFamily },
                set: { v in vm.timers.updateConfig(rt.id) { $0.fontFamily = v } })
    }
    private func bindingForFontSize(_ rt: TimerRuntime) -> Binding<Int> {
        Binding(get: { rt.config.fontSize },
                set: { v in vm.timers.updateConfig(rt.id) { $0.fontSize = v } })
    }
    private func bindingForColor(_ rt: TimerRuntime) -> Binding<InkColor> {
        Binding(get: { rt.config.color },
                set: { v in vm.timers.updateConfig(rt.id) { $0.color = v } })
    }
    private func bindingForStartOverlay(_ rt: TimerRuntime) -> Binding<Int> {
        Binding(get: { rt.config.startOverlaySeconds },
                set: { v in vm.timers.updateConfig(rt.id) { $0.startOverlaySeconds = v } })
    }
    private func bindingForSyncMarkdown(_ rt: TimerRuntime) -> Binding<Bool> {
        Binding(get: { rt.config.syncMarkdown },
                set: { v in vm.timers.updateConfig(rt.id) { $0.syncMarkdown = v } })
    }
}

// MARK: - Helpers

private struct DurationField: View {
    @Binding var seconds: Int
    var body: some View {
        HStack(spacing: 4) {
            field("H", value: hBinding)
            field("M", value: mBinding)
            field("S", value: sBinding)
        }
    }
    private func field(_ label: String, value: Binding<Int>) -> some View {
        HStack(spacing: 2) {
            TextField(label, value: value, formatter: NumberFormatter())
                .frame(width: 36)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
            Text(label).font(.caption).foregroundColor(.secondary)
        }
    }
    private var hBinding: Binding<Int> {
        Binding(get: { seconds / 3600 },
                set: { seconds = $0 * 3600 + (seconds % 3600) })
    }
    private var mBinding: Binding<Int> {
        Binding(get: { (seconds % 3600) / 60 },
                set: { seconds = (seconds / 3600) * 3600 + $0 * 60 + (seconds % 60) })
    }
    private var sBinding: Binding<Int> {
        Binding(get: { seconds % 60 },
                set: { seconds = (seconds / 60) * 60 + $0 })
    }
}

private struct PopupRow: View {
    let pop: PopupSchedule
    let onChange: (PopupSchedule) -> Void
    let onRemove: () -> Void

    private var intervalMinutes: Int { pop.interval / 60 }
    private var intervalSeconds: Int { pop.interval % 60 }

    var body: some View {
        HStack(spacing: 3) {
            Picker("", selection: Binding(
                get: { pop.kind },
                set: { onChange(PopupSchedule(kind: $0, interval: pop.interval, duration: pop.duration)) }
            )) {
                Text("once").tag(PopupSchedule.Kind.oneShot)
                Text("every").tag(PopupSchedule.Kind.recurring)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(width: 70)

            miniField(intervalMinutes) { m in
                onChange(PopupSchedule(kind: pop.kind, interval: m * 60 + intervalSeconds, duration: pop.duration))
            }
            Text("m").font(.caption2).foregroundColor(.secondary)
            miniField(intervalSeconds) { s in
                onChange(PopupSchedule(kind: pop.kind, interval: intervalMinutes * 60 + s, duration: pop.duration))
            }
            Text("s").font(.caption2).foregroundColor(.secondary)

            Text("for").font(.caption2).foregroundColor(.secondary)
            miniField(pop.duration) { d in
                onChange(PopupSchedule(kind: pop.kind, interval: pop.interval, duration: d))
            }
            Text("s").font(.caption2).foregroundColor(.secondary)

            Spacer(minLength: 2)
            Button(action: onRemove) { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
        }
        .font(.caption)
    }

    private func miniField(_ value: Int, onSet: @escaping (Int) -> Void) -> some View {
        let b = Binding<Int>(get: { value }, set: onSet)
        return TextField("", value: b, formatter: NumberFormatter())
            .frame(width: 32)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
    }
}
