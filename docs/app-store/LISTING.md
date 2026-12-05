# Tsubame on the App Store: the listing's text

The text of Tsubame's page on the App Store, in English, for the owner to read and enter in App Store Connect (issue #85). The screenshots are the second half of that issue and come when the app is finished.

Each field gives its length beside its limit. Lengths are counted the way App Store Connect states its limits: characters, and bytes for the keywords. The description's count includes its line breaks. Every field is plain ASCII except the bullets (•) in the description.

## Name

The limit is 30 characters.

| Name | Length | What it says |
|---|---|---|
| **Tsubame Speed Test** | 18 / 30 | The app's name, then what it is. The Home Screen shows "Tsubame", the name's first word. |
| Tsubame | 7 / 30 | The name alone, as on the Home Screen and in About. It says nothing about what the app does, so the subtitle has to. |
| Tsubame: Network Speed Test | 27 / 30 | Like the first, with "network" added. Longer, and it says no more. |

**Chosen: Tsubame Speed Test.** Apple asks for a name that is distinctive and hints at what the app does. "Tsubame" is the distinctive part and "Speed Test" the hint. App Store search reads the name, so "speed" and "test" need no room in the keywords. "Speed Test" is two ordinary words. "Speedtest", written as one word, is another company's product, and stays out.

## Subtitle

The limit is 30 characters.

| Subtitle | Length | What it says |
|---|---|---|
| **Responsiveness, every reading** | 29 / 30 | The two things the app is built around: how quickly a busy connection reacts, and the readings behind each number. It goes with the chosen name. |
| Speed, delay, responsiveness | 28 / 30 | What Apple's test measures, in the app's words. It goes with the name "Tsubame" alone: beside "Tsubame Speed Test" it would repeat "speed". |
| Measure your connection | 23 / 30 | The first title of the app's welcome. Plain, but it adds little to "Speed Test". |

**Chosen: Responsiveness, every reading.** Under the name it reads "Tsubame Speed Test / Responsiveness, every reading": what the app is, the measure it is built around, and what it shows.

## Promotional text

The limit is 170 characters. It appears above the description and can be changed at any time without a new version, so it can later carry news.

```text
Free and open source, with no account, no advertising and no tracking. Your results stay on your device.
```

104 / 170 characters.

## Description

1,895 / 4,000 characters, line breaks included.

The description is everything from "Tsubame measures" to the next heading. In App Store Connect, each paragraph and each bullet is separated from the next by one empty line, as here. The first sentence is the one a visitor reads without tapping "more" (Apple, product page), so it says what the app measures. The second says what the app shows.

Tsubame measures the download and upload speed of your connection, and how quickly it reacts while it is busy. Each number opens to the readings behind it.

By default it runs the Responsiveness test, a method drafted at the IETF, against the servers Apple uses to measure network quality. One run gives download and upload speed, the idle delay, and responsiveness in each direction, in round trips per minute and in milliseconds. Responsiveness is what you notice in a video call or a game while something else on the line is downloading.

• Your own servers. Add a server set up for the Responsiveness test, and it gets that test. Add a LibreSpeed or OpenSpeedTest server, or any pair of download and upload addresses, and it gets a classic test: download, upload, ping, jitter and loaded ping, the ping while the line is busy. A server on your local network works too.

• Every reading. Each number opens to a chart of its readings, and to every single reading with its time. Responsiveness and the idle delay also show the times they are worked out from.

• History. Your results are kept on your device and listed by day, each with its server, the kind of connection and the data used. You can delete one or all of them, and export them all as JSON. A test that fails is listed too, with its reason.

• Mobile data. Tsubame asks before it tests on mobile data, because a test can use hundreds of megabytes.

Tsubame collects no data. It has no account, no advertising and no tracking, it does not ask for your location, and it sends nothing about you or your tests to its developer. Your results stay on your device. The server you test against sees your IP address, as every server you connect to does.

