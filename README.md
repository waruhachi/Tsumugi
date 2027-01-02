<p align="center">
  <img src="Resources/Banner.png" alt="Tsumugi, a modern WebKit for older versions of iOS" width="100%" />
</p>

<h1 align="center">Tsumugi</h1>

<p align="center">A modern WebKit for older versions of iOS</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-1.1.0-0a84ff?style=for-the-badge" />
  <img alt="Platform" src="https://img.shields.io/badge/platform-iOS%2014%E2%80%9317.6-111111?style=for-the-badge" />
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-GPLv3-blue?style=for-the-badge" /></a>
  <img alt="Language" src="https://img.shields.io/badge/language-Objective--C%20%26%20Logos-2b2b2b?style=for-the-badge" />
  <a href="https://crowdin.com/project/tsumugi"><img src="https://img.shields.io/badge/translate_on-Crowdin-2E3340?style=for-the-badge&amp;logo=crowdin" alt="Translate on Crowdin" /></a>
</p>

## About

Tsumugi gives Safari and the web views in your apps the WebKit from iOS 17.7, so newer websites work on an older iOS. Your apps need no changes.

You can install it on iOS 14.0 through 17.6, on rootful, rootless and roothide jailbreaks. **On iOS 17 with Dopamine, you only get website compatibility fixes for now**, without the newer WebKit and its security fixes. [Compatibility](#compatibility) says why. Installing it needs about 600 MB of free space, and it then takes about 220 MB.

## Features

- Works in Safari, in the Safari pages that apps open, in websites on your Home Screen, on the sign-in pages of Wi-Fi networks, and in the web views of other apps, both yours and Apple's.
- Adds what newer pages rely on, such as container queries, popovers, CSS nesting, subgrid, dialogs and `:has()`.
- Tells websites they are talking to the Safari from iOS 17.7, so they send pages made for it. Apps that set their own user agent keep it.
- Loads its WebKit into an app only when the app first opens a web view.
- Does nothing in the apps your device depends on: the Home Screen and Lock Screen, Settings, setup, calls, passcode and account prompts, Wallet, and your package manager.
- Keeps app extensions on iOS's own WebKit, with System JIT off.
- Keeps the JavaScript JIT off, because attackers use it more than any other part of WebKit. You can turn it on in the settings.
- Fixes 95 known bugs that iOS 17.7 never got fixes for, 35 of them in the JavaScript engine. [Security](docs/security.md) says what is still open.
- Lets you turn WebAssembly, WebGL, voice calls and video calls on or off in Settings > Tsumugi. A switch at the top turns Tsumugi itself off.
- Has a button for Control Center that does the same. It needs CCSupport, and [Control Center](#control-center) says how to add it.
- Has rules for single websites, so you can turn the JIT on only where you need it.
- Lets you change the user agent, platform and vendor that websites are told.

## Compatibility

Tsumugi has run on an iPad (6th generation) with iOS 14.8, an iPhone 11 with iOS 15.2.1, an iPhone 13 with iOS 16.3.1 and an iPhone 8 with iOS 16.7.16. iOS 15.5 and 17.0.1 were only tested in Apple's simulator, which can't show everything a real device does.

On iOS 17 with Dopamine, regular or RootHide, Tsumugi's WebKit stays off for now. iOS 17 draws pages in a separate process, and Dopamine can't load Tsumugi there. This is confirmed with RootHide on iOS 17.2 and with regular Dopamine on iOS 17. Both refuse it on iOS 16 too, but that does no harm, because Tsumugi doesn't need that process there.

Safari and your apps then keep iOS's own WebKit, and Tsumugi only adds functions that newer websites expect, such as `Promise.withResolvers`. Pages that need newer CSS still look wrong, Tsumugi's security fixes don't apply, and most of its settings are hidden. System JIT is off by default, and you can turn it on in Settings > Tsumugi.

The package checks this when you install it. If its WebKit has to stay off, Safari shows a message once and Settings > Tsumugi says so. When an update to your jailbreak fixes this, install Tsumugi again to get everything.

RootHide's Bootstrap only loads tweaks into apps, so Tsumugi stays off with it on iOS 15 and 16, and only adds the same functions on iOS 17.0.

If you update a device from iOS 15 or older to iOS 16 or newer, install Tsumugi again. The [known limits](docs/known-limits.md) list what doesn't work.

## The JIT

The JIT turns a page's scripts into machine code while the page runs. With it off, most pages load about as fast, but long calculations often take around 10 times as long. WebAssembly doesn't work either, so some web games and editors won't.

- **Off** is the default.
- **Basic** turns on the simplest compiler only. It is faster than off, and it leaves out the parts that attackers have used most.
- **Full** is as fast as iOS's own WebKit. It has many later fixes, but attackers use this part of WebKit more than any other. WebAssembly needs this choice and has a switch of its own.

If only a few websites need the JIT, leave it off and add a rule for each of them under Website rules in Settings > Tsumugi. Ads and everything else inside those pages get it too. A rule can only turn something on for pages with https.

Changes apply right away. Open pages load again, and text you haven't sent is lost.

App extensions, such as the ones in the share sheet, run their pages in iOS's own WebKit, which has none of Tsumugi's fixes. System JIT in Settings > Tsumugi turns their JIT on. It is off by default, covers every website, and counts for pages that open after you change it.

Keeping the JIT off lowers the risk but doesn't remove it. The rest of this WebKit has known bugs too, and not all of them could be fixed. [Security](docs/security.md) has the details.

## Control Center

Install [CCSupport](https://github.com/opa334/CCSupport) and restart SpringBoard. Then add Tsumugi in Settings > Control Center.

Tap the button to turn Tsumugi on or off. Safari and websites on your Home Screen close when you do, and other apps change when you open them again. Turning it off can sign you out of websites, and the [known limits](docs/known-limits.md) say why. Hold it to choose the JIT or to switch WebAssembly, WebGL, voice calls and video calls. WebAssembly only shows with the full JIT. On a locked device, changing anything asks for your passcode.

## Localization and open source

Tsumugi includes English. You can help translate it into your language on [Crowdin](https://crowdin.com/project/tsumugi). You don't need to know how to code, and translations come with Tsumugi's next update. If your language isn't listed, [open an issue](https://github.com/waruhachi/Tsumugi/issues) and it'll be added.

Thanks to everyone who translates Tsumugi:

<!-- CROWDIN-CONTRIBUTORS-START -->
<table>
  <tbody></tbody>
</table>
<!-- CROWDIN-CONTRIBUTORS-END -->

Tsumugi's own code is open source under the [GNU GPLv3 license](LICENSE). The packages also hold Apple's libraries and a JavaScript engine built from WebKit's source, which that license doesn't cover. [Third-party software](docs/third-party.md) lists them.

Tsumugi is not made or endorsed by Apple. WebKit and its logo belong to Apple.

You can read [how Tsumugi works](docs/how-it-works.md) or [build it yourself](docs/building.md). Pull requests are welcome, and so are [issue reports](https://github.com/waruhachi/Tsumugi/issues). Crash logs hold details about your device, so look through one before you post it.

## Download

You can download Tsumugi from [GitHub](https://github.com/waruhachi/Tsumugi/releases).
