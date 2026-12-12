# Usage widget

A small always-on-top Windows window showing your Claude, Codex, Gemini and Grok plan usage: what is left of each limit and the part used, when it resets, and where the current pace lands by the reset (red when it runs out early). It has a taskbar button whose hover card shows the same, a summary of today, the last 14 days and past weeks, and each model's tokens on this PC.

It is one PowerShell script for Windows PowerShell 5.1, which every Windows 10 and 11 PC has. Nothing else to install.

## Install or update

Paste into Windows PowerShell (not Command Prompt):

```powershell
irm https://github.com/B2CPROS/usage-widget/releases/latest/download/install.ps1 | iex
```

To read the installer before it runs, download it, open it, then run it:

```powershell
irm https://github.com/B2CPROS/usage-widget/releases/latest/download/install.ps1 -OutFile "$env:TEMP\usage-widget-install.ps1"
notepad "$env:TEMP\usage-widget-install.ps1"
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$env:TEMP\usage-widget-install.ps1"
```

Either way installs it the first time and updates it after. It downloads the widget from the latest release and checks it before it touches anything. Only then does it close a running widget (the way Exit does, so its size and place are kept), put the new copy and the installer in `%LOCALAPPDATA%\UsageWidget\app`, add Start menu and sign-in shortcuts, and start it. A failed download stops with a message and leaves the running widget as it was. It changes no PC setting: the script policy is set for the widget's own process only.

Once installed, the widget updates itself on a click. Once a day it reads the latest release's version from GitHub; when there is a newer one, a download icon shows in its header and the right-click menu offers Update. Right-click, Check for update looks at once. Nothing updates without that click.

## What it needs

- Windows 10 or 11.
- Claude Code signed in with a Claude account, for the Claude rows.
- Codex signed in with ChatGPT (`codex login`), for the Codex rows.
- Antigravity's CLI (`agy`) signed in, for the Gemini rows. Without it there is no Gemini row.
- Grok Build (`grok`) installed and signed in, for the Grok row. Without it there is no Grok row.

## What it reads and sends

Every 5 minutes it makes the same reads the tools' own screens make:

- Claude: `GET https://api.anthropic.com/api/oauth/usage` (what `/usage` in Claude Code shows), with the sign-in Claude Code keeps in `%USERPROFILE%\.claude\.credentials.json`.
- Codex: `GET https://chatgpt.com/backend-api/wham/usage` (what `/status` in Codex shows), with the sign-in Codex keeps in `%USERPROFILE%\.codex\auth.json`.
- Gemini: `agy usage --json`, Antigravity's own quota read, with the sign-in agy keeps in Windows Credential Manager.
- Grok: `grok usage --json`, Grok Build's own read of the plan's limit (what `/usage` in Grok Build shows), whichever way Grok Build is signed in. Grok has one pool, weekly or monthly, shared by chat, Build and its other products, so the row is that pool. The read needs Grok's background service, which it starts for a few seconds when Grok is not open, so then Grok is read every 30 minutes instead of every 5.

None is a model call, so it spends no tokens and no usage allowance. The Claude and Codex sign-ins are read fresh on every poll and sent only to their own vendor; Gemini and Grok are read through their own CLIs, which use their own sign-ins. The widget never renews, writes, logs or stores a sign-in, an email or an account id. When a sign-in has expired it says so and keeps the last reading; using the tool once renews it.

`agy` and `grok` run hidden, with their own update checks turned off for the widget's reads, so no window opens. Without that, Antigravity's updater opened a terminal window every 15 minutes. Both still update themselves whenever you use them.

These are the tools' own endpoints, not published APIs, so an update to a tool can change them. The widget then shows an error line until it is updated.

The update check is the one other request: once a day, `version.txt` from this repo's latest release on github.com. It sends nothing about the PC or its accounts.

The tokens by model come from each tool's own logs on this PC, never from a vendor: Claude Code's session logs (`%USERPROFILE%\.claude\projects`), Codex's (`%USERPROFILE%\.codex\sessions`) and Antigravity's transcripts (`%USERPROFILE%\.gemini\antigravity-cli\brain`). Grok Build's logs are not read yet, so Grok has no tokens by model. Tokens are new input plus output, cache reads left out. The first scan reads the last 60 days and can take a few minutes; after that each scan reads only what is new.

## Use

- Start it from the Start menu: press the Windows key and type Usage Widget. Right-click it there to pin it to the taskbar or Start. Pressing it while the widget runs brings the widget back on screen and reads again.
- Drag to move. Drag an edge or corner to resize: the text grows to the largest size that fits.
- Ctrl and the mouse wheel grow or shrink the whole box. Double-click toggles compact view.
- Click a provider's name to open or close its tokens by model.
- Header icons: Summary, Refresh, Hide to taskbar, Exit, and Update when there is one.
- Right-click: Refresh now, Summary, Compact view, Reset size, Hide to taskbar, Start at sign-in, Open data folder, Check for update, Exit.
- Hover its taskbar button for a card with each limit's bar. Click the button to hide the widget and bring it back.

From a console, `UsageWidget.ps1 -Once` prints one reading as text, `-Summary` prints the summary, and `-Snapshot x.png` draws the widget, the hover card and the summary to PNG files.

Run from inside a packaged app's terminal (the Claude desktop app's, for one), Windows gives the widget that app's private copy of AppData. Start it from the Start menu instead.

## Data

Everything is kept in `%LOCALAPPDATA%\UsageWidget`: `state.json` (place, size, options), `history.json` (each reading), `tracking.json` (each day's use, kept 400 days), `models.json` (the log scan's place and sums) and `widget.log`. Each copy shows only the accounts signed in on its own PC.

## Uninstall

Right-click the widget and choose Exit, then run:

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$env:LOCALAPPDATA\UsageWidget\app\UsageWidget.ps1" -Uninstall
```

That removes the Start menu and sign-in shortcuts. Delete `%LOCALAPPDATA%\UsageWidget` to remove the widget and its data, and unpin it if you pinned it.

## Releasing

1. Change `$script:Version` near the top of `UsageWidget.ps1` (for example to `1.0.1`) and commit.
2. Tag the commit with the same version and push the tag: `git tag v1.0.1`, then `git push origin v1.0.1`.

The release workflow checks that both scripts parse and are plain ASCII and that the tag matches `$script:Version`, then publishes the release with `UsageWidget.ps1`, `install.ps1` and `version.txt`. Installed widgets offer the update within a day.

Both scripts stay plain ASCII: Windows PowerShell 5.1 reads a script without a byte order mark as ANSI.
