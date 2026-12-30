[Русский](README.md)

# Pulse · Open Zvuk

A free, unofficial desktop client for [Zvuk](https://zvuk.com/) on Apple Silicon Macs running macOS 15 or later. Search for music, browse your library and control playback with the keyboard. Blood and AppKit power the native interface. The official Zvuk web player handles sign-in and playback inside WebKit.

Pulse is a free, independent, open-source project created out of appreciation for Zvuk and respect for the work of its team. Its goal is to make the service more convenient to use on a Mac. As the developer, I earn no income from the app, sell no subscriptions, run no ads of my own and collect no user data. I am grateful to the [Zvuk](https://zvuk.com/) team for their work.

## Install and update

1. Download `Pulse-0.5.1-arm64.zip` from [release 0.5.1](https://github.com/AlekseyBeketov/open-zvuk/releases/tag/v0.5.1). A SHA-256 checksum is available alongside the archive.
2. Unzip and move `Пульс.app` to Applications. Quit Pulse with ⌘Q before updating. This build has an ad hoc signature and has not been notarized by Apple. macOS may ask for confirmation on first launch. Keep Gatekeeper enabled.
3. Choose **Войти** and sign in on Zvuk’s page. Pulse has a persistent WebKit profile separate from your browser. If Zvuk asks you to verify your identity, complete the check manually in the same window. Zvuk controls session expiry and verification.

## Using Pulse

- **Compact mode:** shrink the window to a third of the screen. The sidebar becomes an on-demand drawer, and playback controls, catalogue and settings adapt to the available width. ⌥⌘1 toggles the right third of the screen and restores the previous window size.

The app’s interface is in Russian.

- **Мой поток** on the home screen has a square mood pad and a popularity slider. Choose **Настроить** for genres and language. If Zvuk shows **Применить**, apply the choices before starting the stream.
- **Эквалайзер** changes playback only in Pulse. Pick one of eight presets or adjust six bands from 60 Hz to 12 kHz. **Ровно** resets the bands. Switch the equalizer off to compare. Sources incompatible with Web Audio keep their original sound.
- **Любимое** loads more tracks as you scroll. A heart changes your Zvuk library. Removing a favorite leaves the row visible until the list refreshes. If the service only offers a heart on the detail page, Pulse opens that native view. Older local bookmarks are not transferred to your account.
- In **Моя коллекция**, use a mouse wheel or trackpad to scroll through covers. Choose **Все** to open a full section.
- The **player** supports track repeat, shuffle and a heart. When Zvuk has no shuffle control, random selection is limited to loaded tracks. Hover over or click **…** to select a playlist. Available actions depend on the item. **Пожаловаться** offers to open Zvuk’s help center.
- The **bell** opens notifications with music, podcast, book and profile filters.
- **Настройки** lets you hide sidebar sections and manage diagnostics. Click the artwork in the playback bar to switch to the mini player.

| Shortcut | Action |
| --- | --- |
| ⌘F or ⌘L | Search |
| Space | Play or pause |
| ⌘← and ⌘→ | Previous and next |
| ⌘⇧M | Mini player |
| ⌥⌘1 | Right third / restore window size |
| ⌘, | Settings |
| ⌘[ and ⌘R | Back and refresh |
| Esc | Leave the sign-in view |

## Data and diagnostics

Pulse has no developer backend, analytics SDK or automatic reporting. The app code does not extract passwords, tokens, cookies or audio stream URLs. Zvuk and its sign-in providers process data when you use their services. Artwork loads from Zvuk’s servers. See [Zvuk’s privacy policy](https://zvuk.com/privacy-policy).

WebKit data, preferences, up to 80 recent items and caches stay on your Mac. Version 0.4.0 enables a local log at `~/Library/Logs/local.zvukbloody.Pulse/Pulse.log`. Entries contain a timestamp, event type and numeric code. They exclude searches, URLs, track names and page contents. The log starts over at about 512 KiB. Under **Настройки → Диагностика**, you can stop logging, reveal the file in Finder or delete it. Review excerpts before sharing them.

## Build and test

Install Xcode Command Line Tools and [Blood 0.0.26](https://github.com/anomalyco/blood/releases/tag/v0.0.26). Add the directory containing `blood` to PATH. JavaScript syntax checks require Node.js.

```sh
blood test --offline
for file in mac/*.js; do node --check "$file" || exit 1; done
sh tests/transport.sh
sh build.sh
open out/Пульс.app
```

Player tests use a separate app, a local page, a silent WAV file and offline test signals for the filters. No account is needed. Run `sh scripts/release.sh` to create the ZIP and SHA-256 checksum, extract the archive and verify the signature locally.

## Limitations and rights

Pulse relies on the website’s controls. Changes to the site can affect actions and filters. Only loaded catalog entries are shown. The book index uses a temporary profile because the main session redirected it to an error page. Selected books use the main profile.

[Zvuk LLC](https://zvuk.com/info-it) owns the service. Pulse is independent of Zvuk and [Sber](https://www.sberbank.ru/ru/person). Official resources include [Zvuk](https://zvuk.com/), [Help](https://help.zvuk.com/) and [SberPrime](https://sberprime.sber.ru/). [Zvuk’s terms](https://zvuk.com/terms) govern access to content.

The [MIT License](LICENSE) covers the project’s own code and artwork. The service, music, artwork, catalogs and trademarks belong to their respective owners. See [rights and third-party notices](NOTICE.md). [Bloodify](https://github.com/awesamarth/bloodify) inspired the choice of Blood for a desktop player.
