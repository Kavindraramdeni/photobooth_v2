import SwiftUI

enum DashboardDestination: String, Identifiable {
    case startScreen
    case captureSettings
    case printLayout
    case sharing
    case camera
    case printer
    case gallery
    case operatorHub

    var id: String { rawValue }
}

/// LumaBooth-style visual iPad Event & Launch Dashboard with Apple SF Symbol cards.
struct EventDashboardView: View {
    @ObservedObject var camera: BuiltInCameraService
    @ObservedObject var printer: PrinterService
    @ObservedObject var subscriptions: SubscriptionManager
    @ObservedObject var api: SnapBoothAPI
    @ObservedObject var config: BoothExperienceConfig
    @ObservedObject var gallery: SessionGalleryStore

    @Binding var activeEvent: BoothEvent
    let onLaunchBooth: () -> Void

    @State private var activeSheet: DashboardDestination?

    private let gridColumns = [
        GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 18)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [Color(.systemGroupedBackground), activeEvent.primaryColor.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        heroLaunchCard
                        hardwareSummaryRow
                        dashboardTileGrid
                    }
                    .padding(24)
                    .frame(maxWidth: 1180)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("SnapBooth")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        SBTheme.hapticLight()
                        activeSheet = .operatorHub
                    } label: {
                        Label(
                            subscriptions.isProUnlocked ? subscriptions.activeTier.displayName : "Upgrade / Cloud",
                            systemImage: subscriptions.isProUnlocked ? "crown.fill" : "icloud.fill"
                        )
                    }
                }
            }
            .sheet(item: $activeSheet) { destination in
                sheetContent(for: destination)
            }
        }
    }

    private var heroLaunchCard: some View {
        SBGlassCard(cornerRadius: 28) {
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(activeEvent.primaryColor)
                        Text("ACTIVE EVENT")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }

                    Text(activeEvent.branding?.eventName ?? activeEvent.name)
                        .font(.system(size: 32, weight: .bold, design: .rounded))

                    Text(activeEvent.venue ?? "Ready for offline or cloud booth operation")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        SBStatusPill(
                            title: config.printLayout.rawValue,
                            systemImage: config.printLayout.systemImage,
                            statusColor: activeEvent.primaryColor
                        )
                        SBStatusPill(
                            title: "\(config.enabledModes.count) Modes",
                            systemImage: "square.grid.2x2.fill",
                            statusColor: .blue
                        )
                        SBStatusPill(
                            title: "\(gallery.sessions.count) Photos",
                            systemImage: "photo.stack.fill",
                            statusColor: .green
                        )
                    }
                    .padding(.top, 4)
                }

                Spacer()

                VStack(spacing: 10) {
                    SBPillButton(
                        title: "Launch Event",
                        systemImage: "play.fill",
                        tint: activeEvent.primaryColor
                    ) {
                        onLaunchBooth()
                    }
                    Text("Enters Full-Screen Kiosk")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(28)
        }
    }

    private var hardwareSummaryRow: some View {
        HStack(spacing: 14) {
            hardwareChip(
                title: "Camera",
                value: camera.activeSource.rawValue,
                systemImage: camera.activeSource.systemImage,
                color: camera.isRunning ? .green : .orange
            ) {
                activeSheet = .camera
            }

            hardwareChip(
                title: "Printer",
                value: printer.mode == .airPrint ? "AirPrint / WPS Pro" : "DNP USB Bridge",
                systemImage: printer.mode.systemImage,
                color: .blue
            ) {
                activeSheet = .printer
            }

            hardwareChip(
                title: "Cloud Sync",
                value: activeEvent.boothToken != nil ? "Connected" : "Offline Demo",
                systemImage: activeEvent.boothToken != nil ? "icloud.fill" : "internaldrive.fill",
                color: activeEvent.boothToken != nil ? .purple : .secondary
            ) {
                activeSheet = .operatorHub
            }
        }
    }

    private func hardwareChip(
        title: String,
        value: String,
        systemImage: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            SBTheme.hapticLight()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 40, height: 40)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var dashboardTileGrid: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Event Setup")
                .font(.title3.weight(.bold))

            LazyVGrid(columns: gridColumns, spacing: 18) {
                dashboardTile(
                    title: "Start Screen",
                    subtitle: config.startScreenStyle.rawValue,
                    systemImage: "sparkles.rectangle.stack.fill",
                    tint: .purple
                ) { activeSheet = .startScreen }

                dashboardTile(
                    title: "Capture Settings",
                    subtitle: "\(config.countdownSeconds)s timer · \(config.allowRetakes ? "Retakes on" : "No retakes")",
                    systemImage: "camera.fill",
                    tint: .pink
                ) { activeSheet = .captureSettings }

                dashboardTile(
                    title: "Print Layout",
                    subtitle: config.printLayout.rawValue,
                    systemImage: "rectangle.split.1x2.fill",
                    tint: .indigo
                ) { activeSheet = .printLayout }

                dashboardTile(
                    title: "Sharing",
                    subtitle: "QR, AirPrint, Email, SMS",
                    systemImage: "square.and.arrow.up.fill",
                    tint: .blue
                ) { activeSheet = .sharing }

                dashboardTile(
                    title: "Camera Setup",
                    subtitle: camera.activeSource.rawValue,
                    systemImage: "camera.aperture",
                    tint: .orange
                ) { activeSheet = .camera }

                dashboardTile(
                    title: "Printer Setup",
                    subtitle: "\(printer.copiesPerPrint)× copy · \(printer.mode == .airPrint ? "AirPrint" : "Bridge")",
                    systemImage: "printer.fill",
                    tint: .teal
                ) { activeSheet = .printer }

                dashboardTile(
                    title: "Event Gallery",
                    subtitle: "\(gallery.sessions.count) captured sessions",
                    systemImage: "photo.on.rectangle.angled",
                    tint: .green
                ) { activeSheet = .gallery }

                dashboardTile(
                    title: "Account & Plans",
                    subtitle: subscriptions.activeTier.displayName,
                    systemImage: "crown.fill",
                    tint: .yellow
                ) { activeSheet = .operatorHub }
            }
        }
    }

    private func dashboardTile(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            SBTheme.hapticLight()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 26, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 138, alignment: .leading)
            .padding(20)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func sheetContent(for destination: DashboardDestination) -> some View {
        switch destination {
        case .startScreen:
            StartScreenSettingsSheet(config: config)
        case .captureSettings:
            CaptureSettingsSheet(config: config)
        case .printLayout:
            TemplateBuilderView(config: config, activeEvent: $activeEvent)
        case .sharing:
            SharingSettingsSheet(config: config)
        case .camera:
            CameraHardwareSheet(camera: camera)
        case .printer:
            PrinterHardwareSheet(printer: printer)
        case .gallery:
            EventGalleryView(gallery: gallery, printer: printer)
        case .operatorHub:
            OperatorHubView(
                camera: camera,
                printer: printer,
                subscriptions: subscriptions,
                api: api,
                activeEvent: $activeEvent
            )
        }
    }
}

