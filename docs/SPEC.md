# Tsubame specification

Draft, 26 November 2026. This file records what has been decided for version 1.0. Where a decision has a reason, the reason is given beside it.

## 1. What Tsubame is

Tsubame is a network speed test app for iPhone, iPad and Mac. It is a native app in the style of Apple's own apps: clean on the surface, with the full data available to anyone who wants it.

- **Free and open source.** The licence is GPL version 3 or later. The source is on GitHub and the app ships on the App Store.
- **Systems.** iOS 27, iPadOS 27 and macOS 27 only.
- **Languages.** English, French, Japanese, Simplified Chinese and Traditional Chinese, all in version 1.0.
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

## 3. Version 1.0

### 3.1 Tests

**Apple's Responsiveness test.** The method is the IETF draft "Responsiveness under Working Conditions" (`draft-ietf-ippm-responsiveness`, version 09 at the time of writing), which Apple ships as the Mac's `networkQuality` tool. One run gives download speed, upload speed, idle delay, and responsiveness for each direction: how quickly the connection reacts while it is busy, in round trips per minute and in milliseconds.

- We write our own implementation from the draft. Apple's is closed, and the open implementation nearest to Apple is nearly three years behind the draft.
- It follows the draft except in five ways:
  1. It uses 1-second steps, as Apple's tool does and as the draft did up to version 08. Version 09 makes them 5 seconds.
  2. It does not send every connection to the one machine a server's settings may name, because URLSession cannot (section 6).
  3. It sets no limit on the data waiting to be sent on a connection, because URLSession cannot (section 6).
  4. It sends upload in bodies sized to take about a quarter of a second each, and counts a body when the server has answered it. The draft loads the line with uploads of "infinitely large files" (its section 5.4), but URLSession counts upload bytes before they have left the device, so a count taken while a request runs is wrong on a slow line (section 6).
  5. Where a server's settings lack one of the draft's three names for the test addresses, it reads Apple's older name for the same address. The draft says to ignore such settings (its section 8.1), but one of Apple's own networks gives its upload address only under the older name, and without this the built-in server would fail there.
- Because of the second, third and fourth, its numbers will not match Apple's tool exactly, even when that tool is run one direction at a time with `-s`. They touch upload responsiveness most, and can push it either way. A timing request on a busy upload connection waits behind that connection's unsent data, which makes responsiveness read worse than the line is. An upload sent in bodies never has more than about a quarter of a second of data on its way, so on an uplink with a deep buffer responsiveness reads better than under one endless upload. This second effect is worked out from a model, not measured. The difference is measured when the engine first runs.
- The draft's timing settings are still changing, so ours are adjustable in code.

**The classic test.** For servers that do not speak Apple's format, the app runs a download and upload test with the same engine. It gives download speed, upload speed, ping, jitter, and ping while the line is busy.

**How a test runs.** A test measures download first and then upload. Apple's tool measures both at once, which makes download read lower on a line where upload is much slower than download. A test stops after about 20 seconds for each direction. The draft's 5-second steps would make it last about a minute for each direction.

**What the numbers mean.** Every number has one defined method, taken from a recognised standard where there is one, and the classic test uses it on every server. The definitions are in the issue for the engine. A speed is reported as it was measured, with nothing added. LibreSpeed's own page multiplies its speeds by 1.06 and OpenSpeedTest's by 1.04, as an allowance for protocol overhead, so on the same line those pages read 4 to 6% above Tsubame.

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

### 3.6 Structure

Three main places: **Test**, **History** and **Settings**.

- **iPhone:** a tab bar at the bottom.
- **iPhone Duo:** the tab bar where the system puts it for the screen in use, closed or open.
- **iPad:** a tab bar at the top that can become a sidebar.
- **Mac:** a sidebar with Test and History, one main window, Settings in its own window, and a Test menu with Start and Stop.

Servers are managed from the Test screen: a picker, with a "Manage servers" list and a sheet to add or edit.

### 3.7 About and privacy

- **In the app.** An About page shows the version, the address of the source repository, the licence, and the privacy text. On iPhone and iPad it is in Settings. On the Mac it is the app's own About window, as in Apple's apps.
- **Privacy policy.** It is a document in this repository, in English only, and the app shows it untranslated.

## 4. Technology

