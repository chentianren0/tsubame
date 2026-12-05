import SwiftUI

/// The root of a window: the app's places (spec 3.6), in the system's tabs.
/// On iPhone and iPad the tab bar holds all three. On the Mac the window holds
/// Test and History: Settings is not one of its tabs there.
///
/// The window opens on Test, whichever place was shown last. Each place keeps
/// its state while another is shown. The test belongs to the app's
/// `TestRunner`, not to a place, so it runs on wherever the user is. So do
/// Export Results… and Clear History…, which the window holds.
///
/// On the first launch the welcome stands over the window.
struct Places: View {
    @Environment(TestRunner.self) private var runner
    @ChosenServer private var server
    @State private var place = Place.test
    /// How many times the person has tapped the tab of the place they are
    /// in, for each place: as in a navigation stack, that goes back from a
    /// test's page to what it opened from.
    @State private var returns: [Place: Int] = [:]

    var body: some View {
        TabView(selection: Binding {
            place
        } set: { tapped in
            if tapped == place {
                returns[tapped, default: 0] += 1
            }
            place = tapped
        }) {
            Tab(Place.test.title, systemImage: Place.test.symbol, value: .test) {
                TestScreen()
                    .environment(\.placeReturns, returns[.test, default: 0])
                    #if os(macOS)
                    .widthCounts(place == .test)
                    #endif
            }
            Tab(Place.history.title, systemImage: Place.history.symbol, value: .history) {
                HistoryScreen()
                    .environment(\.placeReturns, returns[.history, default: 0])
                    #if os(macOS)
                    .widthCounts(place == .history)
                    #endif
            }
            #if !os(macOS)
            Tab(Place.settings.title, systemImage: Place.settings.symbol, value: .settings) {
                SettingsScreen()
            }
            #endif
        }
        .testAlerts()
        .offersAllResults()
        .welcomeSheet()
        // What a failed test said was about the server chosen then. Another
        // choice, or an edit of the chosen server, in whichever place the
        // Servers sheet was opened, forgets it.
        .onChange(of: server) {
            runner.clearFailure()
        }
        #if os(macOS)
        .offersTestMenu()
        .focusedSceneValue(\.place, $place)
        #endif
    }
}

#if os(macOS)
extension View {
    /// Lets the least width that a place needs (`LeastWidth`) reach the
    /// Mac's window only while the place is shown. The tabs keep a place that is
    /// not shown, with its state, and the width of History's results or of a
    /// page's evidence would otherwise keep the Mac's window wide in the
    /// other place.
    fileprivate func widthCounts(_ isShown: Bool) -> some View {
        transformPreference(LeastWidth.self) { width in
            if !isShown {
                width = 0
            }
        }
    }
}
#endif

extension EnvironmentValues {
    /// How many times the person has tapped the tab of the place they are
    /// in: a place goes back from a test's page each time.
    @Entry var placeReturns = 0
}

/// One of the app's three places.
enum Place: Hashable {
    case test
    case history
    case settings

    var title: LocalizedStringResource {
        switch self {
        case .test: LocalizedStringResource("Test", comment: "The place of the Test screen: its tab, its item in the Mac's View menu, and the Mac's menu that holds Start and Stop.")
        case .history: LocalizedStringResource("History", comment: "The place that lists the results of past tests: its tab, its title, and its item in the Mac's View menu.")
        case .settings: LocalizedStringResource("Settings", comment: "The place of the app's settings and of About, on iPhone and iPad: its tab and its title.")
        }
    }

    /// The symbol of the place's tab: for Test the two arrows of its
    /// readouts.
    var symbol: String {
        switch self {
        case .test: "arrow.up.arrow.down"
        case .history: "clock"
        case .settings: "gearshape"
        }
    }
}

#if os(macOS)
/// The places of the Mac's window in its View menu, with the keys of Apple's
/// apps that show one of a few places: Test (⌘1) and History (⌘2).
struct PlaceCommands: Commands {
    @FocusedBinding(\.place) private var place

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            item(.test, key: "1")
            item(.history, key: "2")
            Divider()
        }
    }

    private func item(_ shown: Place, key: KeyEquivalent) -> some View {
        Button {
            place = shown
        } label: {
            Label(shown.title, systemImage: shown.symbol)
        }
        .keyboardShortcut(key)
        .disabled(place == nil)
    }
}

extension FocusedValues {
    /// The place that the main window shows.
    @Entry var place: Binding<Place>?
}
#endif
