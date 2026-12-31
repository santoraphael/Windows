<div align="center">
  <img src="Docs/Windows.png" width="112" height="112" alt="Windows app icon">
  <h1>Windows for macOS</h1>
  <p>Snap a window with the keyboard. Save your whole desk. Pick up where you left off when your displays change.</p>
  <p><a href="#build-and-install">Installation</a> · <a href="#keyboard-shortcuts">Shortcuts</a> · <a href="#save-your-first-layout">Layouts</a> · <a href="#automation">Automation</a> · <a href="README.pt-BR.md">Português do Brasil</a></p>
</div>

Windows is a menu bar app for macOS. It remembers where your windows belong on each display and lets you switch between named arrangements. You can use it with a laptop on its own, a desk full of monitors, or both.

Imagine writing code on an ultrawide display with a terminal beside the editor and documentation on a second monitor. When you take the laptop to a meeting, you want your editor and browser side by side. Save both arrangements once, then switch from the menu or let Windows choose when the displays change.

## Find Windows in Dock

Hover over the Dock icon of a background app to see its windows, including minimized ones. In **0.2.23**, the gallery stays closed for the active app and closes when the app gains focus. Pause briefly over a thumbnail to see a larger preview without restoring the window. Move away to dismiss the preview. Type part of a title, then click the result or press Return. Press Escape to dismiss the panel. Toggle **Find Windows in Dock** in the menu bar to disable it.

The panel uses Accessibility for the Dock and the selected app. If Screen Recording is already authorized, it can also display thumbnails. Otherwise you get icons and titles. Choose **Enable previews** in the gallery to request access. The gallery releases its images when it closes.

## Choose how Windows remembers your desk

| What you want | What to use | What changes over time |
| --- | --- | --- |
| Return to a favorite arrangement whenever you want | A **Manual** layout | The saved rules stay the same until you edit them. |
| Always start with the same arrangement at a particular desk | An **Exact configuration** or **Same hardware** profile | Windows applies the named layout on the triggers you enable. |
| Resume wherever you left each window | **Remember the last arrangement per display setup** | Windows updates a separate snapshot as you work. |

You can keep a manual layout as a reliable starting point while automatic memory follows your day-to-day changes.

## Build and install

