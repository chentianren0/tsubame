import SwiftUI

/// Settings (spec 3.6 and 3.7), in the system's grouped form. On iPhone and
/// iPad it is a place: the servers, the question before a test on mobile
/// data, then About as the last block of the page. On the Mac it is the
/// Settings window (⌘,), which holds the servers and the question: About is
/// a window of its own there.
struct SettingsScreen: View {
    var body: some View {
        #if os(macOS)
        Form {
            ServersSetting()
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
                ServersSetting()
                MobileDataSetting()
                AboutSection()
            }
            .navigationTitle(Text(Place.settings.title))
        }
        #endif
    }
}

/// The Servers row: the chosen server, which opens the Servers sheet, where
/// the server is chosen and the user's servers are added, edited and removed
/// (spec 3.2). The small chevron is the one of the Test screen's status line,
/// which opens the same sheet.
private struct ServersSetting: View {
    @ChosenServer private var server
    @State private var opensServers = false

    var body: some View {
        Section {
            Button {
                opensServers = true
            } label: {
                HStack {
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
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                // The whole row opens the sheet, not its text alone.
                .contentShape(.rect)
            }
            #if os(macOS)
            .buttonStyle(.plain)
            #endif
            .sheet(isPresented: $opensServers) {
                ServersSheet()
            }
        }
    }
}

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
