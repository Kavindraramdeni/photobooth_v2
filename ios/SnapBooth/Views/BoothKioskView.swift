import SwiftUI
import UIKit

enum BoothStage {
    case attract
    case countdown
    case preview
}

struct BoothKioskView: View {
    @ObservedObject var camera: BuiltInCameraService
    @ObservedObject var printer: PrinterService
    @ObservedObject var subscriptions: SubscriptionManager
    @ObservedObject var api: SnapBoothAPI
    @ObservedObject var config: BoothExperienceConfig
    @ObservedObject var gallery: SessionGalleryStore

    @Binding var activeEvent: BoothEvent
    var onExitToDashboard: () -> Void = {}

    @State private var stage: BoothStage = .attract
    @State private var selectedMode: CaptureMode = .single
    @State private var selectedFilter: BoothFilter = .natural
    @State private var countdownValue: Int = 3
    @State private var currentShotIndex: Int = 0
    @State private var rawShots: [UIImage] = []
    @State private var composedImage: UIImage?
    @State private var activeSessionID: UUID?
    @State private var flashOpacity: Double = 0
    @State private var showOperatorHub = false
    @State private var showShareSheet = false
    @State private var showQRModal = false
    @State private var showLeadCapture = false
    @State private var generatedGIFURL: URL?
    @State private var uploadedURL: String?
    @State private var statusBanner: String?

    private var availableModes: [CaptureMode] {
        let filtered = CaptureMode.allCases.filter { config.enabledModes.contains($0) }
        return filtered.isEmpty ? [.single] : filtered
    }

