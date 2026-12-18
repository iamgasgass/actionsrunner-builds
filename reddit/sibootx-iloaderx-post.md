**Title:** siboot X 2.10.0 (a-Shell / Node.js Lab) + 1.9.0 (iSH) and iLoader X 1.7.4: sideload to other iPhones on your Wi-Fi, Tools › Profiles, pairing-file import, a much faster iSH build

---

Hi r/sideloaded! A big update to **siboot X** and **iLoader X** just landed on `main`. siboot X is the on-device sideloader that runs in **a-Shell / a-Shell mini** (recommended), **iSH** and **Node.js Lab**. iLoader X is its companion app (a SideInstaller fork). I tested everything in this update on a real iPhone.

## 📱 Install on other iPhones on the same Wi-Fi (Tools › Devices)

One siboot X (or one iLoader X) can now install to **several iPhones**, the way a Mac reaches a paired iPhone over Wi-Fi. You don't need a second copy on the other iPhone, a pairing file or a computer.

- **Pair another iPhone:** siboot X announces itself on the Wi-Fi. On the other iPhone, **Pair with siboot X** shows up in Settings › Privacy & Security › Developer Mode, the same as on your own. Its pairing is kept separately, per UDID.
- **Pair at an address:** for Wi-Fi networks that drop multicast. Type the other iPhone's IP (Settings › Wi-Fi › ⓘ) and siboot X announces itself straight to it.
- **It finds paired iPhones again on its own.** Each iPhone publishes a `_remotepairing._tcp` service with an authTag. siboot X recognizes it with SipHash-2-4, keyed with the altIRK the iPhone sent when it paired (the same way pymobiledevice3 and idevice do it). So when the other iPhone's address changes, nobody has to type anything.
- **Look on this Wi-Fi** lists what it finds: paired iPhones you can use, and unpaired ones you can pair.
- **Two tabs, This iPhone and Other devices.** Each iPhone's card shows its model, iOS, UDID, address (and how it was found), pairing, last connection, and the apps installed on it with their days left. Buttons: **Use this iPhone**, **Export pairing file**, **Pair again**, **Address…**, **Forget**.
- **Everything works on the iPhone you pick:** Install, My Apps (and its refresh), Profiles, Tools and **JIT**. JIT is judged by that iPhone's own model and iOS.
- **What's shared between iPhones:** the Apple ID, the certificate, downloads and sources.

## 📂 Import pairing file (siboot 2.4.0, iOS 17–26)

- iOS 17 to 26 can't pair with themselves, so you can now **import a pairing file** made on a computer. It works with files from idevice_pair, jitterbugpair, LL Pair, SideStore, StikDebug, or siboot X itself.
- Below iOS 27, the Install tab shows an **Import a pairing file** card. Tools › Pairing can import, export and forget the file.
- **On a-Shell and Node.js Lab** this now works the same as in iSH. **Import pairing file** sits in Tools › Pairing and in the Pair popup, and no Wi-Fi is needed just to import.
- **For another iPhone,** only its RemotePairing part is kept. A lockdown-only file is refused, with an explanation, because lockdown only works for your own iPhone through the loopback.
- **If the iPhone later refuses a file** (it was erased, or its trusted computers were reset), the file is dropped. The install then asks for a new one and says why, instead of failing over and over.

## 🧹 Tools › Profiles (new tool)

- It lists every provisioning profile on the iPhone, with the apps each one covers.
- **Remove the unneeded** takes away the ones that are expired, used by no app, or replaced by a newer profile. Each app keeps the profile it opens with.
- This is handy on free accounts, where profiles from apps deleted long ago pile up.

## 🧠 Increased Memory Limit, checked against GetMoreRam

- It's requested together with the other capabilities in **one request**, the way GetMoreRam does it.
- It's judged by what the **new provisioning profile actually grants**, not by Apple's reply to the request. Before, Madeira could get installed without it and nothing told you. Now a profile that comes back without it stops the install with an explanation.

## ⚙️ More install options (applied to Info.plist before signing)

