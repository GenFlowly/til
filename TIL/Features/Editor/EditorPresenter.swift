import SwiftUI

extension View {
    /// Presents the entry editor for `request`, then the Day complete screen if that save completed the day for the first time.
    func entryEditor(_ request: Binding<EditorRequest?>) -> some View {
        modifier(EditorPresenter(request: request))
    }
}

private struct EditorPresenter: ViewModifier {
    @Binding var request: EditorRequest?
    @State private var completedDay: DayKey?
    @State private var pendingCompletion: DayKey?

    func body(content: Content) -> some View {
        content
            .sheet(item: $request, onDismiss: {
                if let day = pendingCompletion {
                    pendingCompletion = nil
                    completedDay = day
                }
            }) { request in
                EntryEditorScreen(request: request) { receipt in
                    if let receipt, receipt.firstCompletion { pendingCompletion = receipt.entry.day }
                    self.request = nil
                }
            }
            .fullScreenCover(item: $completedDay) { day in
                DayCompleteView(day: day) { completedDay = nil }
            }
    }
}

extension DayKey: Identifiable {
    var id: String { description }
}
