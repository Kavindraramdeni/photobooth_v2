import SwiftUI

struct OperatorHubView: View {
    @ObservedObject var camera: BuiltInCameraService
    @ObservedObject var printer: PrinterService
    @ObservedObject var subscriptions: SubscriptionManager
    @ObservedObject var api: SnapBoothAPI
    @ObservedObject private var logs = LogStore.shared

    @Binding var activeEvent: BoothEvent
    @Environment(\.dismiss) private var dismiss

    @State private var email = ""
    @State private var password = ""
    @State private var events: [EventSummary] = []
    @State private var authMessage: String?
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Label(activeEvent.name, systemImage: "sparkles.rectangle.stack.fill")
                            .font(.headline)
                        Spacer()
                        Text(subscriptions.activeTier.displayName)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.purple.opacity(0.15), in: Capsule())
                    }
                    Button {
                        activeEvent = .demo
                        authMessage = "Switched to Offline Demo Booth"
                    } label: {
                        Label("Use Offline Demo Event", systemImage: "play.circle.fill")
                    }
                } header: {
                    Text("Active Booth Event")
                }

                Section {
                    Picker("Camera Source", selection: Binding(
                        get: { camera.activeSource },
                        set: { camera.switchSource(to: $0) }
                    )) {
                        ForEach(CameraSourceType.allCases) { source in
                            Label(source.rawValue, systemImage: source.systemImage).tag(source)
                        }
                    }

                    Picker("Printer Mode", selection: $printer.mode) {
                        ForEach(PrinterMode.allCases) { mode in
                            Label(mode.rawValue, systemImage: mode.systemImage).tag(mode)
                        }
                    }

                    if printer.mode == .localBridge {
                        TextField("Local DNP Bridge URL", text: $printer.bridgeURLString)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Stepper("Copies per print: \(printer.copiesPerPrint)", value: $printer.copiesPerPrint, in: 1...5)
                } header: {
                    Text("Hardware (Camera & Printer)")
                } footer: {
                    Text("AirPrint works directly with AirPrint printers & DNP WPS Pro. For USB DNP printers or USB DSLRs, enter your local booth bridge URL.")
                }

                Section {
                    ForEach(SubscriptionTier.allCases.filter { $0 != .free }) { tier in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tier.displayName).font(.headline)
                                Text(tier.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(subscriptions.product(for: tier)?.displayPrice ?? tier.fallbackPrice) {
                                Task { await subscriptions.purchase(tier) }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(subscriptions.isPurchasing)
                        }
                        .padding(.vertical, 4)
                    }

                    Button("Restore Purchases") {
                        Task { await subscriptions.restorePurchases() }
                    }
                } header: {
                    Text("SnapBooth Pro Plans")
                }

                Section {
                    TextField("Backend URL", text: $api.baseURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Operator Email", text: $email)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                    SecureField("Password", text: $password)

                    Button {
                        signInAndLoadEvents()
                    } label: {
                        if isLoading {
                            ProgressView()
                        } else {
                            Label("Sign In & Sync Events", systemImage: "icloud.and.arrow.down")
                        }
                    }

                    if let authMessage {
                        Text(authMessage).font(.caption).foregroundStyle(.secondary)
                    }

                    ForEach(events) { item in
                        Button {
                            loadEvent(item.slug)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.name).foregroundStyle(.primary)
                                    Text(item.venue ?? item.slug).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                        }
                    }
                } header: {
                    Text("SnapBooth Cloud Account")
                }

                Section {
                    if logs.entries.isEmpty {
                        Text("No logs yet").foregroundStyle(.secondary)
                    } else {
                        ForEach(logs.entries.prefix(15), id: \.self) { entry in
                            Text(entry).font(.caption2.monospaced())
                        }
                    }
                } header: {
                    Text("On-Device Diagnostics")
                }
            }
            .navigationTitle("Operator Hub")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func signInAndLoadEvents() {
        isLoading = true
        authMessage = nil
        Task {
            defer { isLoading = false }
            do {
                try await api.login(email: email, password: password)
                events = try await api.fetchEvents()
                authMessage = "Loaded \(events.count) events"
            } catch {
                authMessage = error.localizedDescription
            }
        }
    }

    private func loadEvent(_ slug: String) {
        Task {
            do {
                activeEvent = try await api.fetchEvent(slugOrId: slug)
                dismiss()
            } catch {
                authMessage = error.localizedDescription
            }
        }
    }
}
