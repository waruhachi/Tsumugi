# Security

Many attacks on phones start in WebKit, so Tsumugi turns some of it off and fixes known bugs in the rest. This lowers the risk but doesn't remove it.

On iOS 17 with Dopamine, Tsumugi's WebKit can't run for now. Safari and your apps keep iOS's own there. System JIT is off by default, and nothing else on this page applies to it.

## What is off

- The JIT is off, and so is WebAssembly. The [README](../README.md#the-jit) explains the choices.
- `OffscreenCanvas` is off. WebKit has fixed several memory bugs in it since iOS 17.

## What is fixed

Most of the libraries come from the last iOS 17 for each chip type: 17.7.12 for the iPhone X and older chips, and 17.7.2 for newer ones, which got no iOS 17 updates after that. Tsumugi adds fixes that Apple made later. The JavaScript engine is built from WebKit's public source instead.

- The engine has 126 later fixes for memory and type errors. 35 of them are for bugs that Apple's notes name and that iOS 17.7 never got fixes for. Another 187 changes stop crashes and wrong results.
- Of the 94 bugs outside the JavaScript engine that Apple fixed after iOS 17.7.2 and that have a public fix, 59 are fixed. 28 aren't in iOS 17.7, and 6 can't be reached there. WebKit removed the fix for the last one again, because it broke websites and didn't add security.
- A WebGL bug that Apple's notes don't name is fixed too. It looks like CVE-2026-132500 from the notes for WebKit on Linux.
- Newer chips also get nine fixes from iPadOS 17.7.6 to 17.7.9. Attackers have used two of these bugs, CVE-2025-24201 and CVE-2025-6558.
- CVE-2025-14174 and CVE-2025-43529 are fixed on every chip. Attackers have used both. The second one is in the full JIT.

There is one list for [the engine](../scripts/engine/fixes.md) and one for [everything else](../scripts/fixes/bugs.md). [scripts/engine](../scripts/engine) and [scripts/fixes](../scripts/fixes) have the source of every change.

## What is still open

- The engine has bugs that nobody has published yet, and some later changes don't fit this version. With the JIT off, a page can't reach the ones in the JIT.
- 51 bugs that Apple has listed for WebKit have no public fix, so they are still open.
- iOS's own code still reads pictures, PDFs, fonts, sound and most video. Websites can reach old bugs there, and Tsumugi can't fix those.
- App extensions stay on iOS's own WebKit, which has none of these fixes. Keeping System JIT off takes away the part that attackers use most and fixes nothing else.
- Settings, calls, Wallet and the other apps that Tsumugi leaves alone also use iOS's own WebKit, with its JIT on. They rarely show websites.
- A page process may still create memory that it can run code from, also with the JIT off.

## Website rules

A rule can turn the JIT on for a website you trust and leave it off for all others. Each page gets a process with the settings of the website in the address bar, and that process keeps them until it ends. A page is never shown in a process that may do more than its website.

- Everything inside a page gets the page's settings. That includes ads, scripts from other companies and other websites in frames.
- What you don't change in a rule follows the main page.
- A rule can only turn something on for pages with https. Without it, somebody on the same network could pose as the website. What a rule turns off is off on both.
- A rule counts for one website, with or without `www.`. Names below it, such as `shop.example.com`, are only included if you switch that on. What a rule turns off is always off there too.
- Endings that many people share, such as `github.io`, can't have a rule. iOS keeps that list, so an older iOS knows fewer of them.

Rules reduce how many websites can reach the JIT. They don't seal websites off from each other: an attack that takes over one page's process may be able to read or change what another website has stored.

## Who can change the settings

The settings file belongs to root, so a web page or an app in iOS's sandbox can't turn the JIT on. The tool that writes the file only answers:

- root
- the Settings app
- SpringBoard, which has the button for Control Center
- apps in the jailbreak's own Applications folder, such as one that shows the settings of your tweaks. Only root can put an app there.

Apps from the App Store or TrollStore get no answer, and neither do Apple's other apps, such as Safari. On a locked device, the button asks for the passcode before it changes anything.

A tweak that runs in one of these apps can use that tool, and a program outside the sandbox can pass as one of them. They can only save settings that the page also offers. Programs like that can already do far more on a jailbroken device.