    var body: some View {
        ZStack {
            startBackgroundLayer

            // Live camera layer stays warm underneath for zero-lag launch
            CameraPreviewView(session: camera.session)
                .ignoresSafeArea()
                .scaleEffect(x: (camera.activeSource == .builtInFront && config.mirrorFrontCamera) ? -1 : 1, y: 1)
                .opacity(cameraOpacity)
                .blur(radius: stage == .attract ? 22 : 0)

            switch stage {
            case .attract:
                attractOverlay
            case .countdown:
                countdownOverlay
            case .preview:
                sharePreviewOverlay
            }

            // Camera shutter flash
            Color.white
                .ignoresSafeArea()
                .opacity(flashOpacity)
                .allowsHitTesting(false)

            // Top bar: Minimal status + Operator/Exit controls
            VStack {
                topStatusBar
                Spacer()
            }
            .padding(20)

            if let statusBanner {
                VStack {
                    Spacer()
                    SBStatusPill(
                        title: statusBanner,
                        systemImage: "checkmark.circle.fill",
                        statusColor: .green
                    )
                    .padding(.bottom, 28)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            camera.start()
            if !availableModes.contains(selectedMode) {
                selectedMode = availableModes.first ?? .single
            }
        }
        .sheet(isPresented: $showOperatorHub) {
            OperatorHubView(
                camera: camera,
                printer: printer,
                subscriptions: subscriptions,
                api: api,
                activeEvent: $activeEvent
            )
        }
        .sheet(isPresented: $showShareSheet) {
            if let gifURL = generatedGIFURL {
                ShareSheet(items: [gifURL])
            } else if let composedImage {
                ShareSheet(items: [composedImage])
            }
        }
        .sheet(isPresented: $showQRModal) {
            qrModalSheet
        }
        .sheet(isPresented: $showLeadCapture) {
            LeadCaptureSheet(
                eventId: activeEvent.id,
                modeTitle: selectedMode.title,
                api: api
            ) { msg in
                showTemporaryBanner(msg)
            }
        }
    }

    private var cameraOpacity: Double {
        if stage != .attract { return 1.0 }
        switch config.startScreenStyle {
        case .frostedBlur: return 0.45
        case .studioDark, .studioLight, .vibrantGradient: return 0.08
        }
    }

    @ViewBuilder
    private var startBackgroundLayer: some View {
        switch config.startScreenStyle {
        case .studioDark:
            Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea()
        case .studioLight:
            LinearGradient(
                colors: [Color(white: 0.96), Color(white: 0.89)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        case .frostedBlur:
            Color.black.ignoresSafeArea()
        case .vibrantGradient:
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.05, blue: 0.12),
                    activeEvent.primaryColor.opacity(0.55),
                    Color(red: 0.05, green: 0.05, blue: 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
    }

    private var topStatusBar: some View {
        HStack(spacing: 10) {
            Button {
                SBTheme.hapticLight()
                onExitToDashboard()
            } label: {
                SBStatusPill(
                    title: "Dashboard",
                    systemImage: "square.grid.2x2.fill",
                    statusColor: activeEvent.primaryColor
                )
            }
            .buttonStyle(.plain)

            SBStatusPill(
                title: camera.isRunning ? "Camera Live" : camera.statusText,
                systemImage: camera.activeSource.systemImage,
                statusColor: camera.isRunning ? .green : .orange
            )

            if stage == .preview {
                SBStatusPill(
                    title: printer.mode == .airPrint ? "AirPrint" : "DNP Bridge",
                    systemImage: printer.mode.systemImage,
                    statusColor: .blue
                )
            }

            Spacer()

            Button {
                SBTheme.hapticLight()
                showOperatorHub = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(config.startScreenStyle == .studioLight && stage == .attract ? .black : .white)
                    .padding(12)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1))
            }
            .accessibilityLabel("Operator Settings")
        }
    }

    // MARK: - LumaBooth-Style Start Screen (Big Circular SF Symbol Buttons)

    private var attractOverlay: some View {
        let isLight = (config.startScreenStyle == .studioLight)
        let titleText = config.customHeadline.isEmpty
            ? (activeEvent.branding?.eventName ?? activeEvent.name)
            : config.customHeadline

        return VStack(spacing: 34) {
            Spacer()

            VStack(spacing: 12) {
                Image(systemName: "camera.shutter.button.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(activeEvent.primaryColor.gradient)
                    .symbolRenderingMode(.hierarchical)

                Text(titleText)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(isLight ? .black : .white)
                    .multilineTextAlignment(.center)

                Text(config.customSubtitle)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(isLight ? .black.opacity(0.6) : .white.opacity(0.75))
            }
            .padding(.horizontal)

            // Big touch-friendly circular experience buttons (LumaBooth signature layout)
            HStack(spacing: 28) {
                ForEach(availableModes) { mode in
                    Button {
                        SBTheme.hapticMedium()
                        selectedMode = mode
                        beginCaptureSession()
                    } label: {
                        VStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(activeEvent.primaryColor.gradient)
                                    .frame(width: 116, height: 116)
                                    .shadow(color: activeEvent.primaryColor.opacity(0.45), radius: 18, y: 8)
                                Image(systemName: mode.systemImage)
                                    .font(.system(size: 44, weight: .semibold))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(.white)
                            }
                            Text(mode.title)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(isLight ? .black : .white)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)

            Spacer()
        }
        .padding()
    }

    // MARK: - Live Viewfinder & Countdown Overlay

    private var countdownOverlay: some View {
        ZStack {
            // Optional live frame guide
            if config.showFrameOverlayOnLiveView {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(.white.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
                    .padding(48)
                    .allowsHitTesting(false)
            }

            // Side thumbnail strip during multi-shot sessions
            if selectedMode.shotCount > 1 && !rawShots.isEmpty {
                HStack {
                    VStack(spacing: 12) {
                        ForEach(Array(rawShots.enumerated()), id: \.offset) { idx, shot in
                            Image(uiImage: shot)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 96, height: 120)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(.white, lineWidth: 2)
                                )
                                .overlay(alignment: .topLeading) {
                                    Text("\(idx + 1)")
                                        .font(.caption2.bold())
                                        .padding(5)
                                        .background(.black.opacity(0.65), in: Circle())
                                        .foregroundStyle(.white)
                                        .padding(4)
                                }
                        }
                    }
                    .padding(16)
                    Spacer()
                }
            }

            // Center radial countdown
            VStack(spacing: 14) {
                if selectedMode.shotCount > 1 {
                    SBStatusPill(
                        title: "Photo \(currentShotIndex + 1) of \(selectedMode.shotCount)",
                        systemImage: "photo.stack.fill",
                        statusColor: activeEvent.primaryColor
                    )
                }

                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 190, height: 190)
                        .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 3))
                    Text("\(countdownValue)")
                        .font(.system(size: 112, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
            }
        }
    }

    // MARK: - Dedicated LumaBooth-Style Post-Capture Share Screen

    private var sharePreviewOverlay: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 62)

            HStack(spacing: 28) {
                // Left: High-res Photo / Strip Preview
                if let composedImage {
                    Image(uiImage: composedImage)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .shadow(color: .black.opacity(0.55), radius: 28)
                        .frame(maxHeight: 560)
                }

                // Right: Filters + Large Apple-Style Share Tiles
                SBGlassCard(cornerRadius: 28) {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Look Great! Share It")
                            .font(.title2.bold())
                            .foregroundStyle(.white)

                        // Filter Picker
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(BoothFilter.allCases) { filter in
                                    Button {
                                        SBTheme.hapticLight()
                                        selectedFilter = filter
                                        recomposePreview()
                                    } label: {
                                        Label(filter.title, systemImage: filter.systemImage)
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .foregroundStyle(.white)
                                            .background(
                                                Capsule().fill(
                                                    selectedFilter == filter
                                                    ? AnyShapeStyle(activeEvent.primaryColor.gradient)
                                                    : AnyShapeStyle(.white.opacity(0.12))
                                                )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Large Share Action Grid
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            if config.enablePrint {
                                shareTile(
                                    title: printer.isPrinting ? "Printing..." : "Print",
                                    systemImage: "printer.fill",
                                    tint: activeEvent.primaryColor
                                ) { printCurrentPhoto() }
                            }
                            if config.enableQR {
                                shareTile(
                                    title: "QR Code",
                                    systemImage: "qrcode",
                                    tint: .indigo
                                ) { showQRModal = true }
                            }
                            if config.enableEmail {
                                shareTile(
                                    title: "Email",
                                    systemImage: "envelope.fill",
                                    tint: .blue
                                ) { showLeadCapture = true }
                            }
                            if config.enableSMS {
                                shareTile(
                                    title: "SMS",
                                    systemImage: "message.fill",
                                    tint: .green
                                ) { showLeadCapture = true }
                            }
                            if config.enableAirDrop {
                                shareTile(
                                    title: "AirDrop",
                                    systemImage: "airdrop",
                                    tint: .cyan
                                ) { showShareSheet = true }
                            }
                        }

                        Divider().overlay(.white.opacity(0.18))

                        HStack(spacing: 12) {
                            if config.allowRetakes {
                                SBPillButton(
                                    title: "Retake",
                                    systemImage: "arrow.counterclockwise",
                                    isProminent: false
                                ) {
                                    beginCaptureSession()
                                }
                            }

                            SBPillButton(
                                title: "Done",
                                systemImage: "checkmark",
                                tint: .green
                            ) {
                                resetToAttract()
                            }
                        }
                    }
                    .padding(24)
                }
                .frame(maxWidth: 420)
            }
            .padding(.horizontal, 28)

            Spacer()
        }
        .background { Color.black.opacity(0.82).ignoresSafeArea() }
    }

    private func shareTile(title: String, systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            SBTheme.hapticMedium()
            action()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title2.weight(.semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .background(tint.opacity(0.85).gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var qrModalSheet: some View {
        let qrTarget = uploadedURL ?? "https://photobooth-v2-ten.vercel.app"
        return NavigationStack {
            VStack(spacing: 20) {
                if let qr = ImageCompositor.generateQRCode(from: qrTarget) {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 260, height: 260)
                        .padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 24))
                        .shadow(radius: 14)
                }
                Text(uploadedURL != nil ? "Scan to download your photo" : "Offline Demo QR (Connect Cloud for live gallery link)")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            }
            .navigationTitle("QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showQRModal = false }
                }
            }
        }
    }

