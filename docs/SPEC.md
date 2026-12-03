# Tsubame specification

Draft, 26 November 2026. This file records what has been decided for the first release. Where a decision has a reason, the reason is given beside it.

## 1. What Tsubame is

Tsubame is a network speed test app for iPhone, iPad and Mac. It is a native app in the style of Apple's own apps: clean on the surface, with the full data available to anyone who wants it.

- **Free and open source.** The licence is GPL version 3 or later. The source is on GitHub and the app ships on the App Store.
- **Systems.** iOS 27, iPadOS 27 and macOS 27 only.
- **Languages.** English, French, Japanese, Simplified Chinese and Traditional Chinese, all in the first release.
- **Later.** The app may grow into a wider internet and Wi-Fi toolkit.

## 2. Principles

- **We host no public test server.** A free app cannot pay for the bandwidth. Tests run against well-known public servers or a server the user adds.
- **The same choices for everyone.** The server list does not change by country or region. A speed test app lets the user choose.
- **A server that does not answer is shown as unreachable.** The app says the server could not be reached and offers the others. When there is no other, it suggests adding one. It must not look broken.
- **The app collects nothing.** Results stay on the device. Before testing, the user is told who will see their IP address.
- **No sensitive permission the app can do without.** The app does not ask for location. As a result it records the kind of connection but not the Wi-Fi network's name.
- **Plain text.** Every server gets the same kind of privacy notice: who sees the user's IP address and what happens to the results. No warning-style or hedging sentences.
- **The app does not send the user elsewhere.** An address is shown as text that can be copied. Nothing in the app opens the browser or another app.
- **Our own app, built from open-source parts** where good ones exist. Copyleft code is acceptable.

## 3. The first release

### 3.1 Tests

**Apple's Responsiveness test.** The method is the IETF draft "Responsiveness under Working Conditions" (`draft-ietf-ippm-responsiveness`, version 09 at the time of writing), which Apple ships as the Mac's `networkQuality` tool. One run gives download speed, upload speed, idle delay, and responsiveness for each direction: how quickly the connection reacts while it is busy, in round trips per minute and in milliseconds.

- We write our own implementation from the draft. Apple's is closed, and the open implementation nearest to Apple is nearly three years behind the draft.
- It uses Apple's 1-second steps, combines the two delays as Apple's tool does, and like that tool stops adding connections once the speed is stable. Otherwise it follows the draft, except where URLSession (section 6) or Apple's own servers leave no choice. Its numbers will therefore not match Apple's tool exactly, even when that tool is run one direction at a time with `-s`. The difference is measured when the engine first runs.
- The draft's timing settings are still changing, so ours are adjustable in code.

**The classic test.** For servers that do not speak Apple's format, the app runs a download and upload test with the same engine. It gives download speed, upload speed, ping, jitter, and ping while the line is busy.

**How a test runs.** A test measures download first and then upload. Apple's tool measures both at once, which makes download read lower on a line where upload is much slower than download. A test stops after about 20 seconds for each direction. The draft's 5-second steps would make it last about a minute for each direction.

**What the numbers mean.** Every number has one defined method, taken from a recognised standard where there is one, and the classic test uses it on every server. The definitions are in the issue for the engine.

### 3.2 Servers

| Server | What the user gives | Test |
|---|---|---|
| Apple's servers (built in, the default) | Nothing | Responsiveness |
| Own server in Apple's format | One settings address | Responsiveness |
| LibreSpeed | The server's address | Classic |
| OpenSpeedTest | The server's address | Classic |
| Any address | A download address and an upload address | Classic |

LibreSpeed and OpenSpeedTest are conveniences on top of "any address": the app already knows where each keeps its download, upload and ping addresses.

A server in Apple's format that does not offer HTTP/2, Apple's own included, gets the classic test instead (section 6).

A server on the local network may use plain HTTP, because home servers rarely have certificates and a test carries no private data. A server on the internet needs HTTPS, and so does a server in Apple's format wherever it is, because the test needs HTTP/2 and URLSession uses HTTP/2 only over HTTPS.

For plain HTTP, and for a certificate they cannot verify, iOS and macOS judge "local" by how the address is written: a private IP address, a name without dots (`nas`) or a name ending in `.local`. A home server with any other name, such as `nas.lan`, is added by its IP address. The app keeps no copy of this rule, which Apple documents only in part (section 6). It asks the system, by trying the server when it is added.

A home server on HTTPS usually has a certificate it made for itself. When the user adds a server whose certificate cannot be verified, the app says so and lets the user choose to use the server anyway. The system allows this only at a local address. Where it does, the app no longer checks that server's certificate. Where it refuses, the app says so.