- **Interface:** SwiftUI, one interface adapted to each device. The layout follows the size of the window, not the kind of device, so it also fits a resized iPad window and an iPhone Duo. If SwiftUI proves buggy for some part, another framework can be used there.
- **Language:** Swift 6 language mode.
- **Storage:** SwiftData, on the device only.
- **Networking:** URLSession. The Responsiveness test needs HTTP/2 and per-request timing, and URLSession provides both. It cannot do all that the draft asks, which we accept for a simpler engine: see section 3.1, and section 6 on the Network framework.
- **The engine is its own Swift package** inside this repository. It can be tested without the app, and a small command-line tool drives it when we check it against servers.
- **Security settings:** App Sandbox with outgoing connections, and Xcode's Enhanced Security.
- **Project:** `Tsubame.xcodeproj` at the repository root.
- **Text:** every user-facing string is localisable from the start, in a String Catalog.
- **Debug build:** it can load sample results, so layouts can be judged without running a test.
- **Tests:** Swift Testing.
- **Third-party code:** version 1.0 links no third-party library. The open implementation in section 6 is read as a worked example.

## 5. Not in version 1.0

- **M-Lab's public test.** It is the one public network that explicitly allows third-party apps, but it publishes each tester's IP address and so needs a consent screen.
- **iperf3,** for tests inside a home or office network.
- **Cloudflare's own service.** Cloudflare publishes no terms for other apps using its public test addresses.
- **A user's own Cloudflare Worker** as a test server.
- **Running the Mac's built-in tool** from the app, as a second way to run Apple's test.
- **The Mac acting as a test server** for an iPhone on the same Wi-Fi.
- A menu bar item on the Mac, iCloud sync, a spreadsheet export, shortcuts and widgets.

## 6. Technical notes

These are the facts the design rests on, checked on 26, 27 and 28 November 2026. Terms and addresses change, so re-check before relying on one.

- The draft: <https://datatracker.ietf.org/doc/draft-ietf-ippm-responsiveness/>.
- Apple's settings address is `https://mensura.cdn-apple.com/api/v1/gm/config`. Apple publishes no terms for other apps using it. It leads to different networks by place and by hour, and one of them offers only HTTP/1.1.
- Open client implementation: `cloudflare/networkquality-rs` (Rust). Its calculations match the draft; its control logic is incomplete.

**What URLSession cannot do**

- It uses HTTP/2 only over HTTPS. The draft allows a test over plain HTTP.
- Over HTTP/1.1 a timing request cannot share a busy connection, so the draft lets a client use the system's own round-trip estimate instead. URLSession does not give it, so responsiveness can be measured only over HTTP/2.
- When a server's settings contain `test_endpoint`, the draft says the client MUST connect to that machine while forming its requests from the addresses as written. URLSession offers no way to choose where a name leads. Apple's settings contain the field.
- The draft says the client SHOULD set `TCP_REPLENISH_TIME` to 5 ms where the system has it, which keeps the data waiting to be sent on a connection to about 5 ms' worth. For other systems it says `TCP_NOTSENT_LOWAT` gives the same effect, without a SHOULD. Apple's systems have no `TCP_REPLENISH_TIME`, and offer `TCP_NOTSENT_LOWAT` only on BSD sockets, not through URLSession or the Network framework. Timing requests on a busy upload connection wait behind that data, so responsiveness during upload can read worse than the line is.
- It counts upload bytes when it hands them to the system, not when they leave the device. This was measured; Apple's documentation does not say. At 2 Mbit/s, the upload speed was off by up to about 20% for this reason. It has no count of the bytes that have left the device, so upload is counted when the server has answered each body (section 3.1).

The Network framework would answer three of these. While a connection (`NWConnection`) runs, it reports the transport bytes it really sent in any stretch of time (its data transfer report) and TCP's own round-trip estimate, and it can connect to the machine a server's settings name. But it has no HTTP, and App Transport Security does not apply to it. The engine would have to write HTTP itself, and keep its own copy of the system's rules on plain HTTP and certificates (section 3.2). HTTP/2, which the draft says a client MUST support (its section 7), would be out of reach. The count of bytes sent was checked on loopback only. Version 1.0 stays on URLSession (section 4).

**Platform rules**

- With `NSAllowsLocalNetworking` set, the system allows plain HTTP, and lets an app accept a certificate it cannot verify, only for a private IP address, a name without dots or a name ending in `.local`. Apple's documentation says only "IP addresses"; the limit to private ones was measured.
- The first connection to a device on the same Wi-Fi or Ethernet network brings the Local Network permission prompt, whatever its address looks like, and the system remembers the answer.
- Reading the Wi-Fi network's name needs location permission.