    // MARK: - Capture & Background Sync

    private func beginCaptureSession() {
        rawShots = []
        uploadedURL = nil
        generatedGIFURL = nil
        activeSessionID = nil
        selectedFilter = .natural
        currentShotIndex = 0
        stage = .countdown
        runCountdownAndCapture()
    }

    private func runCountdownAndCapture() {
        Task {
            let totalShots = (selectedMode == .boomerang) ? 3 : selectedMode.shotCount
            for shot in 0..<totalShots {
                currentShotIndex = shot
                for sec in stride(from: config.countdownSeconds, through: 1, by: -1) {
                    withAnimation(.spring(response: 0.3)) {
                        countdownValue = sec
                    }
                    SBTheme.hapticLight()
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }

                withAnimation(.easeOut(duration: 0.12)) { flashOpacity = 0.9 }
                SBTheme.hapticSuccess()
                try? await Task.sleep(nanoseconds: 120_000_000)
                withAnimation(.easeIn(duration: 0.2)) { flashOpacity = 0 }

                do {
                    var image = try await camera.capturePhoto()
                    if config.virtualBackdrop != .none {
                        image = await BackgroundRemover.replaceBackground(in: image, with: config.virtualBackdrop)
                    }
                    rawShots.append(image)
                } catch {
                    showTemporaryBanner(error.localizedDescription)
                    resetToAttract()
                    return
                }
            }

            if selectedMode == .gif || selectedMode == .boomerang {
                if let gifData = AnimatedMediaGenerator.createGIFData(
                    from: rawShots,
                    frameDelay: selectedMode == .boomerang ? 0.18 : 0.35,
                    isBoomerang: selectedMode == .boomerang
                ) {
                    generatedGIFURL = AnimatedMediaGenerator.writeTemporaryGIF(
                        data: gifData,
                        prefix: selectedMode.rawValue
                    )
                }
            }

            recomposePreview()
            stage = .preview
            saveAndSyncInBackground()
        }
    }

