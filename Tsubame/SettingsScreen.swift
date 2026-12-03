import SwiftUI

/// Settings (spec 3.6 and 3.7): the app's settings and, on iPhone and iPad,
/// About. Until its piece (issue 70) lands, a page with its title alone.
struct SettingsScreen: View {
    var body: some View {
        NavigationStack {
            Color.clear
                .navigationTitle(Text(Place.settings.title))
        }
    }
}

#Preview {
    SettingsScreen()
}
