# Known bugs in iOS 17.7's WebKit

These are the bugs Apple named in its security notes after iOS 17.7.2, up to iOS 27.3.1. The first column is the number in [WebKit's bug tracker](https://bugs.webkit.org), where Apple keeps many of them closed.

"Fixed" means that Tsumugi's files hold Apple's or ANGLE's published change, or the same change adapted to the older code.

## Fixed

CVE-2025-14174 (303614) has been used in attacks. Apple published the fix for 293895 only as part of a large ANGLE update, so Tsumugi has the memory fixes that could be told apart in it.

| Bug | CVE | Part | Apple's text |
| --- | --- | --- | --- |
| 242869 | CVE-2026-113955 | WebCore | Processing maliciously crafted web content may disclose sensitive user information |
| 268724 | CVE-2024-40857 | WebCore | Processing maliciously crafted web content may lead to universal cross site scripting |
| 276208 | CVE-2025-43480 | WebCore | A malicious website may exfiltrate data cross-origin |
| 279226 | CVE-2024-44212 | WebKit | Cookies belonging to one origin may be sent to another origin |
| 283117 | CVE-2025-24143 | WebCore | A maliciously crafted webpage may be able to fingerprint the user |
| 286381 | CVE-2025-24208 | WebKit | Loading a malicious iframe may lead to a cross-site scripting attack |
| 290985 | CVE-2025-31216, CVE-2025-31257, CVE-2025-43374 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 290992 | CVE-2025-31205 | WebCore | A malicious website may exfiltrate data cross-origin |
| 293895 | CVE-2025-43419 | ANGLE | Processing maliciously crafted web content may lead to memory corruption |
| 294374 | CVE-2025-43228 | WebKit | Visiting a malicious website may lead to address bar spoofing |
| 295943 | CVE-2025-43376 | WebCore | A remote attacker may be able to view leaked DNS queries with Private Relay turned on |
| 297566 | CVE-2025-43392 | WebCore | A website may exfiltrate image data cross-origin |
| 299391 | CVE-2025-43435 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 300926 | CVE-2025-43511 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 303614 | CVE-2025-14174 | ANGLE | Processing maliciously crafted web content may lead to memory corruption |
| 303959 | CVE-2026-20652 | WebCore | A remote attacker may be able to cause a denial-of-service |
| 304951 | CVE-2026-20665 | WebCore | Processing maliciously crafted web content may prevent Content Security Policy from being enforced |
| 305020 | CVE-2026-20676 | WebCore | A website may be able to track users through Safari web extensions |
| 305859 | CVE-2026-28871 | WebCore | Visiting a maliciously crafted website may lead to a cross-site scripting attack |
| 306827 | CVE-2026-20691 | WebKit | A maliciously crafted webpage may be able to fingerprint the user |
| 307014 | CVE-2026-28861 | WebCore | A malicious website may be able to access script message handlers intended for other origins |
| 308675 | CVE-2026-28907 | WebCore | Processing maliciously crafted web content may prevent Content Security Policy from being enforced |
| 308906 | CVE-2026-43660 | WebCore | Processing maliciously crafted web content may prevent Content Security Policy from being enforced |
| 309004 | CVE-2026-28819, CVE-2026-28920, CVE-2026-28994, CVE-2026-43670 | WebCore | Processing maliciously crafted web content may bypass Content Security Policy |
| 311131 | CVE-2026-28920, CVE-2026-28944, CVE-2026-28965, CVE-2026-28994 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 311228 | CVE-2026-28958 | WebCore | An app may be able to access sensitive user data |
| 313085 | CVE-2026-43732 | WebKit | Processing maliciously crafted web content may disclose sensitive user information |
| 313175 | CVE-2026-43720 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 313220 | CVE-2026-64728 | WebCore | Maliciously crafted web content may violate iframe sandboxing policy |
| 313452 | CVE-2026-43795 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 313521 | CVE-2026-64783 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 313577 | CVE-2026-43715 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 313691 | CVE-2026-43727 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 313857 | CVE-2026-43726 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 313935 | CVE-2026-43674, CVE-2026-64718, CVE-2026-84617, CVE-2026-84636, CVE-2026-86953, CVE-2026-86957 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 314398 | CVE-2026-43709 | ANGLE | Processing maliciously crafted web content may lead to an unexpected process crash |
| 314528 | CVE-2026-43705 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 314806 | CVE-2026-43713 | WebCore | Visiting a website may leak sensitive data |
| 315121 | CVE-2026-64753 | WebCore | Processing maliciously crafted web content may disclose sensitive user information |
| 315161 | CVE-2026-43742 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 316816 | CVE-2026-43804 | WebCore | Visiting a website may lead to an app denial-of-service |
| 318405 | CVE-2026-65341 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 321934 | CVE-2026-112654 | WebCore | Processing maliciously crafted web content may lead to an unexpected process termination |
| 322120 | CVE-2026-112651 | WebCore | Processing maliciously crafted web content may lead to arbitrary code execution |
| 322671 | CVE-2026-112695 | WebCore | Processing maliciously crafted web content may lead to an unexpected process termination |
| 322743 | CVE-2026-112639 | WebKit | Processing maliciously crafted web content may lead to arbitrary code execution |
| 322761 | CVE-2026-65390, CVE-2026-65391 | WebRTC | Processing maliciously crafted web content may lead to memory corruption |
| 322916 | CVE-2026-112697 | WebCore | Processing maliciously crafted web content may lead to arbitrary code execution |
| 323096 | CVE-2026-113901 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 323097 | CVE-2026-113949 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 323098 | CVE-2026-112702 | WebCore | Processing maliciously crafted web content may lead to an unexpected process termination |
| 323173 | CVE-2026-112669 | WebKit | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 323377 | CVE-2026-112637 | WebCore | Processing maliciously crafted web content may lead to arbitrary code execution |
| 324004 | CVE-2026-113952 | WebCore | A website may be able to use a media format that should be restricted in Lockdown Mode |
| 324262 | CVE-2026-112640 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 324735 | CVE-2026-112615 | WebCore | Processing maliciously crafted web content may lead to an unexpected process termination |
| 326635 | CVE-2026-132512 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 327526 | CVE-2026-145410 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 327580 | CVE-2026-145424 | WebCore | A malicious website may exfiltrate data cross-origin |
| 327883 | CVE-2026-132509 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 328382 | CVE-2026-145377 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 328459 | CVE-2026-132513, CVE-2026-132526 | WebCore | Processing maliciously crafted web content may result in the disclosure of process memory |

One fixed bug isn't in Apple's notes. WebKit's bug 324896 is a canvas that a page can free while it is still in use, when WebGL fails to start. It looks like CVE-2026-132500 from the [notes for WebKit on Linux](https://webkitgtk.org/security/WSA-2026-0008.html): the bug named there is closed to the public, and this is the only change in that release that fits.

## Fixed on A12 and newer

Apple fixed these in iPadOS 17.7.6 to 17.7.9. The files for A11 and older come from iPadOS 17.7.12 and already have them. CVE-2025-24201 (285858) and CVE-2025-6558 (296459) have been used in attacks.

| Bug | CVE | Part | Apple's text |
| --- | --- | --- | --- |
| 277967 | CVE-2024-54534 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 281912 | CVE-2024-54502 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 284055 | CVE-2025-24216 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 285858 | CVE-2025-24201 | WebCore | Maliciously crafted web content may be able to break out of Web Content sandbox |
| 286462 | CVE-2025-24209 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 286580 | CVE-2025-30425 | WebCore | A malicious website may be able to track users in Safari private browsing mode |
| 289677 | CVE-2025-31217 | ANGLE | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 295382 | CVE-2025-43216 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 296459 | CVE-2025-6558 | ANGLE | Processing maliciously crafted web content may lead to an unexpected Safari crash |

## Not in iOS 17.7

The faulty code came later.

| Bug | CVE | Part | Apple's text |
| --- | --- | --- | --- |
| 268770 | CVE-2024-44192 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 289653 | CVE-2025-31238 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 294550 | CVE-2025-43272 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 296153 | CVE-2025-43356 | WebKit | A website may be able to access sensor information without user consent |
| 296276 | CVE-2025-43368 | WebKit | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 300095 | CVE-2025-43495 | WebKit | An app may be able to monitor keystrokes without user permission |
| 306050 | CVE-2026-20643 | WebCore | Processing maliciously crafted web content may bypass Same Origin Policy |
| 308248 | CVE-2026-28859 | WebKit | A malicious website may be able to process restricted web content outside the sandbox |
| 311288 | CVE-2026-28971 | WebKit | A malicious iframe may use another website's download settings |
| 312180 | CVE-2026-28942 | WebCore | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 312832 | CVE-2026-43725 | WebKit | A malicious website may be able to process restricted web content outside the sandbox |
| 313478 | CVE-2026-43721 | WebCore | A malicious website may be able to silently hijack clipboard data |
| 313528 | CVE-2026-39872 | WebCore | Processing maliciously crafted web content may lead to an unexpected process crash |
| 313703 | CVE-2026-64787 | WebCore | Processing maliciously crafted web content may lead to an unexpected process termination |
| 314115 | CVE-2026-43731 | WebKit | Processing maliciously crafted web content may lead to memory corruption |
| 314642 | CVE-2026-43704 | WebKit | A malicious web extension may be able to cause an unexpected process crash |
| 314867 | CVE-2026-43821 | WebKit | An app may be able to read files outside of its sandbox |
| 315306 | CVE-2026-43708 | WebKit | A malicious website may exfiltrate data cross-origin |
| 316827 | CVE-2026-64713 | WebCore | Websites may know if the user has visited a given link |
| 317317 | CVE-2026-43794 | WebKit | Processing maliciously crafted web content may lead to memory corruption |
| 318271 | CVE-2026-132526, CVE-2026-86898, CVE-2026-86980 | WebKit | Opening a maliciously crafted webarchive file may lead to universal cross-site scripting |
| 321065 | CVE-2026-65352 | WebKit | A website may be able to determine a user's IP address with Private Relay turned on |
| 321669 | CVE-2026-112666 | WebCore | Processing maliciously crafted web content may lead to an unexpected process termination |
| 323986 | CVE-2026-112686 | WebCore | Processing maliciously crafted web content may lead to an unexpected process termination |
| 324150 | CVE-2026-112655 | WebCore | Processing maliciously crafted web content may lead to arbitrary code execution |
| 326842 | CVE-2026-132520 | WebCore | Processing maliciously crafted web content may lead to memory corruption |
| 326965 | CVE-2026-145416 | WebCore | Maliciously crafted web content may violate iframe sandboxing policy |
| 327394 | CVE-2026-132452 | WebKit | Processing maliciously crafted web content may disclose sensitive user information |

## Can't be reached

A web page can't get to the faulty code in Tsumugi.

| Bug | CVE | Part | Apple's text |
| --- | --- | --- | --- |
| 283718 | CVE-2025-24150 | Web Inspector | Copying a URL from Web Inspector may lead to command injection |
| 309698 | CVE-2026-28962 | WebKit | Processing maliciously crafted web content may disclose sensitive user information |
| 315368 | CVE-2026-43700 | WebCore | Processing maliciously crafted web content may disclose sensitive user information |
| 323079 | CVE-2026-112620, CVE-2026-112622, CVE-2026-113909, CVE-2026-86973, CVE-2026-86980 | WebRTC | Processing maliciously crafted web content may lead to an unexpected process crash |
| 323148 | CVE-2026-112680 | WebGPU | Processing maliciously crafted web content may result in the disclosure of process memory |
| 327266 | CVE-2026-145405 | WebGPU | Processing maliciously crafted web content may lead to an unexpected process crash |

## Taken back by WebKit

Apple's fix for this bug stopped websites from opening Wallet passes, calendar files and contact cards. WebKit [removed it again](https://github.com/WebKit/WebKit/commit/2077ff8b9089) and wrote that it didn't add security, so Tsumugi leaves it out too.

| Bug | CVE | Part | Apple's text |
| --- | --- | --- | --- |
| 315004 | CVE-2026-43701 | WebCore | A malicious website may be able to process restricted web content outside the sandbox |

## Still open

Apple hasn't published the fixes for these 51, or they can't be found under the bug's number. Some may not be in iOS 17.7 at all.

| Bug | CVE | Apple's text |
| --- | --- | --- |
| 279452 | CVE-2024-40856, CVE-2024-44187, CVE-2024-44227 | A malicious website may exfiltrate data cross-origin |
| 279780 | CVE-2024-44244, CVE-2024-54556 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 287577 | CVE-2025-24223 | Processing maliciously crafted web content may lead to memory corruption |
| 287874 | CVE-2024-54467 | A malicious website may exfiltrate data cross-origin |
| 296693 | CVE-2025-43458 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 298093 | CVE-2025-43433 | Processing maliciously crafted web content may lead to memory corruption |
| 299518 | CVE-2025-46299 | Processing maliciously crafted web content may disclose internal states of the app |
| 299843 | CVE-2025-43443 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 300718 | CVE-2025-43421 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 304657 | CVE-2026-20636 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 304661 | CVE-2026-20621, CVE-2026-20635 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 308545 | CVE-2026-28905 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 309628 | CVE-2026-28953 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 310207 | CVE-2026-28901 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 310527 | CVE-2026-28917 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 310880 | CVE-2026-28955 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 311631 | CVE-2026-28913 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 311660 | CVE-2026-64730 | Visiting a website that frames malicious content may lead to UI spoofing |
| 313350 | CVE-2026-43718 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 313351 | CVE-2026-43717 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 313357 | CVE-2026-43735 | A malicious website may exfiltrate data cross-origin |
| 313693 | CVE-2026-43734 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 313939 | CVE-2026-28883 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 314090 | CVE-2026-43746 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 314235 | CVE-2026-43712 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 315951 | CVE-2026-43707 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 317227 | CVE-2026-43699 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 317231 | CVE-2026-43676 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 317324 | CVE-2026-28979 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 317465 | CVE-2026-112599 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 319404 | CVE-2026-64719, CVE-2026-64726, CVE-2026-64755 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 321480 | CVE-2026-64782 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 321484 | CVE-2026-64781 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 321485 | CVE-2026-64779 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 321517 | CVE-2026-65351 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 322124 | CVE-2026-64778 | Visiting a maliciously crafted website may leak sensitive data |
| 323130 | CVE-2026-112699 | Processing maliciously crafted web content may result in the disclosure of process memory |
| 328114 | CVE-2026-113904 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 328129 | CVE-2026-113897 | A remote attacker may be able to break out of Web Content sandbox |
| 328131 | CVE-2026-112693 | Processing maliciously crafted web content may lead to an unexpected Safari crash |
| 328132 | CVE-2026-112684 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 328141 | CVE-2026-112626 | Processing maliciously crafted web content may lead to arbitrary code execution |
| 328215 | CVE-2026-145397 | Processing maliciously crafted web content may lead to memory corruption |
| 329816 | CVE-2026-145406 | An app may be able to read sensitive location information |
| 330608 | CVE-2026-113893, CVE-2026-113931, CVE-2026-113959, CVE-2026-113962, CVE-2026-113973, CVE-2026-113975, CVE-2026-113977, CVE-2026-113999, CVE-2026-114016, CVE-2026-125350, CVE-2026-132305, CVE-2026-132313, CVE-2026-132314, CVE-2026-132323, CVE-2026-132330, CVE-2026-132382, CVE-2026-132386, CVE-2026-132402, CVE-2026-132413, CVE-2026-132430, CVE-2026-132434, CVE-2026-132436, CVE-2026-132437, CVE-2026-132447, CVE-2026-132450, CVE-2026-132471, CVE-2026-132508, CVE-2026-132541, CVE-2026-132548, CVE-2026-132551, CVE-2026-132552, CVE-2026-132553, CVE-2026-132557, CVE-2026-145387, CVE-2026-145396, CVE-2026-145402, CVE-2026-145421, CVE-2026-145430 | Processing maliciously crafted web content may lead to memory corruption |
| 333796 | CVE-2026-132514 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 333825 | CVE-2026-145409 | Processing maliciously crafted web content may lead to memory corruption |
| 333829 | CVE-2026-132408 | Processing maliciously crafted web content may lead to an unexpected process crash |
| 333832 | CVE-2026-132521 | Processing maliciously crafted web content may lead to memory corruption |
| 333836 | CVE-2026-132415 | Processing maliciously crafted web content may lead to memory corruption |
| 336615 | CVE-2026-145443 | A website may be able to determine a user's IP address with Private Relay turned on |

## The JavaScript engine

Apple's notes have 83 bugs with a public fix in the engine and the base library it shares with the rest of WebKit. Going by the source, 35 aren't in iOS 17.7 and 11 are in features that are off. Another 35 are fixed in Tsumugi's [own engine](../engine/fixes.md). The last two, 313857 and 323097, needed a change in WebCore and are in the first table.

A package made with `ENGINE=apple` has Apple's engine from iOS 17.7. There those 35 are open, and 11 more on A12 and newer that Apple fixed in iPadOS 17.7.3 to 17.7.9.
