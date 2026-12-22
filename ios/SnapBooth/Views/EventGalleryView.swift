import SwiftUI

/// Visual grid of captured sessions inside the active event for 1-tap reprint & reshare.
struct EventGalleryView: View {
    @ObservedObject var gallery: SessionGalleryStore
    @ObservedObject var printer: PrinterService
    @Environment(\.dismiss) private var dismiss

    @State private var selectedSession: CapturedSession?
    @State private var shareTarget: CapturedSession?
    @State private var printBanner: String?

    private let columns = [
        GridItem(.adaptive(minimum: 180, maximum: 260), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if gallery.sessions.isEmpty {
                    ContentUnavailableView(
                        "No Photos Yet",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("Captured sessions from this event will appear here for instant reprint or reshare.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(gallery.sessions) { session in
                                Button {
                                    SBTheme.hapticLight()
                                    selectedSession = session
                                } label: {
                                    VStack(spacing: 8) {
                                        Image(uiImage: session.image)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(height: 220)
                                            .clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                                        HStack {
                                            Label(session.mode.title, systemImage: session.mode.systemImage)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            if session.shortCode != nil {
                                                Image(systemName: "icloud.fill")
                                                    .font(.caption)
                                                    .foregroundStyle(.purple)
                                            }
                                        }
                                    }
                                    .padding(10)
                                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle("Event Gallery (\(gallery.sessions.count))")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $selectedSession) { session in
                NavigationStack {
                    VStack(spacing: 20) {
                        Image(uiImage: session.image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .shadow(radius: 16)
                            .padding(.horizontal)

                        if let printBanner {
                            SBStatusPill(title: printBanner, systemImage: "checkmark.circle.fill", statusColor: .green)
                        }

                        HStack(spacing: 14) {
                            SBPillButton(title: "Reprint", systemImage: "printer.fill") {
                                Task {
                                    do {
                                        try await printer.printImage(session.image)
                                        printBanner = "Sent to Printer"
                                    } catch {
                                        printBanner = error.localizedDescription
                                    }
                                }
                            }
                            SBPillButton(title: "Share", systemImage: "square.and.arrow.up", isProminent: false) {
                                shareTarget = session
                            }
                            SBPillButton(title: "Delete", systemImage: "trash", tint: .red) {
                                gallery.delete(session)
                                selectedSession = nil
                            }
                        }
                    }
                    .padding(.vertical)
                    .navigationTitle(session.mode.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Close") { selectedSession = nil }
                        }
                    }
                    .sheet(item: $shareTarget) { item in
                        ShareSheet(items: [item.image])
                    }
                }
            }
        }
    }
}
