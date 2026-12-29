import Foundation

/// Device-wide app behavior that is not part of `ConversationPreferences`.
nonisolated struct AppPreferences: Sendable, Hashable, Codable {

    enum DiffLayout: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {
        case unified
        case sideBySide

        var id: String { rawValue }

        var title: String {
            switch self {
            case .unified:    "Unified"
            case .sideBySide: "Side by side"
            }
        }
    }

    enum WorktreeStrategy: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {
        case sharedCheckout
        case isolatedWorktree

        var id: String { rawValue }

        var title: String {
            switch self {
            case .sharedCheckout:   "Shared checkout"
            case .isolatedWorktree: "Separate worktrees"
            }
        }
    }

    /// What the changes in `Details` are first compared with.
    enum DetailsComparison: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {
        case uncommitted
        case staged
        case mainBranch

        var id: String { rawValue }

        var title: String {
            switch self {
            case .uncommitted: "Uncommitted"
            case .staged:      "Staged"
            case .mainBranch:  "Against main"
            }
        }
    }

    var showsUsageOnNewChat   = false
    var detailsComparison     = DetailsComparison.uncommitted
    var diffLayout            = DiffLayout.unified
    var worktreeStrategy      = WorktreeStrategy.sharedCheckout
    var prefersIsolatedPreview = false
    /// The agents the person turned off. Every other one is on, those that come with a later version too.
    var disabledProviders     : Set<ModelProvider> = []
    var editor                = EditorPreferences()

    init() {}

    /// Missing keys keep their defaults so adding a field never invalidates the preferences file.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        showsUsageOnNewChat = try values.decodeIfPresent(Bool.self, forKey: .showsUsageOnNewChat) ?? false
        detailsComparison = try values.decodeIfPresent(DetailsComparison.self, forKey: .detailsComparison) ?? .uncommitted
        diffLayout = try values.decodeIfPresent(DiffLayout.self, forKey: .diffLayout) ?? .unified
        worktreeStrategy = try values.decodeIfPresent(WorktreeStrategy.self, forKey: .worktreeStrategy) ?? .sharedCheckout
        prefersIsolatedPreview = try values.decodeIfPresent(Bool.self, forKey: .prefersIsolatedPreview) ?? false
        // By name, for one that only another version knows not to cost the rest.
        let disabled = try values.decodeIfPresent([String].self, forKey: .disabledProviders) ?? []
        disabledProviders = Set(disabled.compactMap(ModelProvider.init))
        editor = try values.decodeIfPresent(EditorPreferences.self, forKey: .editor) ?? EditorPreferences()
    }
}