Tsubame is free and open source, under the GNU General Public License, version 3 or later. The source code is at github.com/chentianren0/tsubame.

Tsubame runs on iPhone, iPad and Mac.

## Keywords

The limit is 100 bytes: words separated by commas, with no spaces after the commas.

```text
internet,network,ping,latency,jitter,bufferbloat,upload,download,mbps,broadband,open source,lag
```

95 / 100 bytes.

- **No word the name or subtitle holds** (Tsubame, speed, test, responsiveness, every, reading), and not the category. Search already reads those, and Apple's search page says not to repeat them. If the owner chooses another name or subtitle, the keywords change with it: a word that enters the name or subtitle leaves the keywords, and "test" or "responsiveness" comes back in if it leaves them.
- **No one else's names or trademarks.** LibreSpeed and OpenSpeedTest are named in the description, where they say which servers the app works with. They are left out of the keywords, which may not hold the names of other apps. "wifi" and "lte" are left out too, because Wi-Fi is the Wi-Fi Alliance's trademark and LTE is ETSI's. People search for "wifi", and the app shows "Wi-Fi" as a kind of connection, so adding it back is the owner's call.
- **No plurals or repeats,** and every word is longer than two characters, as App Store Connect asks.

## Notes for the owner

**What leans on a rule I could not confirm**

- **How much shows before "more".** Apple says the promotional text appears at the top of the description, and that the description's first sentence can be read without tapping. I found no page that says how many lines show when both are present. The name and subtitle say what the app is, so the promotional text can open the page: it gives what the app does not do.
- **Credit lines for Apple's trademarks.** Apple's marketing guidelines ask for a line such as "iPhone is a trademark of Apple Inc." in marketing communications, "wherever legal information is provided". The product page has no field for legal information, and no page I read says the description needs such a line. The description carries none.
- **The name against the Home Screen.** Guideline 2.3.8 asks for metadata, including the app's name, to be similar "to avoid creating confusion". I read "Tsubame Speed Test" on the store and "Tsubame" on the Home Screen as similar. No page says how far the two may differ.
- **A name that is already taken.** None of the pages I read says whether App Store Connect accepts a name that another app already uses. If "Tsubame Speed Test" is refused, "Tsubame: Network Speed Test" is the fallback.
- **LibreSpeed and OpenSpeedTest in the description.** Guideline 2.3.7 forbids packing metadata with trademarked terms and other apps' names "to game the system". Here the names say which servers the app works with. I found no rule on naming another project's server for that purpose. If App Review objects, "a self-hosted speed test server" can take their place.
- **Failed tests in History.** The sentence "A test that fails is listed too, with its reason" describes the piece in issue #90. If that piece is not in the release, the sentence comes out, because guideline 2.3 requires the description to match the app.

**How the description refers to Apple**

The description names Apple once: "the servers Apple uses to measure network quality". It names the test "the Responsiveness test, a method drafted at the IETF". "Responsiveness" is the IETF draft's name, not an Apple trademark. Apple appears nowhere in the name, the subtitle, the promotional text or the keywords.

Apple's rules allow this wording:

- **Its trademark guidelines** let developers use Apple's word marks "in a referential phrase", to say that a product works with an Apple product or technology. The word mark must not be part of the product's name, must be less prominent than that name, and must not suggest that Apple endorses the product. Guideline 5.2.4(a) says the same for the store: no hint that Apple is "a source or supplier" of the app or endorses it. The phrase only says which servers the test uses.
- **Apple's trademark list** says its trademarks should not be made "plural or possessive". The app's own label, "Apple's servers", uses the possessive, as ordinary writing about a company does. The listing avoids it, which costs the sentence nothing.
- **No disclaimer.** The trademark guidelines ask for a "not sponsored by Apple" disclaimer only for books, magazines, seminars and conferences. They ask for none when a product refers to the Apple technology it works with. The owner's tone has no room for one either.
- **iPhone, iPad and Mac** appear once, in "runs on", the form Apple's marketing guidelines ask for. The text does not name iOS or macOS, as those guidelines also ask.

