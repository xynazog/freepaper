import SwiftUI

/// The menu-bar popover: master toggle, intensity, texture picker, and the
/// automation controls (snooze, schedule, battery, login). Bound to `AppState`.
struct MenuBarView: View {
    @ObservedObject var state: AppState

    private let columns = [GridItem(.flexible(), spacing: 10),
                           GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    snoozeSection
                    Divider()
                    intensitySection
                    Divider()
                    textureSection
                    Divider()
                    displaysSection
                    Divider()
                    exclusionSection
                    Divider()
                    scheduleSection
                    Divider()
                    automationToggles
                }
                .padding(14)
            }
            // A ScrollView inside a MenuBarExtra window has no intrinsic height
            // and collapses to ~0 with only a maxHeight. Pin a fixed height so
            // the scrollable settings (Intensity, Texture, Displays, …) show.
            .frame(height: 460)
            Divider()
            footer
                .padding(14)
        }
        .frame(width: 320)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: state.menuBarSymbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(state.isOverlayVisible ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text("MattePaper").font(.headline)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $state.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private var statusText: String {
        if !state.isEnabled { return "Paper off" }
        if state.isSnoozing {
            return "Snoozed until \(timeString(state.snoozeUntil))"
        }
        if state.isBatteryPaused { return "Paused — on battery" }
        if state.isExcludedAppFrontmost { return "Hidden for this app" }
        if !state.scheduleAllowsNow { return "Paused by schedule" }
        return "Paper on"
    }

    // MARK: - Snooze

    private var snoozeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Snooze").font(.subheadline.weight(.medium))
            if state.isSnoozing {
                HStack {
                    Label("Until \(timeString(state.snoozeUntil))", systemImage: "moon.zzz")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Resume now") { state.cancelSnooze() }
                        .controlSize(.small)
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(AppState.snoozeOptions, id: \.self) { minutes in
                        Button("\(minutes) min") { state.snooze(minutes: minutes) }
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(!state.isEnabled)
            }
        }
    }

    // MARK: - Intensity

    private var intensitySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Intensity").font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int((state.intensity * 100).rounded()))%")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $state.intensity, in: AppState.intensityRange) {
                Text("Intensity")
            } minimumValueLabel: {
                Text("15%").font(.caption2).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text("30%").font(.caption2).foregroundStyle(.secondary)
            }
            .disabled(!state.isEnabled)
        }
    }

    // MARK: - Textures

    private var textureSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Texture").font(.subheadline.weight(.medium))
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(TextureKind.catalog) { kind in
                    textureCell(kind)
                }
            }
        }
    }

    private func textureCell(_ kind: TextureKind) -> some View {
        let isSelected = state.selectedTexture == kind
        return Button {
            state.select(kind)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                TexturePreview(kind: kind)
                    .frame(height: 46)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: isSelected ? 2 : 0)
                    )
                Text(kind.displayName).font(.caption.weight(.medium)).lineLimit(1)
                Text(kind.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .opacity(kind.isAvailable ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!kind.isAvailable)
    }

    // MARK: - Displays

    private var displaysSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Displays").font(.subheadline.weight(.medium))
            Text("Global texture & intensity apply to all enabled displays.")
                .font(.caption2).foregroundStyle(.secondary)
            ForEach(state.displays) { display in
                Toggle(isOn: Binding(
                    get: { state.isDisplayEnabled(display.id) },
                    set: { state.setDisplay(display.id, enabled: $0) }
                )) {
                    Label(display.name, systemImage: "display")
                        .font(.caption)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(!state.isEnabled)
            }
        }
    }

    // MARK: - App exclusion

    private var exclusionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Hide for apps").font(.subheadline.weight(.medium))
                Spacer()
                addAppMenu
            }
            if state.excludedBundleIDs.isEmpty {
                Text("The overlay stays on for all apps.")
                    .font(.caption2).foregroundStyle(.secondary)
            } else {
                ForEach(state.excludedBundleIDs, id: \.self) { bundleID in
                    HStack(spacing: 6) {
                        if let icon = AppCatalog.icon(for: bundleID) {
                            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                        }
                        Text(AppCatalog.displayName(for: bundleID))
                            .font(.caption).lineLimit(1)
                        Spacer()
                        Button {
                            state.removeExcludedApp(bundleID)
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var addAppMenu: some View {
        Menu {
            let candidates = AppCatalog.runningApps()
                .filter { !state.excludedBundleIDs.contains($0.bundleID) }
            ForEach(candidates) { app in
                Button(app.name) { state.addExcludedApp(app.bundleID) }
            }
            if !candidates.isEmpty { Divider() }
            Button("Choose from Applications…") {
                if let id = AppCatalog.chooseApplication() { state.addExcludedApp(id) }
            }
        } label: {
            Label("Add", systemImage: "plus")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .controlSize(.small)
    }

    // MARK: - Schedule

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Schedule").font(.subheadline.weight(.medium))
            Picker("Schedule", selection: $state.scheduleMode) {
                ForEach(ScheduleMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch state.scheduleMode {
            case .off:
                Text("Follows the master toggle only.")
                    .font(.caption2).foregroundStyle(.secondary)
            case .custom:
                customScheduleControls
            case .solar:
                solarScheduleControls
            }
        }
    }

    private var customScheduleControls: some View {
        VStack(spacing: 6) {
            HStack {
                Text("On at").font(.caption).foregroundStyle(.secondary)
                Spacer()
                DatePicker("", selection: minutesBinding(\.customOnMinutes),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            HStack {
                Text("Off at").font(.caption).foregroundStyle(.secondary)
                Spacer()
                DatePicker("", selection: minutesBinding(\.customOffMinutes),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
        }
    }

    private var solarScheduleControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("When", selection: $state.solarDuringDay) {
                Text("At night").tag(false)
                Text("During day").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if state.location.isAuthorized || state.location.coordinate != nil {
                Label("Using your location", systemImage: "location.fill")
                    .font(.caption2).foregroundStyle(.secondary)
            } else if state.location.isDenied {
                Text("Location denied — enter coordinates:")
                    .font(.caption2).foregroundStyle(.secondary)
                manualCoordinateFields
            } else {
                Button {
                    state.location.requestIfNeeded()
                } label: {
                    Label("Use my location", systemImage: "location")
                }
                .controlSize(.small)
            }
        }
    }

    private var manualCoordinateFields: some View {
        HStack(spacing: 6) {
            TextField("Lat", value: optionalDoubleBinding(\.manualLatitude), format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 90)
            TextField("Lon", value: optionalDoubleBinding(\.manualLongitude), format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 90)
        }
    }

    // MARK: - Toggles

    private var automationToggles: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Pause on battery", isOn: $state.pauseOnBattery)
            Toggle("Launch at login", isOn: $state.launchAtLogin)
        }
        .toggleStyle(.switch)
        .font(.subheadline)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Label("Toggle: \(DefaultHotKey.displayString)", systemImage: "keyboard")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .controlSize(.small)
        }
    }

    // MARK: - Helpers

    private func timeString(_ date: Date?) -> String {
        guard let date else { return "" }
        let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = .none
        return f.string(from: date)
    }

    /// Bridges a "minutes from midnight" Int setting to a `DatePicker` Date.
    private func minutesBinding(_ keyPath: ReferenceWritableKeyPath<AppState, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minutes = state[keyPath: keyPath]
                let start = Calendar.current.startOfDay(for: Date())
                return Calendar.current.date(byAdding: .minute, value: minutes, to: start) ?? start
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                state[keyPath: keyPath] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }

    private func optionalDoubleBinding(_ keyPath: ReferenceWritableKeyPath<AppState, Double?>) -> Binding<Double?> {
        Binding(
            get: { state[keyPath: keyPath] },
            set: { state[keyPath: keyPath] = $0 }
        )
    }
}
