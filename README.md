<div align="center">
  <img src="Docs/Windows.png" width="112" height="112" alt="Windows app icon">
  <h1>Windows for macOS</h1>
  <p>Snap a window with the keyboard. Save your whole desk. Pick up where you left off when your displays change.</p>
  <p><a href="#build-and-install">Installation</a> · <a href="#keyboard-shortcuts">Shortcuts</a> · <a href="#save-your-first-layout">Layouts</a> · <a href="#automation">Automation</a> · <a href="README.pt-BR.md">Português do Brasil</a></p>
</div>

Windows is a menu bar app for macOS. It remembers where your windows belong on each display and lets you switch between named arrangements. You can use it with a laptop on its own, a desk full of monitors, or both.

Imagine writing code on an ultrawide display with a terminal beside the editor and documentation on a second monitor. When you take the laptop to a meeting, you want your editor and browser side by side. Save both arrangements once, then switch from the menu or let Windows choose when the displays change.

## Choose how Windows remembers your desk

| What you want | What to use | What changes over time |
| --- | --- | --- |
| Return to a favorite arrangement whenever you want | A **Manual** layout | The saved rules stay the same until you edit them. |
| Always start with the same arrangement at a particular desk | An **Exact configuration** or **Same hardware** profile | Windows applies the named layout on the triggers you enable. |
| Resume wherever you left each window | **Remember the last arrangement per display setup** | Windows updates a separate snapshot as you work. |

You can keep a manual layout as a reliable starting point while automatic memory follows your day-to-day changes.

## Build and install

The **0.1.1** package targets macOS 14 or later and contains both Apple silicon and Intel executables. The build and tests were run on Apple silicon with Xcode 27.3. Intel hardware testing is still pending.

1. Install Xcode and select its command-line tools. The first build downloads the pinned Swift package dependency.
2. Clone the repository and run the build script.

   ```sh
   git clone https://github.com/santoraphael/Windows.git
   cd Windows
   Scripts/build.sh
   ```

3. Extract `.build/Windows/Windows-0.1.1-universal.zip`, move **Windows.app** to **Applications**, and open it. The four-pane icon appears in the menu bar.
4. Follow the app's prompt to grant **Accessibility** access in **System Settings → Privacy & Security**. This lets Windows move and resize other apps' windows. Reopen Windows if the permission change has not taken effect.
5. Pause any other utility that handles the same keyboard shortcuts or screen edges. Focus a resizable window and try **Control + Option + →** with the default shortcut preset.

The build script checks both architectures, the app signature, and the bundled license notices. It produces a locally signed, unnotarized build. macOS may ask for permission again after you replace the app.

## Keyboard shortcuts

These are the standard bindings for the Control + Option preset. Open **Shortcuts** to inspect the active preset or record your own combinations.

| Keys | Action |
| --- | --- |
| ⌃ ⌥ ← / → | Snap to the left or right half |
| ⌃ ⌥ ↑ / ↓ | Snap to the top or bottom half |
| ⌃ ⌥ U / I | Snap to the top-left or top-right corner |
| ⌃ ⌥ J / K | Snap to the bottom-left or bottom-right corner |
| ⌃ ⌥ Return | Maximize within the usable display area |
| ⌃ ⌥ ⌫ | Restore the focused window's previous frame |
| ⌃ ⌥ ⌘ ← / → | Move to the previous or next display |

### Use Control and a single arrow

If you prefer **Control + →**, first free the corresponding shortcuts under **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**. Check Mission Control, Application windows, and moving left or right a space. Reassigning these keys affects the entire Mac. You can keep the trackpad gestures.

In **Shortcuts**, record **⌃←**, **⌃→**, **⌃↑**, and **⌃↓** for **Left**, **Right**, **Top**, and **Bottom**. To add a gentle slide, enable **Behavior → Extras → Animate windows**. A keyboard move on the same display takes about 180 ms for supported windows. The animation respects Reduce Motion.

### Compose corners and cycle widths

Open **Layouts → Edit layouts… → Displays & shortcuts → Sequential arrows** and choose a free modifier combination. This optional mode has its own arrow behavior.

- Press **→** followed by **↑** to place the window in the upper-right quarter.
- Repeat **←** or **→** to cycle through half, two-thirds, and one-third widths. You can choose **Cross displays** or **Stay** instead.
- Press **↑** on its own to maximize or **↓** to restore.