[Download Windows 0.2.23 for Mac](https://windows.hypercubelabs.xyz/Windows-0.2.23-universal.dmg) · [Watch the demos](https://windows.hypercubelabs.xyz/?lang=en) · [SHA-256](https://windows.hypercubelabs.xyz/Windows-0.2.23-universal.dmg.sha256)

Open the DMG, drag Windows to Applications and launch it. Allow window control in Privacy & Security. The download is signed by Hypercube Labs and notarized by Apple.

### Build from source

The **0.2.23** package targets macOS 14 or later and contains both Apple silicon and Intel executables. The build and tests were run on Apple silicon with Xcode 27.3. Intel hardware testing is still pending.

1. Install Xcode and select its command-line tools. The first build downloads the pinned Swift package dependency.
2. Clone the repository and run the build script.

   ```sh
   git clone https://github.com/santoraphael/Windows.git
   cd Windows
   Scripts/build.sh
   ```

3. Extract `.build/Windows/Windows-0.2.23-universal.zip`, move **Windows.app** to **Applications**, and open it. The four-pane icon appears in the menu bar.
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

## Glass snapping

With drag snapping enabled, move a window by its title bar toward another window. Release when the two glass edges connect. The windows match heights with a 12-point gap. To split a column, bring a third window above or below one of the pair. Both orientations work. Hold **Option** to bypass glass snapping or press **Esc** to cancel the preview. Display edges and configured drop zones take priority.

When two side-by-side windows fill the available height, drag a third by its title bar until **the pointer is in the lower half of the desired column**. Release when the T-shaped preview appears. Use the top 30% to insert above. If you close or drag a window out of the last intact group, the others fill its space. Minimizing the group preserves the layout.

Some apps only reveal their minimum size when resized. Windows recalculates the split using the accepted sizes. If the group still cannot fit, Windows tries to restore the previous positions.

Open **Layouts → Edit layouts… → Tools** to turn off **Glass snapping**. With Reduce Transparency enabled, a separate switch allows translucency in Windows only. Reduce Motion makes the placement immediate. Enable **Minimize and restore the last group together** before joining windows to link their yellow buttons. This follows the latest intact group in apps that report miniaturization. The Dock uses the system animation.

If a window is larger than the display, snapping uses the available space on the display under the pointer. The group can shrink, grow or shift to accommodate the minimum sizes reported by the applications.

## Resize two or three windows with one drag

Hover in the gap until the white handle appears. Drag the long divider of a T layout to resize all three windows. Drag the short divider to change only the split within that column or row.

To give the browser above Terminal more space, drag the horizontal handle down. Terminal resizes in whole rows. On release, Windows fits the browser to the height Terminal accepted and restores the original gap.

Place two windows side by side with their top and bottom edges aligned, or stack them with matching left and right edges. They can start at any split. With drag snapping enabled, move the pointer over the shared edge until the resize cursor appears. Drag from either side. The other window follows while the outer edges stay in place. For example, a 50/50 split can become 65/35 in one drag.

Hold **Option** before grabbing the edge to resize a single window using macOS behavior. To switch off linked resizing, go to **Layouts → Edit layouts… → Tools → Resize adjacent windows together**. This option is on by default and works with keyboard animations.

Both windows must be visible, resizable, and on the same display. A gap of up to 14 points or an overlap of up to two points is allowed. When a stack of two windows matches the height of its neighbor, dragging the vertical divider adjusts all three. Drag along the straight edge, away from the corners. An app's minimum size may limit the split when you release the mouse.

## Align displays

Choose **Align Displays…** in the Windows menu. Drag displays as many times as you like. **Discard** clears the draft. **Save** starts a 15-second preview on the macOS desktop. Displays snap to a shared edge. The white bar marks the main display. **Keep** saves the arrangement. **Revert now** restores the previous positions, as does letting the 15-second countdown expire. The preview can move open windows. It keeps the same main display and resolutions.

Select **Align pointer…** to calibrate movement. With a MacBook below two neighboring displays, the guide has two steps.

1. Look at your external displays. Use **Up** and **Down** to bring the yellow line level with the blue one.
2. Select **Next → MacBook**. Use **Left** and **Right** to place the yellow line under the gap between the monitors. Move the pointer up on each side of the line to test both paths, then choose **Done**.

The split applies in both directions with continuous movement enabled. Return to **Arrange** and choose **MacBook below the seam** to place the matching layout in the draft. Pointer adjustments are saved as you go. Choose **Advanced** for individual pairs, or use the following controls directly on other setups.

Select two neighboring displays, check their diagonals in inches, then drag one display or align their tops, centers or bottoms. For stacked displays, align their left edges, centers or right edges.

Choose **Test with line**. Adjust the selected display with the arrow buttons until the cyan line looks straight across the two screens. Move the slider to check other parts of the seam. If the line matches at one end but drifts at the other, check both diagonals. Enable continuous movement to test the pointer. **Esc** hides the line when the alignment window has focus. Changes are saved for this display set without changing the macOS arrangement.

## Move through blocked screen edges

Open **Layouts → Edit layouts… → Passages** and turn on **Screen passages**. When two displays share only part of an edge, keep pushing the pointer against the blocked part to cross. You can also drag a window by its title bar. Hold **Option (⌥)** to bypass passages. With **Continuous movement** off, native crossings stay unchanged.

Enable **Continuous movement** to keep the same physical height or horizontal position across neighboring screens. Under **Physical layout**, check each diagonal in inches, then drag the screens to match your desk. Fine-tune the offsets in millimeters. The map starts with centers aligned. Your adjustments are saved per display set and leave macOS display settings unchanged. Where the other screen falls short, ordinary macOS behavior and blocked edge rules still apply.

Under **Blocked edges**, select a gray segment on the map or use **From**. Drag the blue endpoints to narrow the blocked area you want to use and the orange endpoints to set where you arrive. If several displays touch that side, choose one under **To**. Windows saves the ranges for each set of displays. **Restore automatic range** resets the selected passage.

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
Scripts/verify.sh .build/Windows/Windows-0.2.23-universal.zip
```

The tests cover window geometry, display matching, persistence, shortcut sequences, and recovery. Physical display changes and app-specific resizing still need hands-on testing. The [test report](Docs/Testes.md) records the scenarios and limitations in Portuguese.

When reporting a problem, include the app version, macOS version, display arrangement, and steps to reproduce it. Use fictional window titles and remove personal data from screenshots and diagnostics. See [Contributing](CONTRIBUTING.md) and [Security](SECURITY.md).

## License

Distributed under the [MIT License](LICENSE). The app includes the applicable copyright and license notices for its components, including [MASShortcut](https://github.com/rxhanson/MASShortcut).

Windows for macOS is an independent project. It is not affiliated with or endorsed by Microsoft or Apple.
