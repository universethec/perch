<p align="center"><img src="assets/icon.png" width="84" alt="Perch icon"></p>

<h1 align="center">Perch</h1>
<p align="center">Move to the top of your Mac. Press a number. Switch VS Code windows.</p>

<p align="center"><a href="https://github.com/universethec/perch/releases/download/v0.2.0/Perch-0.2.0-arm64.zip"><strong>Download for Apple silicon</strong></a> · <a href="https://github.com/universethec/perch/releases/tag/v0.2.0">Release notes</a> · <a href="LICENSE">Free for personal use</a></p>

**0.2.0 preview · macOS 14+ · Apple silicon**
Switch VS Code windows by number. Add the optional local connectors to see terminal activity, pause alerts per terminal and spot projects that need a reply. The demo below uses fictional projects.

![Simulated workflow. Hover at the notch, press 2 for Studio and press 1 to return to Atlas.](assets/perch.gif)

## Try it

1. Download the ZIP, extract it, and move Perch to Applications. The download is ad hoc signed and has not been notarized by Apple. macOS may block it. You can also build from the source below.
2. Launch Perch. Setup opens at the top center of the display. Click **Open Accessibility** and enable Perch. If missing, use + to add it from Applications. Only enable access for a copy you trust. When the panel says **Access enabled**, click **Show windows**. Reopening the app brings the panel back.
3. Open a few windows in Visual Studio Code. Hover over the camera, click the Perch menu bar icon or press **Control + ,**. Wait for the list before typing a number.
4. Right-click the Perch menu bar icon to try the sample activity panel, disable hover, open Accessibility settings or quit. Demo selections close the panel without switching windows.