A sequence resets after 1.6 seconds or when focus changes. **Reset on release** also clears the sequence when you let go of the modifiers. Check the conflict list if a combination is already taken.

## Resize two windows with one drag

Place two windows side by side with their top and bottom edges aligned, or stack them with matching left and right edges. They can start at any split. With drag snapping enabled, move the pointer over the shared edge until the resize cursor appears. Drag from either side. The other window follows while the outer edges stay in place. For example, a 50/50 split can become 65/35 in one drag.

Hold **Option** before grabbing the edge to resize a single window using macOS behavior. To switch off linked resizing, go to **Layouts → Edit layouts… → Tools → Resize adjacent windows together**. This option is on by default and works with keyboard animations.

Both windows must be visible, resizable, and on the same display. A gap or overlap of up to two logical points is allowed. Drag along the straight edge, away from the corners. An app's minimum size may limit the split when you release the mouse.

## Save your first layout

1. Arrange the windows you want to keep. Bring them onto the visible desktop and leave native full screen.
2. Click the menu bar icon and choose **Layouts → Save current layout**. Windows captures eligible visible windows and opens the editor.
3. Give the layout a name such as **Writing**. Keep **Profile** on **Manual** to recall it yourself. For automatic recall, choose **Bind current screens**. This switches a manual layout to **Exact configuration**.
4. Inspect the preview. Drag a window outline to move it or its lower-right handle to resize it. Use **Save** to keep your edits. **Apply** moves windows using the current rules.
5. Move a window, then choose **Layouts → Writing** to try the saved arrangement. **Undo layout** reverses the last batch of changes while the original windows are available.

To save just one app or display, use **+ → Capture…** in the editor. You can also select individual windows. Leave **Titles** off unless you need a title to distinguish windows of the same app.

### Match windows precisely

Each rule describes an app, a target display, and a frame. Use logical points for a fixed size or percentages for a frame that scales with the available area. Coordinates start at the top left. The app can enforce a minimum size.

Rules can match an app by bundle identifier, use `*` for any app, or narrow the match by title. Title matching supports exact text, a substring, a regular expression, or word similarity. **Remaining** matches all eligible windows that earlier rules have left unassigned.

**Launch missing apps** is optional. Windows waits up to six seconds for eligible windows. A layout stores placement rules. Reopening individual files, browser tabs, and sessions depends on the other app. Two indistinguishable windows may swap places after they are closed and recreated.

## Work across multiple displays

Open **Layouts → Edit layouts… → Displays & shortcuts**. Enable **Remember the last arrangement per display setup** and select **Connect** and **Disconnect**. Arrange the windows on your desk and give Windows a couple of seconds to record the changes. Disconnect the external displays, arrange the laptop screen, then reconnect to try the saved desk arrangement.

You can also enable **Wake**, **Launch**, and **New window**. **Launch** runs when Windows starts. Turn on launch at login separately if you want the app to start with your Mac.

When multiple profiles could apply, Windows checks them in this order.

| Priority | Match |
| --- | --- |
| 1. Exact configuration | The same displays, primary display, positions, logical sizes, rotation, and scale |
| 2. Same hardware | The same displays, even after rearranging them or changing resolution |
| 3. Exact memory | The most recent snapshot of this exact configuration |
| 4. Hardware memory | The most recent snapshot for these displays in a different arrangement |
| 5. Fallback | A layout you marked for otherwise unmatched setups |

The first named profile in a matching category wins. Move a profile higher in the list to give it priority. If an old layout keeps overriding a newer snapshot, switch that layout back to **Manual**.

For two identical displays, assign distinct aliases before binding a layout. Windows pauses automatic matching when it cannot distinguish displays. If the displays lack unique identifiers, check the aliases after changing cables or swapping their positions.

### Try the included examples

Download [the sample layouts](Examples/Perfis.json) or use the file in your clone. In the layout editor, choose **Import → Merge**. All three examples start in Manual mode with app launching off. Edit the app and display targets to suit your desk.

| Layout | Built-in display | First external display | Second external display |
| --- | --- | --- | --- |
| Notebook | Codex and Chrome side by side | — | — |
| Escritório | Hyper Bots | Codex ⅔, Chrome ⅓ | — |
| Escritório expandido | Hyper Bots | Codex ⅔, Terminal ⅓ | Chrome |

External displays follow their spatial order. If you work with the lid closed, bind the layout while only the external displays are active. Applying a layout manually with a missing target can place multiple windows on the primary display.

