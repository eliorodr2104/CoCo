import Foundation

/// A project as the sidebar shows it.
struct SidebarSection: Identifiable {

    let project   : SidebarProject
    let isExpanded: Bool

    var id: UUID { project.id }

    /// A search opens every project it finds something in.
    static func sections(of viewModel: SidebarViewModel) -> [SidebarSection] {
        viewModel.filteredProjects.map { project in
            SidebarSection(
                project   : project,
                isExpanded: viewModel.isSearching || viewModel.isExpanded(project.id)
            )
        }
    }
}
