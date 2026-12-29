import Foundation

/// Interactive agent-side card displayed in the transcript for tool permissions and multiple-choice
/// prompts, preserving a compiled read-only state after completion and allowing collapse into a
/// compact tool-style row.
nonisolated struct AgentInteraction: Sendable, Hashable, Identifiable {

    struct ChoiceOption: Sendable, Hashable, Identifiable {

        let id    : String
        let label : String
        let detail: String?

        init(
            id    : String,
            label : String,
            detail: String? = nil
        ) {
            self.id     = id
            self.label  = label
            self.detail = detail
        }
    }

    enum Kind: Sendable, Hashable {
        case permission(
            requestID: ACPRequestID,
            toolKind : ProviderToolCallUpdate.Kind?,
            toolTitle: String,
            detail   : String?,
            options  : [ProviderPermissionOption]
        )
        case question(
            prompt                 : String,
            detail                 : String?,
            options                : [ChoiceOption],
            allowsMultipleSelection: Bool,
            allowsOther            : Bool
        )
    }

    enum Resolution: Sendable, Hashable {
        case approved(optionID: String, label: String)
        case denied(optionID: String?, label: String)
        case answered(optionIDs: [String], labels: [String], otherText: String?)
        case cancelled
    }

    let id        : UUID
    let kind      : Kind
    var resolution: Resolution?
    var isCollapsed: Bool
    /// Whether CoCo can save a rule for exactly this action, when the person asks it to.
    var canRemember = false
    let createdAt : Date
    var resolvedAt: Date?

    init(
        id         : UUID = UUID(),
        kind       : Kind,
        resolution : Resolution? = nil,
        isCollapsed: Bool = false,
        createdAt  : Date = Date(),
        resolvedAt : Date? = nil
    ) {
        self.id          = id
        self.kind        = kind
        self.resolution  = resolution
        self.isCollapsed = resolution == nil ? false : isCollapsed
        self.createdAt   = createdAt
        self.resolvedAt  = resolvedAt
    }

    var isPending: Bool {
        resolution == nil
    }

    var isResolved: Bool {
        resolution != nil
    }

    var isPermission: Bool {
        if case .permission = kind { true } else { false }
    }

    var isDenied: Bool {
        if case .denied = resolution { true } else { false }
    }

    var headingText: String {
        switch (kind, resolution) {
        case (.permission, nil):
            "Approval required"
        case (.permission, .approved):
            "Approved"
        case (.permission, .denied):
            "Denied"
        case (.permission, .cancelled), (.permission, .answered):
            "Cancelled"
        case (.question, nil):
            "Question"
        case (.question, .answered):
            "Answered"
        case (.question, .cancelled), (.question, .approved), (.question, .denied):
            "Skipped"
        }
    }

    var promptText: String {
        switch kind {
        case .permission(_, _, let toolTitle, _, _):
            toolTitle.isEmpty ? "Permission requested" : toolTitle
        case .question(let prompt, _, _, _, _):
            prompt
        }
    }

    var detailText: String? {
        switch kind {
        case .permission(_, _, _, let detail, _):
            detail
        case .question(_, let detail, _, _, _):
            detail
        }
    }

    /// The main button of a permission: never what allows more than this one time.
    var primaryOption: ProviderPermissionOption? {
        if case .permission(_, _, _, _, let options) = kind { options.narrowest(for: .allow) } else { nil }
    }

    var isCommandPermission: Bool {
        if case .permission(_, .execute, _, _, _) = kind { true } else { false }
    }

    var headerSymbolName: String {
        if let resolution {
            return switch resolution {
            case .approved, .answered: "checkmark.circle.fill"
            case .denied:              "xmark.circle.fill"
            case .cancelled:           "minus.circle.fill"
            }
        }
        return switch kind {
        case .permission(_, .read, _, _, _), .permission(_, .search, _, _, _):
            "doc.text"
        case .permission(_, .edit, _, _, _), .permission(_, .delete, _, _, _), .permission(_, .move, _, _, _):
            "square.and.pencil"
        case .permission(_, .execute, _, _, _):
            "terminal"
        case .permission:
            "hammer"
        case .question:
            "questionmark.circle"
        }
    }

    var compactSymbolName: String {
        switch (kind, resolution) {
        case (.permission, .approved):
            "checkmark.shield"
        case (.permission, .denied):
            "xmark.shield"
        case (.permission, .cancelled), (.permission, _):
            "shield.slash"
        case (.question, .answered):
            "checkmark.circle"
        case (.question, _):
            "minus.circle"
        }
    }

    var outcomeSummary: String? {
        guard let resolution else { return nil }

        return switch resolution {
        case .approved(_, let label):
            label
        case .denied(_, let label):
            label
        case .answered(_, let labels, let otherText):
            {
                var parts = labels
                if let trimmed = otherText?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !trimmed.isEmpty {
                    parts.append(trimmed)
                }
                return parts.isEmpty ? "Submitted" : parts.joined(separator: ", ")
            }()
        case .cancelled:
            isPermission ? "Cancelled" : "Skipped"
        }
    }

    var compactSummary: String {
        let base = promptText
        guard let outcome = outcomeSummary, !outcome.isEmpty else {
            return "\(headingText) · \(base)"
        }
        return "\(headingText) · \(outcome) — \(base)"
    }
}
