import SwiftUI
import UIKit

enum PrintLayoutPreset: String, CaseIterable, Identifiable {
    case fourBySix = "4×6 Postcard"
    case twoBySixStrip = "2×6 Photo Strip"
    case squareSocial = "Square (1:1)"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .fourBySix: return "rectangle.portrait.fill"
        case .twoBySixStrip: return "rectangle.split.1x2.fill"
        case .squareSocial: return "square.fill"
        }
    }
}

enum StartScreenStyle: String, CaseIterable, Identifiable {
    case studioDark = "Dark Studio"
    case studioLight = "White Studio"
    case frostedBlur = "Live Blur"
    case vibrantGradient = "Event Gradient"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .studioDark: return "moon.stars.fill"
        case .studioLight: return "sun.max.fill"
        case .frostedBlur: return "camera.aperture"
        case .vibrantGradient: return "paintpalette.fill"
        }
    }
}

/// Customizable booth experience settings modeled after LumaBooth's Event Setup.
@MainActor
final class BoothExperienceConfig: ObservableObject {
    static let shared = BoothExperienceConfig()

    // Start Screen
    @Published var startScreenStyle: StartScreenStyle = .vibrantGradient
    @Published var customHeadline: String = ""
    @Published var customSubtitle: String = "Tap an experience below to begin"
    @Published var enabledModes: Set<CaptureMode> = Set(CaptureMode.allCases)

    // Capture Settings
    @Published var countdownSeconds: Int = 3
    @Published var mirrorFrontCamera: Bool = true
    @Published var allowRetakes: Bool = true
    @Published var showFrameOverlayOnLiveView: Bool = true
    @Published var autoResetSeconds: Int = 45

    // Print Layout & AI Green Screen
    @Published var printLayout: PrintLayoutPreset = .fourBySix
    @Published var showDateOnPrint: Bool = true
    @Published var virtualBackdrop: VirtualBackdrop = .none
    @Published var requireLeadCapture: Bool = false

    // Sharing Options
    @Published var enablePrint: Bool = true
    @Published var enableQR: Bool = true
    @Published var enableEmail: Bool = true
    @Published var enableSMS: Bool = true
    @Published var enableAirDrop: Bool = true
    @Published var enableSaveToPhotos: Bool = true
}

/// Stores captured sessions on-device so operators can browse, reprint, and reshare.
@MainActor
final class SessionGalleryStore: ObservableObject {
    static let shared = SessionGalleryStore()

    @Published private(set) var sessions: [CapturedSession] = []

    func add(_ session: CapturedSession) {
        sessions.insert(session, at: 0)
    }

    func updateRemoteURL(for id: UUID, galleryURL: String?, shortCode: String?) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].remoteGalleryURL = galleryURL
        sessions[index].shortCode = shortCode
    }

    func delete(_ session: CapturedSession) {
        sessions.removeAll { $0.id == session.id }
    }
}
