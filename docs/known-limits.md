# Known limits

Websites are told they are on iOS 17.7.2 with Safari 17.8.1. A few things that Safari has on that version are off or missing here.

## On every iOS version

- WebAssembly is off until you turn it on in the settings. Some sites that need it show no error and seem to wait forever.
- `OffscreenCanvas` is off.
- `ManagedMediaSource` is off, because it can't play any format on iOS 16. Another user agent doesn't change what a page can do: some sites check more than that.
- Turning Tsumugi off or removing it gives apps the older WebKit. Safari and websites on the Home Screen close right away, and other apps change when you open them again. For every website you open then, it deletes the IndexedDB databases that the newer one has stored, so the website loses that data and may sign you out. Websites on the Home Screen often keep more there than others. Cookies and local storage stay. Cache storage is kept apart for each WebKit and is back when you turn Tsumugi on again. Tested on iOS 16.3.1.
- Apps can still use `UIWebView`, the web view from before iOS 8, and can run scripts without any page. Both stay on iOS's own WebKit, without Tsumugi's fixes. They run without the JIT anyway. Tested on iOS 14.8 and 15.2.1.
- App extensions stay on iOS's own WebKit. With System JIT off, which is the default, pages there can't use WebAssembly, and long calculations take longer.
- Settings, calls, setup, passcode and account prompts, Wallet, the Home Screen and your package manager stay on iOS's own WebKit with its JIT on, so a fault in Tsumugi can't lock you out of your device. [TsumugiKind.m](../Tweak/TsumugiKind/TsumugiKind.m) has the whole list.
- You can't add apps to that list, and a small part of Tsumugi runs in every other app, even before it opens a web view. If an app has problems, a tweak that keeps other tweaks out of that app leaves it on iOS's own WebKit.
- Choicy can keep tweaks out of WebKit's own processes. If its settings do that to Tsumugi, Tsumugi stays off, and Safari, Settings > Tsumugi and the Control Center button say so. To allow it again, open Tweak Troubleshooting in Choicy, tap Tsumugi, then Fix, and restart your apps. Tsumugi doesn't check other tweaks that can do this.
- Nobody has tried the sign-in page of a real Wi-Fi network yet.
- After a change in the settings, open pages load again, and text you haven't sent is lost. A page you reached by sending a form doesn't, so that the form isn't sent twice. It gets the new settings when you load it again.
- An app that keeps all its pages in one WebKit process uses the same settings for all of them. A website rule can take something away there but not allow more.
- View transitions, which Safari has from iOS 18, are on because some sites don't open without them. Pages change without the animation, and a script that animates `::view-transition` parts gets an error.

## RootHide's Bootstrap

- Bootstrap loads tweaks into apps, but not into WebKit's own processes, so Tsumugi's WebKit can't run with it. On iOS 15 and 16 Tsumugi stays off, and Settings > Tsumugi says so. On iOS 17.0 you get the website compatibility fixes described under iOS 17, in Safari and in the apps that are turned on in Bootstrap's app list. Nobody has tried this on a device yet.

## Up to iOS 16

- WebM files with Opus or Vorbis sound don't play their sound, and Web Audio can't decode them. Sites that check first, such as YouTube, use AAC.
- WebCodecs handles VP8 but not H.264. Ordinary H.264 video does work.
- Page processes can reach the graphics and playback services that iOS normally keeps for another process.
- On iOS 14.8, one WebM test page kept the processor busy even after another page was opened. YouTube doesn't do this. If a device gets warm after a video, close Safari from the app switcher.

## iOS 16 with palera1n

- Pages may crash when they play sound or use the microphone. Dopamine turns off the iOS check that causes this, and palera1n doesn't. Nobody has tried it yet.

## iOS 16.4 to 17.3

- Notifications from websites on the Home Screen were only tested on iOS 16.7.16. iOS 17 with Dopamine isn't affected, because Tsumugi's WebKit stays off there.

## Before iOS 16

- AVIF pictures don't show.
- Passkeys and security keys don't work.

## iPads on iOS 14

- A page can't copy a frame from a streamed video into a canvas.
- On an iPad (6th generation) with iOS 14.8, a page with WebGL sometimes stopped for about five seconds and lost its 3D content. It happened when two WebGL test pages opened one after the other. If 3D content stays away after loading the page again, close Safari from the app switcher and open it again.

## iOS 17

- With Dopamine, regular or RootHide, Tsumugi's WebKit stays off for now. iOS 17 draws pages in a separate process that only runs code from iOS's own folders, so Dopamine can't load Tsumugi there. This is confirmed with RootHide on iOS 17.2 and with regular Dopamine on iOS 17. Other jailbreaks haven't been tried.
- Tsumugi checks this when you install it. If it can't load there, or if the check doesn't finish, you only get website compatibility fixes. Safari says so once, and Settings > Tsumugi says it below Enable. The installer says it too, and keeps what the check found in `usr/lib/tsumugi/Blocked`. The check only runs at install, so if an update to your jailbreak changes this, install Tsumugi again.
- The website compatibility fixes are a script that runs in every page and adds functions that iOS 17.0 to 17.6 may lack, such as `Promise.withResolvers` and `URL.parse`. Scripts can also use attribute names such as `@click`, which iOS 17 otherwise refuses. Pages that need newer CSS, new syntax or these functions inside a worker still don't work.
- With only these fixes, Safari and your apps keep the WebKit of your iOS version and its known bugs. Of Tsumugi's settings, only the one for the JIT is left, so the way to stop the fixes is to remove Tsumugi. An earlier version of them has run on an iPhone with iOS 17.2, this one only in Apple's simulator with iOS 17.0.1.
- Tsumugi's WebKit has only run on iOS 17 in Apple's simulator, with iOS 17.0.1. On a real device with iOS 17, only the check has run.
- Nobody has tried the camera and microphone in web pages yet. They work on iOS 14.8 and 16.
- A video that goes full screen before any of it has loaded stays black, as it does with Apple's own WebKit. Playing it first avoids that.
