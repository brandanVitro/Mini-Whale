<p align="center">
  <img src="docs/icon.png" width="112" alt="Mini Whale app icon">
</p>
<h1 align="center">Mini Whale</h1>
<p align="center">
  Ask DeepSeek a quick question from your Mac’s menu bar.<br>
  Pin the answer beside your work, or give the conversation a full window.
</p>

<p align="center">
  <img src="docs/ocean.gif" width="660" alt="A glowing blue whale dives, flips and splashes through the pixel waves in Mini Whale’s toolbar">
</p>

<p align="center">
  <a href="https://github.com/brandanVitro/Mini-Whale/releases/latest/download/Mini-Whale.dmg"><img src="docs/download.svg" width="254" alt="Download Mini Whale for macOS (.dmg)"></a>
</p>
<p align="center">
  <strong>Apple silicon · macOS 14 or later</strong><br>
  <a href="https://github.com/brandanVitro/Mini-Whale/releases/latest">Release notes</a> &nbsp;·&nbsp;
  <a href="https://github.com/brandanVitro/Mini-Whale/releases/latest/download/Mini-Whale.zip">ZIP download</a> &nbsp;·&nbsp;
  <a href="#build-from-source">Build from source</a>
</p>

## Get started

1. **[Download Mini Whale](https://github.com/brandanVitro/Mini-Whale/releases/latest/download/Mini-Whale.dmg)** and open the disk image.
2. Drag **Mini Whale** into **Applications**, then open it from there.
3. Click the **whale in the menu bar** at the top of your screen and sign in to [DeepSeek Chat](https://chat.deepseek.com/). You can use your existing account. No Chrome or API key required.

> [!IMPORTANT]
> **First launch** · This independent build is ad hoc signed. It has no Apple Developer ID signature or notarization. If macOS can’t verify the developer, try opening the app once. Only if you trust this download, go to **System Settings → Privacy & Security → Open Anyway** and confirm. [Apple’s guide](https://support.apple.com/en-us/102445)

<details>
<summary>Verify the download, update the app, or troubleshoot sign-in</summary>

Compare the output of this Terminal command with the line for the disk image in [SHA256SUMS.txt](https://github.com/brandanVitro/Mini-Whale/releases/latest/download/SHA256SUMS.txt).

```sh
shasum -a 256 ~/Downloads/Mini-Whale.dmg
```

**Updating** · Finish any replies first. Right-click the menu bar whale, quit Mini Whale, then replace the copy in Applications. Quitting also ends any Keep Awake session.

**Signing in** · Mini Whale uses its own WebKit session. If your sign-in provider blocks embedded browsers, try email sign-in if available for your account.

</details>

## Meet the whale

Move your pointer over the left or middle of the toolbar. The whale follows a few tail strokes behind. Watch it disappear below the waves, then spring out of the water. The deeper the dive, the higher the jump.

**Click the swimming whale** for a spout, a spray of water, a tail slap, a backflip, a roll, a belly flop or a splash on its back. Click mid-jump to queue the next trick. The whale swims behind the buttons and always leaves those clicks to you.

Prefer a quiet toolbar? Turn off **More Options → Animate Whale**. Mini Whale also respects **Reduce Motion**. Choose **Control Panel → Menu Bar Icon → Outline** for a monochrome icon that matches your Mac.

## Quick Chat

| To… | Use |
| --- | --- |
| Show or hide chat | Click the menu bar whale |
| Keep chat above your work | Click the pin |
| Switch between the popover and a resizable window | Click the diagonal arrows or press ⇧⌘Return |
| Start a new chat | ⌘N |
| Reload or go back | ⌘R or ⌘[ |
| Open Control Panel | Click the sliders or Option-click the menu bar whale |
| Return to your draft | Click **×**, click the sliders again or press Esc |
| Close the front panel | ⌘W |
| Open at login, free chat memory or quit | Right-click the menu bar whale |

**Waiting on a reply?** Pin the panel or leave the window open. Mini Whale unloads chat 45 seconds after you close it to free memory. Unsent drafts and unfinished replies can be lost.

## MacBook controls

Option-click the menu bar whale to open the controls without loading chat. If you’re already chatting, the sliders open the same panel over your conversation.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/controls-dark.png">
    <img src="docs/controls-light.png" width="340" alt="Control Panel with Charge Limit set to 80%, Keep Awake off and the blue menu bar icon selected">
  </picture>
</p>

**Charge Limit** · On supported Apple silicon MacBooks with macOS 26.4 or later, choose 80%, 85%, 90%, 95% or 100%. Choose 100% to remove the manual limit. macOS keeps the setting after you quit and may [occasionally charge to full](https://support.apple.com/en-us/102338). Mini Whale uses Apple’s private PowerUI framework, which may change with system updates. The gear opens Battery Settings.

**Keep Awake** · Keep a task running with the lid closed on battery or external power. Start above 15% charge, approve the administrator prompt and wait for **On** before closing the lid. At 15% or below, Mini Whale restores the sleep setting and asks macOS to sleep, even with the lid open. Turning the switch off or quitting ends the session.

> [!WARNING]
> Keep Awake changes a system-wide sleep setting. Keep the Mac on a hard, ventilated surface and end the session before putting it in a bag. [Apple’s temperature guidance](https://support.apple.com/en-us/102336)

<details>
<summary>How Keep Awake works and how to restore sleep</summary>

Keep Awake uses the undocumented `disablesleep` setting in [pmset](https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.m). It declines to override an existing session. The display can still turn off. Behavior varies across Macs and macOS versions, so test a short task first.

A temporary privileged monitor watches the app and battery. Mini Whale stores no administrator password and installs no permanent privileged service. Abrupt power loss or force-stopping the monitor can leave sleep disabled. If Mini Whale detects an interrupted session, use **Restore Sleep** in Control Panel.

An administrator can also check `pmset -g` for `SleepDisabled 1` and, after confirming no other tool needs that setting, run `sudo pmset -a disablesleep 0`.

</details>

## Privacy and performance

Mini Whale is an independent Mac app, unaffiliated with DeepSeek. Swift and AppKit handle the windows and controls. Apple’s WebKit loads the DeepSeek website, where DeepSeek processes messages and account information under its own terms. Mini Whale has no analytics, global keyboard hooks or prompt logging. External links can open in your default browser.

- The launcher does no periodic polling when controls are closed and Keep Awake is off. The charge helper runs on demand.
- The animation runs only in the frontmost visible chat window. The native drawing code targets 20 frames per second while cruising, 30 during tricks or interaction and 15 in Low Power Mode. The GIF above is only for this page.
- During Keep Awake, the launcher listens for power changes and checks the battery about every 30 seconds as a backup.

## Build from source

On an Apple silicon Mac with macOS 14 or later, install Xcode or its Command Line Tools, then run the following in Terminal.

```sh
git clone https://github.com/brandanVitro/Mini-Whale.git
cd Mini-Whale
./build.sh
open .build
```

Drag **Mini Whale.app** to Applications. The script builds and ad hoc signs the app locally. Keep the same bundle identifier when upgrading to retain preferences and WebKit data. Set `MINI_BUNDLE_ID` to customize it.

<details>
<summary>Tests, icon rendering and login item repair</summary>

Run `./test.sh` with Python 3 installed to check movement, waves, toolbar bounds, window placement, navigation, charge choices and sleep recovery. Simulated power tests leave system settings untouched.

Run `./test.sh ui` on a signed-in Mac desktop with a battery. Keep the windows in front during the offline tests. They cover opening controls without WebKit, switching icons, restoring drafts, focus, text selection, whale interaction and the animation clock. Screenshots and logs go to `.build/`.

Run `./build.sh icon 2048` to render the Swift artwork to `.build/MiniWhale.png`. Sizes from 16 through 4096 are supported.

If you renamed the app and macOS still lists an old login item path, quit Mini Whale and run `open "/Applications/Mini Whale.app" --args --refresh-login` with the installed path. This only refreshes an enabled login item.

</details>
