import Foundation
import SwiftUI

enum CaptureMode: String, CaseIterable, Identifiable, Codable {
    case single
    case strip
    case boomerang
    case gif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .single: return "Single"
        case .strip: return "Photo Strip"
        case .boomerang: return "Boomerang"
        case .gif: return "Animated GIF"
        }
    }

    var systemImage: String {
        switch self {
        case .single: return "camera.fill"
        case .strip: return "photo.stack.fill"
        case .boomerang: return "infinity"
        case .gif: return "sparkles.rectangle.stack.fill"
        }
    }

    var shotCount: Int {
        switch self {
        case .single: return 1
        case .strip: return 3
        case .boomerang: return 1
        case .gif: return 3
        }
    }
}

enum BoothFilter: String, CaseIterable, Identifiable {
    case natural
    case glamBW
    case hollywoodGlow
    case goldenHour
    case vintageMatte

    var id: String { rawValue }

    var title: String {
        switch self {
        case .natural: return "Natural"
        case .glamBW: return "Glam B&W"
        case .hollywoodGlow: return "Hollywood"
        case .goldenHour: return "Golden Hour"
        case .vintageMatte: return "Vintage"
        }
    }

    var systemImage: String {
        switch self {
        case .natural: return "camera.filters"
        case .glamBW: return "circle.lefthalf.filled"
        case .hollywoodGlow: return "sparkles"
        case .goldenHour: return "sun.max.fill"
        case .vintageMatte: return "film"
        }
    }
}

struct EventBranding: Codable {
    var primaryColor: String?
    var secondaryColor: String?
    var accentColor: String?
    var eventName: String?
    var templateHeadline: String?
    var templateSubtitle: String?
    var templateNames: String?
    var templateDate: String?
}

struct EventSettings: Codable {
    var countdownSeconds: Int?
    var allowRetakes: Bool?
    var silentPrinting: Bool?
    var printerName: String?
    var availableModes: [String]?
}

struct BoothEvent: Codable, Identifiable {
    let id: String
    let name: String
    let slug: String
    var date: String?
    var venue: String?
    var status: String?
    var branding: EventBranding?
    var settings: EventSettings?
    var boothToken: String?

    var primaryColor: Color {
        Color(hex: branding?.primaryColor ?? "#8b5cf6", fallback: .purple)
    }

    var countdown: Int {
        max(1, min(settings?.countdownSeconds ?? 3, 10))
    }

    static let demo = BoothEvent(
        id: "00000000-0000-0000-0000-000000000001",
        name: "SnapBooth Studio Demo",
        slug: "snapbooth-demo",
        date: "2026-12-22",
        venue: "Demo Lounge (Offline Ready)",
        status: "active",
        branding: EventBranding(
            primaryColor: "#8b5cf6",
            secondaryColor: "#ec4899",
            accentColor: "#d4af37",
            eventName: "SnapBooth Studio",
            templateHeadline: "SNAPBOOTH STUDIO",
            templateSubtitle: "Tap to capture your moment",
            templateNames: "Guest Edition",
            templateDate: "2026"
        ),
        settings: EventSettings(
            countdownSeconds: 3,
            allowRetakes: true,
            silentPrinting: true,
            printerName: "AirPrint / DNP Bridge",
            availableModes: ["single", "strip", "boomerang", "gif"]
        ),
        boothToken: nil
    )
}

struct EventSummary: Codable, Identifiable {
    let id: String
    let name: String
    let slug: String
    let date: String?
    let venue: String?
    let status: String?
}

struct LoginResponse: Codable {
    let success: Bool
    let token: String
    let refreshToken: String?
    let user: AuthUser
}

struct AuthUser: Codable {
    let id: String
    let email: String
    let name: String?
}

struct PhotoUploadResponse: Codable {
    let success: Bool
    let photoUrl: String?
    let thumbUrl: String?
    let galleryUrl: String?
    let shortCode: String?
}

enum SubscriptionTier: String, CaseIterable, Identifiable {
    case free
    case eventPass
    case proMonthly
    case proAnnual

    var id: String { rawValue }

    var productID: String {
        switch self {
        case .free: return "com.snapbooth.kiosk.free"
        case .eventPass: return "com.snapbooth.kiosk.event_pass"
        case .proMonthly: return "com.snapbooth.kiosk.pro_monthly"
        case .proAnnual: return "com.snapbooth.kiosk.pro_annual"
        }
    }

    var displayName: String {
        switch self {
        case .free: return "Free Demo"
        case .eventPass: return "Weekend Event Pass"
        case .proMonthly: return "Pro Monthly"
        case .proAnnual: return "Pro Annual"
        }
    }

    var fallbackPrice: String {
        switch self {
        case .free: return "$0"
        case .eventPass: return "$7.99"
        case .proMonthly: return "$9.99 / mo"
        case .proAnnual: return "$79.99 / yr"
        }
    }

    var summary: String {
        switch self {
        case .free: return "Built-in camera, AirPrint & watermarked preview."
        case .eventPass: return "Unlock 1 full event for 72 hours with zero watermark."
        case .proMonthly: return "Unlimited events, custom frames, DSLR & DNP bridge, cloud sync."
        case .proAnnual: return "Everything in Pro Monthly — save 33%."
        }
    }
}

struct CapturedSession: Identifiable {
    let id = UUID()
    let mode: CaptureMode
    let image: UIImage
    let createdAt = Date()
    var remoteGalleryURL: String?
    var shortCode: String?
}
