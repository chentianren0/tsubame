import SwiftUI

/// The Test screen. A placeholder until the screen that runs a test is built.
struct TestView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Test", systemImage: "gauge.with.needle")
                .navigationTitle("Test")
        }
    }
}