| Control | Action |
| --- | --- |
| Control + , | Press once to open and again to close. Right-click → Keyboard shortcut to change it. Command + . can override Quick Fix and Control + ` can override the VS Code terminal shortcut. |
| 1 through 9 | Select a window on the current page |
| Left and right arrows | Change pages when more than nine windows are open |
| Click a row | Select that window |
| Escape | Close the panel |

The list is a snapshot. Numbers are assigned to windows when you open it. If you close or add a window, reopen the list to refresh. Never assume a project keeps the same key.

## Optional terminal activity

### One-command setup

Move Perch.app to Applications before connecting. For the download, open the **Optional Setup** folder from the ZIP and run **setup.command**. Keep the folder together for later checks or removal. This step requires Python 3.11+, Swift and the VS Code CLI. You can also run the command below from the repository root or the Optional Setup folder.

```sh
./setup.command
```

This checks the app signature, installs the local VS Code extension if absent, sets up the passive observer for detected providers and checks Codex’s actual hook list. Review any listed events and their exact command before typing `TRUST`. Only the reviewed entries are recorded in your user settings. Changed or unexpected definitions stop the review. The script does not reset Accessibility, replace Perch, restart terminals or send a prompt.

Use `./setup.command --check` to print the current connection status without installing anything. A detected terminal may have no recent activity. Try a new turn in a fresh CLI session to verify delivery. Existing sessions can keep their previous hook list. Resume them when convenient.

### Terminal controls and manual setup

Use the number on the far right for the **window**. Click the smaller count beside it for the **terminal** picker. Blue moving bars mark a running command, an agent that reported work, or recent response activity. **Working** comes from a provider signal or an in-progress Codex turn. Perch checks the latest local turn, even during long gaps in output. It looks for a live Codex thread writer and matches either an explicit resume UUID or a unique thread created around launch in the same folder. It checks linked workers before marking a turn finished. This is best-effort, particularly after switching conversations inside an existing CLI. Ambiguous matches fall back to recent activity. **Active** means a Codex response marker appeared in the last eight seconds. **Open** means the process is present but its current turn is unconfirmed. **Idle** is a quiet state for inactive sessions at least three hours old. Confirmed running turns and live loops remain active regardless of age. Background utilities such as `caffeinate` remain selectable and do not count as work. A permission request can resolve automatically. Only a separate waiting notification is treated as a confirmed wait.

**In loop** means a separate local worker holds the project's current Loop Kit worker log open for writing. Perch checks the project directory, worker name, current log pointer and live file descriptor. It never reads the worker log. The label describes the background process, not proof that its work is succeeding. A confirmed wait still takes priority. Confirmed idle or finished agents turn amber when no other detected work is running. An open terminal by itself stays neutral.

After building Perch, use Python 3 and the VS Code `code` command to install the local extension once.

```sh
python3 tools/package-bridge.py
code --install-extension "$PWD/build/perch-windows.vsix"
```

It activates automatically in trusted local VS Code workspaces. It reports terminal counts and foreground activity. SSH, tmux, remote sessions and editor chat sidebars do not have reliable per-agent mapping. Perch matches unique workspace names and skips duplicate names.

For additional Claude Code and Codex CLI activity, inspect the helper and preview the changes before applying them. The installer only updates existing user settings files. For already-open sessions the Mac app checks foreground process identity. For Codex, it inspects the beginning of the launch arguments locally for a resume UUID. It queries only identifiers, workspace paths, parent links, status and timestamps in the local Codex state and turn databases, opened read-only. It does not select conversation text or store launch arguments. It looks at the local Claude session status file for that process and at the last 8 KiB of a recently updated diagnostic log held open by that exact Codex process. It checks timestamped event prefixes only, never opens conversation rollouts and never saves diagnostic text. If those local formats change, the fallback may report only Open. The hooks receive provider event data locally. They never return an approval decision. Perch saves workspace names, local routing identifiers, process metadata and status in a user-only cache. It does not store prompt text, terminal output or command arguments.

```sh
python3 tools/connect.py
python3 tools/connect.py --apply
```

In Codex, review the new `perch-observer` entries in `/hooks`. New or changed hooks require trust before they run. Existing sessions may need to be resumed before they load new hooks. Shell activity works independently. A completed turn or idle session is not an approval request.

To disconnect, run `python3 tools/connect.py --disconnect --apply` before removing the helper from `~/Library/Application Support/Perch`. Uninstall the extension with `code --uninstall-extension universethec.perch-windows`. The app and extension do not need a remote service.

## Separate terminals and alert timing

Click the terminal count to pick an individual terminal or choose **Pause alerts** for just that terminal. Use **Resume alerts** in the same menu to restore its status. These controls affect Perch only. They never interrupt the agent. Pauses are tied to the terminal identity and shell process for up to three hours. A new terminal gets a fresh identity.

A recent finish can ask for follow-up. At three hours of inactivity the alert becomes gray **Idle** and leaves the attention count. An agent still working in another terminal keeps the project active. An explicit question or permission request in a different terminal still gets attention. A live background loop is independent of terminal pauses.

## Reading the notch

When the list is closed, a small amber light appears just to the right of the camera on a notched display if any matched VS Code window needs attention. Perch checks every three seconds while closed. The light is click-through and disappears when you open the list. It returns if there are still outstanding requests.

When you open the list, windows that need you appear first, above a divider. Numbers stay fixed until you close it, even if a status changes. A page with only one group has no divider.

The left count shows how many windows need attention. The right count shows windows with observed activity. The highlighted number opens the suggested window. It does not answer questions or approve anything. Confirmed permission prompts and questions come first, followed by requests to check, then idle or finished agents. Recent completions come before older idle sessions. Other ties use screen order on the current page. Window numbers stay put.

- **Amber pulse** — follow up. The row tells you what to do. The suggested key is tinted amber.
- **Mint loop** — a live worker is writing to the current loop file. The cycle comes from the worker filename. A coordinator without an active worker shows “Loop open · No worker.”
- **Blue moving bars** — recent output or running work.
- **Still outline** — no confirmed activity. Last output reports the newest verified marker across the project's terminals. It does not imply a stalled agent.

Reduce Motion keeps these cues static. The numbered shortcut opens a window. Use the terminal count to pick an individual terminal.

## If Perch is already switched on

A local rebuild can change the signature macOS uses for Accessibility. If the switch is on but Perch still asks for permission, select **Perch** in the Accessibility list, click **−**, then click **+** and choose the current **Perch** in Applications. Turn it on and return to the notch. This replaces only the permission entry. Quit and reopen Perch if the status does not refresh.

## What to expect

- Standard local VS Code windows only. Titles come from the macOS window list. A custom title format can change the labels. Similar titles may be hard to distinguish.
- The panel takes keyboard focus while visible. A key typed during hover can go to the panel. Disable “Open at top edge” for click-only use. Perch registers one shortcut with macOS. It does not collect keystrokes or intercept scrolling.
- Other Spaces, full-screen windows, minimization, multiple displays and competing notch utilities need real-world testing. “Check window” means Perch could not confirm the intended window was frontmost.
- The app itself does not install hooks or make network calls. Running the optional setup installs a local VS Code extension and passive hooks for detected providers. Perch never approves requests. The local metadata used for status is described above.
- Tested on the build Mac with model checks, a native panel smoke test and simulated input. Live focus across an actual VS Code session is not verified. This is a preview, not a production release.

## Build locally

Use a Mac with a Swift toolchain and macOS SDK. The build was prepared with Swift 6.2.3. No package manager or external runtime dependencies are required.

```sh
git clone https://github.com/universethec/perch.git
cd perch
bash tools/build.sh
open build/Perch.app
```

The build script runs the model tests and creates an ad hoc signed app for the build Mac's architecture. To run the separate graphical smoke test from an interactive Mac desktop, compile with the test flag.

```sh
swiftc -D PERCH_SMOKE -module-cache-path build/cache Sources/*.swift -o build/smoke
build/smoke
```

The smoke test displays sample rows, saves a local panel image and sends a test digit directly to its own panel. The optional motion graphic can be regenerated with `bash tools/motion.sh` and FFmpeg.

## Remove

If you used the optional connectors, follow the disconnect steps above first. Quit Perch from the Perch menu, remove the app and revoke its Accessibility access. No background service or login item is installed.

## License

Free for individual, non-commercial use under the [Perch Personal Use License](LICENSE). Share the link to this repository. Commercial use and redistribution require permission.
