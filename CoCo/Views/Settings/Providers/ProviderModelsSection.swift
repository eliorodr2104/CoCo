#if os(macOS)
import SwiftUI

/// Controls which models from a provider appear in the model picker.
struct ProviderModelsSection: View {

    let provider: ModelProvider
    let services: AppServices
    var onRefresh: (() async -> Void)? = nil

    @State
    private var isRefreshing = false

    var body: some View {
        let models = services.knownModels(for: provider).filter { !$0.id.isEmpty }
        let enabledCount = models.filter { services.isModelEnabled($0.id, for: provider) }.count

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Models")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                if !models.isEmpty {
                    Text(enabledCount < models.count
                         ? "\(enabledCount) of \(models.count) shown"
                         : "\(models.count) model\(models.count == 1 ? "" : "s")")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                }
                Spacer()
                if services.appPreferences.modelVisibility.hasDisabledModels(for: provider) {
                    Button("Enable All") {
                        services.enableAllModels(for: provider)
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                }
                if let onRefresh, !models.isEmpty {
                    refreshButton(title: "Refresh", action: onRefresh)
                }
            }

            if models.isEmpty {
                Text("No models loaded yet.")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                if let onRefresh {
                    refreshButton(title: "Load Models", action: onRefresh)
                }
            } else {
                Group {
                    if models.count > 8 {
                        ScrollView {
                            modelRows(models)
                        }
                        .frame(maxHeight: 280)
                    } else {
                        modelRows(models)
                    }
                }
                .background(Color.primary.opacity(SettingsInk.field), in: CoCoRadii.shape(CoCoRadii.control))
            }
        }
    }

    private func modelRows(_ models: [ModelInfo]) -> some View {
        VStack(spacing: 0) {
            ForEach(models) { model in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.title)
                            .font(.system(size: 12.5))
                        if model.title != model.id {
                            Text(model.id)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(SettingsInk.quiet)
                        }
                    }
                    .opacity(services.isModelEnabled(model.id, for: provider) ? 1 : 0.5)
                    Spacer(minLength: 8)
                    Toggle("", isOn: Binding(
                        get: { services.isModelEnabled(model.id, for: provider) },
                        set: { services.setModel(model.id, for: provider, enabled: $0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .accessibilityLabel("Show \(model.title)")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                if model.id != models.last?.id {
                    Rectangle()
                        .fill(Color.primary.opacity(SettingsInk.hairline))
                        .frame(height: 1)
                        .padding(.leading, 10)
                }
            }
        }
    }

    @ViewBuilder
    private func refreshButton(title: String, action: @escaping () async -> Void) -> some View {
        Button {
            Task {
                isRefreshing = true
                await action()
                isRefreshing = false
            }
        } label: {
            if isRefreshing {
                ProgressView()
                    .controlSize(.small)
            } else {
                Text(title)
            }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .disabled(isRefreshing)
    }
}
#endif