### 3.3 First launch

A welcome screen says what the app does. It carries one plain sentence on privacy (the server you test against sees your IP address) and a link to the full privacy page, then a Continue button. It is shown once. This follows Apple's guidance: no alert at launch and no "I agree" contract.

### 3.4 Mobile data

A test can move hundreds of megabytes, and more than a gigabyte on a very fast line. Before a test on mobile data, the app shows a pop-up that says so, with two buttons, Run and Cancel. It appears every time until the user turns it off in Settings. A connection through an iPhone's Personal Hotspot counts as mobile data.

### 3.5 Results and history

- **Full data.** The app shows everything it measured, for transparency.
- **What a result records.** Date and time; the server and the test; the kind of connection (Wi-Fi, mobile or wired); every measured number and the readings over time behind it; the data used; the duration.
- **A result keeps its own copy of the server's details,** so that editing or deleting a server does not change old results.
- **History.** The user can review results, delete one or all, and export them as JSON. The export carries a version number.

### 3.6 Interface

The interface is designed as a whole, in the manner of Apple's own apps: simple on the surface but not empty, with one clear focus on each screen. The first interface, built from the system's stock forms and lists, was removed. The new one is built piece by piece (issue 59), and this section grows with it. What is decided:

- **Three places:** Test, History and Settings. The app opens on Test, whichever place was shown last. A place keeps its state while the user is in another, and a test runs on in every place: it belongs to the app, not to the Test screen.
- **The way between the places** is the system's. On iPhone and iPad it is the tab bar with the three places, where the system puts it: at the bottom on iPhone and in a narrow iPad window, at the top in a wide one, along the side on some screens of an iPhone Duo. On the Mac the main window holds Test and History, as the system shows two tabs in a window, and the View menu has Test (⌘1) and History (⌘2). Settings is not a tab there: it is its own window.
- **Layers follow importance.** A result has three levels: the two speeds at a glance; the full result, with every main number and its chart, the server, the connection and the data used; and the evidence, the raw readings and the times behind a number.
- **Animation** where something important appears, disappears or changes.
- **Who sees the user's IP address** is said in the welcome, where a server is chosen, and in the privacy policy.
- **iPhone is used upright.** iPad, iPhone Duo and Mac follow the size of the window.
- **Text size.** The screens that are read follow the user's text size up to the third accessibility size. The Test screen's numbers keep their size, and its labels follow the standard sizes.
- **Mac:** one main window, Settings in its own window, and a Test menu with Start (⌘R) and Stop (⌘.). Both work whichever place the window shows, and Start brings the window back to Test.

**The Test screen** (issue 61) is one instrument whose parts are always there: two readouts, Download above Upload, then a status line and one button. The app opens on it.

- **A readout** is a direction's label, its speed, and below the speed the line of that speed over the time of the direction. At rest, before a test and after one, both readouts have the same middle size. While a direction is measured, its readout is large and the other is one small row that keeps its number.
- **A test changes the size and the content of these parts and never swaps one for another,** so each change of state (ready, reaching the server, download, upload, finished, stopped, failed) is one movement of things already on the screen, which the next change can take over at any moment. With Reduce Motion a readout changes size by a fade between its two sizes, and the line is drawn reading by reading.
- **The number leads, and the line is its record:** thin, with no axes, labels or grid. It shows the engine's speed readings, the average each second (section 3.1), joined by a smooth curve that shows no speed between them that no reading gave. Before there is data, a readout shows a dash with the unit, one quiet line of text in the number's place, and a flat hairline. A number that arrives rolls in in the dash's place, and a number that changes rolls. A number that leaves fades as one piece with its unit, and the dash comes after it.
- **A speed of 1,000 Mbps or more is written without a decimal,** everywhere in the app, so that a speed never needs more than five digits.
- **After a test** each readout shows the direction's other main number below its line, its responsiveness or its loaded ping, and one row below the readouts shows the idle numbers. A stopped test leaves nothing. A failed test shows its title and its sentence below the readouts.
- **The status line** names the server and the kind of connection, and says so while the server is reached. At rest it is where the server is chosen: a button, with a small chevron after its text, that opens the Servers sheet. During a test it is plain text. **The button** is Start, in the accent colour, or Stop, in plain glass: it changes in place.
- **Colour arrives with the data.** A blue carries download and a violet carries upload, and a direction never depends on its colour alone: each readout has its arrow and its label. The app's accent colour is the download blue, a shade deeper in the dark appearance, so that white text on it keeps its contrast.
- **The instrument fits the space it has** and never scrolls: where the space is short, its numbers and lines shrink in proportion. On iPhone the readouts are in the upper part of the screen and the button is low, above the tab bar. A window is never shorter than the Test screen needs with the tab bar at the largest standard text size: an iPad window is at least 560 points high below its top inset, taller than the system's smallest window, and every iPhone is taller already. In a wide window the same instrument sits in a column in the middle, and in a large window it grows, by one factor for all its sizes, up to about 1.3. Where a screen folds, the readouts keep to one side of the fold and the status line and the button to the other. An iPhone Duo that is open flat is one surface, and the column sits in its middle.
- **Orientation.** The app supports only the upright orientation on iPhone. An iPhone Duo is upright while it is closed, and turns freely while it is open: the one setting does both, as tried in the simulator of iOS 27.3.