As the owner decided, nothing is prepared for questions about using Apple's test service (guideline 5.2.2). If App Review asks, the owner answers then.

**What is left for the owner**

- **The support URL.** It is required, and it must lead to real contact information. The privacy policy sends questions to the repository's issues.
- **The copyright line.** It is required: the year, then the owner's name. App Store Connect adds the © itself.
- **The privacy policy URL.** It is required for iOS and macOS apps. The policy is `docs/privacy/PRIVACY.md` in the repository.
- **The marketing URL.** It is optional. The repository's address would fit.
- **The category.** The keywords assume Utilities and so do not hold the word. If the owner picks another category, its name stays out of the keywords too.
- **The primary language,** English (U.S.) or English (U.K.). The text avoids words that the two spell differently. "License" in "GNU General Public License" is part of a name, and is spelt that way in both.
- The age rating, the privacy answers ("Data Not Collected" follows from the policy), the notes for App Review, the preview video and the screenshots.

## The rules this text follows

All read on 4 December 2026.

| Rule | Where |
|---|---|
| Name: at least 2 and at most 30 characters. Subtitle: a summary shown under the name, at most 30 characters. A privacy policy URL is required for iOS and macOS apps. | App Store Connect Help, [App and compliance information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information) |
| Promotional text: at most 170 characters, shown above the description, changeable without a new version. Description: at most 4,000 characters, plain text, no HTML. Keywords: at most 100 bytes, each longer than two characters; don't repeat the app's name or the company's name; names of other apps or companies aren't allowed. Support URL: required, and leads to contact information. Copyright: required, the year and the owner's name, © added automatically. | App Store Connect Help, [Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information) |
| Name: simple, memorable, easy to spell, hints at what the app does, distinctive; avoid generic terms. Subtitle: a concise phrase that explains the app's value; no generic claims such as "world's best app". Description: a concise, informative paragraph, then a short list of main features; the first sentence is what users can read without tapping "more"; no unnecessary keywords, no prices. Promotional text appears at the top of the description and doesn't affect search. Keywords: commas without spaces; no plurals of words already there, no category names, no duplicates; no trademarked terms, competing app names or irrelevant terms. | [Creating your product page](https://developer.apple.com/app-store/product-page/) |
| Search reads the name, subtitle, keywords and primary category. Don't repeat in the keywords any word in the name, subtitle or category. | [App Store search](https://developer.apple.com/app-store/search/) |
| 2.3: metadata reflects the app's core experience and is kept up to date. 2.3.7: a unique name of at most 30 characters; no packing with trademarked terms or popular app names; subtitles make no unverifiable claims and don't reference other apps. 2.3.8: name and icons similar, to avoid confusion. 2.3.10: no names of other mobile platforms. 5.2.1: no third-party trademarks without permission. 5.2.2: permission to use a third-party service, shown on request. 5.2.4(a): no suggestion that Apple is a source or supplier of the app, or endorses it. | [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/), last updated 16 October 2026 |
| Apple word marks may be used in a referential phrase ("runs on", "for use with", "for", "compatible with") to say that a product works with an Apple product, if the mark is not part of the product's name, is less prominent than that name, and implies no endorsement. No Apple trademark in a product's name. A disclaimer is asked for publications, seminars and conferences. | [Guidelines for Using Apple Trademarks and Copyrights](https://www.apple.com/legal/intellectual-property/guidelinesfor3rdparties.html) |
| Trademarks are adjectives, and are not made plural or possessive. | [Apple Trademark List](https://www.apple.com/legal/intellectual-property/trademark/appletmlist.html) |
| Name the Apple products the app runs on, in a referential phrase; avoid naming iOS and macOS; product names in the singular. Credit lines in marketing communications, wherever legal information is provided. | [App Store Marketing Guidelines](https://developer.apple.com/app-store/marketing/guidelines/) |
