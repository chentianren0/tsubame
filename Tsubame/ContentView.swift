import SwiftUI

/// The app's three places. The sidebar-adaptable style gives a tab bar at the
/// bottom on iPhone, a tab bar at the top that can become a sidebar on iPad,
/// and a sidebar on the Mac, where Settings has its own window instead. The
/// first launch shows the welcome screen over them.
struct ContentView: View {
    /// Interface tests set it for one launch with the launch arguments
    /// `-welcomeSeen YES` or `-welcomeSeen NO`.
    @AppStorage("welcomeSeen") private var welcomeSeen = false

    var body: some View {
        TabView {
            Tab(LocalizedStringResource("Test", comment: "The place where the user runs a speed test: a tab, an item in the sidebar, the title of its screen, and on the Mac the menu that holds Start and Stop."), systemImage: "gauge.with.needle") {
                TestView()
            }
            Tab(LocalizedStringResource("History", comment: "The place that lists the results of past tests: a tab, an item in the sidebar and the title of its screen."), systemImage: "clock") {
                HistoryView()
            }
            #if !os(macOS)
            Tab(LocalizedStringResource("Settings", comment: "The place for the app's settings: a tab and the title of its screen."), systemImage: "gear") {
                SettingsView()
            }
            #endif
        }
        .tabViewStyle(.sidebarAdaptable)
        .sheet(isPresented: showsWelcome) {
            WelcomeView()
        }
    }

    /// Shows the welcome screen until it has been seen, and records that it
    /// was seen when it closes.
    private var showsWelcome: Binding<Bool> {
        Binding {
            !welcomeSeen
        } set: { isShown in
            if !isShown {
                welcomeSeen = true
            }
        }
    }
}

#Preview {
    ContentView()
}
