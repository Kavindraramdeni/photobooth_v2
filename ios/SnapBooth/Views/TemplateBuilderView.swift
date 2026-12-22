import SwiftUI

/// Visual Print Layout & Overlay Template Builder (4x6 Postcard, 2x6 Strip, Square).
struct TemplateBuilderView: View {
    @ObservedObject var config: BoothExperienceConfig
    @Binding var activeEvent: BoothEvent
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                // Left: Live Visual Template Preview
                ZStack {
                    Color(.systemGroupedBackground).ignoresSafeArea()
                    templatePreviewCard
                        .padding(32)
                }
                .frame(maxWidth: .infinity)

                Divider()

                // Right: Apple Settings Controls
                Form {
                    Section {
                        Picker("Layout Preset", selection: $config.printLayout) {
                            ForEach(PrintLayoutPreset.allCases) { preset in
                                Label(preset.rawValue, systemImage: preset.systemImage).tag(preset)
                            }
                        }
                        .pickerStyle(.inline)
                    } header: {
                        Text("Print Size")
                    }

                    Section {
                        TextField("Event Headline", text: $config.customHeadline)
                        TextField("Footer Subtitle", text: $config.customSubtitle)
                        Toggle("Show Date Stamp", isOn: $config.showDateOnPrint)
                    } header: {
                        Text("Overlay Branding")
                    }

                    Section {
                        Picker("Virtual Backdrop", selection: $config.virtualBackdrop) {
                            ForEach(VirtualBackdrop.allCases) { backdrop in
                                Label(backdrop.rawValue, systemImage: backdrop.systemImage).tag(backdrop)
                            }
                        }
                    } header: {
                        Text("AI Green Screen (On-Device Vision)")
                    } footer: {
                        Text("Uses Apple's offline Vision person segmentation to replace the background with zero API cost.")
                    }

                    Section {
                        Toggle("Require Lead Capture Before Share", isOn: $config.requireLeadCapture)
                    } header: {
                        Text("Guest Flow")
                    }
                }
                .frame(maxWidth: 380)
            }
            .navigationTitle("Template Builder")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var templatePreviewCard: some View {
        let aspect: CGFloat = {
            switch config.printLayout {
            case .fourBySix: return 2.0 / 3.0
            case .twoBySixStrip: return 1.0 / 3.0
            case .squareSocial: return 1.0
            }
        }()

        let headline = config.customHeadline.isEmpty
            ? (activeEvent.branding?.eventName ?? activeEvent.name)
            : config.customHeadline

        return VStack(spacing: 12) {
            if config.printLayout == .twoBySixStrip {
                VStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(activeEvent.primaryColor.opacity(0.22 + Double(idx) * 0.1))
                            .overlay(
                                Image(systemName: "person.fill")
                                    .font(.title2)
                                    .foregroundStyle(activeEvent.primaryColor.opacity(0.75))
                            )
                    }
                }
                .padding(12)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        config.virtualBackdrop == .none
                        ? activeEvent.primaryColor.opacity(0.22)
                        : Color(config.virtualBackdrop.uiColor).opacity(0.9)
                    )
                    .overlay(
                        VStack(spacing: 8) {
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(.white.opacity(0.85))
                            if config.virtualBackdrop != .none {
                                Text(config.virtualBackdrop.rawValue)
                                    .font(.caption.bold())
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                    )
                    .padding(14)
            }

            VStack(spacing: 4) {
                Text(headline)
                    .font(.headline.bold())
                    .foregroundStyle(.black)
                    .lineLimit(1)
                Text(config.customSubtitle)
                    .font(.caption)
                    .foregroundStyle(.gray)
                    .lineLimit(1)
                if config.showDateOnPrint {
                    Text(activeEvent.date ?? "2026")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 16)
            .padding(.horizontal, 12)
        }
        .aspectRatio(aspect, contentMode: .fit)
        .frame(maxHeight: 500)
        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 24, y: 12)
    }
}
