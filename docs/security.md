# Security

Many attacks on phones start in WebKit, so Tsumugi turns some of it off.

- The JIT is off, and so is WebAssembly. The [README](../README.md#the-jit) explains the choices.
- WebGL doesn't let a page set the image size behind CVE-2025-14174, which attackers have used.
- `OffscreenCanvas` is off. WebKit has fixed several memory bugs in it since iOS 17.
- The libraries come from the last iOS 17 for each chip type: 17.7.12 for the iPhone X and older chips, and 17.7.2 for newer ones, which got no iOS 17 updates after that.

This lowers the risk but doesn't remove it. WebKit has known bugs outside the JIT that iOS 17 never got fixes for.

Only root and the Settings app can change Tsumugi's settings, so a web page or another app can't turn the JIT on.
