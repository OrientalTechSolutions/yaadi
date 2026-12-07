# Changelog

## Unreleased (Milestone 3, in progress)

### Reading server

- `server/`: a small Dart server that reads one photo or PDF into a card with Claude, each value with the words on the paper it came from. It stores nothing and logs no content. Grown from the flutter-ai-chat-starter proxy; CI tests it against a fake Anthropic API.

### Capture (Android)

- Add offers Scan a paper (Google's document scanner, camera or gallery, up to four pages), Choose a PDF, or Type it in.
- "Share to Yaadi" for one photo or PDF from WhatsApp, the gallery or Files.
- Saving the item keeps the paper with it, inside the encrypted vault (schema v2), and the item's page shows it; a photo opens full screen with pinch to zoom. Deleting the item deletes its papers, and Undo brings them back.
- Read it for me sends the paper to the reading server and opens the editor filled in, under a card that shows the words on the paper each value came from and marks the ones to check. A medicine gets only its name; times are always typed. Nothing is saved until Save.
- Before the first read, Yaadi asks, saying where the paper goes, that our server keeps nothing, and that Anthropic deletes it within 30 days (longer only if flagged under its usage policy) and does not train on it. Settings has the same switch, "Read papers with Claude".
- Builds name their reading server with `--dart-define=YAADI_READER_URL=…`; without one, papers are scanned and kept and the details are typed.
- Photos are scaled to 2576 px on the long edge and re-encoded without EXIF, so no location or camera details go anywhere. Every copy a scanner, picker or share leaves in the cache is deleted once read; nothing is saved to the gallery.

### Android

- `flutter_local_notifications` 23.0.4. The app now compiles against API 37 with Android Gradle Plugin 9.1.1, which version 23 needs; the target SDK is unchanged. This also removes the workaround that compiled `receive_sharing_intent` against API 36.

### Vault

- SQLCipher 4.20.0 on SQLite 3.54.1, from the `sqlite3` 3.9.2 release (was 4.19.0 on 3.53.4). The encryption tests and the schema v1 fixture pass on it, and the bundled licence names the new version.

## Unreleased (Milestone 2)

### Reminders

- Bills the day before and on the day, tasks on the day, appointments the day before and an hour before, expiry dates 30, 7 and 1 days before and on the day, and every medicine time typed in, three days ahead. Only what is still ahead: an overdue item is in the morning summary instead.
- A morning summary notification on days that have something in them, at 8:00 unless changed.
- Paid, Done, Tomorrow and Taken on the notification open Yaadi and do the same as on the Today screen, with Undo. Tapping a reminder opens its item.
- By default notifications never name an item, because the phone keeps them outside the encrypted vault. "Show titles in notifications" turns names on; references and notes never appear.
- The whole schedule is planned again after every change, on every launch and when the app comes back, so reminders follow edits, payments, midnight and time-zone changes. Times that a clock change skips move to the next minute that exists.
- Settings: Remind me, the reminder time, the morning summary and its time, titles, and "Will reminders arrive?", which checks notifications, exact times and battery saving, gives an Autostart tip on Xiaomi, Oppo, Vivo and similar phones, and sends a test reminder.
- Today asks once, with a card, while the phone blocks notifications. Demo households pause reminders.

### Android

- First Android build. CI builds a test APK on every push, signed with the debug key: for the maker's own phones only.

### Urdu

- A native speaker reviewed all 289 Urdu messages. 17 were reworded into plainer everyday Urdu, for example چابی instead of کلید for the vault key, ورژن instead of بلڈ, اصل instead of سرکاری for an official build, نوٹ instead of نوٹس, and ہلکا beside گہرا for the light and dark themes.
- An expiry item is now called میعاد کی تاریخ, matching the rest of the app, and the open status reads ابھی باقی ہے.

## 0.1.0 - 2026-10-28

First version (Milestone 1): items added by hand, the Today screen, offline search, English and Urdu, an encrypted SQLCipher vault whose encryption at rest is tested on every CI run, and a web demo with two made-up households, live at https://orientaltechsolutions.github.io/yaadi/.

### Screens

- Today: a morning summary, then past appointments to confirm, Overdue, Today, Next 7 days, Expiring soon and Later. The summary counts the medicine times not marked yet, and its totals count every fixed instalment still owed, snoozed or not.
- Quick actions: Paid, Done, Snooze, Reschedule and dose marks, each with Undo. The confirmation names the item and, for a repeating one, when it is due next. A medicine time marked by mistake is unmarked with another tap.
- Paying a bill months late asks at once what happened to the missed ones, with the usual answer for that kind of bill already chosen, and one Undo takes back the payment and the choice together. At most 400 missed occurrences are settled; older ones are passed over.
- Items: everything saved, filtered by kind and by Open or Finished. A medicine course past its last day counts as finished. An empty Finished list explains that a paid repeating bill stays under Open.
- Editor: bills, appointments, expiry dates, medicine and tasks, with amounts, repeats, end dates, notes and a hidden reference number. An ID number in the title or notes is pointed out; moving it to Reference goes back to that field so what is left can be tidied before saving.
- Item page: every field, its history (what each line was for and when it was recorded), Mark as paid or done, Mark as not paid for a mistaken tap, Edit, and Delete with Undo.
- Search: English, Urdu script and Roman Urdu, with highlighted matches. "net ka bill" and "gais" are understood, and a plural ranks with its word.
- Settings: language, theme, Large text, the currency new bills start in, demo households, Delete all and About.
- Messages with Undo stay until dismissed for screen reader users, and are hidden when another tab, screen or language is shown.
- Money and dates in lists never split across lines, and Urdu lists use the Urdu comma.

### Demo households

- The Khan family in Lahore (rupees, English and Urdu titles) and the Taylor family in Manchester (pounds); all names are invented. Each has one finished item.
- On a phone a household is shown from memory and the vault is never written; one tap goes back, after a question.
- The web demo opens on a household picker, which says what this milestone does and links the source code, and keeps the visitor's changes in the browser tab. Switching or clearing a household asks first, and starts with an empty search and no filters.

### Vault

- Tests on Windows and in Linux CI load the SQLCipher build of the `sqlite3` hook, and phone builds are configured to load the same one: SQLCipher 4.19.0 community on SQLite 3.53.4, from the `sqlite3` 3.8.0 release, checked against the sha256 hashes shipped in the pub.dev package. The Windows build reports OpenSSL 4.0.3, linked in statically. Tests do not use the operating system's SQLite.
- The encryption tests run on every test run and never skip. They cover: no plaintext in the vault file, its header or its WAL; "not a database" without the key; a wrong key, a missing key or a plaintext file landing on Recovery with the file untouched; and the production open path applying every vault setting.
- An encrypted schema v1 vault, `test/fixtures/vault_v1.sqlite`, is opened through the startup path on every run, so a library upgrade that cannot read existing vaults fails CI.
- The fail-closed open is tested on every run against a simulated build without SQLCipher.
- The SQLCipher and OpenSSL licences ship in `assets/licenses` and appear on the in-app licence page of phone builds (OpenSSL on Android only). A test fails when the licence names a different SQLCipher version from the library that loaded.

### CI and web demo

- GitHub Actions runs on every push to main and every pull request: generated code up to date, format, analyze, the full test suite with coverage, the encryption tests on their own, `gh attestation verify` on a freshly downloaded SQLCipher library, the date tests in four time zones and a release web build.
- Each passing run on main publishes the web demo to GitHub Pages.
- The web demo shows a loading screen until its first frame, and requests only its own files. Characters its bundled fonts cannot draw, such as emoji, are left out as they are typed, with a note.

### Known limits

- No phone build is part of this milestone yet. The Android and iOS SQLCipher libraries, Android Keystore, the iOS Keychain and the backup rules are checked on devices in M2.
- The Urdu text is waiting for a review by a native speaker.
- No reminders, widget, backup or export yet (M2), and no golden screenshot tests yet.
