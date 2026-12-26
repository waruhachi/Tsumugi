# Known limits

Websites are told they are on iOS 17.7.2 with Safari 17.8.1. A few things that Safari has on that version are off or missing here.

## On every iOS version

- WebAssembly is off until you turn it on in the settings. Some sites that need it show no error and seem to wait forever.
- `ManagedMediaSource` and `OffscreenCanvas` are off.
- View transitions, which Safari has from iOS 18, are on because some sites don't open without them. Pages change without the animation, and a script that animates `::view-transition` parts gets an error.

## Up to iOS 16

- WebM files with Opus or Vorbis sound don't play their sound, and Web Audio can't decode them. Sites that check first, such as YouTube, use AAC.
- WebCodecs handles VP8 but not H.264. Ordinary H.264 video does work.
- Page processes can reach the graphics and playback services that iOS normally keeps for another process.

## iOS 16 with palera1n

- Pages may crash when they play sound or use the microphone. Dopamine turns off the iOS check that causes this, and palera1n doesn't. Nobody has tried it yet.

## Before iOS 16

- AVIF pictures don't show.
- Passkeys and security keys don't work.

## iPads on iOS 14

- A page can't copy a frame from a streamed video into a canvas.

## iOS 17

- Nobody has tried the camera and microphone in web pages yet. They work on iOS 14.8 and 16.
- A video that goes full screen before any of it has loaded may stay black. Playing it first avoids that.
