# Tsubame specification

Draft, 26 November 2026. This file records what has been decided for version 1.0 and what is still open. Where a decision has a reason, the reason is given beside it.

## 1. What Tsubame is

Tsubame is a network speed test app for iPhone, iPad and Mac. It is a native app in the style of Apple's own apps: clean on the surface, with the full data available to anyone who wants it.

- **Free and open source.** The licence is GPL version 3 or later. The source is on GitHub and the app ships on the App Store.
- **Systems.** iOS 27, iPadOS 27 and macOS 27 only.
- **Languages.** English, French, Japanese, Simplified Chinese and Traditional Chinese, all in version 1.0.
- **Later.** Speed testing comes first. The app may grow into a wider internet and Wi-Fi toolkit.

## 2. Principles

- **We host no public test server.** A free app cannot pay for the bandwidth. Tests run against well-known public servers or a server the user adds.
- **The same choices for everyone.** The server list does not change by country or region. A speed test app lets the user choose.
- **A server that does not answer is shown as that.** The app says the server could not be reached and offers the others. When there is no other, it suggests adding one. It must not look broken.
- **The app collects nothing.** Results stay on the device. Before testing, the user is told who will see their IP address.
- **No sensitive permission the app can do without.** The app does not ask for location. As a result it records the kind of connection but not the Wi-Fi network's name.
- **Plain text.** Every server gets the same kind of privacy notice: who sees the user's IP address and what happens to the results. No warning-style or hedging sentences.
- **Our own app, built from open-source parts** where good ones exist. Copyleft code is acceptable.

## 3. Version 1.0

### 3.1 Tests

**Apple's Responsiveness test.** The method is the IETF draft "Responsiveness under Working Conditions" (`draft-ietf-ippm-responsiveness`, version 09 at the time of writing), which Apple's engineers wrote and Apple ships as the Mac's `networkQuality` tool. One run gives download speed, upload speed, idle delay, and responsiveness for each direction: how quickly the connection reacts while it is busy, in round trips per minute and in milliseconds.

- We write our own implementation from the draft. Apple's is closed, and the open implementation nearest to Apple is two years behind the draft.
- It runs against Apple's servers on Mac, iPhone and iPad, and against a user's own server that speaks the same format.
- It follows the draft with two differences that URLSession forces on us, so its numbers will not match the Mac's built-in tool exactly. Section 7 has the details, and the difference is measured when the engine first runs.
- The draft's timing settings are still changing, so ours are adjustable in code.

**The classic test.** For servers that do not speak Apple's format, the app runs a download and upload test with the same engine. It gives download speed, upload speed, ping, jitter, and ping while the line is busy.

**The Mac's built-in test.** On the Mac, Apple's test can also be run by the system's own tool. The app offers this as a "Run with" choice: this app, or the macOS built-in tool. Every result states which one measured it. The built-in tool reports only at the end, so its run shows progress without live numbers. The app runs it one direction at a time as well, so that its numbers are of the same kind as ours.

**How a test runs.** A test measures download first and then upload, one direction at a time. Apple's tool measures both at once, which makes download read lower on a line where upload is much slower than download. The Responsiveness test uses Apple's 1-second steps, and a test stops after about 20 seconds for each direction. The draft's 5-second steps would make it last about a minute for each direction.

**What the numbers mean.** Every number has one defined method, taken from a recognised standard where there is one, and the classic test uses it on every server. The definitions are set out in the issue for the engine, not in this file.

### 3.2 Servers

| Server | What the user gives | Test |
|---|---|---|
| Apple's servers (built in, the default) | Nothing | Responsiveness |
| Own server in Apple's format | One settings address | Responsiveness |
| LibreSpeed | The server's address | Classic |
| OpenSpeedTest | The server's address | Classic |
| Own Cloudflare Worker | The Worker's address | Classic |
| Any address | A download address and an upload address | Classic |

LibreSpeed and OpenSpeedTest are conveniences on top of "any address": the app already knows where each keeps its download, upload and ping addresses. The Worker's server program lives in its own repository, not in this one.