- **Custom name**, including in each language's `InfoPlist.strings`.
- **Every device:** removes `UISupportedDevices`, so apps limited to certain models install on yours.
- **Documents in Files:** the app's Documents folder shows up in the Files app.
- **Minimum iOS:** sets the app's minimum iOS, and lowers its extensions' along with it.

## ⌨️ New command: `sibootx install`

```
sibootx install https://example.com/App.ipa       # sign + install from a link
sibootx install ~/Documents/App.ipa               # or from a file
sibootx install https://example.com/App.ipa --lc  # hand it to LiveContainer instead
```

It signs and installs like the Install tab's Custom, keeping your install options. In Node.js Lab, use `node sibootx.js install …`.

**About `--lc` (LiveContainer):**

- On iSH and Node.js Lab, siboot X has to be running.
- On a-Shell, a link works even without siboot X running, but a file needs it.

**All commands:**

| Command | What it does |
|---|---|
| `sibootx` | Opens siboot X |
| `sibootx refresh [BUNDLE-ID]` | Refreshes every app siboot X installed, or one of them. Works in Shortcuts |
| `sibootx openjit APP [script]` | Enables JIT for an app and opens it. Optional script: detach, universal, legacy, geode, macios |
| `sibootx openjit lc APP [script]` | Opens an app inside LiveContainer with JIT |
| `sibootx install IPA [--lc]` | Installs an IPA from a link or a file, or hands it to LiveContainer |
| `sibootx update` | Updates siboot X to the newest build |
| `sibootx log` | Prints siboot X's log, to share when something goes wrong |
| `sibootx --version` | Shows the version |

## ⚡ iSH build: much faster, no more freezes

I rewrote the iSH build's networking core. It now uses one `poll` loop with non-blocking TCP, TLS with time limits, slow work moved onto separate threads, and a different memory allocator. Measured on the same binary:

| Measure | Before | After |
|---|---|---|
| One page request | 150 ms | 7.6 ms |
| System calls in 5 s idle | 446 | 58 |
| CPU ticks in 20 s idle | 15 | 1 |
| Memory-mapping calls, 100 requests | ~2,900 | 18 |

These waits could run forever before, and they all have time limits now. That fixes the "it just freezes / loses the connection" reports.

**a-Shell and Node.js Lab got the matching fixes:**

- Answers go out in one write, with Nagle's algorithm turned off.
- A tunnel that opens too late is now closed instead of staying open next to the new one.
- An idle tunnel no longer wakes up 20 times a second.
- Node generates its RSA key in the background, so the page doesn't stall.

## 📲 iLoader X 1.7.4

iLoader X gets all of the above as its own app screens:

- **Tools › Devices**, laid out like siboot X's (Pair another iPhone, Pair at an address, Look on this Wi-Fi with authTag matching, JIT on the selected iPhone).
- **Tools › Profiles**.
- **Import pairing file**, with siboot 2.4.0's rules.
- **Increased Memory Limit**, judged by the profile.
- **Install links to LiveContainer:** `iloaderx://install?url=…&lc=1`.
- **Customize a custom IPA like SideStore:** Install › Advanced › Customize, with Save. Install then signs with your saved choices.
- Every new string is translated into all nine languages.

## 🔗 Links

- **siboot X:** https://github.com/iamgasgass/sibootX. Install lines are in the README:
  - a-Shell: `curl -fsSL https://raw.githubusercontent.com/iamgasgass/sibootX/main/ashell/install.sh | sh`
  - iSH: `wget -qO- https://raw.githubusercontent.com/iamgasgass/sibootX/main/ish/install.sh | sh`
  - Already installed? Run `sibootx update`, or in Node.js Lab tap About › Check for updates.
- **iLoader X:** https://github.com/iamgasgass/iLoaderX/releases (IPA, plus a TIPA for TrollStore). Install page: https://iamgasgass.github.io/iLoaderX/

Thanks to siboot, SideInstaller (FrizzleM), GetMoreRam, idevice and pymobiledevice3, whose work made this possible. Bug reports are welcome on GitHub (Settings › Help in the app opens one for you). 🙏
