import SwiftUI

/// History (spec 3.5 and 3.6): the results of past tests. Until its piece
/// (issue 71) lands, a page with its title alone.
struct HistoryScreen: View {
    var body: some View {
        NavigationStack {
            Color.clear
                .navigationTitle(Text(Place.history.title))
        }
    }
}

#Preview {
    HistoryScreen()
}
