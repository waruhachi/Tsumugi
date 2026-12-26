# Third-party software

The GPL in `LICENSE` covers the code in this repository. The packages in Releases also hold libraries and resource files taken from Apple's iOS 17.7.2 and iPadOS 17.7.12, changed so they load on older versions. They belong to Apple and the other owners below, and Tsumugi's license gives you no rights to them. Tsumugi isn't made or approved by Apple.

| Files in `/usr/lib/tsumugi` | From | Terms |
| --- | --- | --- |
| `TsumugiJavaScriptCore`, `TsumugiWebCore`, `TsumugiWebKit`, `TsumugiWebKitLegacy`, `TsumugiWebInspector`, `TsumugiWebGPU` and WebCore's resource files | [WebKit](https://github.com/WebKit/WebKit) | LGPL 2.1 for the parts that come from KHTML and KJS, BSD for most of the rest. Apple's builds also hold code that Apple hasn't published. |
| `TsumugiANGLE` | [ANGLE](https://chromium.googlesource.com/angle/angle) | [BSD](https://github.com/WebKit/WebKit/blob/main/Source/ThirdParty/ANGLE/LICENSE) |
| `TsumugiWebRTC` | [WebRTC](https://webrtc.org) | [BSD](https://github.com/WebKit/WebKit/blob/main/Source/ThirdParty/libwebrtc/Source/webrtc/LICENSE) |
| `TsumugiBrowserEngineCore` | iOS | Apple's |

The LGPL is in [licenses/LGPL-2.1.txt](licenses/LGPL-2.1.txt). Apple publishes the source of WebKit's open parts for each iOS version at [opensource.apple.com](https://opensource.apple.com/releases/) and in the [WebKit repository](https://github.com/WebKit/WebKit/tags). The changes Tsumugi makes to the libraries are in `scripts/converter`, and `scripts/libraries.sh` repeats them.