A server on the local network may use plain HTTP, because home servers rarely have certificates and a test carries no private data. A server on the internet needs HTTPS, and so does a server in Apple's format wherever it is, because the Responsiveness test requires it.

iOS and macOS judge "local" by how the address is written: an IP address, a name without dots (`nas`) or a name ending in `.local`. A home server with any other name, such as `nas.lan`, is added by its IP address.

A home server on HTTPS usually has a certificate it made for itself. When the user adds such a server at a local address, the app says that the certificate cannot be verified and lets the user choose to use the server anyway. After that the app does not check that server's certificate.

### 3.3 First launch

A welcome screen says what the app does. It carries one plain sentence on privacy (the server you test against sees your IP address) and a link to the full privacy page, then a Continue button. It is shown once. The privacy page stays available in Settings. This follows Apple's guidance: no alert at launch and no "I agree" contract.

### 3.4 Mobile data

A test can move hundreds of megabytes. Before a test on mobile data, the app shows a pop-up with the expected data use and two buttons, Run and Cancel. It appears every time until the user turns it off in Settings.

### 3.5 Results and history

- **Full data.** The app shows everything it measured, for transparency. The layout is not decided: see section 6.
- **What a result records.** Date and time; the server and the test; what measured it (this app or the macOS built-in tool); the kind of connection (Wi-Fi, mobile or wired); every measured number and the readings over time behind it; the settings the test ran with; the data used; the duration.
- **A result keeps its own copy of the server's details,** so that editing or deleting a server does not change old results.
- **History.** Results are kept on the device. The user can review them, delete one or all, and export them as JSON. The export carries a version number. There is no iCloud sync.

### 3.6 Structure

Three main places: **Test**, **History** and **Settings**.

- **iPhone:** a tab bar at the bottom.
- **Folding iPhone:** as an iPhone when closed; when open, History shows the list and one result side by side.
- **iPad:** a tab bar at the top that can become a sidebar.
- **Mac:** a sidebar with Test and History, one main window, Settings in its own window, and a Test menu with Start and Stop. No menu bar item in 1.0.

The first build manages servers from the Test screen (a picker, with a "Manage servers" list and a sheet to add or edit), keeps History as its own place, and makes Settings a tab on iPhone and iPad. The alternatives are tried in the debug build: see section 6.

### 3.7 About and privacy

- **In the app.** Settings has an About page with the version, a link to the source repository, the licence, and the privacy text.
- **Privacy policy.** A privacy document in this repository is the app's privacy policy.

## 4. Technology

- **Interface:** SwiftUI, one interface adapted to each device. If SwiftUI proves buggy for some part, another framework can be used there.
- **Language:** Swift 6 language mode.
- **Storage:** SwiftData, on the device only.
- **Networking:** URLSession. The Responsiveness test needs HTTP/2 and per-request timing, and URLSession provides both. It cannot do all that the draft asks, which we accept for a simpler engine: see section 3.1.
- **The engine is its own Swift package** inside this repository. It can be tested without the app, and a small command-line tool drives it when we check it against servers.
- **Security settings:** App Sandbox with outgoing connections, and Xcode's Enhanced Security.
- **Project:** `Tsubame.xcodeproj` at the repository root.
- **Text:** every user-facing string is localisable from the start, in a String Catalog.
- **Debug build:** a switch, absent from release builds, changes between interface variants and loads sample results, so layouts can be judged without running a test.
- **Tests:** Swift Testing.
- **Third-party code:** version 1.0 links no third-party library. The open implementation in section 7 is read as a worked example.

For development, test servers live in `dev-servers/` in the working copy, which git ignores: Apple's reference server, LibreSpeed and OpenSpeedTest, beside the server mode built into the Mac's own test tool.

## 5. Not in version 1.0

- **M-Lab's public test.** It is the one public network that explicitly allows third-party apps, but it publishes each tester's IP address and so needs a consent screen.
- **iperf3,** for tests inside a home or office network.
- **Cloudflare's own service.** Its public test addresses limit and do not permit other apps; its official service for other apps is in private beta.
- **The Mac acting as a test server** for an iPhone on the same Wi-Fi.
- A menu bar item on the Mac, iCloud sync, a spreadsheet export, shortcuts and widgets.

