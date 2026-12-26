<p align="center">
  <img src="Resources/Banner.png" alt="Tsumugi, a modern WebKit for older versions of iOS" width="100%" />
</p>

<h1 align="center">Tsumugi</h1>

<p align="center">A modern WebKit for older versions of iOS</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-1.0.0--rc.2-0a84ff?style=for-the-badge" />
  <img alt="Platform" src="https://img.shields.io/badge/platform-iOS%2014%E2%80%9317.6-111111?style=for-the-badge" />
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-GPLv3-blue?style=for-the-badge" /></a>
  <img alt="Language" src="https://img.shields.io/badge/language-Objective--C%20%26%20Logos-2b2b2b?style=for-the-badge" />
</p>

## About

Tsumugi gives Safari and the web views in your apps the WebKit from iOS 17.7, so newer websites work on an older iOS. Your apps need no changes.

It runs on iOS 14.0 through 17.6, on rootful, rootless and roothide jailbreaks. Installing it needs about 600 MB of free space, and it then takes about 220 MB.

## Features

- Works in Safari, in the Safari pages that apps open, and in the web views of apps you installed.
- Adds what newer pages rely on, such as container queries, popovers, CSS nesting, subgrid, dialogs and `:has()`.
- Tells websites they are talking to the Safari from iOS 17.7, so they send pages made for it. Apps that set their own user agent keep it.
- Leaves an app alone until it first opens a web view.
- Leaves app extensions, Apple's other apps and your package manager on iOS's own WebKit.
- Keeps the JavaScript JIT off, because attackers use it more than any other part of WebKit. You can turn it on in the settings.
- Lets you turn WebAssembly, WebGL, and voice and video calls on or off in Settings > Tsumugi.

## Compatibility

Tsumugi has run on an iPad (6th generation) with iOS 14.8, an iPhone 13 with iOS 16.3.1 and an iPhone 8 with iOS 16.7.16. Nobody has confirmed iOS 15 or iOS 17 yet.

On iOS 17, WebKit draws pages in a separate process, and some jailbreaks can't load tweaks there. The package checks this when you install it. If your jailbreak can't, Tsumugi stays off and its settings page says so.

If you update a device from iOS 15 or older to iOS 16 or newer, install Tsumugi again. The [known limits](docs/known-limits.md) list what doesn't work.

## The JIT

The JIT turns a page's scripts into machine code while the page runs. With it off, most pages load about as fast, but long calculations often take around 10 times as long. WebAssembly doesn't work either, so some web games and editors won't.

- **Off** is the default.
- **Basic** turns on the simplest compiler only. It is faster than off, and it leaves out the parts that attackers have used most.
- **Full** is as fast as iOS's own WebKit. Its known bugs were fixed only in later iOS versions, so any website you open could use them. WebAssembly needs this choice and has a switch of its own.

Keeping the JIT off lowers the risk but doesn't remove it. The rest of this WebKit has known bugs too, and iOS 17 never got fixes for them. [Security](docs/security.md) has the details.

## Localization and open source

Tsumugi includes English.

Tsumugi's own code is open source under the [GNU GPLv3 license](LICENSE). The packages also hold Apple's libraries, which that license doesn't cover. [Third-party software](docs/third-party.md) lists them.

You can read [how Tsumugi works](docs/how-it-works.md) or [build it yourself](docs/building.md). Pull requests are welcome, and so are [issue reports](https://github.com/waruhachi/Tsumugi/issues). Crash logs hold details about your device, so look through one before you post it.

## Support development

Tsumugi is free. It will be on [GitHub](https://github.com/waruhachi/Tsumugi/releases) and Havoc when version 1.0.0 is ready.

Tsumugi is not made or endorsed by Apple. WebKit and its logo belong to Apple.