**A result's page** (issue 68) is the second level of a result: the full result. One page serves a result wherever it comes from, the Test screen after a test and History, and knows nothing of where it is shown.

- **It speaks the instrument's language,** with the instrument's own drawing: a number leads, with its unit small beside it, a label names it, and the line of its readings lies under it. It is one column with the instrument's margins and at most its width, and it scrolls.
- **The title** is the date and the time of the test, as the system writes them ("Today at 21:04"), and below it one line with the server's short name and the kind of connection. On the Mac, whose window shows its tabs in the toolbar and no title, the page shows them at its top.
- **A direction** is led by its speed at the instrument's middle size, with its line. Below it, smaller, its other main number: the responsiveness with the time of one round trip beside it ("1,153 RPM · 52.0 ms") and no line, because its handful of readings, one each second from the second the speed became stable, would draw only a stub, and they are in its evidence; or the loaded ping with the line of its readings, in the direction's colour.
- **Idle,** under its heading, has the numbers measured before any load, smaller and without colour: the idle delay, or the ping with the line of its readings and the jitter.
- **The test,** as rows of a label and a value: the server's kind, and for a server the user added each address under its label, as text that can be selected and copied, and that its certificate is not checked when the user chose so; the connection; the duration; the data used, sent and received together. A classic result from a server in Apple's format says that responsiveness was not measured, because the connection to the server did not use HTTP/2: the server may not offer it, or something on the way, such as a proxy, may have ended the connection on HTTP/1.1.
- **Every number the test holds is shown.** One that it measured without a value reads "No Value"; one that it does not hold is not shown.
- **The page follows the text size** up to the third accessibility size. The two speeds keep the instrument's size.

**The evidence** is the third level: what lies behind one number. Each number on the page is a button, with a small chevron at the end of its label, that opens its evidence in the system's inspector: a column at the trailing side of a wide window, beside the page, and on iPhone and in a narrow iPad window a sheet that rests at half the screen, over which the page can still be scrolled and its numbers chosen; the page scrolls a chosen number above the sheet when the sheet would hide it. Choosing another number changes what the inspector shows, so the reader never goes back and forth. Where the inspector is a column, a toolbar button shows and hides it, and the chosen number stands on a quiet ground. On the Mac the window widens when the inspector opens, if it is too narrow for both, and cannot be made narrower than both need while it is open; the View menu has Show Inspector and Hide Inspector.

- **From the top:** the number with its full name, its group above its name ("Download", "Responsiveness"), and one plain sentence that says what it measured and whether more or less is better; how sure it is, for a speed and a responsiveness; for a responsiveness the time of one round trip, for a speed the data the test moved in its direction.
- **The chart of its readings** leads here, so it has what the readout's line leaves out: an axis of time since the test started, an axis in the number's unit, and a mark for each reading. A speed's and a responsiveness's readings, one each second, are joined by a line; the readings of a time are single timing requests, so their chart marks points and joins nothing. A number or a time with fewer than two readings has no chart: its list shows the reading.
- **The times behind a number,** for a responsiveness and for the idle delay: each with its name, its value, its sentence and the chart of its own readings, and a row that opens all its readings in place. Where a time was too short for the system to measure, such as a handshake under 1 ms, the number leaves it out (section 3.1), and the evidence says so. The jitter, which has no readings of its own, shows those of the ping.
- **The readings,** every one, each with its time and its value; a handshake's in whole milliseconds, as the system times it, and one of 0 as under 1 ms: the first ten, and one row that opens the rest in place, with their count, and closes them again. The readings of a time behind a number open below their row, which stays in place. A list that would hide only a few shows them all. A direction's thousands of timing readings open without a pause, because the evidence is a lazy stack and a chart of single timings is drawn as one plot.
- **A number without a value** says that the test measured it but got no reading of it.