## 6. Open points

These are settled by trying them in the debug build:

- The layout of the result screen, including a side-by-side view of this app's result and the built-in tool's.
- Where servers are managed: from the Test screen, inside Settings, or in a place of their own.
- Whether History is its own place, or recent results sit under the Start button.
- Whether Settings is a tab on iPhone and iPad, or a button that opens a sheet.

## 7. Technical notes

These are the facts the design rests on, checked on 26 November 2026 unless marked. Terms and addresses change, so re-check before relying on one.

**The Responsiveness test**

- Draft: <https://datatracker.ietf.org/doc/draft-ietf-ippm-responsiveness/>. It requires HTTP/2 over TLS and lets a server publish its settings at `/.well-known/nq`.
- A server's settings file is JSON with three addresses: a tiny download, a very large download and an upload. Two naming styles exist in the wild (`small_download_url` and `small_https_download_url`, and so on); accept both.
- Apple's settings address is `https://mensura.cdn-apple.com/api/v1/gm/config`. Apple publishes no terms for other apps using it. Its large file is 4 GiB, so a download restarts when it ends. Its settings name a `test_endpoint` machine, which URLSession cannot target.
- The draft now sets a 5-second interval; Apple's tool keeps 1 second unless told otherwise, and measures both directions at once unless run with `-s`.
- With URLSession, each load-bearing connection is its own session, and per-request timing comes from `URLSessionTaskTransactionMetrics`.
- Open server implementations: <https://github.com/network-quality/server> and <https://github.com/network-quality/goserver>. A Mac can also serve with `networkQuality -S <port>`.
- Open client implementation to read: `cloudflare/networkquality-rs` (Rust). Its calculations match the draft; its control logic is incomplete.
- The reference server runs on HTTPS with a certificate it makes for itself each time it starts.

**What URLSession cannot do**

- When a server's settings contain `test_endpoint`, the draft says the client MUST connect to that machine while forming its requests from the addresses as written. URLSession offers no way to choose where a name leads. Apple's settings contain the field; the reference server's do not.
- The draft says the client SHOULD limit the data waiting to be sent on a connection. URLSession gives no access to that. Timing requests on a busy upload connection wait behind that data, so responsiveness during upload can read worse than the line is.
- URLSession reports upload bytes when it hands them to the system, not when they leave the device.

**The Mac's built-in tool**

- `/usr/bin/networkQuality -c` prints one JSON object at the end, with `dl_throughput`, `ul_throughput`, `responsiveness` and `base_rtt` among its fields. `-M` limits the run time and `-s` tests one direction at a time.
- Several Mac App Store apps run it from inside the App Sandbox. Whether it runs under our Enhanced Security settings is not yet checked.

**Classic servers** (paths to confirm against a running server when each is built)

- LibreSpeed: `garbage.php` for download, `empty.php` for upload and ping, `getIP.php` for the user's address and provider. Its editions place these under slightly different paths.
- OpenSpeedTest: `GET /downloading` and `POST /upload`.
- Cloudflare Worker: `GET /__down?bytes=N` and `POST /__up`. On the free plan one upload request carries at most 100 MB.
- LibreSpeed and OpenSpeedTest serve plain HTTP as we run them in `dev-servers/`.

**Platform rules**

- With `NSAllowsLocalNetworking` set, the system allows plain HTTP, and lets an app accept a certificate it cannot verify, only for an IP address, a name without dots or a name ending in `.local`. Any connection to a local address brings the Local Network permission prompt.
- Reading the Wi-Fi network's name needs location permission, which is why the app does not record it.
- `NWPathMonitor` reports whether a connection is expensive (mobile data or a personal hotspot) and whether Low Data Mode is on.

**M-Lab, for later**

- Conditions for third-party apps: informed consent before a test, a published privacy policy, and at most 40 tests per user per day. Its standard test uses a single connection, so fast lines read low; a multi-connection test exists, and M-Lab should be asked before an app uses it.
