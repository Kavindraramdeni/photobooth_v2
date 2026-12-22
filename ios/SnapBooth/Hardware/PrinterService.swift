import Foundation
import UIKit

enum PrinterMode: String, CaseIterable, Identifiable {
    case airPrint = "AirPrint / DNP WPS Pro"
    case localBridge = "Local DNP USB Bridge"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .airPrint: return "printer.fill"
        case .localBridge: return "network"
        }
    }
}

enum PrinterError: LocalizedError {
    case printingNotAvailable
    case bridgeURLInvalid
    case printFailed(String)

    var errorDescription: String? {
        switch self {
        case .printingNotAvailable:
            return "AirPrint is not available on this device."
        case .bridgeURLInvalid:
            return "Invalid Local Print Bridge URL."
        case .printFailed(let msg):
            return msg
        }
    }
}

@MainActor
final class PrinterService: ObservableObject {
    static let shared = PrinterService()

    @Published var mode: PrinterMode = .airPrint
    @Published var bridgeURLString: String = "http://192.168.1.50:4000/print"
    @Published var copiesPerPrint: Int = 1
    @Published private(set) var isPrinting = false
    @Published var lastPrintStatus: String = "Ready"

    func printImage(_ image: UIImage) async throws {
        isPrinting = true
        defer { isPrinting = false }

        switch mode {
        case .airPrint:
            try await printViaAirPrint(image)
        case .localBridge:
            try await printViaLocalBridge(image)
        }
    }

    private func printViaAirPrint(_ image: UIImage) async throws {
        guard UIPrintInteractionController.isPrintingAvailable else {
            throw PrinterError.printingNotAvailable
        }

        let controller = UIPrintInteractionController.shared
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.outputType = .photo
        printInfo.jobName = "SnapBooth Print"
        controller.printInfo = printInfo
        controller.printingItem = image

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            controller.present(animated: true) { _, completed, error in
                if let error {
                    self.lastPrintStatus = "AirPrint Error"
                    continuation.resume(throwing: PrinterError.printFailed(error.localizedDescription))
                } else if completed {
                    self.lastPrintStatus = "Sent to AirPrint"
                    LogStore.shared.log("Printed via AirPrint")
                    continuation.resume()
                } else {
                    self.lastPrintStatus = "Cancelled"
                    continuation.resume()
                }
            }
        }
    }

    private func printViaLocalBridge(_ image: UIImage) async throws {
        guard let url = URL(string: bridgeURLString),
              let jpegData = image.jpegData(compressionQuality: 0.95) else {
            throw PrinterError.bridgeURLInvalid
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = [
            "copies": copiesPerPrint,
            "imageBase64": jpegData.base64EncodedString()
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (_, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PrinterError.printFailed("Local DNP bridge did not respond.")
        }

        lastPrintStatus = "Sent to DNP Bridge"
        LogStore.shared.log("Sent print job to \(bridgeURLString)")
    }
}
