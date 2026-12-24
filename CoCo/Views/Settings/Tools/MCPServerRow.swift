#if os(macOS)
import SwiftUI

/// A server there is: its name and whether it is on, and once open what it runs, who can use it and what to do with it.
struct MCPServerRow: View {

    let server  : MCPServerConfig
    /// All of them: which one is in the way of another is known only together.
    let servers : [MCPServerConfig]
    let isOpen  : Bool
    let onOpen  : () -> Void
    let onToggle: (Bool) -> Void
    let onEdit  : () -> Void
    let onDelete: () -> Void

    @State
    private var isHovered = false

    var body: some View {
        let reach = MCPServerReach(of: server, in: servers)

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onOpen) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(server.name)
                                .font(.system(size: 13, weight: isOpen ? .semibold : .regular))
                                .lineLimit(1)
                            Text("\(server.transport.kindTitle) · Global")
                                .font(.system(size: 11.5))
                                .foregroundStyle(SettingsInk.quiet)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(reach.summary)
                            .font(.system(size: 12))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SteadyButtonStyle())
                .accessibilityElement(children: .combine)
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

                Toggle("\(server.name) enabled", isOn: Binding(get: { server.isEnabled }, set: onToggle))
                    .labelsHidden()

                // The row's own button says so already.
                SettingsChevron(isOpen: isOpen)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onOpen)
            }
            .padding(.horizontal, SettingsRowMetrics.inset)
            .frame(height: 56)
            .background(Color.primary.opacity(isHovered ? SettingsInk.selected / 2 : 0))
            .onHover { isHovered = $0 }

            if isOpen {
                detail(reach)
                    .transition(.opacity)
            }
        }
        .clipped()
    }

    private func detail(_ reach: MCPServerReach) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(server.transport.endpointText)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(SettingsInk.field), in: CoCoRadii.shape(CoCoRadii.control))
                .accessibilityLabel(server.isRemote ? "Address" : "Command")
                .accessibilityValue(server.transport.endpointText)

            VStack(alignment: .leading, spacing: 7) {
                ForEach(reach.agents) { agent in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        SettingsStatusDot(color: color(of: agent.state))
                        Text(agent.name)
                            .frame(width: 116, alignment: .leading)
                        Text(agent.words)
                            .foregroundStyle(SettingsInk.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(size: 12))
                    .accessibilityElement(children: .combine)
                }
            }

            HStack(spacing: 8) {
                if !server.secretRefs.isEmpty {
                    Label("\(server.transport.valueNames.formatted(.list(type: .and))) in your Keychain", systemImage: "key.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Button("Edit…", action: onEdit)
                    .accessibilityLabel("Edit \(server.name)")
                Button("Delete", role: .destructive, action: onDelete)
                    .accessibilityLabel("Delete \(server.name)")
            }
        }
        .padding(.horizontal, SettingsRowMetrics.inset)
        .padding(.top, 2)
        .padding(.bottom, 14)
    }

    /// Nil for what is no fault: off, or not known until an agent connects.
    private func color(of state: MCPServerReach.State) -> Color? {
        switch state {
        case .usable:                          .green
        case .invalid:                         .red
        case .ifSupported, .off, .unsupported: nil
        }
    }
}
#endif
