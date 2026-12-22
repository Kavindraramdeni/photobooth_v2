import Foundation
import UIKit

/// In-app diagnostic logger so issues can be inspected on iPad without Xcode attached.
@MainActor
final class LogStore: ObservableObject {
    static let shared = LogStore()
    @Published private(set) var entries: [String] = []

    func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        entries.insert("[\(timestamp)] \(message)", at: 0)
        if entries.count > 100 {
            entries.removeLast(entries.count - 100)
        }
    }
}

enum APIError: LocalizedError {
    case invalidURL
    case serverError(String)
    case unauthorized

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid backend URL."
        case .serverError(let msg): return msg
        case .unauthorized: return "Session expired. Please sign in again."
        }
    }
}

@MainActor
final class SnapBoothAPI: ObservableObject {
    static let shared = SnapBoothAPI()

    @Published var baseURLString: String = "https://photobooth-fzrn.onrender.com"
    @Published var authToken: String?
    @Published var currentUser: AuthUser?

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    func login(email: String, password: String) async throws {
        guard let url = URL(string: "\(baseURLString)/api/auth/login") else { throw APIError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["email": email, "password": password])

        let (data, response) = try await session.data(for: req)
        try validate(response: response, data: data)

        let decoded = try JSONDecoder().decode(LoginResponse.self, from: data)
        self.authToken = decoded.token
        self.currentUser = decoded.user
        LogStore.shared.log("Signed in as \(decoded.user.email)")
    }

    func fetchEvents() async throws -> [EventSummary] {
        guard let token = authToken else { throw APIError.unauthorized }
        guard let url = URL(string: "\(baseURLString)/api/events") else { throw APIError.invalidURL }

        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: req)
        try validate(response: response, data: data)

        struct EventsWrapper: Codable { let events: [EventSummary] }
        return try JSONDecoder().decode(EventsWrapper.self, from: data).events
    }

    func fetchEvent(slugOrId: String) async throws -> BoothEvent {
        guard let url = URL(string: "\(baseURLString)/api/events/\(slugOrId)") else { throw APIError.invalidURL }
        var req = URLRequest(url: url)
        if let token = authToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: req)
        try validate(response: response, data: data)

        struct EventWrapper: Codable { let event: BoothEvent }
        let wrapper = try JSONDecoder().decode(EventWrapper.self, from: data)
        LogStore.shared.log("Loaded event: \(wrapper.event.name)")
        return wrapper.event
    }

    func uploadPhoto(
        image: UIImage,
        eventId: String,
        boothToken: String,
        mode: CaptureMode,
        clientCaptureId: String
    ) async throws -> PhotoUploadResponse {
        guard let url = URL(string: "\(baseURLString)/api/photos/upload"),
              let jpegData = image.jpegData(compressionQuality: 0.92) else {
            throw APIError.invalidURL
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(boothToken)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        let fields: [(String, String)] = [
            ("eventId", eventId),
            ("mode", mode.rawValue),
            ("clientCaptureId", clientCaptureId)
        ]
        for (key, value) in fields {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"photo\"; filename=\"capture.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(jpegData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        req.httpBody = body

        let (data, response) = try await session.data(for: req)
        try validate(response: response, data: data)

        let decoded = try JSONDecoder().decode(PhotoUploadResponse.self, from: data)
        LogStore.shared.log("Uploaded photo (\(mode.rawValue)): \(decoded.shortCode ?? "ok")")
        return decoded
    }

    func submitLead(
        eventId: String,
        name: String?,
        email: String?,
        phone: String?,
        company: String?,
        consented: Bool
    ) async throws {
        guard let url = URL(string: "\(baseURLString)/api/leads") else { throw APIError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var payload: [String: Any] = [
            "eventId": eventId,
            "consented": consented
        ]
        if let name { payload["name"] = name }
        if let email { payload["email"] = email }
        if let phone { payload["phone"] = phone }
        if let company { payload["company"] = company }

        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, response) = try await session.data(for: req)
        try validate(response: response, data: data)
        LogStore.shared.log("Lead submitted for event \(eventId)")
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard (200...299).contains(http.statusCode) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw APIError.serverError(msg ?? "HTTP \(http.statusCode)")
        }
    }
}
