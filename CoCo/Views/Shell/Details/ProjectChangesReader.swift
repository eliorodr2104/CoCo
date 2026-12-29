#if os(macOS)
import SwiftUI

/// Reads what changed in the project while `Details` or the diff over the composer shows it, and puts `Details` on the
/// comparison they start from. It follows them in a body of its own: in the window's, each step of a reading and each
/// opening of the two would build the sidebar, the chat and the composer again.
struct ProjectChangesReader: ViewModifier {

    let services: AppServices
    let changes : GitChangesViewModel
    let card    : DiffCardModel
    let project : ChatToolbarModel.Refresh

    @Binding
    var showsDetails: Bool

    /// Which comparison `Details` start from in each project.
    @State
    private var opening = DetailsOpening()

    private var showsChanges: Bool {
        showsDetails || card.isOpen
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: showsChanges) {
                if showsChanges {
                    load()
                } else {
                    changes.cancel()
                }
            }
            .onChange(of: DetailsOpening.Moment(
                isPresented: showsDetails,
                isLoading  : changes.isLoading,
                comparisons: changes.comparisons
            )) {
                settle()
            }
            .task(id: project) {
                if showsChanges {
                    load()
                }
            }
    }

    private func load() {
        opening.load(project.folder, in: changes)
        settle()
    }

    private func settle() {
        guard showsDetails else { return }

        if card.isOpen {
            opening.leaveAsIs()
        } else {
            opening.settle(on: services.appPreferences.detailsComparison, in: changes)
        }
    }
}
#endif
