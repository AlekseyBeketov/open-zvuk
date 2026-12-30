[Русский](README.md)

# Pulse · Open Zvuk

A free, unofficial desktop client for [Zvuk](https://zvuk.com/) on Apple Silicon Macs running macOS 15 or later. Search for music, browse your library and control playback with the keyboard. Blood and AppKit power the native interface. The official Zvuk web player handles sign-in and playback inside WebKit.

I built Pulse because I wanted a dedicated Mac app for a service I enjoy. This is an open-source fan project. I earn no income from it and collect no user data. Thanks to the [Zvuk](https://zvuk.com/) team for the service!

## Install and update

1. Download `Pulse-0.3.0-arm64.zip` from [release 0.3.0](https://github.com/AlekseyBeketov/open-zvuk/releases/tag/v0.3.0). A SHA-256 checksum is available alongside the archive.
2. Unzip and move `Пульс.app` to Applications. Quit Pulse with ⌘Q before updating. This build has an ad hoc signature and has not been notarized by Apple. macOS may ask for confirmation on first launch. Keep Gatekeeper enabled.
3. Choose **Войти** and sign in on Zvuk’s page. Pulse has a persistent WebKit profile separate from your browser. If Zvuk asks you to verify your identity, complete the check manually in the same window. Zvuk controls session expiry and verification.

## Using Pulse

The app’s interface is in Russian.

- **Мой поток → Настроить** and **Эквалайзер** open the same recommendation controls. Move the mood point and set popularity. Choose **Выбрать жанры и язык** to select genres and language, then **Применить** to apply and **Запустить поток** to start. Some versions of Zvuk present all controls together. These settings do not change audio frequencies.
- **Моя коллекция** shows playlists, albums and artists. Browse favorites in groups of 30. Bookmarks stay on your Mac. The heart changes your Zvuk favorites.
- The **bell** opens notifications with music, podcast, book and profile filters.
- **Настройки** lets you hide sidebar sections and manage diagnostics. Click the artwork in the playback bar to switch to the mini player.

| Shortcut | Action |
| --- | --- |
| ⌘F or ⌘L | Search |
| Space | Play or pause |
| ⌘← and ⌘→ | Previous and next |
| ⌘⇧M | Mini player |
| ⌘, | Settings |
| ⌘[ and ⌘R | Back and refresh |
| Esc | Leave the sign-in view |

## Data and diagnostics

Pulse has no developer backend, analytics SDK or automatic reporting. The app code does not extract passwords, tokens, cookies or audio stream URLs. Zvuk and its sign-in providers process data when you use their services. Artwork loads from Zvuk’s servers. See [Zvuk’s privacy policy](https://zvuk.com/privacy-policy).

WebKit data, preferences, bookmarks, up to 80 recent items and caches stay on your Mac. Version 0.3.0 enables a local log at `~/Library/Logs/local.zvukbloody.Pulse/Pulse.log`. Entries contain a timestamp, event type and numeric code. They exclude searches, URLs, track names and page contents. The log starts over at about 512 KiB. Under **Настройки → Диагностика**, you can stop logging, reveal the file in Finder or delete it. Review excerpts before sharing them.

## Build and test

Install Xcode Command Line Tools and [Blood 0.0.26](https://github.com/anomalyco/blood/releases/tag/v0.0.26). Add the directory containing `blood` to PATH. JavaScript syntax checks require Node.js.

```sh
blood test --offline
for file in mac/*.js; do node --check "$file" || exit 1; done
sh tests/transport.sh
sh build.sh
open out/Пульс.app
```

Player tests use a separate app, a local page and a silent WAV file. No account is needed. Run `sh scripts/release.sh` to create the ZIP and SHA-256 checksum, extract the archive and verify the signature locally.

## Limitations and rights

Pulse relies on the website’s controls. Changes to the site can affect actions and filters. Only loaded catalog entries are shown. The book index uses a temporary profile because the main session redirected it to an error page. Selected books use the main profile.

[Zvuk LLC](https://zvuk.com/info-it) owns the service. Pulse is independent of Zvuk and [Sber](https://www.sberbank.ru/ru/person). Official resources include [Zvuk](https://zvuk.com/), [Help](https://help.zvuk.com/) and [SberPrime](https://sberprime.sber.ru/). [Zvuk’s terms](https://zvuk.com/terms) govern access to content. Section 10.1 restricts copying, modifying and distributing the service and its content. The author has not obtained separate authorization from Zvuk for this client. Some features require a subscription.

The [MIT License](LICENSE) covers the project’s own code and artwork. The service, music, artwork, catalogs and trademarks belong to their respective owners. See [rights and third-party notices](NOTICE.md). [Bloodify](https://github.com/awesamarth/bloodify) inspired the choice of Blood for a desktop player.
