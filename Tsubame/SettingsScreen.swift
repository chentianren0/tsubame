import SwiftUI

/// Settings (spec 3.6 and 3.7), in the system's grouped form. On iPhone and
/// iPad it is a place: the question before a test on mobile data, the
/// servers, then About as the last block of the page. On the Mac it is the
/// Settings window (⌘,), which holds the question alone: About is a window
/// of its own there, and a server is chosen from the Test screen's status
/// line.
struct SettingsScreen: View {
    var body: some View {
        #if os(macOS)
        Form {
            MobileDataSetting()
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        // The width of the Mac's settings windows; the height of the content.
        .frame(width: 450)
        .fixedSize(horizontal: false, vertical: true)
        #else
        NavigationStack {
            Form {
                MobileDataSetting()
                ServersSetting()
                AboutSection()
            }
            .navigationTitle(Text(Place.settings.title))
        }
        #endif
    }
}

#if !os(macOS)
/// The Servers row, on iPhone and iPad: the chosen server, which opens the
/// Servers sheet, where the server is chosen and the user's servers are
/// added, edited and removed (spec 3.2). It looks like the form's other rows
/// with a value and a chevron, though it opens a sheet rather than a page.
private struct ServersSetting: View {
    @ChosenServer private var server
    @State private var opensServers = false

    var body: some View {
        Section {
            Button {
                opensServers = true
            } label: {
                // The distances of the system's own chevron in a form row,
                // as in the Privacy Policy row below: 14 points after the
                // value (with the 4 that the value keeps after it) and 2
                // points in from the row's end.
                HStack(spacing: 10) {
                    LabeledContent {
                        Text(server.shortName)
                            .foregroundStyle(Color.secondary)
                    } label: {
                        Text(ServersSheet.title)
                            .foregroundStyle(Color.primary)
                    }
                    Image(systemName: "chevron.forward")
                        .imageScale(.small)
                        .fontWeight(.semibold)
                        // The grey of the system's own chevron: inside a
                        // button, .tertiary would take the button's tint.
                        .foregroundStyle(Color(uiColor: .tertiaryLabel))
                        .padding(.trailing, 2)
                        .accessibilityHidden(true)
                }
                // The whole row opens the sheet, not its text alone.
                .contentShape(.rect)
            }
            .sheet(isPresented: $opensServers) {
                ServersSheet()
            }
        }
    }
}
#endif

/// The switch for the question before a test on mobile data (spec 3.4), with
/// how much data a test can use and what counts as mobile data below it.
private struct MobileDataSetting: View {
    @AppStorage(MobileData.asksKey) private var asks = true

    var body: some View {
        Section {
            Toggle(isOn: $asks) {
                Text("Ask Before Testing on Mobile Data", comment: "The switch in Settings for the question before each test on mobile data, which includes an iPhone's Personal Hotspot.")
            }
        } footer: {
            Text("\(Text(MobileData.dataUse)) A connection through an iPhone's Personal Hotspot counts as mobile data.", comment: "Below the switch in Settings for the question before a test on mobile data. The placeholder is the sentence on how much data a test can use; a Mac or an iPad joined to an iPhone's hotspot is on mobile data too.")
        }
    }
}

#Preview {
    SettingsScreen()
}