**From the Test screen,** after a test, a Details button with a chevron stands at the end of the row of idle numbers, in the accent colour, and a tap on either readout does the same. A stopped or a failed test has no result and no button. The page shows the result that the instrument shows, also when it could not be saved. It is a page of the Test place, with the tab bar as on any page: on iPhone and iPad it grows out of the instrument in the system's zoom and closes back into it, and on the Mac it opens as the system opens a page. A new test returns to the instrument: on the Mac, Start in the Test menu does so while the page is open.

**Settings** (issue 70) is the system's grouped form: settings are the one place where the system's form is the right tool. On iPhone and iPad it is the third place. On the Mac it is the Settings window (⌘,).

- **The question on mobile data** (section 3.4) is one switch, Ask Before Testing on Mobile Data, on until the user turns it off. Below it the form says how much data a test can use, and that a connection through an iPhone's Personal Hotspot counts as mobile data. The Mac's Settings window holds this alone.
- **Servers**, on iPhone and iPad, is a section of its own between the question and About: one row with the chosen server's name and the small chevron of the Test screen's status line, which opens the Servers sheet (below). The Mac's Settings window has no such row: there a server is chosen from the status line.
- **About** is the last block of the page on iPhone and iPad (section 3.7). It is quiet, not a hero: the app's icon at 64 points with the name and the version beside it, then a row each for the source code, the licence and the privacy policy. At the accessibility text sizes the name and the version go below the icon.
- **The icon.** On iPhone and iPad the system gives no image of an icon made with Icon Composer, so the page shows an image in the asset catalog, made from the owner's exports of the icon: 64 points at 2x and 3x, with a light and a dark appearance. The light icon's ground is white and stands on a white row, so it has a thin inner edge, as the system gives light icons in its lists. On the Mac the About window takes the icon from the system.
- **Text size.** Settings and the policy follow the text size up to the third accessibility size. Where a row's label and value do not fit side by side, the system's form puts the value below the label. The space between the policy's paragraphs grows with its text.

**Servers** (issue 69) are chosen, added, edited and removed in one sheet, the system's, which the Test screen's status line opens, and so does the Servers row in Settings on iPhone and iPad.

- **The list** is like the system's list of Wi-Fi networks: Apple's servers first, then the user's in the order they were added, each with its short name and below it its kind, and the chosen one with a checkmark. A server whose certificate is not checked says so in its second line. A tap on a row chooses the server: the choice holds at once and is remembered, and the checkmark and the notice change together. Add Server is the last row. Below the list, the chosen server's notice says who sees the user's IP address and that the results stay on the device (section 2).
- **A server's page.** Each server of the user's has an info button, which opens its page inside the sheet, and Add Server opens the same page empty: the type, and the kind's addresses, each with its label, its hint below it, and below that what is wrong with it. An address that is not a web address, or a server in Apple's format without HTTPS, is refused there before anything is tried. Then the server is tried with one request (section 3.2): meanwhile the page says so, its fields are dimmed and Cancel stops it. A failure is said in an alert, in the words of a failed test, and a certificate that cannot be verified offers Use Anyway. An edit that leaves the addresses as they were tries nothing. A server that was just added is chosen.
- **Removing.** Remove Server, at the bottom of a server's page, asks first. Removing the chosen server leaves Apple's servers chosen. A result keeps its own copy of its server, so History does not change.
- **After a test** the status line names the test's server and connection until the user chooses another server. A failed test offers one button below its sentence: Choose Another Server, or Add a Server when there is no other, which opens the sheet on the page that adds one (section 2). Choosing another server, or editing the chosen one, clears the failure.

### 3.7 About and privacy

- **In the app.** About shows the app's icon, its name, the version with its build number, the address of the source repository, the licence (GNU GPL 3.0 or later) and the way to the privacy policy. On iPhone and iPad it is the last block of the Settings page. On the Mac it is the app's own About window, which About Tsubame in the app menu opens in place of the system's panel, as in Apple's apps: like that panel it has no title in its bar, cannot be minimized and takes the size of its content, and its last line is a button that opens the privacy policy.
- **Nothing in About opens anything outside the app** (section 2). The address of the source code is text that can be selected and copied. VoiceOver reads it with its dots and slashes, reads the licence in words, and passes over the icon, which is decoration.
- **Privacy policy.** It is a document in this repository, `docs/privacy/PRIVACY.md`, in English only, and the app bundles it and shows it untranslated: VoiceOver reads it in an English voice whatever the app's language. Its page shows the document's title as the page's title, then every heading and paragraph, as text that can be selected, in a column that keeps its lines short enough to read in a wide window.
- **One page, shown where the user is.** The policy is pushed from About on iPhone and iPad. On the Mac it has a window of its own, opened from the About window and from the Help menu, which holds it in place of the system's help item: the app has no help book. The page brings no bar of its own: whoever shows it gives it one, so that the welcome can show it in a sheet (issue 72).