    private func recomposePreview() {
        let filtered = rawShots.map { ImageCompositor.applyFilter(selectedFilter, to: $0) }
        composedImage = ImageCompositor.composeOutput(
            shots: filtered,
            mode: selectedMode,
            event: activeEvent,
            includeWatermark: !subscriptions.isProUnlocked
        )
    }

    private func saveAndSyncInBackground() {
        guard let image = composedImage else { return }

        let session = CapturedSession(mode: selectedMode, image: image)
        activeSessionID = session.id
        gallery.add(session)

        if config.enableSaveToPhotos {
            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        }

        guard let boothToken = activeEvent.boothToken else { return }
        Task {
            do {
                let res = try await api.uploadPhoto(
                    image: image,
                    eventId: activeEvent.id,
                    boothToken: boothToken,
                    mode: selectedMode,
                    clientCaptureId: session.id.uuidString
                )
                let remoteURL = res.galleryUrl ?? res.photoUrl
                uploadedURL = remoteURL
                gallery.updateRemoteURL(for: session.id, galleryURL: remoteURL, shortCode: res.shortCode)
            } catch {
                LogStore.shared.log("Background upload queued/failed: \(error.localizedDescription)")
            }
        }
    }

    private func printCurrentPhoto() {
        guard let image = composedImage else { return }
        Task {
            do {
                try await printer.printImage(image)
                showTemporaryBanner("Sent to Printer")
            } catch {
                showTemporaryBanner(error.localizedDescription)
            }
        }
    }

    private func resetToAttract() {
        rawShots = []
        composedImage = nil
        uploadedURL = nil
        activeSessionID = nil
        stage = .attract
    }

    private func showTemporaryBanner(_ text: String) {
        withAnimation { statusBanner = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation { statusBanner = nil }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