## Make room for the way you work

- **Drop zones.** In **Tools**, enable Shift-drag zones and add a grid or a **⅔ + ⅓** split. With drag snapping enabled, hold Shift while dragging a title bar. Release on the preview or press Escape to cancel. The first matching zone in the list wins.
- **Quick actions.** Assign a shortcut to open your favorite actions and layouts near the pointer. You can change the order of built-in actions in Tools.
- **Groups.** Use **Split two** or **Large and two small** to arrange visible windows around the focused one. Optional reflow rearranges the group when a member closes or minimizes.
- **Drawers.** Park a window at a screen edge and click its tab to bring it back. Drawers use macOS minimization, so the Dock remains a recovery option.
- **Pointer gestures.** Enable gestures in Tools, hold the chosen modifiers, move the pointer, and release to apply the preview. Escape cancels the gesture.

## Automation

Run the helper from the repository root. The list command reads saved layout names and UUIDs locally.

```sh
Scripts/windows list
```

For the other commands, open Windows and enable **Tools → Local automation → Allow janelinhas:// commands from other apps**. Replace the example UUID with one returned by the list command.

```sh
Scripts/windows apply 12345678-1234-1234-1234-123456789ABC
Scripts/windows save
Scripts/windows undo
```

**Save** captures a new layout. **Undo** reverses the last layout operation. To apply a layout from Apple Shortcuts, use the **Open URLs** action with a URL like `janelinhas://workspace?name=apply&id=12345678-1234-1234-1234-123456789ABC`.

Enabling this option lets other apps and links request workspace actions. Leave it off if you only use the menu and keyboard shortcuts.

## Privacy and local storage

The layout engine uses macOS Accessibility and visible window geometry. It works without screen recording permission. Optional window thumbnails are a separate feature. You can use layouts offline without an account.

Windows stores its data in `~/Library/Application Support/local.janelinhas.windows/`.

| File | Contents |
| --- | --- |
| `layouts.json` | Named layouts, window rules, and any titles you chose to save |
| `memory.json` | Up to 32 display snapshots without window titles |
| `drawers.json` | Recovery information for parked windows |

Review full JSON exports before sharing them. They may contain window titles, app identifiers, and display details. **Results → Export title-free diagnostic** is a better starting point for a bug report.

For manual transfer between Macs, choose a shared folder under **Tools**, select layouts, and choose **Publish selection**. The portable copy removes window titles, display identifiers, and display-specific variations. Your layout names and labels remain visible. On the other Mac, use **Receive…** and review the merge before confirming. Avoid publishing from both Macs at once.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| A shortcut switches desktops | Free the combination in Mission Control or choose a different binding in Shortcuts. |
| A window is missing from a capture | Bring it to the visible desktop, unminimize it, and close modal dialogs. Check Accessibility access. |
| A window stops short of a zone | Try a larger zone. Some apps enforce a minimum window size. |
| Windows move after a display change | Choose **Pause 15 min** while you adjust the automatic profiles. Check **Results** for the outcome of each rule. |
| A keyboard move is instant | Check **Animate windows**, Reduce Motion, and cooperative corner resizing. Transfers between displays can be immediate. |
| You want to undo a move | Use **⌃ ⌥ ⌫** for a single shortcut move or **Undo layout** for a batch. |

## Development and testing

The app uses Swift, AppKit, SwiftUI, and the macOS Accessibility APIs. The build scripts select the Xcode project and scheme. Run them from the repository root.

```sh
Scripts/test.sh
Scripts/build.sh
Scripts/verify.sh .build/Windows/Windows-0.1.1-universal.zip
```

The tests cover window geometry, display matching, persistence, shortcut sequences, and recovery. Physical display changes and app-specific resizing still need hands-on testing. The [test report](Docs/Testes.md) records the scenarios and limitations in Portuguese.

When reporting a problem, include the app version, macOS version, display arrangement, and steps to reproduce it. Use fictional window titles and remove personal data from screenshots and diagnostics. See [Contributing](CONTRIBUTING.md) and [Security](SECURITY.md).

## License

Distributed under the [MIT License](LICENSE). The app includes the applicable copyright and license notices for its components, including [MASShortcut](https://github.com/rxhanson/MASShortcut).

Windows for macOS is an independent project. It is not affiliated with or endorsed by Microsoft or Apple.