## 4. Technology

- **Interface:** SwiftUI, one interface adapted to each device. The layout follows the size of the window, not the kind of device, so it also fits a resized iPad window and an iPhone Duo. If SwiftUI proves buggy for some part, another framework can be used there.
- **Language:** Swift 6 language mode.
- **Storage:** SwiftData, on the device only.
- **Networking:** URLSession. The Responsiveness test needs HTTP/2 and per-request timing, and URLSession provides both. It cannot do all that the draft asks, which we accept for a simpler engine: see section 3.1.
- **The engine is its own Swift package** inside this repository. It can be tested without the app, and a small command-line tool drives it when we check it against servers.
- **Security settings:** App Sandbox with outgoing connections, and Xcode's Enhanced Security.
- **Project:** `Tsubame.xcodeproj` at the repository root.
- **Text:** every user-facing string is localisable from the start, in a String Catalog.
- **Debug build:** it can load sample results, so layouts can be judged without running a test. It can also play a sample test: the readings of one of the sample results, in their own time, through the path of a real test, without the network and without saving. The launch argument `-sampleTest` with `apple`, `classic` or `failure` chooses the sample that Start plays, and is the only way to it. `-startsTest YES` starts a test as the app opens, once in a launch. `-sampleResult` with a number from 1 to 6 shows the page of that sample result, in the order of the sample file, as the result of the last test, without running one. The interface tests run on it.
- **Tests:** Swift Testing.
- **Third-party code:** the first release links no third-party library. The open implementation in section 6 is read as a worked example.

## 5. Not in the first release

- **M-Lab's public test.** It is the one public network that explicitly allows third-party apps, but it publishes each tester's IP address and so needs a consent screen.
- **iperf3,** for tests inside a home or office network.
- **Cloudflare's own service.** Cloudflare publishes no terms for other apps using its public test addresses.
- **A user's own Cloudflare Worker** as a test server.
- **Running the Mac's built-in tool** from the app, as a second way to run Apple's test.
- **The Mac acting as a test server** for an iPhone on the same Wi-Fi.
- A menu bar item on the Mac, iCloud sync, a spreadsheet export, shortcuts and widgets.

## 6. Technical notes

These are the facts the design rests on, checked on 26 and 27 November 2026. Terms and addresses change, so re-check before relying on one.

- The draft: <https://datatracker.ietf.org/doc/draft-ietf-ippm-responsiveness/>.
- Apple's settings address is `https://mensura.cdn-apple.com/api/v1/gm/config`. Apple publishes no terms for other apps using it. It leads to different networks by place and by hour, and one of them offers only HTTP/1.1.
- Open client implementation: `cloudflare/networkquality-rs` (Rust). Its calculations match the draft; its control logic is incomplete.

**What URLSession cannot do**

- It uses HTTP/2 only over HTTPS. The draft allows a test over plain HTTP.
- Over HTTP/1.1 a timing request cannot share a busy connection, so the draft lets a client use the system's own round-trip estimate instead. URLSession does not give it, so responsiveness can be measured only over HTTP/2.
- When a server's settings contain `test_endpoint`, the draft says the client MUST connect to that machine while forming its requests from the addresses as written. URLSession offers no way to choose where a name leads. Apple's settings contain the field.
- The draft says the client SHOULD keep the data waiting to be sent on a connection to about 5 ms' worth. URLSession gives no access to that setting. Timing requests on a busy upload connection wait behind that data, so responsiveness during upload can read worse than the line is.
- It counts upload bytes when it hands them to the system, not when they leave the device. This was measured; Apple's documentation does not say. At 2 Mbit/s, the upload speed was off by up to about 20% for this reason.

**Platform rules**

- With `NSAllowsLocalNetworking` set, the system allows plain HTTP, and lets an app accept a certificate it cannot verify, only for a private IP address, a name without dots or a name ending in `.local`. Apple's documentation says only "IP addresses"; the limit to private ones was measured.
- The first connection to a device on the same Wi-Fi or Ethernet network brings the Local Network permission prompt, whatever its address looks like, and the system remembers the answer.
- Reading the Wi-Fi network's name needs location permission.