// MARK: - Modular Settings Sheets (Apple HIG Form Style)

private struct StartScreenSettingsSheet: View {
    @ObservedObject var config: BoothExperienceConfig
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Theme Style") {
                    Picker("Background Style", selection: $config.startScreenStyle) {
                        ForEach(StartScreenStyle.allCases) { style in
                            Label(style.rawValue, systemImage: style.systemImage).tag(style)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section("Text & Branding") {
                    TextField("Custom Headline (blank uses Event Name)", text: $config.customHeadline)
                    TextField("Subtitle", text: $config.customSubtitle)
                }

                Section("Enabled Capture Modes") {
                    ForEach(CaptureMode.allCases) { mode in
                        Toggle(isOn: Binding(
                            get: { config.enabledModes.contains(mode) },
                            set: { isOn in
                                if isOn {
                                    config.enabledModes.insert(mode)
                                } else if config.enabledModes.count > 1 {
                                    config.enabledModes.remove(mode)
                                }
                            }
                        )) {
                            Label(mode.title, systemImage: mode.systemImage)
                        }
                    }
                }
            }
            .navigationTitle("Start Screen")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct CaptureSettingsSheet: View {
    @ObservedObject var config: BoothExperienceConfig
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Timing") {
                    Stepper("Countdown: \(config.countdownSeconds) seconds", value: $config.countdownSeconds, in: 1...10)
                    Stepper("Auto-reset idle: \(config.autoResetSeconds)s", value: $config.autoResetSeconds, in: 15...120, step: 15)
                }
                Section("Camera Experience") {
                    Toggle("Mirror Front Camera", isOn: $config.mirrorFrontCamera)
                    Toggle("Allow Guest Retakes", isOn: $config.allowRetakes)
                    Toggle("Show Frame Guide on Live View", isOn: $config.showFrameOverlayOnLiveView)
                }
            }
            .navigationTitle("Capture Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct PrintLayoutSettingsSheet: View {
    @ObservedObject var config: BoothExperienceConfig
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Paper & Layout Preset") {
                    Picker("Layout", selection: $config.printLayout) {
                        ForEach(PrintLayoutPreset.allCases) { preset in
                            Label(preset.rawValue, systemImage: preset.systemImage).tag(preset)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
            .navigationTitle("Print Layout")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct SharingSettingsSheet: View {
    @ObservedObject var config: BoothExperienceConfig
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Guest Share Buttons") {
                    Toggle(isOn: $config.enablePrint) { Label("Print", systemImage: "printer.fill") }
                    Toggle(isOn: $config.enableQR) { Label("QR Code", systemImage: "qrcode") }
                    Toggle(isOn: $config.enableEmail) { Label("Email", systemImage: "envelope.fill") }
                    Toggle(isOn: $config.enableSMS) { Label("SMS / Text", systemImage: "message.fill") }
                    Toggle(isOn: $config.enableAirDrop) { Label("AirDrop / Share Sheet", systemImage: "airdrop") }
                    Toggle(isOn: $config.enableSaveToPhotos) { Label("Auto-save to iPad Photos", systemImage: "photo.fill") }
                }
            }
            .navigationTitle("Sharing")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct CameraHardwareSheet: View {
    @ObservedObject var camera: BuiltInCameraService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Active Camera Source") {
                    Picker("Camera", selection: Binding(
                        get: { camera.activeSource },
                        set: { camera.switchSource(to: $0) }
                    )) {
                        ForEach(CameraSourceType.allCases) { source in
                            Label(source.rawValue, systemImage: source.systemImage).tag(source)
                        }
                    }
                    .pickerStyle(.inline)
                }
                Section {
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(camera.statusText).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Built-in iPad cameras work natively with zero cables. External DSLRs connect over Wi-Fi (PTP/IP) or a local USB booth bridge.")
                }
            }
            .navigationTitle("Camera Setup")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct PrinterHardwareSheet: View {
    @ObservedObject var printer: PrinterService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Printer Connection") {
                    Picker("Mode", selection: $printer.mode) {
                        ForEach(PrinterMode.allCases) { mode in
                            Label(mode.rawValue, systemImage: mode.systemImage).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)

                    if printer.mode == .localBridge {
                        TextField("Local DNP Bridge URL", text: $printer.bridgeURLString)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                Section {
                    Stepper("Copies per print: \(printer.copiesPerPrint)", value: $printer.copiesPerPrint, in: 1...5)
                    HStack {
                        Text("Last Status")
                        Spacer()
                        Text(printer.lastPrintStatus).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Print Options")
                } footer: {
                    Text("AirPrint works directly with AirPrint printers and DNP WPS Pro. Use Local DNP Bridge for USB-connected DNP printers inside the booth.")
                }
            }
            .navigationTitle("Printer Setup")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
