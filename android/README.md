# Helium for Android

This directory turns the shared Helium patches into an Android browser. It holds
only what Android needs on top of them:

| File | Purpose |
| --- | --- |
| `build.sh` | Fetches, patches, configures and builds |
| `flags.gn` | GN flags that are added to, or override, the ones in `../flags.gn` |
| `patches/` | Patches applied after the ones in `../patches` |
| `generate_resources.txt`, `helium_resources.txt` | App icons |
| `revision.txt` | Platform part of the Helium version |

> [!WARNING]
> This port is new and hasn't been tested on a real phone. A `LIGHT=1` arm64 APK
> was run in an Android 12 emulator: it installs, opens, loads a local test page,
> and uBlock Origin blocks ad scripts and hides ad banners on it. Everything else in the lists below
> describes what the code does, not what has been tested.

## Building
Chromium for Android can only be built on x86-64 Linux. Plan for about 100 GB of
disk space, and at least 32 GB of RAM.

```sh
android/build.sh                  # everything, output goes to build/
TARGET_CPU=x64 android/build.sh   # for an emulator
```

On anything smaller than a build server, set `LIGHT=1`. It skips link-time optimization and
the V8 context snapshot, which also removes about a third of the build steps. The
browser has the same features, but may start and run slower. A build like this
took about 7 hours on 4 cores with 16 GB of RAM.

The steps can also run one at a time: `fetch`, `prepare`, `configure`, `compile`.
The APK ends up in `build/src/out/Android-arm64/apks/ChromePublic.apk`. It's
signed with Chromium's public debug key, so sign it with your own key before
giving it to anyone:

```sh
apksigner sign --ks my.keystore ChromePublic.apk
adb install ChromePublic.apk
```

The app is called Helium, its package is `net.imput.helium`, and it needs
Android 10 or newer.

The APK is about 190 MB, because its libraries and code are stored compressed.
Android unpacks them when it installs the app, which then takes up roughly 450 MB.
Libraries for VR and AR headsets are left out.

`prepare` can only run once per checkout. Builds don't use PGO.

## How it works
Chromium has a "desktop Android" configuration (`is_desktop_android`). It compiles
the extension system in, and picks between the phone and desktop layouts when the
app runs. Phones therefore get the regular mobile UI, but can still run
extensions, including the bundled uBlock Origin.

Helium's desktop UI is written with Views and WebUI, neither of which Android
uses for the browser itself. Shared code (networking, privacy, search, extensions)
carries over, and anything that needs a setting gets it in a native screen at
**Settings > Helium**.

## What's different from desktop

### Shared code, expected to work the same way
Fingerprinting protection, Global Privacy Control, removal of Google services and
Safe Browsing, split ClientHello and DNS changes, !bangs, search engine defaults,
proxied extension downloads, bundled uBlock Origin with CNAME uncloaking,
component updates, the `helium://` scheme, `helium://flags`.

### Changed
- **Consent and settings.** There's no onboarding page. Helium services stay off
  until they're turned on in Settings > Helium, which counts as consent.
- **Extensions on phones.** The mobile toolbar has no room for extension buttons,
  so extension popups (like uBlock Origin's) can't be opened from it. The menu
  leads to `helium://extensions` instead. Tablets have the extensions menu.
- **Extensions in the background.** Manifest V2 extensions work, which Chromium
  doesn't support on Android. Background pages that always run, like uBlock
  Origin's, get a higher priority so that Android is less likely to stop them, and
  are restarted if it does.
- **Ads right after launch.** The first page doesn't wait for uBlock Origin to
  start, so a page opened or restored at launch can show ads until it's reloaded.
  The code is shared with desktop, but Android restarts apps far more often.
- **Push notifications.** Android can only wake an app up via Google Play
  services, so Helium's own push server isn't used. Push is off by default and
  has its own toggle that says so.
- **Protected content.** Uses the DRM built into Android, so there's no
  Widevine download and no prompt for it. There's a global toggle.
- **Passwords.** Saving passwords in the browser is off, like on desktop. Password
  managers work via Android's autofill.
- **Native messaging.** Extensions can only talk to Android apps that support it,
  not to desktop programs.
- **Google features that only Android has.** Discover, Touch to Search, the
  first-run experiments download, Google account sign-in, and connectivity
  checks against Google servers are disabled by the patches in this directory.
- **App updates.** Helium can't update itself. A new APK has to be installed by
  the user or by a store.

### Not available
- Layouts (vertical, compact, dynamic, zen), rounded frame, native frame
  materials, UI density, toolbar customization, tab pins, split view, hover cards
- `helium://settings` and `helium://setup`
- Custom keyboard shortcuts and MRU tab cycling
- Scanning uploads for a company (Chrome Enterprise content analysis). The scans
  go through Safe Browsing, so files upload unscanned even if a policy asks.
- Container tabs. The core is compiled, but nothing can open one yet.
- Private sync. The engine is compiled, but it has to be set up from the desktop
  settings page.
- Immersive VR and AR on headsets
- Page translation, because only macOS has a translation provider
- Importing from other browsers
- Detection of network sign-in pages, since Android already does it
- Spell checking dictionaries, since the keyboard already does it

## Changing patches
Patches here must apply on top of the whole shared series without fuzz. They're
kept out of `../patches` because the source archive used by CI doesn't include
`chrome/android`.
