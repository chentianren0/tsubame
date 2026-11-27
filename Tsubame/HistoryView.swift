import SwiftUI

/// The History screen. A placeholder until results are stored and shown.
struct HistoryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("History", systemImage: "clock")
                .navigationTitle("History")
        }
    }
}
