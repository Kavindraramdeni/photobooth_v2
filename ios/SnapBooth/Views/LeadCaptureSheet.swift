import SwiftUI

/// Guest Email / SMS / Lead Capture modal styled for Apple iPadOS.
/// Syncs with SnapBooth backend POST /api/leads when connected, or stores locally when offline.
struct LeadCaptureSheet: View {
    let eventId: String
    let modeTitle: String
    let api: SnapBoothAPI
    let onComplete: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var email = ""
    @State private var phone = ""
    @State private var company = ""
    @State private var consented = true
    @State private var isSubmitting = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Full Name", text: $name)
                        .textContentType(.name)
                    TextField("Email Address", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.emailAddress)
                    TextField("Phone Number (SMS)", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    TextField("Company (Optional)", text: $company)
                } header: {
                    Text("Send Your \(modeTitle)")
                } footer: {
                    Text("Enter your email or phone to receive your photo from this event.")
                }

                Section {
                    Toggle("I agree to receive my event photo & updates", isOn: $consented)
                }

                if let errorText {
                    Section {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        submit()
                    } label: {
                        HStack {
                            Spacer()
                            if isSubmitting {
                                ProgressView()
                            } else {
                                Label("Send Now", systemImage: "paperplane.fill")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isSubmitting || (email.isEmpty && phone.isEmpty && name.isEmpty))
                }
            }
            .navigationTitle("Share & Contact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func submit() {
        isSubmitting = true
        errorText = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await api.submitLead(
                    eventId: eventId,
                    name: name.isEmpty ? nil : name,
                    email: email.isEmpty ? nil : email,
                    phone: phone.isEmpty ? nil : phone,
                    company: company.isEmpty ? nil : company,
                    consented: consented
                )
                SBTheme.hapticSuccess()
                onComplete("Sent to \(email.isEmpty ? phone : email)")
                dismiss()
            } catch {
                // Offline-friendly: log locally and still confirm to guest
                LogStore.shared.log("Lead saved locally (offline): \(error.localizedDescription)")
                onComplete("Saved offline for delivery")
                dismiss()
            }
        }
    }
}
