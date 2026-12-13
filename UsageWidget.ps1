<#
  Usage Widget: a small always-on-top window showing Claude, Codex, Gemini and Grok plan usage,
  each window's reset time, and where the current burn rate will land by the reset.

  How it reads usage, and why it spends nothing:
  - Claude: GET https://api.anthropic.com/api/oauth/usage, the same read Claude Code's
    /usage screen makes (checked in Claude Code 2.1.332, 29 Nov 2026).
  - Codex:  GET https://chatgpt.com/backend-api/wham/usage, the same read Codex's /status
    makes (checked in codex-cli 0.172.0, 29 Nov 2026).
  - Gemini: `agy usage --json`, Antigravity's own quota read (agy 1.5.22 on, 7 Dec 2026),
    with the Google sign-in agy keeps in Windows Credential Manager. Only on a PC where
    Antigravity's CLI is installed; elsewhere the widget shows no Gemini row.
  - Grok:   `grok usage --json`, Grok Build's own read of the plan's limit (Grok Build
    2.0.15 on, 8 Dec 2026), whichever way Grok Build is signed in. Only on a PC where Grok
    Build is installed. Read every 5 minutes while Grok is open, every 30 when it is not.
  None is a model call: no tokens and no usage allowance are spent. One read of each
  every 5 minutes. agy and grok run hidden, with their own update checks turned off for
  the widget's read, so no window flashes.

  Sign-ins: the Claude and Codex reads take the access token from the tool's own sign-in
  file (~/.claude/.credentials.json, ~/.codex/auth.json), fresh on every poll, and send it
  only to that tool's own host. The widget never refreshes a token (that would rotate the
  refresh token under Claude Code or Codex and could sign them out), never writes any of
  those files, and never logs or stores a token, email or account id. Gemini and Grok are
  read through their own CLIs, which handle their own sign-ins. When a token has expired
  the widget says so and keeps showing the last reading; using the tool once renews it.

  Pace: every reading is kept (percent and time, per window) in history.json. The burn
  rate is the change over the last hour for a 5-hour window, or the last day for a weekly
  one; until that much history exists it is the window's average since it began, shown
  once the window is 10 minutes (5-hour) or an hour (weekly) old. Projected at reset =
  now + rate x time left. Over 100% says when the limit runs out.
  The faint part of each bar is that projection.

  Taskbar (4 Dec 2026): the widget has its own taskbar button, the same button as the
  pinned icon and the Start menu entry: all three carry the AppUserModelID
  B2CPros.UsageWidget, which the widget writes on its own shortcuts. Hovering the button
  shows a card drawn for the hover preview: each window's percent and bar, when one runs
  out early, and what today used. A live preview of the widget was no use: a 700 px wide
  widget shrinks to about 200 px there and its text cannot be read. The card's tooltip
  has the full lines; under it are Refresh, Summary, and Show or hide. The icon's badge
  is the most pressing window's percent, the fill under it coloured by its level.
  Clicking the button hides the widget to the taskbar and brings it back.

  Tracking (4 Dec 2026): each reading's rise is added to the day it was read, per window,
  in tracking.json, with every window's peak and when it reached 100%, kept 400 days.
  The first run counts what history.json still holds. Summary (the header's chart icon,
  the right-click menu, the hover card, or -Summary) shows now, today, each of the last
  14 days as a chart or a table, the average day, and the weeks already over.

  By model (7 Dec 2026): click a provider's name to open its detail: each model's tokens
  today and since its weekly limit reset (a click on that heading shows the last 7 days
  instead, 12 Dec 2026), read from that tool's own logs on this PC (the region
  Usage by model says which), and the model limits still at 0%. Click again to close it.
  The box grows to show it at the same text size. The scan runs in a runspace of its own
  and keeps its place and sums in models.json, so after the first (about 3 minutes for 589
  MB of Claude Code logs) it reads only what is new, in a second or two.

  Use:
    UsageWidget.ps1              show the widget (one copy at a time)
    UsageWidget.ps1 -Install     add Start menu and sign-in shortcuts, then start it
    UsageWidget.ps1 -Uninstall   remove both shortcuts (the data folder is kept)
    UsageWidget.ps1 -Once        print one reading as text and exit
    UsageWidget.ps1 -Summary     read once, then print the summary as text and exit
    UsageWidget.ps1 -Snapshot x.png   draw the widget, every provider open (x.open.png),
                                 the hover card (x.card.png) and the summary
                                 (x.summary.png) to PNGs and exit
  Start it from the Start menu (Usage Widget), or pin that to the taskbar or Start.
  Pressing it while the widget runs brings the widget back on screen and reads again.
  Right-click the widget for Refresh, Summary, Compact view, Reset size, Hide to taskbar,
  Start at sign-in, Check for update, Exit.
  Drag to move; double-click toggles compact view. Each bar has one line of text, never
  wrapped. Drag any edge or corner to resize: the text grows or shrinks to the largest
  size that fits the box and the bars stretch to its width. Ctrl + mouse wheel grows or
  shrinks the whole box. The size is kept.

  Data: %LOCALAPPDATA%\UsageWidget (state.json, history.json, tracking.json, models.json,
  widget.log).
  Run from inside a packaged app (the Claude desktop app's terminal), Windows gives the
  widget that app's private copy of AppData instead: start it from the Start menu.
  Each copy shows only the accounts signed in on its own PC.

  Updates (7 Dec 2026): source, releases and the installer are at
  https://github.com/B2CPROS/usage-widget. Once a day the widget reads version.txt from
  the latest release (a few bytes from github.com; nothing about the PC or its accounts is
  sent). When it is newer than $script:Version, a download icon appears in the header and
  the right-click menu offers Update to vX. Updating runs install.ps1, kept beside the
  widget, which downloads and checks the new copy before it closes this one, so a failed
  download leaves the widget as it was. Nothing updates without that click. USAGE_WIDGET_FROM, if set, is
  read in place of the release's address (a test against a local server).
  Plain ASCII on purpose: Windows PowerShell 5.1 reads a script without a BOM as ANSI.
#>
[CmdletBinding()]
param(
  [switch]$Once,
  [switch]$Install,
  [switch]$Uninstall,
  [switch]$Summary,
  [string]$Snapshot
)

$ErrorActionPreference = 'Stop'
# The release this copy is. A release's tag must match it (the release workflow checks).
$script:Version = '1.0.6'
$script:UpdateFrom = 'https://github.com/B2CPROS/usage-widget/releases/latest/download'
if ($env:USAGE_WIDGET_FROM) { $script:UpdateFrom = $env:USAGE_WIDGET_FROM.TrimEnd('/') }
$script:Self = $PSCommandPath
$script:DataDir = Join-Path $env:LOCALAPPDATA 'UsageWidget'
$script:StatePath = Join-Path $script:DataDir 'state.json'
$script:HistPath = Join-Path $script:DataDir 'history.json'
$script:LogPath = Join-Path $script:DataDir 'widget.log'
$script:TrackPath = Join-Path $script:DataDir 'tracking.json'
$script:AppId = 'B2CPros.UsageWidget'
$script:PinnedLnk = Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\Usage Widget.lnk'
$script:PollMinutes = 5
$script:MutexName = 'Local\UsageWidget-ClaudeCodex'
$script:Dot = ' ' + [char]0x00B7 + ' '
$script:StartupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Usage Widget.lnk'
$script:MenuLnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'Usage Widget.lnk'
New-Item -ItemType Directory -Force -Path $script:DataDir | Out-Null

#region The read (runs in a background runspace, so it is self-contained)
$script:FetchScript = {
  # Only (13 Dec 2026): the tools to read this time. None named reads all four, one after
  # another (-Summary, -Once, -Snapshot); the widget itself reads Claude and Codex in one
  # runspace, Antigravity in a second and Grok in a third (Start-Fetch).
  param([string[]]$Only)
  $ErrorActionPreference = 'Stop'
  function Test-Want([string]$N) { -not $Only -or $Only -contains $N }
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $ua = 'usage-widget/1.0'

  function ConvertTo-Epoch($v) {
    if ($null -eq $v -or "$v" -eq '') { return $null }
    if ($v -is [datetime]) { return ([DateTimeOffset]$v.ToUniversalTime()).ToUnixTimeSeconds() }
    if ($v -is [string]) { return [DateTimeOffset]::Parse($v, [Globalization.CultureInfo]::InvariantCulture).ToUnixTimeSeconds() }
    return [int64]$v
  }

  # A reason a person can act on. Never the exception text alone: it can carry a URL.
  function Get-Reason([string]$Tool, $Err) {
    $m = [string]$Err.Exception.Message
    # Short: the widget shows it on one line.
    if ($m -eq 'NOSIGNIN') { return "Not signed in to $Tool here" }
    if ($m -eq 'EXPIRED') { return "Sign-in expired: use $Tool once to renew" }
    if ($m -like 'AGY:*') { return $m.Substring(4) }
    if ($m -like 'GROK:*') {
      # Grok's own words can run to a paragraph, which widened the whole widget (13 Dec 2026).
      $t = $m.Substring(5)
      if ($t -match '(?i)not ready within') { return 'Grok Build''s service was slow to start: retrying' }
      if ($t.Length -gt 80) { $t = $t.Substring(0, 77).TrimEnd() + '...' }
      return $t
    }
    $code = $null
    try { $code = [int]$Err.Exception.Response.StatusCode } catch {}
    if ($code -eq 401 -or $code -eq 403) { return "Sign-in refused ($code): use $Tool once to renew" }
    if ($code -eq 429) { return 'Usage reads limited (429): retrying' }
    if ($code) { return "Usage server error ($code)" }
    return 'Usage server unreachable (offline?)'
  }

  $claude = @{ ok = $false; error = $null; plan = $null; windows = @(); extra = $null }
  try {
    if (-not (Test-Want 'claude')) { throw 'SKIP' }
    $path = Join-Path $env:USERPROFILE '.claude\.credentials.json'
    if (-not (Test-Path $path)) { throw 'NOSIGNIN' }
    $o = (Get-Content $path -Raw | ConvertFrom-Json).claudeAiOauth
    if (-not $o -or -not $o.accessToken) { throw 'NOSIGNIN' }
    if ($o.subscriptionType) { $claude.plan = (Get-Culture).TextInfo.ToTitleCase([string]$o.subscriptionType) }
    if ($o.expiresAt -and ([double]$o.expiresAt / 1000) -lt $now) { throw 'EXPIRED' }
    $hdr = @{ Authorization = 'Bearer ' + $o.accessToken; 'anthropic-beta' = 'oauth-2025-04-20' }
    $o = $null
    $r = Invoke-RestMethod -Uri 'https://api.anthropic.com/api/oauth/usage' -Headers $hdr -UserAgent $ua -TimeoutSec 20
    $hdr = $null
    $wins = New-Object System.Collections.ArrayList
    if ($r.five_hour) {
      [void]$wins.Add(@{ key = 'claude:session'; label = '5-hour'; pct = [double]$r.five_hour.utilization; resetsAt = (ConvertTo-Epoch $r.five_hour.resets_at); windowSec = 18000 })
    } else {
      # No 5-hour window is open: it starts with the next message.
      [void]$wins.Add(@{ key = 'claude:session'; label = '5-hour'; pct = 0.0; resetsAt = $null; windowSec = 18000; idle = $true })
    }
    if ($r.seven_day) {
      [void]$wins.Add(@{ key = 'claude:weekly'; label = 'Weekly'; pct = [double]$r.seven_day.utilization; resetsAt = (ConvertTo-Epoch $r.seven_day.resets_at); windowSec = 604800 })
    }
    foreach ($l in @($r.limits)) {
      if ($l -and $l.kind -eq 'weekly_scoped') {
        $n = $null
        try { $n = [string]$l.scope.model.display_name } catch {}
        if (-not $n) { $n = 'model' }
        [void]$wins.Add(@{ key = "claude:weekly:$n"; label = "Weekly $([char]0x00B7) $n"; pct = [double]$l.percent; resetsAt = (ConvertTo-Epoch $l.resets_at); windowSec = 604800; scoped = $true })
      }
    }
    $claude.windows = @($wins)
    $x = $r.extra_usage
    if ($x -and $x.is_enabled -and $null -ne $x.used_credits) {
      $dp = 2
      if ($null -ne $x.decimal_places) { $dp = [int]$x.decimal_places }
      $claude.extra = @{ amount = [double]$x.used_credits / [math]::Pow(10, $dp); currency = [string]$x.currency }
    }
    $claude.ok = $true
  } catch { $claude.error = Get-Reason 'Claude Code' $_ }

  $codex = @{ ok = $false; error = $null; plan = $null; windows = @(); limitReached = $false }
  try {
    if (-not (Test-Want 'codex')) { throw 'SKIP' }
    $path = Join-Path $env:USERPROFILE '.codex\auth.json'
    if (-not (Test-Path $path)) { throw 'NOSIGNIN' }
    $t = (Get-Content $path -Raw | ConvertFrom-Json).tokens
    if (-not $t -or -not $t.access_token) { throw 'NOSIGNIN' }
    $hdr = @{ Authorization = 'Bearer ' + $t.access_token }
    if ($t.account_id) { $hdr['chatgpt-account-id'] = [string]$t.account_id }
    $t = $null
    $r = Invoke-RestMethod -Uri 'https://chatgpt.com/backend-api/wham/usage' -Headers $hdr -UserAgent $ua -TimeoutSec 20
    $hdr = $null
    # prolite is what the usage read calls the plan the billing page names ChatGPT Pro 100.
    $names = @{ prolite = 'Pro 100'; pro = 'Pro'; plus = 'Plus'; team = 'Team'; business = 'Business'; enterprise = 'Enterprise'; edu = 'Edu'; free = 'Free' }
    if ($r.plan_type) {
      $codex.plan = $names[[string]$r.plan_type]
      if (-not $codex.plan) { $codex.plan = [string]$r.plan_type }
    }
    $wins = New-Object System.Collections.ArrayList
    foreach ($which in 'primary_window', 'secondary_window') {
      $w = $r.rate_limit.$which
      if (-not $w) { continue }
      $len = [int64]$w.limit_window_seconds
      if ($len -eq 18000) { $label = '5-hour' }
      elseif ($len -eq 604800) { $label = 'Weekly' }
      elseif ($len -ge 86400) { $label = ('{0:0.#}-day' -f ($len / 86400)) }
      else { $label = ('{0:0.#}-hour' -f ($len / 3600)) }
      if ($w.reset_at) { $reset = [int64]$w.reset_at } else { $reset = $now + [int64]$w.reset_after_seconds }
      [void]$wins.Add(@{ key = "codex:$len"; label = $label; pct = [double]$w.used_percent; resetsAt = $reset; windowSec = $len })
    }
    $codex.windows = @($wins)
    $codex.limitReached = [bool]$r.rate_limit.limit_reached
    $codex.ok = $true
  } catch { $codex.error = Get-Reason 'Codex' $_ }

  # Gemini (7 Dec 2026): run as a process with a time limit, since Windows PowerShell 5.1
  # turns a native command's stderr into errors under Stop. agy reports what is left of
  # each allowance; the widget shows what is used, like the other two. The Claude and GPT
  # models Antigravity also offers (Claude Opus 5.5 and Sonnet 5.5 on 11 Dec 2026) draw on an
  # allowance of their own within the AI Pro plan, apart from Gemini's and from the Claude
  # plan above: named "Claude/GPT in Antigravity" so it is not read as the Claude plan (Gord,
  # 11 Dec 2026: "why is claude listed under gemini"). Each group is its own pool (Set-Held).
  $gemini = @{ ok = $false; error = $null; plan = 'AI Pro'; windows = @() }
  try {
    if (-not (Test-Want 'gemini')) { throw 'SKIP' }
    $agy = $null
    try { $agy = (Get-Command agy -ErrorAction Stop).Source } catch {}
    if (-not $agy) { $agy = Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe' }
    if (-not (Test-Path $agy)) { throw 'NOAGY' }
    $psi = New-Object System.Diagnostics.ProcessStartInfo($agy, 'usage --json')
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
    # Without this, every read more than 15 minutes after agy's last update check starts its
    # background updater, detached, which runs `agy --version` in a console of its own: a
    # terminal window flashed on screen every 15 minutes (8 Dec 2026, seen as "PowerShell
    # flashes up"). Only the exact value true turns it off (1, TRUE and yes do not, agy
    # 1.5.26). agy still updates itself whenever it is used.
    $psi.EnvironmentVariables['AGY_CLI_DISABLE_AUTO_UPDATE'] = 'true'
    $pr = [System.Diagnostics.Process]::Start($psi)
    $null = $pr.StandardError.ReadToEndAsync()
    # Read as it comes, so the time limit holds (13 Dec 2026): a read to the end first waited
    # for agy however long it took. 90 seconds: agy took 62 that day, past the 30 it had.
    $outTask = $pr.StandardOutput.ReadToEndAsync()
    if (-not $pr.WaitForExit(90000)) { try { $pr.Kill() } catch {}; throw 'AGY:Antigravity usage read timed out' }
    $j = $outTask.Result | ConvertFrom-Json
    if ([string]$j.status -ne 'SUCCESS') {
      if ([string]$j.error -match 'auth') { throw 'AGY:Not signed in to Antigravity: run agy once' }
      throw 'AGY:Antigravity usage read failed'
    }
    $wins = New-Object System.Collections.ArrayList
    foreach ($g in @($j.command.data.groups)) {
      $third = [string]$g.name -notmatch 'Gemini'
      foreach ($b in @($g.buckets)) {
        $len = 604800; $lab = 'Weekly'
        if ([string]$b.window -eq '5h') { $len = 18000; $lab = '5-hour' }
        if ($third) { $lab = 'Claude/GPT in Antigravity ' + $lab.ToLower() }
        $reset = $null
        try { $reset = ConvertTo-Epoch $b.reset_time } catch {}
        $w = @{ key = 'gemini:' + [string]$b.id; label = $lab; pct = [math]::Round((1 - [double]$b.remaining_fraction) * 100, 1); resetsAt = $reset; windowSec = $len }
        if (-not $reset -or $reset -le 0) { $w.resetsAt = $null; $w.idle = $true }
        $w.pool = 'antigravity-gemini'
        if ($third) { $w.scoped = $true; $w.pool = 'antigravity-3p' }
        # agy's own word that a limit does not apply now: its 5-hour while the weekly is spent.
        if ($b.disabled) { $w.disabled = $true }
        [void]$wins.Add($w)
      }
    }
    $gemini.windows = @($wins | Sort-Object { [int][bool]$_.scoped }, { [int64]$_.windowSec })
    $gemini.ok = $true
  } catch {
    if ([string]$_.Exception.Message -eq 'NOAGY') { $gemini = $null } else { $gemini.error = Get-Reason 'Antigravity' $_ }
  }

  # Grok (8 Dec 2026): `grok usage --json`, Grok Build's own read of the plan's limit (2.0.15
  # on). It answers for every way Grok Build signs in (xAI, SuperGrok, a Cursor account), and
  # Grok renews its own sign-in, so the widget never opens Grok's auth.json. The first try (7
  # Dec) sent auth.json's token to cli-chat-proxy.grok.com/v1/billing, as Grok Build's open
  # source does, and the first real account it met, a Cursor sign-in, was refused (401). One
  # pool, weekly or monthly, shared by every Grok product. The read needs Grok's background
  # service: with no Grok open it starts one for about 8 seconds (node, hidden, gone after),
  # so then Grok is read every 30 minutes rather than every poll. The runspace is kept from
  # read to read, so it remembers the last one. No Grok Build on the PC, or one signed in
  # only with an API key or another model endpoint (no plan pool): no row.
  $grok = @{ ok = $false; error = $null; plan = $null; windows = @(); extra = $null }
  try {
    if (-not (Test-Want 'grok')) { throw 'SKIP' }
    $gh = $env:GROK_HOME
    if (-not $gh) { $gh = Join-Path $env:USERPROFILE '.grok' }
    $gx = Join-Path $gh 'bin\grok.exe'
    if (-not (Test-Path $gx)) { throw 'NOGROK' }
    $open = @(Get-Process -Name grok, gork, agent, agent-host, node -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($gh, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
    if (-not $open -and $global:UsageWidgetGrokAt -and ($now - $global:UsageWidgetGrokAt) -lt 1800) {
      $grok = @{ skip = $true }
    } else {
      $psi = New-Object System.Diagnostics.ProcessStartInfo($gx, 'usage --json')
      $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
      $psi.EnvironmentVariables['NO_COLOR'] = '1'
      # No update check from the widget's read, so no updater of Grok's can open a window
      # (agy's did: see the Gemini read). Grok updates itself whenever it is used.
      $psi.EnvironmentVariables['GROK_DISABLE_AUTOUPDATER'] = '1'
      # Grok waits 60 seconds for its background service and then gives up, too soon on a busy
      # PC (13 Dec 2026: "not ready within 60s"). 100, inside the 120 the widget waits below.
      $psi.EnvironmentVariables['GROK_AGENT_HOST_READY_TIMEOUT_SECS'] = '100'
      $pr = [System.Diagnostics.Process]::Start($psi)
      $errTask = $pr.StandardError.ReadToEndAsync()
      $outTask = $pr.StandardOutput.ReadToEndAsync()
      # 120 seconds (13 Dec 2026): Grok Build took 90 that day, past the 45 it had.
      if (-not $pr.WaitForExit(120000)) { try { $pr.Kill() } catch {}; throw 'GROK:Grok Build usage read timed out' }
      $global:UsageWidgetGrokAt = $now
      $err = [string]$errTask.Result
      $j = $null
      try { $j = $outTask.Result | ConvertFrom-Json } catch {}
      if (-not $j -or -not $j.status) {
        if ($err -match '(?i)unrecognized|unexpected argument|subcommand') { throw 'GROK:Update Grok Build to show its usage (grok update)' }
        if ($err -match '(?i)sign.?in|log.?in|auth') { throw 'GROK:Not signed in to Grok Build: run grok once' }
        $first = @($err -split "`r?`n" | Where-Object { $_.Trim() -and $_ -notmatch 'still waiting' })
        if ($first.Count) { throw ('GROK:Grok Build: ' + $first[0].Trim()) }
        throw 'GROK:Grok Build gave no usage figures'
      }
      $st = [string]$j.status
      if ($st -match '(?i)api.?key|endpoint') { throw 'NOGROK' }
      if ($st -match '(?i)team') { throw 'GROK:Your team manages this plan''s limits' }
      if ($st -ne 'ok') { throw 'GROK:Grok has no usage figures for this plan' }
      $plan = [string]$j.plan
      if ($plan -eq 'Super') { $plan = 'SuperGrok' }
      $grok.plan = $plan
      $reset = $null
      try { $reset = ConvertTo-Epoch $j.resetsAt } catch {}
      if ([string]$j.period -match '(?i)month') { $len = 2592000; $lab = 'Monthly'; $wk = 'grok:monthly' } else { $len = 604800; $lab = 'Weekly'; $wk = 'grok:weekly' }
      $w = @{ key = $wk; label = $lab; pct = [math]::Round([double]$j.usedPercent, 1); resetsAt = $reset; windowSec = $len }
      if (-not $reset) { $w.idle = $true }
      $grok.windows = @($w)
      # Pay as you go past the plan, in US cents, while it is turned on.
      $pg = $j.payAsYouGo
      if ($pg -and [string]$pg.mode -notmatch '(?i)disabled|off|none' -and $null -ne $pg.usedCents) { $grok.extra = @{ amount = [double]$pg.usedCents / 100; currency = 'USD' } }
      $grok.ok = $true
    }
  } catch {
    if ([string]$_.Exception.Message -eq 'NOGROK') { $grok = $null } else { $grok.error = Get-Reason 'Grok Build' $_ }
  }

  # Only the tools asked for: Merge-Reading leaves the others as they were.
  $res = @{ at = $now }
  foreach ($n in 'claude', 'codex', 'gemini', 'grok') { if (Test-Want $n) { $res[$n] = Get-Variable -Name $n -ValueOnly } }
  $res
}
#endregion

#region Usage by model (7 Dec 2026): each tool's own logs on this PC, in its own runspace
# What the plan reads above cannot give: tokens by model. Claude Code writes every reply's
# usage beside its model in .claude\projects (sessions and their subagents), Codex every
# response's in .codex\sessions, and a wrapper of ours (codex-run.ps1), where it is used,
# one line a `codex exec` call in .codex\b2c-usage.log (its runs are --ephemeral, so they
# leave no session file); Antigravity writes every step's in .gemini\antigravity-cli\brain.
# Counted as new input plus output, cache reads left out. Only what this PC ran.
# Each file is read on from where the last scan stopped (models.json keeps the place and
# each file's sums), so after the first scan (589 MB of Claude logs on 7 Dec 2026) a scan
# reads only what is new. Lines are matched, not parsed as JSON: Windows PowerShell 5.1
# parses JSON far too slowly for that much. A key is matched with its quotes unescaped,
# which only the line's own structure has: the same words inside a message are escaped.
$script:ModelScan = {
  param([string]$DataDir)
  $ErrorActionPreference = 'Stop'
  $t0 = [DateTime]::UtcNow
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $ord = [StringComparison]::Ordinal
  $keepDays = 60
  $since = (Get-Date).Date.AddDays(-$keepDays)
  $cutKey = $since.ToString('yyyy-MM-dd', $inv)
  $cachePath = Join-Path $DataDir 'models.json'

  function ConvertTo-Map($o) {
    $h = @{}
    if ($null -eq $o) { return $h }
    if ($o -is [hashtable]) { foreach ($k in $o.Keys) { $h[$k] = $o[$k] }; return $h }
    foreach ($p in $o.PSObject.Properties) { $h[$p.Name] = $p.Value }
    $h
  }
  function Get-Num([string]$S, [string]$Name) {
    $m = [regex]::Match($S, '"' + $Name + '":(\d+)')
    if ($m.Success) { return [int64]$m.Groups[1].Value }
    [int64]0
  }
  function Get-Str([string]$S, [string]$Name) {
    $m = [regex]::Match($S, '"' + $Name + '":"([^"\\]*)"')
    if ($m.Success) { return $m.Groups[1].Value }
    ''
  }
  function Get-When([string]$Ts) {
    if (-not $Ts) { return $null }
    try { return [DateTimeOffset]::Parse($Ts, $inv) } catch { return $null }
  }
  # A line dated before its file was made was copied there (a forked or resumed session);
  # the file it came from counted it.
  function Test-Copied($F, $When) { $When.ToUnixTimeSeconds() -lt ([int64]$F.born - 120) }
  # Sums by the hour, in UTC (12 Dec 2026), so a limit's window can be cut where it began:
  # by the day, the 7.1M Codex used on 11 Dec before its 10:01 PM reset could not be told
  # from what came after. Days are made from the hours for the totals.
  function Get-Key($When, [string]$Model) { $When.UtcDateTime.ToString('yyyy-MM-ddTHH', $inv) + '|' + $Model }
  function Add-To($F, [string]$Key, [int64]$N) { $F.sums[$Key] = [int64]$F.sums[$Key] + $N }

  # Claude Code writes a reply over several lines, one a content block, each with the
  # reply's usage as it stood: counted once, at its last line's figures.
  function Use-Claude($F, [string]$L) {
    if ($L.IndexOf('"type":"assistant"', $ord) -lt 0) { return }
    $model = Get-Str $L 'model'
    if (-not $model -or $model.StartsWith('<')) { return }
    $when = Get-When (Get-Str $L 'timestamp')
    if (-not $when -or (Test-Copied $F $when)) { return }
    $u = $L.IndexOf('"usage":{', $ord)
    $seg = $L.Substring($u, [math]::Min(700, $L.Length - $u))
    $n = (Get-Num $seg 'input_tokens') + (Get-Num $seg 'cache_creation_input_tokens') + (Get-Num $seg 'output_tokens')
    $key = Get-Key $when $model
    $id = [regex]::Match($L, '"id":"(msg_[^"\\]+)"').Groups[1].Value
    if ($id -and [string]$F.last.id -eq $id) { Add-To $F ([string]$F.last.key) (0 - [int64]$F.last.n) }
    Add-To $F $key $n
    $F.last = @{ id = $id; key = $key; n = $n }
  }
  # Codex: one usage record a response, which names the model that answered (since Codex
  # 0.177; else the model of the turn's context line before it). Its input counts the
  # cached part too, so that is taken off.
  function Use-Codex($F, [string]$L) {
    if ($L.IndexOf('"type":"turn_context"', $ord) -ge 0) { $m = Get-Str $L 'model'; if ($m) { $F.model = $m }; return }
    $when = Get-When (Get-Str $L 'timestamp')
    if (-not $when -or (Test-Copied $F $when)) { return }
    $u = $L.IndexOf('"usage":{', $ord)
    if ($u -lt 0) { return }
    $seg = $L.Substring($u, [math]::Min(400, $L.Length - $u))
    $n = (Get-Num $seg 'input_tokens') - (Get-Num $seg 'cached_input_tokens') + (Get-Num $seg 'output_tokens')
    $model = Get-Str $L.Substring(0, $u) 'model'
    if (-not $model) { $model = [string]$F.model }
    if (-not $model) { $model = 'Codex' }
    Add-To $F (Get-Key $when $model) ([math]::Max(0, $n))
  }
  # Antigravity: one line a step, its input already without the cache reads.
  function Use-Gemini($F, [string]$L) {
    $model = Get-Str $L 'model'
    if (-not $model) { return }
    $when = Get-When (Get-Str $L 'created_at')
    if (-not $when -or (Test-Copied $F $when)) { return }
    Add-To $F (Get-Key $when $model) ((Get-Num $L 'input_tokens') + (Get-Num $L 'output_tokens'))
  }

  # The file's new whole lines, from where the last scan stopped, 4 MB at a time. A line
  # still being written (no newline yet) waits for the next scan. A file that shrank was
  # rewritten: it is read again from the start, its sums with it.
  function Read-New($F, [string]$Path) {
    $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try {
      if ($fs.Length -lt [int64]$F.off) { $F.off = [int64]0; $F.sums = @{}; $F.last = @{}; $F.model = '' }
      if ($fs.Length -eq [int64]$F.off) { return }
      [void]$fs.Seek([int64]$F.off, [IO.SeekOrigin]::Begin)
      $buf = New-Object byte[] 4194304
      $carry = New-Object IO.MemoryStream
      $pos = [int64]$F.off
      while (($n = $fs.Read($buf, 0, $buf.Length)) -gt 0) {
        $nl = [Array]::LastIndexOf($buf, [byte]10, $n - 1)
        if ($nl -lt 0) { $carry.Write($buf, 0, $n); continue }
        $carry.Write($buf, 0, $nl + 1)
        $count = [int]$carry.Length
        $text = [Text.Encoding]::UTF8.GetString($carry.GetBuffer(), 0, $count)
        $pos += $count
        $carry.SetLength(0)
        if ($nl + 1 -lt $n) { $carry.Write($buf, $nl + 1, $n - $nl - 1) }
        foreach ($line in $text.Split([char]10)) {
          if ($line.Length -lt 40) { continue }
          if ($F.p -eq 'claude') { if ($line.IndexOf('"usage":{', $ord) -ge 0) { Use-Claude $F $line } }
          elseif ($F.p -eq 'codex') { if ($line.IndexOf('"type":"token_usage_record"', $ord) -ge 0 -or $line.IndexOf('"type":"turn_context"', $ord) -ge 0) { Use-Codex $F $line } }
          elseif ($line.IndexOf('"input_tokens":', $ord) -ge 0) { Use-Gemini $F $line }
        }
      }
      $F.off = $pos
    } finally { $fs.Dispose() }
  }

  # codex-run.ps1's log, where there is one, read whole each time (one short line a call). A
  # line from before 7 Dec 2026 names only its profile: its model is the profile's, in
  # .codex\<profile>.config.toml (or a [profiles.<name>] table of config.toml, where Codex
  # kept them before), else config.toml's own. That model is the profile's when a scan first
  # sees the line, kept in models.json from then on (11 Dec 2026): that evening all four
  # profiles moved to gpt-6.3-astra, and the next scan put a week of calls that ran on
  # gpt-6.2-sol and gpt-6.2-astra on the new model. A scan runs every few minutes, so the
  # profile it reads is still the one the call ran on. A call logged at over 50 million tokens is a
  # misread count, not a call: on 1 Dec 2026 the log took a ten-digit number from Codex's answer.
  # Since 11 Dec 2026 codex-run's calls are not --ephemeral and its line names the call's
  # session: such a line is skipped while that session's file is counted, or the call would
  # count twice (its file and its line gave the same totals: 16,729, 37,069 and 26,174 on the
  # first three). A line whose file is gone (archived, or past the 60 days) still counts.
  function Read-CodexLog($Frozen, $Sessions) {
    $log = Join-Path $env:USERPROFILE '.codex\b2c-usage.log'
    if (-not (Test-Path $log)) { return $null }
    $map = @{}; $def = ''; $sec = ''
    $cfg = Join-Path $env:USERPROFILE '.codex\config.toml'
    if (Test-Path $cfg) {
      foreach ($ln in (Get-Content $cfg)) {
        $t = $ln.Trim()
        if ($t -match '^\[(.+)\]$') { $sec = $Matches[1]; continue }
        if ($t -notmatch '^model\s*=\s*"([^"]+)"') { continue }
        $mv = $Matches[1]
        if (-not $sec) { $def = $mv } elseif ($sec -match '^profiles\."?([^"]+?)"?$') { $map[$Matches[1]] = $mv }
      }
    }
    foreach ($pf in @(Get-ChildItem (Join-Path $env:USERPROFILE '.codex') -File -Filter '*.config.toml' -ErrorAction SilentlyContinue)) {
      $pm = Select-String -Path $pf.FullName -Pattern '^\s*model\s*=\s*"([^"]+)"' | Select-Object -First 1
      if ($pm) { $map[$pf.Name -replace '\.config\.toml$', ''] = $pm.Matches[0].Groups[1].Value }
    }
    $F = @{ p = 'codex'; sums = @{}; frozen = @{} }
    foreach ($ln in (Get-Content $log)) {
      $c = $ln.Split([char]9)
      if ($c.Count -lt 6 -or $c[0].Length -lt 10) { continue }
      $day = $c[0].Substring(0, 10)
      if ($day -lt $cutKey) { continue }
      $lt = [DateTime]::MinValue
      if (-not [DateTime]::TryParseExact($c[0].Trim(), 'yyyy-MM-dd HH:mm', $inv, [Globalization.DateTimeStyles]::None, [ref]$lt)) { continue }
      $tm = [regex]::Match($ln, 'tokens ([\d,]+)')
      if (-not $tm.Success) { continue }
      $n = [int64]($tm.Groups[1].Value -replace ',', '')
      if ($n -gt 50000000) { continue }
      $sm = [regex]::Match($ln, '\tsession ([0-9A-Fa-f-]{36})')
      if ($sm.Success -and $Sessions -and $Sessions[$sm.Groups[1].Value.ToLower()]) { continue }
      $who = $c[1].Trim()
      $sp = $who.IndexOf(' ')
      if ($sp -gt 0) { $model = $who.Substring($sp + 1) -replace '@.*$', '' }
      else {
        $lk = $c[0] + '|' + $who + '|' + $c[3].Trim()
        $model = [string]$Frozen[$lk]
        if (-not $model) { $model = $map[$who]; if (-not $model) { $model = $def }; if (-not $model) { $model = $who } }
        $F.frozen[$lk] = $model
      }
      Add-To $F ($lt.ToUniversalTime().ToString('yyyy-MM-ddTHH', $inv) + '|' + $model) $n
    }
    $F
  }

  $files = @{}
  $old = $null
  if (Test-Path $cachePath) {
    try { $old = Get-Content $cachePath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
    if ($old -and $old.v -eq 2 -and $old.files) {
      foreach ($p in $old.files.PSObject.Properties) {
        $f = ConvertTo-Map $p.Value
        $f.sums = ConvertTo-Map $f.sums
        $f.last = ConvertTo-Map $f.last
        $files[$p.Name] = $f
      }
    }
  }

  $frozen = @{}
  if ($old -and $old.logModels) { $frozen = ConvertTo-Map $old.logModels }

  $roots = @(
    @{ p = 'claude'; dir = (Join-Path $env:USERPROFILE '.claude\projects'); filter = '*.jsonl' },
    @{ p = 'codex'; dir = (Join-Path $env:USERPROFILE '.codex\sessions'); filter = '*.jsonl' },
    @{ p = 'gemini'; dir = (Join-Path $env:USERPROFILE '.gemini\antigravity-cli\brain'); filter = 'transcript_full.jsonl' }
  )
  $seen = @{}
  $bad = 0
  foreach ($r in $roots) {
    if (-not (Test-Path $r.dir)) { continue }
    foreach ($fi in @(Get-ChildItem $r.dir -Recurse -File -Filter $r.filter -ErrorAction SilentlyContinue)) {
      if ($fi.LastWriteTime -lt $since) { continue }
      $path = $fi.FullName
      $seen[$path] = $true
      $F = $files[$path]
      if (-not $F) {
        $F = @{ p = $r.p; off = [int64]0; born = ([DateTimeOffset]$fi.CreationTimeUtc).ToUnixTimeSeconds(); model = ''; last = @{}; sums = @{} }
        $files[$path] = $F
      }
      if ($fi.Length -eq [int64]$F.off) { continue }
      try { Read-New $F $path } catch { $bad++ }
    }
  }

  # Totals by provider, day and model; sums older than the 60 days, and files gone with
  # nothing left in them, are dropped.
  $totals = @{ claude = @{}; codex = @{}; gemini = @{} }
  # The hours too, for the last 32 days: where a weekly or monthly window began.
  $hours = @{ claude = @{}; codex = @{}; gemini = @{} }
  $hourCut = [DateTime]::UtcNow.AddDays(-32).ToString('yyyy-MM-ddTHH', $inv)
  $dayOf = @{}
  $utc = [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal
  $keep = @{}
  $logF = $null
  # The Codex sessions counted this scan, by the id that ends each file's name.
  $sessions = @{}
  foreach ($path in $seen.Keys) {
    $im = [regex]::Match($path, '([0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12})\.jsonl$')
    if ($im.Success -and $files[$path].p -eq 'codex') { $sessions[$im.Groups[1].Value.ToLower()] = $true }
  }
  try { $logF = Read-CodexLog $frozen $sessions } catch { $bad++ }
  $all = @($files.GetEnumerator() | ForEach-Object { @{ path = $_.Key; f = $_.Value } })
  if ($logF) { $all += @{ path = ''; f = $logF } }
  foreach ($e in $all) {
    $F = $e.f
    foreach ($k in @($F.sums.Keys)) { if ($k.Substring(0, 10) -lt $cutKey -or [int64]$F.sums[$k] -le 0) { $F.sums.Remove($k) } }
    if ($e.path) {
      if (-not $seen[$e.path] -and $F.sums.Count -eq 0) { continue }
      $keep[$e.path] = $F
    }
    foreach ($k in $F.sums.Keys) {
      $i = $k.IndexOf('|')
      $hk = $k.Substring(0, $i)
      $m = $k.Substring($i + 1)
      $v = [int64]$F.sums[$k]
      $day = $dayOf[$hk]
      if (-not $day) { $day = [DateTime]::ParseExact($hk, 'yyyy-MM-ddTHH', $inv, $utc).ToLocalTime().ToString('yyyy-MM-dd', $inv); $dayOf[$hk] = $day }
      $pt = $totals[[string]$F.p]
      if (-not $pt.ContainsKey($day)) { $pt[$day] = @{} }
      $pt[$day][$m] = [int64]$pt[$day][$m] + $v
      if ($hk -ge $hourCut) {
        $ph = $hours[[string]$F.p]
        if (-not $ph.ContainsKey($hk)) { $ph[$hk] = @{} }
        $ph[$hk][$m] = [int64]$ph[$hk][$m] + $v
      }
    }
  }
  $at = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $secs = [math]::Round(([DateTime]::UtcNow - $t0).TotalSeconds, 1)
  $out = @{ v = 2; at = $at; secs = $secs; bad = $bad; totals = $totals; hours = $hours; files = $keep }
  # A failed log read keeps the models already fixed, rather than losing them.
  if ($logF) { $out.logModels = $logF.frozen } elseif ($frozen.Count) { $out.logModels = $frozen }
  $tmp = "$cachePath.tmp"
  Set-Content -Path $tmp -Value (ConvertTo-Json -InputObject $out -Depth 6 -Compress) -Encoding UTF8
  Move-Item -Path $tmp -Destination $cachePath -Force
  @{ at = $at; secs = $secs; bad = $bad; files = $keep.Count }
}
#endregion

#region Files, history and pace
function Write-Log([string]$Msg) {
  try {
    if ((Test-Path $script:LogPath) -and (Get-Item $script:LogPath).Length -gt 1MB) { Move-Item $script:LogPath "$($script:LogPath).1" -Force }
    Add-Content -Path $script:LogPath -Value ('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Msg) -Encoding UTF8
  } catch {}
}

function Read-JsonFile([string]$Path) {
  if (-not (Test-Path $Path)) { return $null }
  try { return (Get-Content $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
  catch { Write-Log ('could not read {0}: {1}' -f $Path, $_.Exception.Message); return $null }
}

# Written beside the file and moved over it, so a crash never leaves half a file.
function Write-JsonFile([string]$Path, $Obj) {
  $tmp = "$Path.tmp"
  Set-Content -Path $tmp -Value (ConvertTo-Json -InputObject $Obj -Depth 6 -Compress) -Encoding UTF8
  Move-Item -Path $tmp -Destination $Path -Force
}

# open: the providers whose model detail is shown, comma separated (7 Dec 2026).
# latest, checkedAt: the newest release's version and when it was last read (7 Dec 2026).
$script:State = @{ left = $null; top = $null; width = $null; height = $null; compact = $false; open = ''; modelSpan = ''; claude = $null; codex = $null; gemini = $null; grok = $null; latest = ''; checkedAt = 0 }
$saved = Read-JsonFile $script:StatePath
if ($saved) { foreach ($k in @($script:State.Keys)) { if ($saved.PSObject.Properties[$k]) { $script:State[$k] = $saved.$k } } }

$script:Hist = @{}
$savedHist = Read-JsonFile $script:HistPath
if ($savedHist) { foreach ($prop in $savedHist.PSObject.Properties) { $script:Hist[$prop.Name] = New-Object System.Collections.ArrayList (, @($prop.Value)) } }

function Save-State {
  if ($script:Win -and $script:Win.IsLoaded) { $script:State.left = $script:Win.Left; $script:State.top = $script:Win.Top }
  try { Write-JsonFile $script:StatePath $script:State } catch { Write-Log ('could not save state: {0}' -f $_.Exception.Message) }
}

function Save-History {
  try { Write-JsonFile $script:HistPath $script:Hist } catch { Write-Log ('could not save history: {0}' -f $_.Exception.Message) }
}

# One sample a reading; kept for the window's length plus a day, at most 3000 a window.
function Add-Sample([string]$Key, [int64]$At, [double]$Pct, [int64]$ResetsAt, [int64]$WindowSec) {
  $list = $script:Hist[$Key]
  if (-not $list) { $list = New-Object System.Collections.ArrayList }
  [void]$list.Add(@{ t = $At; p = $Pct; r = $ResetsAt })
  $cut = $At - $WindowSec - 86400
  # A plain loop: a pipeline over the 500 or so readings a week keeps took 30 ms a window.
  $keep = New-Object System.Collections.ArrayList
  foreach ($s in $list) { if ([int64]$s.t -ge $cut) { [void]$keep.Add($s) } }
  if ($keep.Count -gt 3000) { $keep.RemoveRange(0, $keep.Count - 3000) }
  $script:Hist[$Key] = $keep
}

# A window is held while a longer limit it sits inside is spent: nothing of it can be used
# then, whatever it reads, and it is back when that limit resets (Gord, 11 Dec 2026: "if i
# have 0 % remaining on my weekly do i really still have a 100% left on the 5hr"; agy itself
# said the 5-hour limit "does not currently apply"). A window holds another of its provider
# when it is at 100%, at least as long, in the same pool, and covers it: a provider-wide
# window covers its per-model ones (Claude's weekly covers Weekly . Fable), a per-model one
# covers only its own pool's (Antigravity's Claude/GPT weekly its 5-hour), never the
# provider's other windows.
function Set-Held($Windows) {
  $ws = @($Windows)
  foreach ($v in $ws) {
    $v.heldBy = $null; $v.heldUntil = $null
    if ([double]$v.pct -ge 100) { continue }
    $by = $null
    foreach ($w in $ws) {
      if ([object]::ReferenceEquals($w, $v) -or [double]$w.pct -lt 100 -or -not $w.resetsAt) { continue }
      if ([int64]$v.windowSec -gt [int64]$w.windowSec -or [string]$v.pool -ne [string]$w.pool) { continue }
      if ($w.scoped -and -not ($v.scoped -and [string]$w.pool)) { continue }
      if (-not $by -or [int64]$w.resetsAt -gt [int64]$by.resetsAt) { $by = $w }
    }
    if (-not $by -and $v.disabled) {
      foreach ($w in $ws) {
        if ([object]::ReferenceEquals($w, $v) -or -not $w.resetsAt -or [string]$v.pool -ne [string]$w.pool) { continue }
        if ([int64]$w.windowSec -gt [int64]$v.windowSec -and (-not $by -or [int64]$w.windowSec -gt [int64]$by.windowSec)) { $by = $w }
      }
    }
    if ($by) { $v.heldBy = [string]$by.label; $v.heldUntil = [int64]$by.resetsAt }
  }
}

# What is left of a window in words, for the summaries: all of it when not started, none
# while it is held.
function Get-LeftText($W, $I, [switch]$Long) {
  if ($I.held) { return '0% left (' + $I.paceShort + ')' }
  $ul = Get-UsedLeft $(if ($W.idle) { 0 } else { $I.pct })
  if ($Long) { return ('{0}% left, {1}% used' -f $ul.left, $ul.used) }
  '{0}% left' -f $ul.left
}

function Merge-Reading($Res) {
  $has = @($Res.Keys)
  foreach ($name in 'claude', 'codex', 'gemini', 'grok') {
    # A reading of some tools only (each of Start-Fetch's reads): the others stay as they were.
    if ($has -notcontains $name) { continue }
    $p = $Res.$name
    # Grok not read this time (no Grok open, read under 30 minutes ago): its row stays as it was.
    if ($p -and $p.skip) { continue }
    # Gemini only where Antigravity's CLI is installed, Grok only where Grok Build is signed
    # in: none there, no row.
    if (-not $p) { $script:State[$name] = $null; continue }
    if ($p.ok) {
      Set-Held $p.windows
      $script:State[$name] = @{ at = $Res.at; plan = $p.plan; windows = @($p.windows); extra = $p.extra; limitReached = $p.limitReached; error = $null }
      foreach ($w in @($p.windows)) {
        if ($w.resetsAt) {
          Add-Sample $w.key $Res.at $w.pct $w.resetsAt $w.windowSec
          Add-Tracked $w.key $w.label $name $Res.at $w.pct $w.resetsAt $w.windowSec
        }
      }
      if ($p.extra) { Add-TrackedExtra $name $Res.at ([double]$p.extra.amount) ([string]$p.extra.currency) }
    } else {
      # Keep the last good reading on screen, marked with why it is old.
      $prev = $script:State[$name]
      if ($prev) {
        $script:State[$name] = @{ at = $prev.at; plan = $prev.plan; windows = @($prev.windows); extra = $prev.extra; limitReached = $prev.limitReached; error = $p.error }
      } else {
        $script:State[$name] = @{ at = $null; plan = $p.plan; windows = @(); extra = $null; limitReached = $false; error = $p.error }
      }
      Write-Log ('{0}: {1}' -f $name, $p.error)
    }
  }
  # Tells Update-Taskbar the hover card has something new to show.
  $script:DataVersion++
  Save-State
  Save-History
  Save-Tracking
}

function Format-Left([double]$Sec) {
  if ($Sec -lt 0) { $Sec = 0 }
  $d = [math]::Floor($Sec / 86400)
  $h = [math]::Floor(($Sec % 86400) / 3600)
  $m = [math]::Floor(($Sec % 3600) / 60)
  if ($d -ge 1) { return ('{0}d {1}h' -f $d, $h) }
  if ($h -ge 1) { return ('{0}h {1:00}m' -f $h, $m) }
  return ('{0}m' -f $m)
}

# A reset or run-out time always reads as short day, date and time ("Wed Dec 9 5:08 PM"), so
# one row never says "Wed" while the next says "Dec 14" (8 Dec 2026). Format-When stays for
# the header and status times, where today's time alone is enough.
function Format-Due([int64]$Epoch) { [DateTimeOffset]::FromUnixTimeSeconds($Epoch).LocalDateTime.ToString('ddd MMM d h:mm tt') }

# What is left of a limit leads its row, the part used beside it (Gord, 11 Dec 2026: "the
# total usage/remaining is paramount"). Both come from one rounded figure, so they add to 100.
# A window not yet started (its idle flag) has all of it left, on its row and in the summary.
function Get-UsedLeft([double]$Pct) {
  $u = [int][math]::Round([math]::Min(100, [math]::Max(0, $Pct)), [MidpointRounding]::AwayFromZero)
  @{ used = $u; left = 100 - $u }
}

function Format-When([int64]$Epoch) {
  $t = [DateTimeOffset]::FromUnixTimeSeconds($Epoch).LocalDateTime
  $today = (Get-Date).Date
  $time = $t.ToString('h:mm tt')
  if ($t.Date -eq $today) { return $time }
  if ($t.Date -eq $today.AddDays(1)) { return "tomorrow $time" }
  if (($t.Date - $today).TotalDays -lt 7) { return $t.ToString('ddd ') + $time }
  return $t.ToString('MMM d ') + $time
}

# Burn rate. A 5-hour window: the change over the last hour of readings once they span
# 10 minutes, else the window's average once it is 10 minutes old. A weekly window: the
# change over the last day of readings (all of this window's, while it is younger than
# a day) once they span an hour, else the window's average once it is an hour old.
# Readings from an earlier window never count.
# On 29 Nov 2026 a weekly window waited a day before any pace, after a Claude week said
# "hits 100% Wed" three hours in. That hid the one number that mattered on 30 Nov: Codex
# weeks restarted at 4:22 AM and 4:48 PM and each ran from 0 to 100% in about 11 hours,
# so the widget showed "pace after day 1" until the limit was gone. A burn rate since
# the window began counts its idle time too, so it is shown from the first hour.
function Get-Pace([string]$Key, [double]$Pct, [int64]$ResetsAt, [int64]$WindowSec, [int64]$Now) {
  if ($ResetsAt -le $Now) { return $null }
  $short = $WindowSec -le 21600
  if ($short) { $lookback = 3600; $minSpan = 600; $minAvg = 600 } else { $lookback = 90000; $minSpan = 3600; $minAvg = 3600 }
  $rate = $null; $basis = $null
  $list = $script:Hist[$Key]
  if ($list) {
    # The earliest of this window's readings in the lookback. A plain loop (7 Dec 2026): the
    # Where-Object, Sort-Object pipeline it replaced took 6 ms a bar over a week's 500
    # readings, and a redraw asks for every bar's pace several times.
    $from = $Now - $lookback
    $old = $null
    foreach ($s in $list) {
      $t = [int64]$s.t
      if ($t -lt $from -or [math]::Abs([int64]$s.r - $ResetsAt) -gt 120) { continue }
      if ($null -eq $old -or $t -lt [int64]$old.t) { $old = $s }
    }
    if ($null -ne $old) {
      $span = $Now - [int64]$old.t
      if ($span -ge $minSpan) { $rate = ($Pct - [double]$old.p) / $span; $basis = 'last ' + (Format-Left $span) }
    }
  }
  $elapsed = $Now - ($ResetsAt - $WindowSec)
  if ($null -eq $rate -and $elapsed -ge $minAvg) { $rate = $Pct / $elapsed; $basis = 'avg' }
  if ($null -eq $rate) { return @{ rate = $null; elapsed = $elapsed; short = $short } }
  if ($rate -lt 0) { $rate = 0 }
  $proj = $Pct + $rate * ($ResetsAt - $Now)
  $hit = $null
  if ($rate -gt 0 -and $proj -ge 100 -and $Pct -lt 100) { $hit = [int64]($Now + (100 - $Pct) / $rate) }
  return @{ rate = $rate; basis = $basis; projected = $proj; hitAt = $hit; short = $short }
}

# Everything a row says, shared by the widget and -Once. One redraw asks for each row's
# figures three or four times (its bar, the taskbar, the hover card and its tooltip), so
# Update-View keeps them for its pass in RowMemo (7 Dec 2026).
$script:RowMemo = $null
function Get-RowInfo($W, [int64]$Now) {
  $memo = $script:RowMemo
  if ($null -eq $memo) { return (Measure-RowInfo $W $Now) }
  $mk = [string]$W.key + '|' + $Now + '|' + [string]$W.pct + '|' + [string]$W.resetsAt + '|' + [string]$W.idle + '|' + [string]$W.heldBy + '|' + [string]$W.heldUntil
  if ($memo.ContainsKey($mk)) { return $memo[$mk] }
  $info = Measure-RowInfo $W $Now
  $memo[$mk] = $info
  return $info
}

function Measure-RowInfo($W, [int64]$Now) {
  $pct = [double]$W.pct
  # reset and pace are the full sentences (tooltip, -Once); resetShort and paceShort are
  # the widget's one line a bar.
  $arrow = ' ' + [char]0x2192 + ' '
  # outShort: when it runs out, for the hover card ('' while it lasts to the reset).
  $info = @{ pct = $pct; level = 'ok'; projected = $null; reset = ''; pace = ''; resetShort = ''; paceShort = ''; outShort = ''; stale = $false }
  # Held (Set-Held): nothing left until the limit that holds it resets. Before the idle
  # check, since a held 5-hour reads as not started.
  if ($W.heldBy) {
    $hb = [string]$W.heldBy
    if ($hb -ceq 'Weekly' -or $hb -ceq 'Monthly') { $hb = $hb.ToLower() }
    $hu = [int64]$W.heldUntil
    $info.held = $true; $info.level = 'danger'
    $info.pace = 'Nothing left to use: the ' + $hb + ' limit is reached'
    $info.paceShort = $hb + ' limit reached'
    if ($hu -gt $Now) {
      $info.reset = 'Back when the ' + $hb + ' limit resets, ' + (Format-Due $hu) + $script:Dot + 'in ' + (Format-Left ($hu - $Now))
      $info.resetShort = 'back ' + (Format-Due $hu) + ' (' + (Format-Left ($hu - $Now)) + ')'
      $info.outShort = 'held, back ' + (Format-Due $hu)
    } else {
      $info.reset = 'The ' + $hb + ' limit reset at ' + (Format-Due $hu) + ': waiting for a new reading'
      $info.resetShort = $hb + ' reset, refreshing'
      $info.stale = $true
    }
    return $info
  }
  if ($W.idle -or -not $W.resetsAt) {
    $info.reset = 'Not started: begins with your next message'; $info.resetShort = 'starts with your next message'
    return $info
  }
  $r = [int64]$W.resetsAt
  if ($r -le $Now) {
    $info.reset = 'Reset at ' + (Format-Due $r) + ': waiting for a new reading'; $info.resetShort = 'reset ' + (Format-Due $r) + ', refreshing'
    $info.stale = $true
    return $info
  }
  $info.reset = 'Resets ' + (Format-Due $r) + $script:Dot + 'in ' + (Format-Left ($r - $Now))
  $info.resetShort = 'resets ' + (Format-Due $r) + ' (' + (Format-Left ($r - $Now)) + ')'
  if ($pct -ge 100) { $info.pace = 'Limit reached: back at the reset'; $info.paceShort = 'limit reached'; $info.outShort = 'limit reached, back ' + (Format-Due $r); $info.level = 'danger'; return $info }
  $p = Get-Pace $W.key $pct $r ([int64]$W.windowSec) $Now
  if ($null -eq $p.rate) {
    $wait = '10 minutes'; $waitShort = 'pace after 10 min'
    if (-not $p.short) { $wait = 'an hour'; $waitShort = 'pace after 1h' }
    $info.pace = ('So far {0:0}% in {1}; pace shows after {2}' -f $pct, (Format-Left ([math]::Max(0, $p.elapsed))), $wait)
    $info.paceShort = $waitShort
  } else {
    # Per hour when a weekly window burns a day's worth or more in a day: "8.1%/h" reads
    # better than "195%/day".
    if ($p.short -or $p.rate * 86400 -ge 100) { $rt = '{0:0.0}%/h' -f ($p.rate * 3600) } else { $rt = '{0:0.0}%/day' -f ($p.rate * 86400) }
    $info.projected = $p.projected
    if ($p.hitAt -and $p.hitAt -lt $r) {
      $info.pace = 'Pace ' + $rt + ' (' + $p.basis + '): runs out ' + (Format-Due $p.hitAt) + ', ' + (Format-Left ($r - $p.hitAt)) + ' early'
      $info.paceShort = $rt + $arrow + 'out ' + (Format-Due $p.hitAt)
      $info.outShort = 'out ' + (Format-Due $p.hitAt)
      $info.level = 'danger'
    } else {
      $info.pace = 'Pace ' + $rt + ' (' + $p.basis + '): about ' + ('{0:0}' -f [math]::Min(100, $p.projected)) + '% at reset'
      $info.paceShort = $rt + $arrow + ('~{0:0}% at reset' -f [math]::Min(100, $p.projected))
    }
  }
  if ($info.level -ne 'danger') {
    if ($pct -ge 90) { $info.level = 'danger' }
    elseif ($pct -ge 75 -or ($null -ne $info.projected -and $info.projected -ge 85)) { $info.level = 'warn' }
  }
  return $info
}
#endregion

#region Tracking and summaries
# history.json keeps a window's length and a day of readings, enough for the pace. This
# keeps the totals (4 Dec 2026), so the widget can say what each day and each week took:
#   days.<yyyy-MM-dd>.<key>   points of that window's limit used that local day, each
#                             reading's rise over the last one counted; a new window's
#                             first reading counts in full, being all new
#   days.<day>.extra:claude   extra usage spent that day, in its currency
#   wins                      one entry a window: key, label, provider, reset (r), length
#                             (w), first and last reading, peak percent, when it hit 100%
#   last.<key>                the last reading counted, so nothing is counted twice
#   since                     the first reading counted; days before it are not tracked
# A rise between the last reading before a reset and the reset itself is not seen.
# Grok has no 5-hour window, and a monthly plan no weekly one: those keys stay empty.
$script:WeekKey = @{ claude = 'claude:weekly'; codex = 'codex:604800'; gemini = 'gemini:gemini-weekly'; grok = 'grok:weekly' }
$script:FiveKey = @{ claude = 'claude:session'; codex = 'codex:18000'; gemini = 'gemini:gemini-5h'; grok = 'grok:5h' }
$script:Names = @{ claude = 'Claude'; codex = 'Codex'; gemini = 'Gemini'; grok = 'Grok' }
# The providers shown: Gemini and Grok only once a reading has them (Antigravity's CLI
# installed, Grok Build signed in).
function Get-Shown { @('claude', 'codex') + @(foreach ($n in 'gemini', 'grok') { if ($script:State[$n]) { $n } }) }
$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:Track = $null

function New-Tracking { @{ v = 1; since = $null; days = @{}; wins = (New-Object System.Collections.ArrayList); last = @{} } }

function ConvertTo-HashTable($Obj) {
  $h = @{}
  if ($Obj) { foreach ($p in $Obj.PSObject.Properties) { $h[$p.Name] = $p.Value } }
  $h
}

function Get-WindowLabel([int64]$Len) {
  if ($Len -eq 18000) { return '5-hour' }
  if ($Len -eq 604800) { return 'Weekly' }
  if ($Len -ge 86400) { return ('{0:0.#}-day' -f ($Len / 86400)) }
  return ('{0:0.#}-hour' -f ($Len / 3600))
}

# A key's provider, label and length, for readings that carry only the key (history.json).
function Get-KeyInfo([string]$Key) {
  $parts = $Key.Split(':')
  $info = @{ provider = $parts[0]; label = $Key; windowSec = 604800 }
  if ($Key -eq 'claude:session') { $info.label = '5-hour'; $info.windowSec = 18000 }
  elseif ($Key -eq 'claude:weekly') { $info.label = 'Weekly' }
  elseif ($Key -like 'claude:weekly:*') { $info.label = 'Weekly' + $script:Dot + $Key.Substring(14) }
  elseif ($parts[0] -eq 'codex' -and $parts.Count -ge 2) { $info.windowSec = [int64]$parts[1]; $info.label = Get-WindowLabel ([int64]$parts[1]) }
  $info
}

function Get-TrackDay([int64]$At) { [DateTimeOffset]::FromUnixTimeSeconds($At).LocalDateTime.ToString('yyyy-MM-dd', $script:Inv) }

function Format-At([int64]$Epoch) { [DateTimeOffset]::FromUnixTimeSeconds($Epoch).LocalDateTime.ToString('ddd MMM d h:mm tt') }

function Read-Tracking {
  if (-not (Test-Path $script:TrackPath)) { return $null }
  $j = Read-JsonFile $script:TrackPath
  if (-not $j) {
    # Unreadable: kept aside, never written over, and tracking starts again.
    $aside = '{0}.unreadable-{1:yyyyMMdd-HHmmss}' -f $script:TrackPath, (Get-Date)
    try { Move-Item $script:TrackPath $aside -Force; Write-Log ('tracking.json unreadable, kept as {0}' -f $aside) } catch {}
    return $null
  }
  $t = New-Tracking
  if ($j.since) { $t.since = [int64]$j.since }
  if ($j.days) { foreach ($d in $j.days.PSObject.Properties) { $h = @{}; foreach ($k in $d.Value.PSObject.Properties) { $h[$k.Name] = [double]$k.Value }; $t.days[$d.Name] = $h } }
  foreach ($w in @($j.wins)) { if ($w) { [void]$t.wins.Add((ConvertTo-HashTable $w)) } }
  if ($j.last) { foreach ($l in $j.last.PSObject.Properties) { $t.last[$l.Name] = ConvertTo-HashTable $l.Value } }
  $t
}

function Save-Tracking {
  if (-not $script:Track) { return }
  try {
    $cut = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 400 * 86400
    $cutDay = Get-TrackDay $cut
    foreach ($d in @($script:Track.days.Keys)) { if ($d -lt $cutDay) { $script:Track.days.Remove($d) } }
    if ($script:Track.wins.Count -and [int64]$script:Track.wins[0].last -lt $cut) {
      $keep = @($script:Track.wins | Where-Object { [int64]$_.last -ge $cut })
      $script:Track.wins = New-Object System.Collections.ArrayList (, $keep)
    }
    Write-JsonFile $script:TrackPath $script:Track
  } catch { Write-Log ('could not save tracking: {0}' -f $_.Exception.Message) }
}

function Add-Used([string]$Day, [string]$Key, [double]$Amount) {
  if ($Amount -le 0) { return }
  $d = $script:Track.days[$Day]
  if (-not $d) { $d = @{}; $script:Track.days[$Day] = $d }
  $v = 0.0
  if ($d.ContainsKey($Key)) { $v = [double]$d[$Key] }
  $d[$Key] = [math]::Round($v + $Amount, 3)
}

function Add-Tracked([string]$Key, [string]$Label, [string]$Provider, [int64]$At, [double]$Pct, [int64]$ResetsAt, [int64]$WindowSec) {
  $prev = $script:Track.last[$Key]
  if ($prev -and $At -le [int64]$prev.t) { return }
  $used = 0.0
  $keepPct = $Pct
  if ($prev) {
    if ([math]::Abs([int64]$prev.r - $ResetsAt) -le 120) {
      $used = $Pct - [double]$prev.p
      # A reading a point lower and back again is not a point used twice.
      $keepPct = [math]::Max($Pct, [double]$prev.p)
    }
    elseif ($ResetsAt -gt [int64]$prev.r) { $used = $Pct }
    else { return }
  }
  Add-Used (Get-TrackDay $At) $Key $used
  $script:Track.last[$Key] = @{ t = $At; p = $keepPct; r = $ResetsAt }
  if (-not $script:Track.since -or $At -lt [int64]$script:Track.since) { $script:Track.since = $At }
  $win = $null
  for ($i = $script:Track.wins.Count - 1; $i -ge 0; $i--) {
    $w = $script:Track.wins[$i]
    if ($w.key -eq $Key -and [math]::Abs([int64]$w.r - $ResetsAt) -le 120) { $win = $w; break }
  }
  if (-not $win) {
    $win = @{ key = $Key; label = $Label; provider = $Provider; r = $ResetsAt; w = $WindowSec; first = $At; last = $At; peak = $Pct; hit = $null }
    [void]$script:Track.wins.Add($win)
  }
  if ($At -gt [int64]$win.last) { $win.last = $At }
  if ($Pct -gt [double]$win.peak) { $win.peak = $Pct }
  if ($Pct -ge 100 -and -not $win.hit) { $win.hit = $At }
}

function Add-TrackedExtra([string]$Provider, [int64]$At, [double]$Amount, [string]$Currency) {
  $k = 'extra:' + $Provider
  $prev = $script:Track.last[$k]
  if ($prev -and $At -le [int64]$prev.t) { return }
  if ($prev -and [string]$prev.c -eq $Currency) {
    $d = $Amount - [double]$prev.a
    # Lower than last time: a new month's credits, all of it spent since.
    if ($d -lt 0) { $d = $Amount }
    Add-Used (Get-TrackDay $At) $k $d
  }
  $script:Track.last[$k] = @{ t = $At; a = $Amount; c = $Currency }
}

# The first run counts the readings history.json still holds (each window's length and a
# day), so the first days have totals at once.
function Initialize-Tracking {
  $script:Track = Read-Tracking
  if ($script:Track) { return }
  $script:Track = New-Tracking
  $all = New-Object System.Collections.ArrayList
  foreach ($k in @($script:Hist.Keys)) {
    foreach ($s in @($script:Hist[$k])) { if ($s) { [void]$all.Add([pscustomobject]@{ k = $k; t = [int64]$s.t; p = [double]$s.p; r = [int64]$s.r }) } }
  }
  foreach ($s in ($all | Sort-Object t)) {
    $i = Get-KeyInfo $s.k
    Add-Tracked $s.k $i.label $i.provider $s.t $s.p $s.r $i.windowSec
  }
  Save-Tracking
  Write-Log ('tracking started, {0} earlier readings counted' -f $all.Count)
}

function Get-Used([string]$Day, [string]$Key) {
  $d = $script:Track.days[$Day]
  if ($d -and $d.ContainsKey($Key)) { return [double]$d[$Key] }
  return 0.0
}

function Get-SinceDay { if ($script:Track -and $script:Track.since) { return (Get-TrackDay ([int64]$script:Track.since)) }; return $null }

# The last $Count local days, oldest first: weekly points by provider, 5-hour windows
# started, limits reached, extra usage. tracked: on or after the first reading; full: a
# whole day tracked (not the first day, not today).
function Get-Days([int]$Count) {
  $sinceDay = Get-SinceDay
  $fives = @{}; $hits = @{}
  foreach ($w in $script:Track.wins) {
    $p = [string]$w.provider
    if ($w.key -eq $script:FiveKey[$p]) {
      $sd = Get-TrackDay ([int64]$w.r - [int64]$w.w)
      if (-not $fives.ContainsKey($sd)) { $fives[$sd] = @{ claude = 0; codex = 0; gemini = 0; grok = 0 } }
      $fives[$sd][$p] = $fives[$sd][$p] + 1
    }
    if ($w.hit) {
      $hd = Get-TrackDay ([int64]$w.hit)
      if (-not $hits.ContainsKey($hd)) { $hits[$hd] = New-Object System.Collections.ArrayList }
      [void]$hits[$hd].Add($w)
    }
  }
  $today = (Get-Date).Date
  for ($i = $Count - 1; $i -ge 0; $i--) {
    $dt = $today.AddDays(-$i)
    $day = $dt.ToString('yyyy-MM-dd', $script:Inv)
    $f = $fives[$day]
    if (-not $f) { $f = @{ claude = 0; codex = 0; gemini = 0; grok = 0 } }
    $h = @()
    if ($hits.ContainsKey($day)) { $h = @($hits[$day]) }
    @{ day = $day; date = $dt; isToday = ($i -eq 0); tracked = [bool]($sinceDay -and $day -ge $sinceDay); full = [bool]($sinceDay -and $day -gt $sinceDay -and $i -gt 0)
      claude = (Get-Used $day $script:WeekKey.claude); codex = (Get-Used $day $script:WeekKey.codex); gemini = (Get-Used $day $script:WeekKey.gemini); grok = (Get-Used $day $script:WeekKey.grok); fives = $f; hits = $h; extra = (Get-Used $day 'extra:claude') }
  }
}

# Weekly points a whole day, over the whole days tracked in the last seven.
function Get-DailyAverage([string]$Provider) {
  $sinceDay = Get-SinceDay
  if (-not $sinceDay) { return $null }
  $sum = 0.0; $n = 0
  for ($i = 1; $i -le 7; $i++) {
    $day = (Get-Date).Date.AddDays(-$i).ToString('yyyy-MM-dd', $script:Inv)
    if ($day -gt $sinceDay) { $sum += Get-Used $day $script:WeekKey[$Provider]; $n++ }
  }
  if ($n -eq 0) { return $null }
  return @{ avg = $sum / $n; days = $n }
}

# Weekly windows that are over: reset, or replaced by a newer one (Codex weeks restarted
# early twice on 30 Nov 2026). Newest first.
function Get-PastWeeks([int64]$Now, [int]$Max = 8) {
  $weekly = @($script:Track.wins | Where-Object { [int64]$_.w -ge 604800 } | Sort-Object { [int64]$_.r })
  $out = New-Object System.Collections.ArrayList
  for ($i = 0; $i -lt $weekly.Count; $i++) {
    $w = $weekly[$i]
    $next = $null
    for ($j = $i + 1; $j -lt $weekly.Count; $j++) { if ($weekly[$j].key -eq $w.key) { $next = $weekly[$j]; break } }
    $end = $null
    if ([int64]$w.r -le $Now) { $end = [int64]$w.r }
    if ($next) {
      $ns = [int64]$next.r - [int64]$next.w
      if ($null -eq $end -or $ns -lt $end) { $end = [math]::Max([int64]$w.last, $ns) }
    }
    if ($null -eq $end -or [double]$w.peak -le 0) { continue }
    [void]$out.Add(@{ win = $w; end = [int64]$end; early = ($end -lt [int64]$w.r) })
  }
  @($out | Sort-Object { $_.end } -Descending | Select-Object -First $Max)
}

function Get-WeekLine($Past) {
  $w = $Past.win
  $s = '{0} {1} to {2}: peak {3:0}%' -f $script:Names[[string]$w.provider], $w.label, (Format-At $Past.end), [double]$w.peak
  if ($w.hit) { $s += ', ran out ' + (Format-At ([int64]$w.hit)) + ', ' + (Format-Left ($Past.end - [int64]$w.hit)) + ' early' }
  $notes = @()
  if ($Past.early) { $notes += 'reset early' }
  if ([int64]$w.first -gt ([int64]$w.r - [int64]$w.w) + 21600) { $notes += 'tracked from ' + (Format-At ([int64]$w.first)) }
  if ($notes.Count) { $s += ' (' + ($notes -join '; ') + ')' }
  $s
}

function Format-Points([double]$V) { if ($V -gt 0 -and $V -lt 0.5) { return '<1%' }; return ('{0:0}%' -f $V) }

# The day's lines, shared by the summary and its text copy.
function Get-DayLine($D) {
  if (-not $D.tracked) { return 'not tracked yet' }
  $s = 'Claude ' + (Format-Points $D.claude) + $script:Dot + 'Codex ' + (Format-Points $D.codex)
  if ($script:State.gemini) { $s += $script:Dot + 'Gemini ' + (Format-Points $D.gemini) }
  if ($script:State.grok) { $s += $script:Dot + 'Grok ' + (Format-Points $D.grok) }
  $n = [int]$D.fives.claude + [int]$D.fives.codex + [int]$D.fives.gemini
  if ($n) { $s += $script:Dot + $n + ' five-hour window'; if ($n -ne 1) { $s += 's' } }
  foreach ($h in $D.hits) { $s += $script:Dot + $script:Names[[string]$h.provider] + ' ' + $h.label + ' limit reached ' + ([DateTimeOffset]::FromUnixTimeSeconds([int64]$h.hit).LocalDateTime.ToString('h:mm tt')) }
  if ($D.extra -gt 0) { $s += $script:Dot + ('{0:N2} extra usage' -f $D.extra) }
  $s
}

# -Short: the few lines of the taskbar card's tooltip. Else the whole summary as text.
function Get-SummaryText([int64]$Now, [switch]$Short) {
  $L = New-Object System.Collections.ArrayList
  $todayDay = Get-TrackDay $Now
  if (-not $Short) { [void]$L.Add('Usage summary, ' + (Format-At $Now)); [void]$L.Add(''); [void]$L.Add('Now') }
  foreach ($name in (Get-Shown)) {
    $p = $script:State[$name]
    if (-not $p) { continue }
    $title = $script:Names[$name]
    if ($Short) {
      $parts = @(foreach ($w in @($p.windows)) {
          if ($w.scoped -and [double]$w.pct -le 0) { continue }
          $i = Get-RowInfo $w $Now
          $s = $w.label + ' ' + (Get-LeftText $w $i)
          if ($i.outShort) { $s += ' (' + $i.outShort + ')' }
          $s
        })
      $line = $title + ': ' + ($parts -join ', ')
      if ($p.error) { $line = $title + ': ' + $p.error; if ($parts.Count) { $line += '; last ' + ($parts -join ', ') } }
      [void]$L.Add($line)
    } else {
      $h = '  ' + $title
      if ($p.plan) { $h += ' (' + $p.plan + ')' }
      [void]$L.Add($h)
      if ($p.error) { [void]$L.Add('    ' + $p.error) }
      foreach ($w in @($p.windows)) {
        if ($w.scoped -and [double]$w.pct -le 0) { continue }
        $i = Get-RowInfo $w $Now
        [void]$L.Add(('    {0} {1}: {2}' -f $w.label, (Get-LeftText $w $i -Long), $i.reset))
        if ($i.pace) { [void]$L.Add('      ' + $i.pace) }
      }
      if ($p.extra) { [void]$L.Add(('    Extra usage spent: {0:N2} {1}' -f [double]$p.extra.amount, $p.extra.currency)) }
    }
  }
  if (-not $script:Track.since) { return $L }
  if ($Short) {
    [void]$L.Add('Today, of each week: ' + ((Get-Shown | ForEach-Object { $script:Names[$_] + ' ' + (Format-Points (Get-Used $todayDay $script:WeekKey[$_])) }) -join ', '))
    $parts = @(foreach ($pn in (Get-Shown)) { $a = Get-DailyAverage $pn; if ($a) { $script:Names[$pn] + ' ' + (Format-Points $a.avg) } })
    if ($parts.Count) { [void]$L.Add('A day lately: ' + ($parts -join ', ')) }
    return $L
  }
  $days = @(Get-Days 14)
  [void]$L.Add(''); [void]$L.Add('Today')
  [void]$L.Add('  ' + (Get-DayLine $days[-1]))
  [void]$L.Add(''); [void]$L.Add('Each day: points of the weekly limit used')
  for ($i = $days.Count - 1; $i -ge 0; $i--) { [void]$L.Add(('  {0,-11} {1}' -f $days[$i].date.ToString('ddd MMM d'), (Get-DayLine $days[$i]))) }
  foreach ($name in (Get-Shown)) {
    $a = Get-DailyAverage $name
    if ($a) { [void]$L.Add(('  {0}: {1} a day over the last {2} whole days, about {3:0}% a week' -f $script:Names[$name], (Format-Points $a.avg), $a.days, ($a.avg * 7))) }
  }
  [void]$L.Add(''); [void]$L.Add('Past weeks')
  $weeks = @(Get-PastWeeks $Now)
  if (-not $weeks.Count) { [void]$L.Add('  None over since tracking began.') }
  foreach ($pw in $weeks) { [void]$L.Add('  ' + (Get-WeekLine $pw)) }
  [void]$L.Add(''); [void]$L.Add('Tracking since ' + (Format-At ([int64]$script:Track.since)) + '.')
  $L
}
#endregion

#region Usage by model: the scan's totals, read back
$script:ModelsPath = Join-Path $script:DataDir 'models.json'
$script:Models = $null
function Read-Models { $m = Read-JsonFile $script:ModelsPath; if ($m -and $m.totals) { $script:Models = $m } }

function Test-Open([string]$Key) { (',' + [string]$script:State.open + ',').Contains(',' + $Key + ',') }

function Format-Tokens([double]$N) {
  if ($N -ge 1e9) { return ('{0:0.0}B' -f ($N / 1e9)) }
  if ($N -ge 1e6) { return ('{0:0.0}M' -f ($N / 1e6)) }
  if ($N -ge 1e4) { return ('{0:0}k' -f ($N / 1e3)) }
  if ($N -ge 1e3) { return ('{0:0.0}k' -f ($N / 1e3)) }
  if ($N -gt 0) { return ('{0:0}' -f $N) }
  '-'
}

# claude-opus-5-5 reads Opus 5.5; any other model keeps its own name.
function Get-ModelName([string]$Id) {
  $m = [regex]::Match($Id, '^claude-([a-z]+)-(\d+)-(\d+)')
  if ($m.Success) { return (Get-Culture).TextInfo.ToTitleCase($m.Groups[1].Value) + ' ' + $m.Groups[2].Value + '.' + $m.Groups[3].Value }
  $Id
}

# The second column of tokens by model: since the provider's weekly limit last reset (Gord,
# 12 Dec 2026: "this week total should be since reset or an option for the last 7 days, as
# it a little confusi[ng] 100% left and 70 millon tokens uesed"), or the last 7 days, a click
# on its heading away (state.modelSpan '7d'). Since reset needs the scan's hours (models.json
# v2) and a window of a day or more with a reset time; else the 7 days. Cut by the hour: the
# hour the window began is counted whole.
function Get-ModelSpan([string]$Provider) {
  if ([string]$script:State.modelSpan -eq '7d') { return $null }
  if (-not $script:Models -or -not $script:Models.hours) { return $null }
  $p = $script:State[$Provider]
  if (-not $p) { return $null }
  $best = $null
  foreach ($w in @($p.windows)) {
    if ($w.scoped -or -not $w.resetsAt -or [int64]$w.windowSec -lt 86400) { continue }
    if (-not $best -or [int64]$w.windowSec -gt [int64]$best.windowSec) { $best = $w }
  }
  if (-not $best) { return $null }
  $start = [int64]$best.resetsAt - [int64]$best.windowSec
  @{ start = $start; hour = [DateTimeOffset]::FromUnixTimeSeconds($start).UtcDateTime.ToString('yyyy-MM-ddTHH', $script:Inv); label = [string]$best.label }
}

function Switch-ModelSpan {
  if ([string]$script:State.modelSpan -eq '7d') { $script:State.modelSpan = 'reset' } else { $script:State.modelSpan = '7d' }
  Resize-ToContent
}

# Each model's tokens today and since the weekly reset, or over the last 7 days (today and
# the 6 before): the second column is .week either way. Most first.
function Get-ModelRows([string]$Provider, [int64]$Now) {
  if (-not $script:Models -or -not $script:Models.totals) { return @() }
  $pt = $script:Models.totals.$Provider
  if (-not $pt) { return @() }
  $today = Get-TrackDay $Now
  $start = [DateTimeOffset]::FromUnixTimeSeconds($Now).LocalDateTime.Date.AddDays(-6).ToString('yyyy-MM-dd', $script:Inv)
  $rows = @{}
  foreach ($d in $pt.PSObject.Properties) {
    if ($d.Name -lt $start -or $d.Name -gt $today) { continue }
    foreach ($m in $d.Value.PSObject.Properties) {
      if (-not $rows.ContainsKey($m.Name)) { $rows[$m.Name] = @{ model = $m.Name; today = [int64]0; week = [int64]0 } }
      $rows[$m.Name].week = [int64]$rows[$m.Name].week + [int64]$m.Value
      if ($d.Name -eq $today) { $rows[$m.Name].today = [int64]$rows[$m.Name].today + [int64]$m.Value }
    }
  }
  $span = Get-ModelSpan $Provider
  if ($span) {
    foreach ($r in $rows.Values) { $r.week = [int64]0 }
    $ph = $script:Models.hours.$Provider
    if ($ph) {
      foreach ($h in $ph.PSObject.Properties) {
        if ($h.Name -lt $span.hour) { continue }
        foreach ($m in $h.Value.PSObject.Properties) {
          if (-not $rows.ContainsKey($m.Name)) { $rows[$m.Name] = @{ model = $m.Name; today = [int64]0; week = [int64]0 } }
          $rows[$m.Name].week = [int64]$rows[$m.Name].week + [int64]$m.Value
        }
      }
    }
  }
  @($rows.Values | Where-Object { [int64]$_.today -gt 0 -or [int64]$_.week -gt 0 } | Sort-Object { - [double]$_.week }, { - [double]$_.today })
}

# The second column's words: 'since reset' or 'in 7 days'.
function Get-SpanWords([string]$Provider) { if (Get-ModelSpan $Provider) { 'since reset' } else { 'in 7 days' } }

function Get-ModelLines([string]$Provider, [int64]$Now, [string]$Indent) {
  $rows = @(Get-ModelRows $Provider $Now)
  if (-not $rows.Count) { return @() }
  $words = Get-SpanWords $Provider
  @(foreach ($r in $rows) { ('{0}{1,-24} {2,8} today {3,8} {4}' -f $Indent, (Get-ModelName $r.model), (Format-Tokens $r.today), (Format-Tokens $r.week), $words) })
}

# The summary's text gains a By model part: tokens this PC sent each model.
function Get-ModelSummary([int64]$Now) {
  $L = New-Object System.Collections.ArrayList
  if (-not $script:Models) { return $L }
  [void]$L.Add(''); [void]$L.Add('By model: tokens this PC used, new input and output (cache reads left out)')
  foreach ($name in (Get-Shown)) {
    $lines = @(Get-ModelLines $name $Now '    ')
    if (-not $lines.Count) { continue }
    [void]$L.Add('  ' + $script:Names[$name])
    foreach ($ln in $lines) { [void]$L.Add($ln) }
  }
  $L
}
#endregion

#region Native help: the taskbar identity and the hover card
# Compiled at start (about a second). If it fails, the widget still runs with a plain
# taskbar button and Windows' own preview, and the log says why.
$script:NativeSource = @'
using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace UsageWidgetNative
{
    public static class AppId
    {
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
        static extern int SetCurrentProcessExplicitAppUserModelID(string id);

        public static void SetProcess(string id)
        {
            int hr = SetCurrentProcessExplicitAppUserModelID(id);
            if (hr != 0) Marshal.ThrowExceptionForHR(hr);
        }

        [ComImport, Guid("0000010b-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IPersistFile
        {
            void GetClassID(out Guid pClassID);
            [PreserveSig] int IsDirty();
            void Load([MarshalAs(UnmanagedType.LPWStr)] string pszFileName, uint dwMode);
            void Save([MarshalAs(UnmanagedType.LPWStr)] string pszFileName, [MarshalAs(UnmanagedType.Bool)] bool fRemember);
            void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string pszFileName);
            void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string ppszFileName);
        }

        [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IPropertyStore
        {
            void GetCount(out uint cProps);
            void GetAt(uint iProp, out PropKey pkey);
            void GetValue(ref PropKey key, out PropVar pv);
            void SetValue(ref PropKey key, ref PropVar pv);
            void Commit();
        }

        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        struct PropKey { public Guid fmtid; public uint pid; }

        [StructLayout(LayoutKind.Explicit)]
        struct PropVar
        {
            [FieldOffset(0)] public ushort vt;
            [FieldOffset(8)] public IntPtr p;
            [FieldOffset(16)] public IntPtr p2;
        }

        [DllImport("ole32.dll")]
        static extern int PropVariantClear(ref PropVar pv);

        public static string OfShortcut(string lnk) { return Stamp(lnk, null); }

        // Reads a shortcut's System.AppUserModel.ID; with id, writes it there when different.
        public static string Stamp(string lnk, string id)
        {
            object link = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("00021401-0000-0000-C000-000000000046")));
            try
            {
                IPersistFile pf = (IPersistFile)link;
                pf.Load(lnk, id == null ? 0u : 2u);
                IPropertyStore ps = (IPropertyStore)link;
                PropKey key = new PropKey();
                key.fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
                key.pid = 5;
                PropVar v;
                ps.GetValue(ref key, out v);
                string cur = v.vt == 31 ? Marshal.PtrToStringUni(v.p) : null;
                PropVariantClear(ref v);
                if (id == null || cur == id) return cur;
                PropVar nv = new PropVar();
                nv.vt = 31;
                nv.p = Marshal.StringToCoTaskMemUni(id);
                try { ps.SetValue(ref key, ref nv); ps.Commit(); }
                finally { PropVariantClear(ref nv); }
                pf.Save(lnk, true);
                return id;
            }
            finally { Marshal.ReleaseComObject(link); }
        }
    }

    // The hover preview: the window asks DWM to show a bitmap of ours instead of itself,
    // and draws Card at the size the taskbar asks for each time it asks.
    public class Thumb
    {
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
        [DllImport("dwmapi.dll")] static extern int DwmSetIconicThumbnail(IntPtr hwnd, IntPtr hbmp, uint flags);
        [DllImport("dwmapi.dll")] static extern int DwmInvalidateIconicBitmaps(IntPtr hwnd);
        [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr hdc, ref BitmapInfoHeader bmi, uint usage, out IntPtr bits, IntPtr section, uint offset);
        [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);

        [StructLayout(LayoutKind.Sequential)]
        struct BitmapInfoHeader
        {
            public int biSize; public int biWidth; public int biHeight;
            public short biPlanes; public short biBitCount;
            public int biCompression; public int biSizeImage;
            public int biXPelsPerMeter; public int biYPelsPerMeter;
            public int biClrUsed; public int biClrImportant;
        }

        readonly IntPtr hwnd;
        public FrameworkElement Card;
        public string LastSize = "";
        public string LastError = "";
        public int Requests;

        public Thumb(Window window)
        {
            hwnd = new WindowInteropHelper(window).Handle;
            int on = 1;
            DwmSetWindowAttribute(hwnd, 7, ref on, 4);   // DWMWA_FORCE_ICONIC_REPRESENTATION
            DwmSetWindowAttribute(hwnd, 10, ref on, 4);  // DWMWA_HAS_ICONIC_BITMAP
            DwmSetWindowAttribute(hwnd, 11, ref on, 4);  // DWMWA_DISALLOW_PEEK: no live preview to peek at
            HwndSource.FromHwnd(hwnd).AddHook(Hook);
        }

        public static void DarkTitle(Window window)
        {
            int on = 1;
            DwmSetWindowAttribute(new WindowInteropHelper(window).Handle, 20, ref on, 4);   // DWMWA_USE_IMMERSIVE_DARK_MODE
        }

        public void Invalidate() { DwmInvalidateIconicBitmaps(hwnd); }

        IntPtr Hook(IntPtr h, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
        {
            if (msg != 0x0323) return IntPtr.Zero;   // WM_DWMSENDICONICTHUMBNAIL
            handled = true;
            try
            {
                long l = lParam.ToInt64();
                int maxW = (int)((l >> 16) & 0xFFFF), maxH = (int)(l & 0xFFFF);
                Requests++;
                LastSize = maxW + "x" + maxH;
                BitmapSource bmp = RenderCard(Card, maxW, maxH);
                if (bmp == null) return IntPtr.Zero;
                IntPtr hb = ToHBitmap(bmp);
                try
                {
                    int hr = DwmSetIconicThumbnail(hwnd, hb, 0);
                    LastError = hr == 0 ? "" : "DwmSetIconicThumbnail 0x" + hr.ToString("X8");
                }
                finally { DeleteObject(hb); }
            }
            catch (Exception e) { LastError = e.Message; }
            return IntPtr.Zero;
        }

        // The card at the largest size that fits maxW x maxH, keeping its shape.
        public static BitmapSource RenderCard(FrameworkElement card, int maxW, int maxH)
        {
            if (card == null || maxW < 8 || maxH < 8) return null;
            Viewbox box = new Viewbox();
            box.Stretch = Stretch.Uniform;
            box.Child = card;
            try
            {
                card.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
                Size d = card.DesiredSize;
                if (d.Width < 1 || d.Height < 1) return null;
                double s = Math.Min(maxW / d.Width, maxH / d.Height);
                int w = Math.Max(1, (int)Math.Floor(d.Width * s));
                int ht = Math.Max(1, (int)Math.Floor(d.Height * s));
                box.Measure(new Size(w, ht));
                box.Arrange(new Rect(0, 0, w, ht));
                box.UpdateLayout();
                RenderTargetBitmap rtb = new RenderTargetBitmap(w, ht, 96, 96, PixelFormats.Pbgra32);
                rtb.Render(box);
                rtb.Freeze();
                return rtb;
            }
            finally { box.Child = null; }
        }

        // A top-down 32-bit DIB of premultiplied BGRA, the form DWM takes.
        static IntPtr ToHBitmap(BitmapSource b)
        {
            int w = b.PixelWidth, h = b.PixelHeight;
            BitmapInfoHeader bi = new BitmapInfoHeader();
            bi.biSize = 40; bi.biWidth = w; bi.biHeight = -h; bi.biPlanes = 1; bi.biBitCount = 32;
            IntPtr bits;
            IntPtr hb = CreateDIBSection(IntPtr.Zero, ref bi, 0, out bits, IntPtr.Zero, 0);
            if (hb == IntPtr.Zero) throw new InvalidOperationException("CreateDIBSection failed");
            b.CopyPixels(Int32Rect.Empty, bits, w * h * 4, w * 4);
            return hb;
        }
    }
}
'@
$script:Native = $false
function Initialize-Native {
  if ($script:Native) { return $true }
  try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
    $refs = @([Windows.Window].Assembly.Location, [Windows.Media.Visual].Assembly.Location, [Windows.DependencyObject].Assembly.Location, [System.Xaml.XamlSchemaContext].Assembly.Location)
    Add-Type -TypeDefinition $script:NativeSource -ReferencedAssemblies $refs
    $script:Native = $true
  } catch { Write-Log ('native help unavailable: {0}' -f $_.Exception.Message) }
  return $script:Native
}

# The pinned icon, the Start menu entry and the widget's window are one taskbar button
# only when all carry the same AppUserModelID. Shortcuts made before 4 Dec 2026 have none,
# so the widget writes it on its own (those that start UsageWidget.ps1) when it starts.
function Set-ShortcutIds {
  if (-not (Initialize-Native)) { return }
  $sh = New-Object -ComObject WScript.Shell
  foreach ($l in $script:MenuLnk, $script:StartupLnk, $script:PinnedLnk) {
    try {
      if (-not (Test-Path $l)) { continue }
      if ($sh.CreateShortcut($l).Arguments -notmatch 'UsageWidget\.ps1') { continue }
      if ([UsageWidgetNative.AppId]::OfShortcut($l) -ne $script:AppId) {
        [void][UsageWidgetNative.AppId]::Stamp($l, $script:AppId)
        Write-Log ('taskbar id written on {0}' -f $l)
      }
    } catch { Write-Log ('taskbar id on {0}: {1}' -f $l, $_.Exception.Message) }
  }
}
#endregion

#region Shortcuts
# Started through a headless console so no window flashes, Windows Terminal included.
# -ExecutionPolicy RemoteSigned for this one process: a PC still on Windows' default
# (Restricted) runs no script at all, and this way the widget runs without changing that
# PC's setting. A downloaded copy still has to be unblocked, and a policy set by Group
# Policy still wins.
$script:LaunchArgs = '--headless powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -STA -WindowStyle Hidden -File "' + $script:Self + '"'
function New-WidgetShortcut([string]$Path) {
  $sh = New-Object -ComObject WScript.Shell
  $s = $sh.CreateShortcut($Path)
  $s.TargetPath = Join-Path $env:WINDIR 'System32\conhost.exe'
  $s.Arguments = $script:LaunchArgs
  $s.WorkingDirectory = Split-Path $script:Self
  $s.WindowStyle = 7
  $s.IconLocation = (Join-Path $env:WINDIR 'System32\perfmon.exe') + ',0'
  $s.Description = 'Claude and Codex usage, resets and pace'
  $s.Save()
  if (Initialize-Native) {
    try { [void][UsageWidgetNative.AppId]::Stamp($Path, $script:AppId) } catch { Write-Log ('taskbar id on {0}: {1}' -f $Path, $_.Exception.Message) }
  }
}
function Test-StartAtSignIn { Test-Path $script:StartupLnk }
function Set-StartAtSignIn([bool]$On) {
  if ($On) { New-WidgetShortcut $script:StartupLnk }
  elseif (Test-Path $script:StartupLnk) { Remove-Item $script:StartupLnk -Force }
}
function Start-Widget {
  Start-Process -FilePath (Join-Path $env:WINDIR 'System32\conhost.exe') -ArgumentList $script:LaunchArgs
}
#endregion

if ($Install) {
  New-WidgetShortcut $script:MenuLnk
  Set-StartAtSignIn $true
  "Installed: Start menu and sign-in shortcuts for $script:Self"
  # One copy runs at a time, so a widget already open keeps its old code until it exits.
  $free = $false
  $probe = New-Object System.Threading.Mutex($false, $script:MutexName)
  try { $free = $probe.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $free = $true }
  if ($free) {
    $probe.ReleaseMutex()
    Start-Widget
    'Widget started: it opens at the top right of the screen.'
  } else {
    'A widget is already running. Right-click it, choose Exit, then run this again to start this copy.'
  }
  return
}
if ($Uninstall) {
  foreach ($l in $script:MenuLnk, $script:StartupLnk) { if (Test-Path $l) { Remove-Item $l -Force } }
  "Shortcuts removed. Exit the widget from its right-click menu; data stays in $script:DataDir."
  return
}

Initialize-Tracking
Read-Models

if ($Summary) {
  $res = & $script:FetchScript
  Merge-Reading $res
  try { $null = & $script:ModelScan $script:DataDir; Read-Models } catch { Write-Log ('model scan: {0}' -f $_.Exception.Message) }
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  Get-SummaryText $now
  Get-ModelSummary $now
  return
}

if ($Once) {
  $res = & $script:FetchScript
  Merge-Reading $res
  try { $null = & $script:ModelScan $script:DataDir; Read-Models } catch { Write-Log ('model scan: {0}' -f $_.Exception.Message) }
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  foreach ($name in (Get-Shown)) {
    $p = $script:State[$name]
    $title = (Get-Culture).TextInfo.ToTitleCase($name)
    if ($p.plan) { $title += " ($($p.plan))" }
    $title
    if ($p.error) { "  ! $($p.error)" }
    foreach ($w in @($p.windows)) {
      $i = Get-RowInfo $w $now
      '  {0,-16} {1,4:0}%  [{2}]' -f $w.label, $i.pct, $i.level
      '      ' + $i.reset
      if ($i.pace) { '      ' + $i.pace }
    }
    if ($p.extra) { '  Extra usage spent: {0:N2} {1}' -f $p.extra.amount, $p.extra.currency }
    $ml = @(Get-ModelLines $name $now '    ')
    if ($ml.Count) { '  By model (tokens on this PC):'; $ml }
  }
  return
}

#region The widget
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$script:C = @{
  Bg = '#F21F2023'; Edge = '#2BFFFFFF'; Text = '#ECECEC'; Sub = '#A6A6A6'; Faint = '#727272'; Track = '#30FFFFFF'
  # Codex was #8AB4F8 until 4 Dec 2026: too light beside Claude's orange on this dark
  # ground for the summary's chart (the palette check's lightness band); #6A98E8 passes.
  # Gemini #3FAF8F (7 Dec 2026): passes the same check beside both, every pair.
  # Grok #CC6FCF (7 Dec 2026): passes beside Gemini, its neighbour in the summary's chart,
  # and clear of Warn and Danger. No fourth hue passes every pair: beside Codex it is
  # close for red-green colour blindness (CVD delta E 5.1), so every Grok mark is named
  # (each row's header, the chart's legend, the table view).
  Claude = '#D97757'; Codex = '#6A98E8'; Gemini = '#3FAF8F'; Grok = '#CC6FCF'; Warn = '#E8A33D'; Danger = '#F06A6A'; Error = '#FF9A8F'
  Card = '#FF1F2023'; Link = '#9DBBF2'
}
# The taskbar badge: the most pressing window's percent on its level's colour.
$script:Badge = @{ ok = '#2F855A'; warn = '#B7791F'; danger = '#C53030' }
$script:LevelRank = @{ ok = 0; warn = 1; danger = 2 }
$script:Brushes = @{}
function Get-Brush([string]$Hex) {
  if (-not $script:Brushes.ContainsKey($Hex)) {
    $b = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]([Windows.Media.ColorConverter]::ConvertFromString($Hex)))
    $b.Freeze()
    $script:Brushes[$Hex] = $b
  }
  $script:Brushes[$Hex]
}
$script:Font = New-Object Windows.Media.FontFamily 'Segoe UI'
$script:IconFont = New-Object Windows.Media.FontFamily 'Segoe Fluent Icons, Segoe MDL2 Assets'

function New-Thickness([double]$L, [double]$T, [double]$R, [double]$B) { New-Object Windows.Thickness($L, $T, $R, $B) }

function Save-Png($Bitmap, [string]$Path) {
  $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
  $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($Bitmap))
  $fs = [IO.File]::Create($Path)
  try { $enc.Save($fs) } finally { $fs.Dispose() }
}

function New-Text([string]$Text, [double]$Size = 11.5, [string]$Color = '', [string]$Weight = 'Normal', [switch]$Wrap) {
  if (-not $Color) { $Color = $script:C.Text }
  $t = New-Object Windows.Controls.TextBlock
  $t.Text = $Text
  $t.FontSize = $Size
  $t.FontFamily = $script:Font
  $t.Foreground = Get-Brush $Color
  $t.FontWeight = [Windows.FontWeights]::$Weight
  if ($Wrap) { $t.TextWrapping = [Windows.TextWrapping]::Wrap } else { $t.TextTrimming = [Windows.TextTrimming]::CharacterEllipsis }
  $t
}

function New-IconButton([int]$Code, [string]$Tip, [scriptblock]$Action) {
  $t = New-Object Windows.Controls.TextBlock
  $t.Text = [string][char]$Code
  $t.FontFamily = $script:IconFont
  $t.FontSize = 12
  $t.Foreground = Get-Brush $script:C.Sub
  $t.Margin = New-Thickness 12 1 0 0
  $t.VerticalAlignment = 'Center'
  $t.Cursor = [Windows.Input.Cursors]::Hand
  $t.ToolTip = $Tip
  $t.Tag = $Action
  # Handled here, or the frame's drag would take the click.
  $t.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true; try { & $s.Tag } catch { Write-Log $_.Exception.Message } })
  $t.Add_MouseEnter({ param($s, $e) $s.Foreground = Get-Brush $script:C.Text })
  $t.Add_MouseLeave({ param($s, $e) $s.Foreground = Get-Brush $script:C.Sub })
  $t
}

# Solid: used. Faint: where the current pace lands by the reset.
function New-Bar([double]$Pct, $Projected, [string]$Color) {
  $g = New-Object Windows.Controls.Grid
  $g.Height = 5
  $g.Margin = New-Thickness 0 3 0 1
  $used = [math]::Max(0, [math]::Min(100, $Pct))
  $ahead = 0
  if ($null -ne $Projected) { $ahead = [math]::Max(0, [math]::Min(100, [double]$Projected) - $used) }
  $rest = [math]::Max(0, 100 - $used - $ahead)
  foreach ($v in $used, $ahead, $rest) {
    $cd = New-Object Windows.Controls.ColumnDefinition
    $cd.Width = New-Object Windows.GridLength($v, [Windows.GridUnitType]::Star)
    $g.ColumnDefinitions.Add($cd)
  }
  # The leading comma keeps it a list of one part; @(@(...)) would flatten it.
  $parts = @(, @(0, 3, $script:C.Track, 1.0))
  if ($used -gt 0) { $parts += , @(0, 1, $Color, 1.0) }
  if ($ahead -gt 0) { $parts += , @(1, 1, $Color, 0.32) }
  foreach ($p in $parts) {
    $rc = New-Object Windows.Shapes.Rectangle
    $rc.RadiusX = 2.5; $rc.RadiusY = 2.5
    $rc.Fill = Get-Brush $p[2]
    $rc.Opacity = $p[3]
    [Windows.Controls.Grid]::SetColumn($rc, $p[0])
    [Windows.Controls.Grid]::SetColumnSpan($rc, $p[1])
    [void]$g.Children.Add($rc)
  }
  $g
}

function New-Run([string]$Text, [string]$Color, [double]$Size) {
  $r = New-Object Windows.Documents.Run($Text)
  $r.Foreground = Get-Brush $Color
  $r.FontSize = $Size
  $r.FontWeight = [Windows.FontWeights]::Normal
  $r
}

function Add-Row($Panel, $W, [string]$Accent, [int64]$Now, [bool]$Stale) {
  $i = Get-RowInfo $W $Now
  $color = $Accent
  if ($i.level -eq 'warn') { $color = $script:C.Warn }
  if ($i.level -eq 'danger') { $color = $script:C.Danger }
  $row = New-Object Windows.Controls.StackPanel
  $row.Margin = New-Thickness 0 4 0 0
  if ($Stale -or $i.stale) { $row.Opacity = 0.55 }

  # One line a bar, never wrapped: the label, when it resets and where the pace lands,
  # then the part used and what is left at the right, what is left in bold at the edge. The
  # full sentences are in the tooltip.
  $top = New-Object Windows.Controls.DockPanel
  $ul = Get-UsedLeft $i.pct
  if ($W.idle) { $ul = Get-UsedLeft 0 }
  $usedText = '{0}% used' -f $ul.used
  if ($i.held) { $ul = @{ used = 100; left = 0 }; $usedText = 'held' }
  $pt = New-Text ('{0}% left' -f $ul.left) 12.5 $script:C.Text 'SemiBold'
  if (-not $script:State.compact) { $pt.Inlines.InsertBefore($pt.Inlines.FirstInline, (New-Run ($usedText + $script:Dot) $script:C.Faint 11.5)) }
  $pt.Margin = New-Thickness 12 0 0 0
  [Windows.Controls.DockPanel]::SetDock($pt, [Windows.Controls.Dock]::Right)
  [void]$top.Children.Add($pt)
  $tb = New-Text $W.label 12 $script:C.Sub
  if (-not $script:State.compact) {
    $paceColor = $script:C.Sub
    if ($i.level -eq 'danger') { $paceColor = $script:C.Danger } elseif ($i.level -eq 'warn') { $paceColor = $script:C.Warn }
    if ($i.resetShort) { $tb.Inlines.Add((New-Run ('   ' + $i.resetShort) $script:C.Faint 11.5)) }
    if ($i.paceShort) { $tb.Inlines.Add((New-Run ($script:Dot + $i.paceShort) $paceColor 11.5)) }
  }
  [void]$top.Children.Add($tb)
  [void]$row.Children.Add($top)
  [void]$row.Children.Add((New-Bar $(if ($i.held) { 100 } else { $i.pct }) $i.projected $color))
  $tip = $W.label + ': ' + $ul.left + '% left, ' + $ul.used + '% used' + "`n" + $i.reset
  if ($i.held) { $tip = $W.label + ': 0% left' + "`n" + $i.reset }
  if ($i.pace) { $tip += "`n" + $i.pace }
  $row.ToolTip = $tip
  [void]$Panel.Children.Add($row)
}

function Add-Provider($Panel, [string]$Name, $P, [string]$Accent, [int64]$Now, [bool]$First) {
  # The header line: name, plan and any extra usage spent; on the first, the time of the
  # last reading, Refresh and Close at the right.
  $head = New-Object Windows.Controls.DockPanel
  if (-not $First) { $head.Margin = New-Thickness 0 8 0 0 }
  if ($First) {
    $close = New-IconButton 0xE8BB 'Exit' { $script:Win.Close() }
    $hide = New-IconButton 0xE921 'Hide to the taskbar: hover its icon to see usage, click it to bring the widget back' { $script:Win.WindowState = [Windows.WindowState]::Minimized }
    $refresh = New-IconButton 0xE72C 'Refresh now' { Start-Fetch }
    $sum = New-IconButton 0xE9D2 'Summary: today, each of the last 14 days, past weeks' { Show-Summary }
    $st = New-Text $script:Status 11 $script:C.Faint
    $st.VerticalAlignment = 'Center'
    $st.Margin = New-Thickness 12 0 0 0
    $st.ToolTip = 'Last reading; one every ' + $script:PollMinutes + ' min. No model calls: the same numbers as /usage in Claude Code and /status in Codex. Right-click for options.'
    $btns = @($close, $hide, $refresh, $sum)
    # Shown only while a newer release is known; the update itself waits for this click.
    if (Test-UpdateReady) {
      $btns += New-IconButton 0xE896 ('Update to v{0} (this is v{1}): the widget closes, updates and opens again' -f $script:State.latest, $script:Version) { Start-Update }
    }
    foreach ($b in @($btns + $st)) { [Windows.Controls.DockPanel]::SetDock($b, [Windows.Controls.Dock]::Right); [void]$head.Children.Add($b) }
  }
  # The name opens and closes the provider's detail (7 Dec 2026): usage by model, and the
  # model limits still at 0%. Handled here, or the frame's drag would take the click.
  $key = $Name.ToLower()
  $open = Test-Open $key
  $hit = New-Object Windows.Controls.StackPanel
  $hit.Orientation = 'Horizontal'
  $hit.HorizontalAlignment = 'Left'
  $hit.Background = [Windows.Media.Brushes]::Transparent
  $hit.Cursor = [Windows.Input.Cursors]::Hand
  $hit.Tag = $key
  if ($open) { $hit.ToolTip = 'Click to close the detail' } else { $hit.ToolTip = 'Click for usage by model: tokens today and since the weekly reset on this PC' }
  $hit.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true; try { Set-Open ([string]$s.Tag) } catch { Write-Log ('open: {0}' -f $_.Exception.Message) } })
  $dot = New-Object Windows.Shapes.Ellipse
  $dot.Width = 7; $dot.Height = 7; $dot.Fill = Get-Brush $Accent
  $dot.Margin = New-Thickness 0 0 6 0
  $dot.VerticalAlignment = 'Center'
  [void]$hit.Children.Add($dot)
  $nt = New-Text $Name 12.5 $script:C.Text 'SemiBold'
  $chev = New-Run ('  ' + [string][char](0xE70D + [int]$open)) $script:C.Sub 8.5
  $chev.FontFamily = $script:IconFont
  $chev.BaselineAlignment = [Windows.BaselineAlignment]::Center
  $nt.Inlines.Add($chev)
  # The first part after the arrow is spaced off, the rest dotted: Grok has no plan name to
  # lead with (7 Dec 2026).
  $sep = '   '
  if ($P -and $P.plan) { $nt.Inlines.Add((New-Run ($sep + $P.plan) $script:C.Faint 11)); $sep = $script:Dot }
  if ($P -and $P.extra -and -not $script:State.compact) {
    $nt.Inlines.Add((New-Run ($sep + ('{0:N2} {1} extra usage' -f [double]$P.extra.amount, $P.extra.currency)) $script:C.Faint 11)); $sep = $script:Dot
  }
  # Points of the weekly limit today took (tracking, 4 Dec 2026). Only with a weekly window:
  # a monthly Grok plan has none to count against.
  $wk = $script:WeekKey[$Name.ToLower()]
  $hasWeek = $P -and @(@($P.windows) | Where-Object { $_.key -eq $wk }).Count
  if ($wk -and $hasWeek -and $script:Track -and $script:Track.since -and -not $script:State.compact) {
    $nt.Inlines.Add((New-Run ($sep + (Format-Points (Get-Used (Get-TrackDay $Now) $wk)) + ' of the week today') $script:C.Faint 11))
  }
  [void]$hit.Children.Add($nt)
  [void]$head.Children.Add($hit)
  [void]$Panel.Children.Add($head)

  if (-not $P) { [void]$Panel.Children.Add((New-Text 'reading...' 11 $script:C.Faint)); return }
  $stale = [bool]$P.error
  if ($P.at -and ($Now - [int64]$P.at) -gt (3 * 60 * $script:PollMinutes)) { $stale = $true }
  if ($P.error) {
    $msg = [string]$P.error
    if ($P.at) { $msg += '. Showing ' + (Format-When ([int64]$P.at)) }
    $e = New-Text $msg 11 $script:C.Error
    $e.Margin = New-Thickness 0 2 0 0
    [void]$Panel.Children.Add($e)
  }
  if ($P.limitReached) { [void]$Panel.Children.Add((New-Text 'Limit reached' 11 $script:C.Danger)) }
  foreach ($w in @($P.windows)) {
    # A per-model window shows when used, or with its provider open; Antigravity's
    # Claude/GPT allowance only when used, even open (Gord, 11 Dec 2026, of those rows at 0%:
    # "why is claude listed under codex").
    if ($w.scoped -and [double]$w.pct -le 0 -and (-not $open -or [string]$w.pool -eq 'antigravity-3p')) { continue }
    Add-Row $Panel $w $Accent $Now $stale
  }
  if ($open) { Add-ModelDetail $Panel $key $Accent $Now }
}

# A provider's detail: each model's tokens today and over the last 7 days on this PC, most
# first, with a bar of its share of the 7 days. Six models at most; the rest are one line.
function Add-ModelDetail($Panel, [string]$Key, [string]$Accent, [int64]$Now) {
  # Kept and put back while the logs read and the day are the same: made again on every
  # 30-second redraw, three of them took half a second of the widget's only thread.
  $span = Get-ModelSpan $Key
  $sig = [string]$Key + '|' + [string]$Accent + '|' + (Get-TrackDay $Now) + '|' + [bool]$script:Models + '|' + $(if ($script:Models) { [string]$script:Models.at }) + '|' + [string]$script:State.modelSpan + '|' + $(if ($span) { $span.hour })
  $kept = $script:DetailKept[$Key]
  if ($kept -and $kept.sig -eq $sig) {
    if ($kept.el.Parent) { $kept.el.Parent.Children.Remove($kept.el) }
    [void]$Panel.Children.Add($kept.el)
    return
  }
  $rows = @(Get-ModelRows $Key $Now)
  if ($rows.Count -gt 6) {
    $rest = @{ model = ('{0} more' -f ($rows.Count - 5)); today = [int64]0; week = [int64]0; other = $true }
    foreach ($r in $rows[5..($rows.Count - 1)]) { $rest.today += [int64]$r.today; $rest.week += [int64]$r.week }
    $rows = @($rows[0..4]) + @($rest)
  }
  $box = New-Object Windows.Controls.Grid
  $box.Margin = New-Thickness 13 6 0 2
  foreach ($wd in 0, 1, 2) {
    $cd = New-Object Windows.Controls.ColumnDefinition
    if ($wd -eq 0) { $cd.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star) } else { $cd.Width = [Windows.GridLength]::Auto; $cd.MinWidth = 52 }
    $box.ColumnDefinitions.Add($cd)
  }
  $line = 0
  $add = {
    param($Text, $Col, $Color, $Weight, $Right)
    $t = New-Text $Text 11 $Color $Weight
    if ($Right) { $t.HorizontalAlignment = 'Right'; $t.Margin = New-Thickness 10 0 0 0 }
    [Windows.Controls.Grid]::SetRow($t, $line)
    [Windows.Controls.Grid]::SetColumn($t, $Col)
    [void]$box.Children.Add($t)
  }
  $newRow = { $rd = New-Object Windows.Controls.RowDefinition; $rd.Height = [Windows.GridLength]::Auto; $box.RowDefinitions.Add($rd) }
  $sumToday = [int64]0; $sumWeek = [int64]0
  foreach ($r in $rows) { $sumToday += [int64]$r.today; $sumWeek += [int64]$r.week }
  & $newRow
  & $add 'Tokens by model' 0 $script:C.Faint 'Normal' $false
  & $add 'today' 1 $script:C.Faint 'Normal' $true
  & $add $(if ($span) { 'since reset' } else { '7 days' }) 2 $script:C.Faint 'Normal' $true
  # The heading switches the column, since reset or the last 7 days, for every provider.
  $hd = $box.Children[$box.Children.Count - 1]
  $hd.Cursor = [Windows.Input.Cursors]::Hand
  $hd.Background = [Windows.Media.Brushes]::Transparent
  if ($span) { $hd.ToolTip = ('Tokens since the {0} limit reset, {1} (from that hour). Click for the last 7 days.' -f ([string]$span.label).ToLower(), (Format-Due $span.start)) }
  elseif ([string]$script:State.modelSpan -eq '7d') { $hd.ToolTip = 'Tokens over the last 7 days, today and the 6 before. Click for since the weekly reset.' }
  else { $hd.ToolTip = 'Tokens over the last 7 days: since the reset shows once this PC''s logs are read by the hour and the limit has a reset time.' }
  $hd.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true; try { Switch-ModelSpan } catch { Write-Log ('span: {0}' -f $_.Exception.Message) } })
  $line++
  if (-not $rows.Count) {
    & $newRow
    $msg = 'None logged on this PC in the last 7 days'
    if ($span) { $msg = 'None logged on this PC since the reset' }
    if (-not $script:Models) { $msg = 'Reading this PC''s logs...' }
    # Grok Build's logs are not read yet (7 Dec 2026): its row has the plan read only.
    if ($Key -eq 'grok') { $msg = 'Not read for Grok yet' }
    & $add $msg 0 $script:C.Faint 'Normal' $false
    $line++
  }
  foreach ($r in $rows) {
    & $newRow
    $name = Get-ModelName $r.model
    $color = $script:C.Sub
    if ($r.other) { $color = $script:C.Faint }
    & $add $name 0 $color 'Normal' $false
    & $add (Format-Tokens $r.today) 1 $script:C.Text 'Normal' $true
    & $add (Format-Tokens $r.week) 2 $script:C.Text 'Normal' $true
    $line++
    & $newRow
    $share = 0
    if ($sumWeek -gt 0) { $share = 100 * [double]$r.week / $sumWeek }
    $bar = New-Bar $share $null $Accent
    $bar.Height = 3
    $bar.Margin = New-Thickness 0 1 0 2
    $bar.ToolTip = ('{0}: {1:0}% of {2} tokens {3}' -f $name, $share, (Format-Tokens $sumWeek), $(if ($span) { 'since reset' } else { 'in 7 days' }))
    [Windows.Controls.Grid]::SetRow($bar, $line)
    [Windows.Controls.Grid]::SetColumnSpan($bar, 3)
    [void]$box.Children.Add($bar)
    $line++
  }
  if ($rows.Count -gt 1) {
    & $newRow
    & $add 'All models' 0 $script:C.Sub 'SemiBold' $false
    & $add (Format-Tokens $sumToday) 1 $script:C.Text 'SemiBold' $true
    & $add (Format-Tokens $sumWeek) 2 $script:C.Text 'SemiBold' $true
    $line++
  }
  $note = 'New input and output, cache reads left out; this PC only'
  if ($script:Models -and $script:Models.at) { $note += $script:Dot + 'logs read ' + (Format-When ([int64]$script:Models.at)) }
  $box.ToolTip = 'Read from ' + $script:LogNames[$Key] + ' on this PC every ' + $script:PollMinutes + ' min. ' + $note + '.'
  [void]$Panel.Children.Add($box)
  $script:DetailKept[$Key] = @{ sig = $sig; el = $box }
}
$script:DetailKept = @{}
$script:LogNames = @{
  claude = 'Claude Code''s session logs (.claude\projects)'
  codex = 'Codex''s session logs (.codex\sessions), and codex-run.ps1''s log of codex exec calls (.codex\b2c-usage.log) where there is one'
  gemini = 'Antigravity''s transcripts (.gemini\antigravity-cli\brain)'
  grok = 'no logs (Grok Build''s are not read yet)'
}

# A glyph, or a percent on a coloured disc, drawn at 16 px (as 32 px, sharp on a scaled
# screen): the taskbar badge and the hover card's buttons.
function New-IconImage([string]$Text, [string]$Fg, [string]$Bg = '', [switch]$Glyph) {
  $g = New-Object Windows.Controls.Grid
  $g.Width = 16; $g.Height = 16
  if ($Bg) { $e = New-Object Windows.Shapes.Ellipse; $e.Fill = Get-Brush $Bg; [void]$g.Children.Add($e) }
  $t = New-Object Windows.Controls.TextBlock
  $t.Text = $Text
  $t.Foreground = Get-Brush $Fg
  $t.HorizontalAlignment = 'Center'
  $t.VerticalAlignment = 'Center'
  if ($Glyph) { $t.FontFamily = $script:IconFont; $t.FontSize = 13 }
  else {
    $t.FontFamily = $script:Font
    $t.FontWeight = [Windows.FontWeights]::Bold
    $t.FontSize = 9.5
    if ($Text.Length -ge 3) { $t.FontSize = 7 }
  }
  [void]$g.Children.Add($t)
  $g.Measure((New-Object Windows.Size(16, 16)))
  $g.Arrange((New-Object Windows.Rect(0, 0, 16, 16)))
  $g.UpdateLayout()
  $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap(32, 32, 192, 192, [Windows.Media.PixelFormats]::Pbgra32)
  $bmp.Render($g)
  $bmp.Freeze()
  $bmp
}

# The hover card. Windows 11 asks for at most 200 x 108 px (logged 4 Dec 2026), so the
# card is made that size to be drawn at full size: one row a window, its name, bar and
# percent; under a weekly row, when it runs out (red) or where it lands at the reset, and
# what today took of it; under a 5-hour row only when it runs out. The first card, with a
# header a provider, was drawn at 72% and its small text could not be read. The tooltip
# over it has the full lines.
function New-Card([int64]$Now) {
  $card = New-Object Windows.Controls.Border
  $card.Background = Get-Brush $script:C.Card
  $card.Padding = New-Thickness 8 4 8 6
  $sp = New-Object Windows.Controls.StackPanel
  $sp.Width = 184
  $card.Child = $sp
  $today = Get-TrackDay $Now
  foreach ($name in (Get-Shown)) {
    $p = $script:State[$name]
    $accent = $script:C[$script:Names[$name]]
    if (-not $p) { [void]$sp.Children.Add((New-Text ($script:Names[$name] + ' reading...') 11 $script:C.Faint)); continue }
    if ($p.error) { [void]$sp.Children.Add((New-Text ($script:Names[$name] + ': ' + $p.error) 10.5 $script:C.Error)) }
    # One row a provider (7 Dec 2026: three providers would not fit 200 x 108 at full
    # size): its most pressing window, worst level then most used.
    $pick = $null
    foreach ($cw in @($p.windows)) {
      if ($cw.idle -or ($cw.scoped -and [double]$cw.pct -le 0)) { continue }
      $ci = Get-RowInfo $cw $Now
      if (-not $pick -or $script:LevelRank[$ci.level] -gt $script:LevelRank[$pick.i.level] -or ($script:LevelRank[$ci.level] -eq $script:LevelRank[$pick.i.level] -and $ci.pct -gt $pick.i.pct)) { $pick = @{ w = $cw; i = $ci } }
    }
    foreach ($w in @(if ($pick) { $pick.w })) {
      $i = Get-RowInfo $w $Now
      $color = $accent
      if ($i.level -eq 'warn') { $color = $script:C.Warn }
      if ($i.level -eq 'danger') { $color = $script:C.Danger }
      $row = New-Object Windows.Controls.StackPanel
      $row.Margin = New-Thickness 0 3 0 0
      if ($p.error -or $i.stale) { $row.Opacity = 0.55 }
      $g = New-Object Windows.Controls.Grid
      foreach ($wd in 84, 0, 50) {
        $cd = New-Object Windows.Controls.ColumnDefinition
        if ($wd) { $cd.Width = New-Object Windows.GridLength($wd) } else { $cd.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star) }
        $g.ColumnDefinitions.Add($cd)
      }
      $short = $w.label
      if ($short -eq 'Weekly') { $short = 'week' }
      if ($short -eq 'Monthly') { $short = 'month' }
      $lb = New-Text ($script:Names[$name] + ' ' + $short) 11.5 $script:C.Text
      $lb.VerticalAlignment = 'Center'
      [void]$g.Children.Add($lb)
      $bar = New-Bar $i.pct $i.projected $color
      $bar.VerticalAlignment = 'Center'
      $bar.Margin = New-Thickness 0 1 0 0
      [Windows.Controls.Grid]::SetColumn($bar, 1)
      [void]$g.Children.Add($bar)
      $pt = New-Text ('{0}%' -f $(if ($i.held) { 0 } else { (Get-UsedLeft $i.pct).left })) 12.5 $script:C.Text 'SemiBold'
      $pt.Inlines.Add((New-Run ' left' $script:C.Faint 10.5))
      $pt.HorizontalAlignment = 'Right'
      [Windows.Controls.Grid]::SetColumn($pt, 2)
      [void]$g.Children.Add($pt)
      [void]$row.Children.Add($g)
      $weekly = [int64]$w.windowSec -ge 604800
      if ($i.outShort -or $weekly) {
        # Today's share at the right, never cut; the out time or projection left of it.
        $sub = New-Object Windows.Controls.DockPanel
        if ($weekly -and $script:Track -and $script:Track.since -and $w.key -eq $script:WeekKey[$name]) {
          $tp = New-Text ((Format-Points (Get-Used $today $w.key)) + ' today') 10.5 $script:C.Faint
          $tp.Margin = New-Thickness 6 0 0 0
          [Windows.Controls.DockPanel]::SetDock($tp, [Windows.Controls.Dock]::Right)
          [void]$sub.Children.Add($tp)
        }
        $lt = ''
        $lc = $script:C.Sub
        if ($i.outShort) { $lt = $i.outShort; $lc = $script:C.Danger }
        elseif ($null -ne $i.projected) { $lt = '~{0:0}% at reset' -f [math]::Min(100, $i.projected) }
        [void]$sub.Children.Add((New-Text $lt 10.5 $lc))
        [void]$row.Children.Add($sub)
      }
      [void]$sp.Children.Add($row)
    }
  }
  $card
}

# The taskbar button: the badge and fill show the most pressing window (worst level,
# then most used), the card and its tooltip are rebuilt, and the taskbar is told to ask
# for the card again.
$script:BadgeKey = ''
$script:ThumbSeen = ''
$script:DataVersion = 0
$script:CardKey = ''
$script:CardAt = [int64]0
function Update-Taskbar([int64]$Now) {
  if (-not $script:Win) { return }
  $ti = $script:Win.TaskbarItemInfo
  if (-not $ti) { return }
  $best = $null
  foreach ($name in (Get-Shown)) {
    $p = $script:State[$name]
    if (-not $p -or $p.error) { continue }
    foreach ($w in @($p.windows)) {
      if ($w.idle -or ($w.scoped -and [double]$w.pct -le 0)) { continue }
      $i = Get-RowInfo $w $Now
      if ($i.stale) { continue }
      $rank = $script:LevelRank[$i.level]
      if (-not $best -or $rank -gt $script:LevelRank[$best.level] -or ($rank -eq $script:LevelRank[$best.level] -and $i.pct -gt $best.pct)) { $best = $i }
    }
  }
  if ($best) {
    $ti.ProgressValue = [math]::Max(0.02, [math]::Min(1.0, $best.pct / 100))
    $ti.ProgressState = @{ ok = 'Normal'; warn = 'Paused'; danger = 'Error' }[$best.level]
    # A badge only when a window runs out early or is used up. Windows 11 (build 26200)
    # draws any badge as a blue dot, as it does Outlook's unread mail, so a badge at all
    # times would be a dot that means nothing.
    $pctText = '{0:0}' -f [math]::Min(100, $best.pct)
    $key = $pctText + '|' + $best.level
    if ($best.level -ne 'danger') { $ti.Overlay = $null; $script:BadgeKey = '' }
    elseif ($key -ne $script:BadgeKey) { $ti.Overlay = New-IconImage $pctText '#FFFFFF' $script:Badge[$best.level]; $script:BadgeKey = $key }
  } else {
    $ti.ProgressState = 'None'
    $ti.Overlay = $null
    $script:BadgeKey = ''
  }
  # The card and its tooltip are made again when a reading has come in, the day has turned
  # or five minutes have passed (for the pace, which moves with the clock), not on every
  # 30-second tick: making them took a quarter of a second of the widget's only thread
  # (7 Dec 2026, the widget slow to answer).
  $cardKey = [string]$script:DataVersion + '|' + (Get-TrackDay $Now) + '|' + [bool]$script:Thumb
  if ($cardKey -ne $script:CardKey -or ($Now - $script:CardAt) -ge 300) {
    $script:CardKey = $cardKey
    $script:CardAt = $Now
    $ti.Description = (Get-SummaryText $Now -Short) -join "`n"
    if ($script:Thumb) {
      $script:Thumb.Card = New-Card $Now
      $script:Thumb.Invalidate()
    }
  }
  if ($script:Thumb) {
    $seen = $script:Thumb.LastSize + ' ' + $script:Thumb.LastError
    if ($script:Thumb.Requests -and $seen -ne $script:ThumbSeen) { $script:ThumbSeen = $seen; Write-Log ('hover card asked at ' + $seen) }
  }
}

function Switch-Hidden {
  if ($script:Win.WindowState -eq [Windows.WindowState]::Minimized) {
    $script:Win.WindowState = [Windows.WindowState]::Normal
    [void]$script:Win.Activate()
  } else { $script:Win.WindowState = [Windows.WindowState]::Minimized }
}

#region The summary window
$script:SumWin = $null
$script:SumBody = $null
$script:SumTable = $false

function New-Link([string]$Text, [scriptblock]$Action) {
  $t = New-Text $Text 12 $script:C.Link
  $t.Cursor = [Windows.Input.Cursors]::Hand
  $t.Margin = New-Thickness 16 0 0 0
  $t.VerticalAlignment = 'Center'
  $t.Tag = $Action
  $t.Add_MouseLeftButtonUp({ param($s, $e) try { & $s.Tag $s } catch { Write-Log ('summary: {0}' -f $_.Exception.Message) } })
  $t.Add_MouseEnter({ param($s, $e) $s.TextDecorations = [Windows.TextDecorations]::Underline })
  $t.Add_MouseLeave({ param($s, $e) $s.TextDecorations = $null })
  $t
}

function Add-SumText($Panel, [string]$Text, [string]$Color = '', [double]$Size = 12, [string]$Weight = 'Normal', [double]$Top = 1, [double]$Left = 0) {
  if (-not $Color) { $Color = $script:C.Sub }
  $t = New-Text $Text $Size $Color $Weight -Wrap
  $t.Margin = New-Thickness $Left $Top 0 1
  [void]$Panel.Children.Add($t)
  $t
}

function New-Dot([string]$Color) {
  $d = New-Object Windows.Shapes.Ellipse
  $d.Width = 8; $d.Height = 8; $d.Fill = Get-Brush $Color
  $d.Margin = New-Thickness 0 0 5 0
  $d.VerticalAlignment = 'Center'
  $d
}

# Each day's points of the weekly limit, Claude and Codex side by side: thin columns with
# a 2 px gap, rounded at the top only, one axis from 0, a faint grid, a legend above, and
# a tooltip over each whole day (the dataviz rules, 4 Dec 2026). Days before tracking
# began have no columns rather than columns of 0.
function New-DayChart($Days) {
  $top = 10.0
  foreach ($d in $Days) { foreach ($sn in 'claude', 'codex', 'gemini', 'grok') { $top = [math]::Max($top, [double]$d[$sn]) } }
  $top = [math]::Ceiling($top / 10) * 10
  $plotH = 110.0
  $g = New-Object Windows.Controls.Grid
  $g.Margin = New-Thickness 0 6 0 0
  foreach ($h in $plotH, -1) {
    $rd = New-Object Windows.Controls.RowDefinition
    if ($h -gt 0) { $rd.Height = New-Object Windows.GridLength($h) } else { $rd.Height = [Windows.GridLength]::Auto }
    $g.RowDefinitions.Add($rd)
  }
  $c0 = New-Object Windows.Controls.ColumnDefinition
  $c0.Width = New-Object Windows.GridLength(40)
  $g.ColumnDefinitions.Add($c0)
  foreach ($d in $Days) { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star); $g.ColumnDefinitions.Add($c) }
  foreach ($v in 0, ($top / 2), $top) {
    $y = $plotH - $v / $top * $plotH
    $ln = New-Object Windows.Controls.Border
    $ln.Height = 1
    $ln.Background = Get-Brush $script:C.Track
    $ln.VerticalAlignment = 'Top'
    $ln.Margin = New-Thickness 0 ([math]::Min($plotH - 1, $y)) 0 0
    [Windows.Controls.Grid]::SetColumn($ln, 1)
    [Windows.Controls.Grid]::SetColumnSpan($ln, $Days.Count)
    [void]$g.Children.Add($ln)
    $lb = New-Text ('{0:0}%' -f $v) 10.5 $script:C.Faint
    $lb.HorizontalAlignment = 'Right'
    $lb.VerticalAlignment = 'Top'
    $lb.Margin = New-Thickness 0 ([math]::Max(0, [math]::Min($plotH - 14, $y - 7))) 8 0
    [void]$g.Children.Add($lb)
  }
  for ($k = 0; $k -lt $Days.Count; $k++) {
    $d = $Days[$k]
    $cell = New-Object Windows.Controls.Grid
    $cell.Background = Get-Brush '#01000000'
    foreach ($h in $plotH, -1) {
      $rd = New-Object Windows.Controls.RowDefinition
      if ($h -gt 0) { $rd.Height = New-Object Windows.GridLength($h) } else { $rd.Height = [Windows.GridLength]::Auto }
      $cell.RowDefinitions.Add($rd)
    }
    $cell.ToolTip = $d.date.ToString('ddd MMM d') + ': ' + (Get-DayLine $d)
    $pair = New-Object Windows.Controls.StackPanel
    $pair.Orientation = 'Horizontal'
    $pair.HorizontalAlignment = 'Center'
    $pair.VerticalAlignment = 'Bottom'
    foreach ($s in @(foreach ($sn in (Get-Shown)) { , @([double]$d[$sn], $script:C[$script:Names[$sn]]) })) {
      $b = New-Object Windows.Controls.Border
      $b.Width = 7
      $b.Margin = New-Thickness 1 0 1 0
      $b.CornerRadius = New-Object Windows.CornerRadius(2, 2, 0, 0)
      $b.Background = Get-Brush $s[1]
      $b.VerticalAlignment = 'Bottom'
      $bh = 0
      if ($d.tracked -and $s[0] -gt 0) { $bh = [math]::Max(2, $s[0] / $top * $plotH) }
      $b.Height = $bh
      [void]$pair.Children.Add($b)
    }
    [void]$cell.Children.Add($pair)
    $lt = $d.date.ToString('ddd d')
    if ($d.isToday) { $lt = 'today' }
    $lc = $script:C.Sub
    if (-not $d.tracked) { $lc = $script:C.Faint }
    $lab = New-Text $lt 10.5 $lc
    $lab.HorizontalAlignment = 'Center'
    $lab.Margin = New-Thickness 0 4 0 0
    [Windows.Controls.Grid]::SetRow($lab, 1)
    [void]$cell.Children.Add($lab)
    [Windows.Controls.Grid]::SetColumn($cell, $k + 1)
    [Windows.Controls.Grid]::SetRowSpan($cell, 2)
    [void]$g.Children.Add($cell)
  }
  $g
}

# The same days as a table, newest first.
function New-DayTable($Days) {
  $g = New-Object Windows.Controls.Grid
  $g.Margin = New-Thickness 0 6 0 0
  # One column a provider shown (7 Dec 2026, with Grok): a fourth fixed one would be empty
  # on most PCs.
  $shown = @(Get-Shown)
  foreach ($wd in @(96) + @($shown | ForEach-Object { 62 }) + @(110, 0)) {
    $cd = New-Object Windows.Controls.ColumnDefinition
    if ($wd) { $cd.Width = New-Object Windows.GridLength($wd) } else { $cd.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star) }
    $g.ColumnDefinitions.Add($cd)
  }
  $rows = New-Object System.Collections.ArrayList
  [void]$rows.Add(@('Day') + @($shown | ForEach-Object { $script:Names[$_] }) + @('5-hour windows', 'Limits reached'))
  for ($i = $Days.Count - 1; $i -ge 0; $i--) {
    $d = $Days[$i]
    if (-not $d.tracked) { [void]$rows.Add(@($d.date.ToString('ddd MMM d')) + @($shown | ForEach-Object { '-' }) + @('-', 'not tracked yet')); continue }
    $hits = @($d.hits | ForEach-Object { $script:Names[[string]$_.provider] + ' ' + $_.label + ' ' + [DateTimeOffset]::FromUnixTimeSeconds([int64]$_.hit).LocalDateTime.ToString('h:mm tt') }) -join ', '
    [void]$rows.Add(@($d.date.ToString('ddd MMM d')) + @($shown | ForEach-Object { Format-Points $d[$_] }) + @([string]([int]$d.fives.claude + [int]$d.fives.codex + [int]$d.fives.gemini), $hits))
  }
  for ($r = 0; $r -lt $rows.Count; $r++) {
    $rd = New-Object Windows.Controls.RowDefinition
    $rd.Height = [Windows.GridLength]::Auto
    $g.RowDefinitions.Add($rd)
    for ($c = 0; $c -lt $rows[$r].Count; $c++) {
      $color = $script:C.Text
      $weight = 'Normal'
      if ($r -eq 0) { $color = $script:C.Faint; $weight = 'SemiBold' }
      $t = New-Text ([string]$rows[$r][$c]) 12 $color $weight
      $t.Margin = New-Thickness 0 2 8 2
      [Windows.Controls.Grid]::SetRow($t, $r)
      [Windows.Controls.Grid]::SetColumn($t, $c)
      [void]$g.Children.Add($t)
    }
  }
  $g
}

function Fill-Summary {
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $b = $script:SumBody
  $b.Children.Clear()
  $top = New-Object Windows.Controls.DockPanel
  $copy = New-Link 'Copy as text' { param($el) $n = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); [Windows.Clipboard]::SetText(((@(Get-SummaryText $n) + @(Get-ModelSummary $n))) -join "`r`n"); $el.Text = 'Copied' }
  $open = New-Link 'Open data folder' { Start-Process explorer.exe $script:DataDir }
  foreach ($l in $open, $copy) { [Windows.Controls.DockPanel]::SetDock($l, [Windows.Controls.Dock]::Right); [void]$top.Children.Add($l) }
  $title = New-Text 'Usage summary' 16 $script:C.Text 'SemiBold'
  $title.Inlines.Add((New-Run ('   ' + (Format-At $now)) $script:C.Faint 11.5))
  [void]$top.Children.Add($title)
  [void]$b.Children.Add($top)

  [void](Add-SumText $b 'Now' $script:C.Text 13.5 'SemiBold' 12)
  foreach ($name in (Get-Shown)) {
    $p = $script:State[$name]
    $hp = New-Object Windows.Controls.StackPanel
    $hp.Orientation = 'Horizontal'
    $hp.Margin = New-Thickness 0 6 0 1
    [void]$hp.Children.Add((New-Dot $script:C[$script:Names[$name]]))
    $ht = New-Text $script:Names[$name] 12.5 $script:C.Text 'SemiBold'
    if ($p -and $p.plan) { $ht.Inlines.Add((New-Run ('  ' + $p.plan) $script:C.Faint 11.5)) }
    [void]$hp.Children.Add($ht)
    [void]$b.Children.Add($hp)
    if (-not $p) { [void](Add-SumText $b 'reading...' $script:C.Faint); continue }
    if ($p.error) { [void](Add-SumText $b $p.error $script:C.Error) }
    foreach ($w in @($p.windows)) {
      if ($w.scoped -and [double]$w.pct -le 0) { continue }
      $i = Get-RowInfo $w $now
      $t = Add-SumText $b ('{0}  {1}' -f $w.label, (Get-LeftText $w $i -Long)) $script:C.Text 12 'Normal' 3 13
      $t.Inlines.Add((New-Run ('   ' + $i.reset) $script:C.Sub 12))
      if ($i.pace) {
        $pc = $script:C.Sub
        if ($i.level -eq 'danger') { $pc = $script:C.Danger } elseif ($i.level -eq 'warn') { $pc = $script:C.Warn }
        [void](Add-SumText $b $i.pace $pc 12 'Normal' 0 13)
      }
    }
    if ($p.extra) { [void](Add-SumText $b ('Extra usage spent: {0:N2} {1}' -f [double]$p.extra.amount, $p.extra.currency) $script:C.Sub 12 'Normal' 1 13) }
    # By model (7 Dec 2026): tokens this PC used, today and since the weekly reset (or the
    # last 7 days, as the widget's heading is set).
    $words = Get-SpanWords $name
    foreach ($r in @(Get-ModelRows $name $now)) {
      $t = Add-SumText $b (Get-ModelName $r.model) $script:C.Text 12 'Normal' 2 13
      $td = 'none today'
      if ([int64]$r.today -gt 0) { $td = (Format-Tokens $r.today) + ' tokens today' }
      $wk = (Format-Tokens $r.week) + ' ' + $words
      if ([int64]$r.week -le 0) { $wk = 'none ' + $words }
      $t.Inlines.Add((New-Run ('   ' + $td + $script:Dot + $wk) $script:C.Sub 12))
    }
  }

  if (-not ($script:Track -and $script:Track.since)) {
    [void](Add-SumText $b 'Tracking starts with the next reading.' $script:C.Faint 12 'Normal' 14)
    return
  }
  $days = @(Get-Days 14)
  [void](Add-SumText $b 'Today' $script:C.Text 13.5 'SemiBold' 16)
  [void](Add-SumText $b ('Points of each weekly limit used: ' + (Get-DayLine $days[-1])))

  $hd = New-Object Windows.Controls.DockPanel
  $hd.Margin = New-Thickness 0 16 0 0
  $label = 'Show as table'
  if ($script:SumTable) { $label = 'Show as chart' }
  $tog = New-Link $label { $script:SumTable = -not $script:SumTable; Fill-Summary }
  [Windows.Controls.DockPanel]::SetDock($tog, [Windows.Controls.Dock]::Right)
  [void]$hd.Children.Add($tog)
  [void]$hd.Children.Add((New-Text 'Each day: points of the weekly limit used' 13.5 $script:C.Text 'SemiBold'))
  [void]$b.Children.Add($hd)
  $lg = New-Object Windows.Controls.StackPanel
  $lg.Orientation = 'Horizontal'
  $lg.Margin = New-Thickness 0 4 0 0
  foreach ($name in (Get-Shown)) {
    [void]$lg.Children.Add((New-Dot $script:C[$script:Names[$name]]))
    $lt = New-Text $script:Names[$name] 11.5 $script:C.Sub
    $lt.Margin = New-Thickness 0 0 16 0
    [void]$lg.Children.Add($lt)
  }
  [void]$b.Children.Add($lg)
  if ($script:SumTable) { [void]$b.Children.Add((New-DayTable $days)) } else { [void]$b.Children.Add((New-DayChart $days)) }
  foreach ($name in (Get-Shown)) {
    $a = Get-DailyAverage $name
    if ($a) {
      $s = '{0}: {1} a day over the last {2} whole day' -f $script:Names[$name], (Format-Points $a.avg), $a.days
      if ($a.days -ne 1) { $s += 's' }
      $s += (', about {0:0}% a week at that rate' -f ($a.avg * 7))
      [void](Add-SumText $b $s $script:C.Sub 12 'Normal' 4)
    }
  }

  [void](Add-SumText $b 'Past weeks' $script:C.Text 13.5 'SemiBold' 16)
  $weeks = @(Get-PastWeeks $now)
  if (-not $weeks.Count) { [void](Add-SumText $b 'None over since tracking began.' $script:C.Faint) }
  foreach ($pw in $weeks) {
    $wc = $script:C.Sub
    if ($pw.win.hit) { $wc = $script:C.Danger }
    [void](Add-SumText $b (Get-WeekLine $pw) $wc)
  }
  [void](Add-SumText $b ('Tracking since ' + (Format-At ([int64]$script:Track.since)) + '. Each reading is kept by day for 400 days in tracking.json.') $script:C.Faint 11.5 'Normal' 16)
}

function Show-Summary {
  if ($script:SumWin) {
    Fill-Summary
    if ($script:SumWin.WindowState -eq [Windows.WindowState]::Minimized) { $script:SumWin.WindowState = [Windows.WindowState]::Normal }
    [void]$script:SumWin.Activate()
    return
  }
  $w = New-Object Windows.Window
  $w.Title = 'Usage summary'
  $w.Width = 660
  $w.SizeToContent = [Windows.SizeToContent]::Height
  $w.MaxHeight = [Windows.SystemParameters]::WorkArea.Height - 40
  $w.Background = Get-Brush $script:C.Card
  $w.Topmost = $true
  $w.ShowInTaskbar = $false
  $w.WindowStartupLocation = [Windows.WindowStartupLocation]::CenterScreen
  if ($script:Win -and $script:Win.Icon) { $w.Icon = $script:Win.Icon }
  $sv = New-Object Windows.Controls.ScrollViewer
  $sv.VerticalScrollBarVisibility = 'Auto'
  $script:SumBody = New-Object Windows.Controls.StackPanel
  $script:SumBody.Margin = New-Thickness 20 12 20 18
  $sv.Content = $script:SumBody
  $w.Content = $sv
  $w.Add_SourceInitialized({ param($s, $e) if ($script:Native) { try { [UsageWidgetNative.Thumb]::DarkTitle($s) } catch {} } })
  $w.Add_KeyDown({ param($s, $e) if ($e.Key -eq [Windows.Input.Key]::Escape) { $s.Close() } })
  $w.Add_Closed({ $script:SumWin = $null })
  $script:SumWin = $w
  Fill-Summary
  $w.Show()
}
#endregion

# The content at its own text size, every line unwrapped (one line a bar, 29 Nov 2026).
function Get-NaturalSize {
  $script:ZoomTx.ScaleX = 1
  $script:ZoomTx.ScaleY = 1
  $script:Frame.InvalidateMeasure()
  $script:Frame.Measure((New-Object Windows.Size([double]::PositiveInfinity, [double]::PositiveInfinity)))
  $script:Frame.DesiredSize
}

# The text is as large as fits the box both ways with no line wrapped; laid out at the
# box's width over that scale, the bars stretch to fill whatever width is left. The
# frame's 8 px margin sits outside the scale, hence the 16.
# Only the shown widget fits (no window in -Snapshot, none before it loads).
function Fit-Text {
  if ($script:NoFit -or -not $script:Win -or -not $script:Win.IsLoaded) { return }
  $W = $script:Win.ActualWidth
  $H = $script:Win.ActualHeight
  if ($W -le 16 -or $H -le 16) { return }
  $nat = Get-NaturalSize
  if ($nat.Width -le 16 -or $nat.Height -le 16) { return }
  $z = [math]::Min(($W - 16) / ($nat.Width - 16), ($H - 16) / ($nat.Height - 16))
  $z = [math]::Max(0.3, [math]::Min(6.0, $z))
  $script:ZoomTx.ScaleX = $z
  $script:ZoomTx.ScaleY = $z
  $script:Frame.InvalidateMeasure()
}

function Update-View {
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $script:RowMemo = @{}
  try {
    $times = @(@($script:State.claude, $script:State.codex, $script:State.gemini, $script:State.grok) | Where-Object { $_ -and $_.at } | ForEach-Object { [int64]$_.at })
    if ($script:Pending['plans']) { $script:Status = 'reading...' }
    elseif ($times.Count) { $script:Status = Format-When ($times | Measure-Object -Maximum).Maximum }
    else { $script:Status = '' }
    if ($script:Notice -and [DateTime]::UtcNow -lt $script:Notice.until) { $script:Status = $script:Notice.text }
    $script:Body.Children.Clear()
    Add-Provider $script:Body 'Claude' $script:State.claude $script:C.Claude $now $true
    Add-Provider $script:Body 'Codex' $script:State.codex $script:C.Codex $now $false
    if ($script:State.gemini) { Add-Provider $script:Body 'Gemini' $script:State.gemini $script:C.Gemini $now $false }
    if ($script:State.grok) { Add-Provider $script:Body 'Grok' $script:State.grok $script:C.Grok $now $false }
    Fit-Text
  } catch { Write-Log ('draw failed: {0}' -f $_.Exception.Message) }
  try { Update-Taskbar $now } catch { Write-Log ('taskbar: {0}' -f $_.Exception.Message) }
  finally { $script:RowMemo = $null }
}

# Compact view keeps the text size and changes the box's height to suit, rather than
# growing the text to fill the box the full view had.
function Set-Compact([bool]$On) {
  $script:State.compact = $On
  Resize-ToContent
}

# Opening or closing a provider's detail does the same (7 Dec 2026): the box grows to
# show it at the text size it has, wider too if a model's line needs it, and shrinks back.
function Set-Open([string]$Key) {
  $on = -not (Test-Open $Key)
  $list = @(([string]$script:State.open).Split(',') | Where-Object { $_ -and $_ -ne $Key })
  if ($on) { $list += $Key }
  $script:State.open = ($list -join ',')
  Resize-ToContent -Wider:$on
  if ($on) { Start-ModelScan }
}

function Resize-ToContent([switch]$Wider) {
  Save-State
  $script:NoFit = $true
  try { Update-View } finally { $script:NoFit = $false }
  if ($script:Win -and $script:Win.IsLoaded) {
    $z = $script:ZoomTx.ScaleX
    $nat = Get-NaturalSize
    $w = $script:Win.ActualWidth
    if ($Wider) { $w = [math]::Max($w, [math]::Ceiling(16 + ($nat.Width - 16) * $z)) }
    Set-BoxSize $w ([math]::Ceiling(16 + ($nat.Height - 16) * $z))
    Fit-Text
  }
}

# The model scan runs in a runspace of its own, never holding up the plan reads; the first
# one reads every log of the last 60 days, so it is given 15 minutes.
function Start-ModelScan {
  if ($script:ModelPending -or -not $script:ModelRunspace) { return }
  $ps = [powershell]::Create()
  $ps.Runspace = $script:ModelRunspace
  # Its own scope, so nothing the scan made outlives it in the runspace.
  [void]$ps.AddScript($script:ModelScan, $true).AddArgument($script:DataDir)
  $script:ModelPending = @{ ps = $ps; handle = $ps.BeginInvoke(); started = [DateTime]::UtcNow }
  $script:ModelCheck.Start()
}

function Complete-ModelScan {
  $p = $script:ModelPending
  if (-not $p) { $script:ModelCheck.Stop(); return }
  if (-not $p.handle.IsCompleted) {
    if (([DateTime]::UtcNow - $p.started).TotalMinutes -gt 15) {
      Write-Log 'model scan timed out'
      try { $p.ps.Stop() } catch {}
      $p.ps.Dispose(); $script:ModelPending = $null; $script:ModelCheck.Stop()
    }
    return
  }
  try {
    $r = @($p.ps.EndInvoke($p.handle))[-1]
    foreach ($er in $p.ps.Streams.Error) { Write-Log ('model scan error: {0}' -f $er) }
    # A long scan (the first reads 60 days of logs, 600 MB here) leaves the memory it read
    # them with; it is handed back now rather than whenever the runtime gets to it.
    if ($r -and [double]$r.secs -gt 20) { Write-Log ('model scan took {0} s' -f $r.secs); $script:FreeAfter = $true }
    if ($r -and [int]$r.bad) { Write-Log ('model scan: {0} logs unread' -f $r.bad) }
  } catch { Write-Log ('model scan failed: {0}' -f $_.Exception.Message) }
  finally { $p.ps.Dispose(); $script:ModelPending = $null; $script:ModelCheck.Stop() }
  if ($script:FreeAfter) { $script:FreeAfter = $false; [GC]::Collect(); [GC]::WaitForPendingFinalizers() }
  Read-Models
  if ([string]$script:State.open) { Update-View }
  if ($script:SumWin) { try { Fill-Summary } catch { Write-Log ('summary: {0}' -f $_.Exception.Message) } }
}

# Three reads, each in a runspace of its own and merged as it finishes (13 Dec 2026). One
# read of all four, one after another, had 75 seconds; that day Antigravity took 62 and Grok
# 90, so from 12:19 PM every read was dropped, Claude's and Codex's figures with it, and the
# widget showed them over 90 minutes old (Gord: "codex is not updating"). A tool's own time
# limit ends its read first; a read's limit here is the backstop.
$script:FetchGroups = @(
  @{ name = 'plans'; only = @('claude', 'codex'); limit = 60 },
  @{ name = 'gemini'; only = @('gemini'); limit = 110 },
  @{ name = 'grok'; only = @('grok'); limit = 140 }
)
# The reads under way, by name; set here, before -Snapshot's first drawing reads it.
$script:Pending = @{}

function Start-Fetch {
  Start-ModelScan
  foreach ($g in $script:FetchGroups) {
    # Still reading, or still stopping (its runspace runs one read at a time).
    if ($script:Pending[$g.name]) { continue }
    $ps = [powershell]::Create()
    $ps.Runspace = $script:Runspaces[$g.name]
    [void]$ps.AddScript($script:FetchScript).AddParameter('Only', [string[]]$g.only)
    $script:Pending[$g.name] = @{ ps = $ps; handle = $ps.BeginInvoke(); started = [DateTime]::UtcNow; group = $g; stopping = $false }
  }
  Update-View
  $script:Check.Start()
}

function Complete-Fetch {
  if (-not $script:Pending.Count) { $script:Check.Stop(); return }
  $merged = $false
  foreach ($name in @($script:Pending.Keys)) {
    $p = $script:Pending[$name]
    if (-not $p.handle.IsCompleted) {
      if (-not $p.stopping -and ([DateTime]::UtcNow - $p.started).TotalSeconds -gt $p.group.limit) {
        Write-Log ('{0} read timed out' -f $name)
        # Asked to stop without waiting: a stop waits for the call the read is in, and the
        # widget's only thread would wait with it. Its tools keep their last reading, marked.
        try { [void]$p.ps.BeginStop($null, $null) } catch {}
        $p.stopping = $true
        $r = @{ at = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
        foreach ($n in $p.group.only) { $r[$n] = @{ ok = $false; error = 'Usage read timed out' } }
        Merge-Reading $r
        $merged = $true
      }
      continue
    }
    $script:Pending.Remove($name)
    try {
      if (-not $p.stopping) {
        $out = $p.ps.EndInvoke($p.handle)
        foreach ($er in $p.ps.Streams.Error) { Write-Log ('{0} read error: {1}' -f $name, $er) }
        $res = @($out)[-1]
        if ($res) { Merge-Reading $res; $merged = $true }
      }
    } catch { Write-Log ('{0} read failed: {1}' -f $name, $_.Exception.Message) }
    finally { $p.ps.Dispose() }
  }
  if (-not $script:Pending.Count) { $script:Check.Stop() }
  if ($merged) {
    Update-View
    if ($script:SumWin) { try { Fill-Summary } catch { Write-Log ('summary: {0}' -f $_.Exception.Message) } }
  }
}

#region Updates (7 Dec 2026): a daily look at the latest release, and the update on a click
# A short line in place of the last reading's time, for about 15 seconds.
$script:Notice = $null
function Show-Notice([string]$Text) {
  $script:Notice = @{ text = $Text; until = [DateTime]::UtcNow.AddSeconds(15) }
  Update-View
}

function Get-VersionOf([string]$Text) {
  $v = $null
  if ([version]::TryParse(([string]$Text).Trim().TrimStart('v'), [ref]$v)) { return $v }
  return $null
}

function Test-UpdateReady {
  $l = Get-VersionOf ([string]$script:State.latest)
  return [bool]($l -and $l -gt (Get-VersionOf $script:Version))
}

# One read a day, in the background: the WebClient's own task, finished on the clock's
# tick, so the window never waits on GitHub. A manual check reads at once and says what it
# found.
$script:UpdateTask = $null
function Start-UpdateCheck([switch]$Now) {
  if ($script:UpdateTask) { return }
  $at = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  if (-not $Now -and ($at - [int64]$script:State.checkedAt) -lt 86400) { return }
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $wc = New-Object System.Net.WebClient
    $wc.Headers['User-Agent'] = 'usage-widget/' + $script:Version
    $script:UpdateTask = @{ wc = $wc; task = $wc.DownloadStringTaskAsync($script:UpdateFrom + '/version.txt'); manual = [bool]$Now; started = [DateTime]::UtcNow }
    $script:UpdateTimer.Start()
    if ($Now) { Show-Notice 'checking for an update...' }
  } catch { Write-Log ('update check: {0}' -f $_.Exception.Message) }
}

function Complete-UpdateCheck {
  $u = $script:UpdateTask
  if (-not $u) { $script:UpdateTimer.Stop(); return }
  if (-not $u.task.IsCompleted) {
    if (([DateTime]::UtcNow - $u.started).TotalSeconds -gt 60) {
      $script:UpdateTimer.Stop()
      try { $u.wc.CancelAsync() } catch {}
      $u.wc.Dispose(); $script:UpdateTask = $null
      Write-Log 'update check timed out'
      if ($u.manual) { Show-Notice 'could not check for an update' }
    }
    return
  }
  $script:UpdateTimer.Stop()
  $script:UpdateTask = $null
  $u.wc.Dispose()
  $found = $null
  if ($u.task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion) { $found = Get-VersionOf $u.task.Result }
  if (-not $found) {
    $why = 'not a version'
    if ($u.task.Exception) { $why = $u.task.Exception.GetBaseException().Message }
    Write-Log ('update check: {0}' -f $why)
    if ($u.manual) { Show-Notice 'could not check for an update' }
    return
  }
  $script:State.latest = $found.ToString()
  $script:State.checkedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  Save-State
  if (Test-UpdateReady) { Write-Log ('update available: v{0}' -f $found) }
  if ($u.manual) {
    if (Test-UpdateReady) { Show-Notice ('v{0} is out: click the download icon' -f $found) }
    else { Show-Notice ('up to date (v{0})' -f $script:Version) }
  } elseif (Test-UpdateReady) { Update-View }
}

# install.ps1 does the update, the same steps as a first install, in a console of its own
# with no window. It downloads and checks the new copy first, then closes this widget the
# way Exit does, so a failed download leaves it running and says so. It runs from the copy
# kept beside the widget, never as a command line that downloads a script and runs it:
# that is what malware does, and Defender refused it with Access is denied (7 Dec 2026).
function Start-Update {
  $inst = Join-Path (Split-Path $script:Self) 'install.ps1'
  if (-not (Test-Path $inst)) { Show-Notice 'install.ps1 is missing: run the install line again'; return }
  Start-Process -FilePath (Join-Path $env:WINDIR 'System32\conhost.exe') -ArgumentList ('--headless powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "' + $inst + '" -Quiet')
  Write-Log ('update to v{0} started' -f $script:State.latest)
  Show-Notice 'updating...'
}

function Get-UpdateHeader {
  if ($script:UpdateTask) { return 'Checking for an update...' }
  if (Test-UpdateReady) { return ('Update to v{0}' -f $script:State.latest) }
  return ('Check for update (v{0})' -f $script:Version)
}
#endregion

# The frame: the two providers, nothing else. The title line, the footer and the extra
# usage line went into the provider headers on 29 Nov 2026: the text is sized to fill the
# box, so every line of chrome taken out leaves the text more of the height (asked for
# bigger text).
$script:Frame = New-Object Windows.Controls.Border
$script:Frame.CornerRadius = New-Object Windows.CornerRadius(10)
$script:Frame.Background = Get-Brush $script:C.Bg
$script:Frame.BorderBrush = Get-Brush $script:C.Edge
$script:Frame.BorderThickness = New-Thickness 1 1 1 1
$script:Frame.Padding = New-Thickness 10 6 10 8
$script:Frame.Margin = New-Thickness 8 8 8 8
$shadow = New-Object Windows.Media.Effects.DropShadowEffect
$shadow.BlurRadius = 14; $shadow.ShadowDepth = 2; $shadow.Opacity = 0.45
$script:Frame.Effect = $shadow
$script:Body = New-Object Windows.Controls.StackPanel
$script:Frame.Child = $script:Body
$script:Status = ''

if ($Snapshot) {
  $res = & $script:FetchScript
  Merge-Reading $res
  try { $null = & $script:ModelScan $script:DataDir; Read-Models } catch { Write-Log ('model scan: {0}' -f $_.Exception.Message) }
  Update-View
  $stage = New-Object Windows.Controls.Grid
  $stage.Background = Get-Brush '#FF3B4654'
  [void]$stage.Children.Add($script:Frame)
  $stage.Measure((New-Object Windows.Size([double]::PositiveInfinity, [double]::PositiveInfinity)))
  $stage.Arrange((New-Object Windows.Rect(0, 0, $stage.DesiredSize.Width, $stage.DesiredSize.Height)))
  $stage.UpdateLayout()
  $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]($stage.ActualWidth * 2), [int]($stage.ActualHeight * 2), 192, 192, [Windows.Media.PixelFormats]::Pbgra32)
  $bmp.Render($stage)
  Save-Png $bmp $Snapshot
  "Saved $Snapshot"
  $base = $Snapshot -replace '\.png$', ''
  # Every provider open, as a click on each name shows it (x.open.png; nothing is saved).
  $keepOpen = $script:State.open
  $script:State.open = 'claude,codex,gemini,grok'
  Update-View
  $stage.Measure((New-Object Windows.Size([double]::PositiveInfinity, [double]::PositiveInfinity)))
  $stage.Arrange((New-Object Windows.Rect(0, 0, $stage.DesiredSize.Width, $stage.DesiredSize.Height)))
  $stage.UpdateLayout()
  $obmp = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]($stage.ActualWidth * 2), [int]($stage.ActualHeight * 2), 192, 192, [Windows.Media.PixelFormats]::Pbgra32)
  $obmp.Render($stage)
  Save-Png $obmp "$base.open.png"
  "Saved $base.open.png"
  $script:State.open = $keepOpen
  Update-View
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  # The card at the size Windows 11 asks for on a 100% screen, as it will be seen.
  if (Initialize-Native) {
    Save-Png ([UsageWidgetNative.Thumb]::RenderCard((New-Card $now), 200, 108)) "$base.card.png"
    "Saved $base.card.png"
  }
  $script:SumBody = New-Object Windows.Controls.StackPanel
  $script:SumBody.Margin = New-Thickness 20 12 20 18
  Fill-Summary
  $sb = New-Object Windows.Controls.Border
  $sb.Background = Get-Brush $script:C.Card
  $sb.Width = 660
  $sb.Child = $script:SumBody
  $sb.Measure((New-Object Windows.Size([double]::PositiveInfinity, [double]::PositiveInfinity)))
  $sb.Arrange((New-Object Windows.Rect(0, 0, $sb.DesiredSize.Width, $sb.DesiredSize.Height)))
  $sb.UpdateLayout()
  $sbmp = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]($sb.ActualWidth * 1.5), [int]($sb.ActualHeight * 1.5), 144, 144, [Windows.Media.PixelFormats]::Pbgra32)
  $sbmp.Render($sb)
  Save-Png $sbmp "$base.summary.png"
  "Saved $base.summary.png"
  return
}

# One copy at a time. A second start (the Start menu or a pinned icon pressed while the
# widget runs) tells the running one to come back on screen and read again, then ends:
# before 1 Dec 2026 it ended silently, so pressing the icon seemed to do nothing.
$script:ShowName = 'Local\UsageWidget-ClaudeCodex-Show'
$script:Mutex = New-Object System.Threading.Mutex($false, $script:MutexName)
$owned = $false
try { $owned = $script:Mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) {
  # A running copy older than this has no such signal; then there is nothing to tell.
  try { $ev = [System.Threading.EventWaitHandle]::OpenExisting($script:ShowName); [void]$ev.Set(); $ev.Dispose() } catch {}
  return
}
$script:ShowEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, $script:ShowName)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# The process's AppUserModelID, before any window: its button and the pinned icon are then
# one (Set-ShortcutIds). Until 4 Dec 2026 the window had no taskbar button at all, and
# hovering the pinned icon showed only its name.
if (Initialize-Native) {
  try { [UsageWidgetNative.AppId]::SetProcess($script:AppId) } catch { Write-Log ('app id: {0}' -f $_.Exception.Message) }
}

# Resizing fits the content to the box the person drags out: the text grows or shrinks to
# fill it and the lines wrap to its width. Two earlier tries on 29 Nov 2026 each did half:
# one scaled the whole layout (line breaks fixed), one stretched it (text size fixed); the
# person wanted the text size and the wrap both to follow the size.
$script:BaseW = 316
$script:NoFit = $false
$script:ZoomTx = New-Object Windows.Media.ScaleTransform(1, 1)
$script:Frame.LayoutTransform = $script:ZoomTx

# With no size kept, the content's own size; with only a width kept, the height that suits it.
Update-View
$nat0 = Get-NaturalSize
$w0 = [math]::Ceiling($nat0.Width)
if ($script:State.width) { $w0 = [math]::Max(150, [math]::Min(2400, [double]$script:State.width)) }
$h0 = $null
if ($script:State.height) { $h0 = [math]::Max(80, [math]::Min(2000, [double]$script:State.height)) }
if (-not $h0) { $h0 = [math]::Ceiling(16 + ($nat0.Height - 16) * ($w0 - 16) / [math]::Max(1, $nat0.Width - 16)) }

$script:Win = New-Object Windows.Window
$script:Win.WindowStyle = [Windows.WindowStyle]::None
$script:Win.AllowsTransparency = $true
# Not fully transparent: a layered window's clear pixels let the mouse through, and the
# 8 px margin round the frame is where the resize border has to catch it.
$script:Win.Background = Get-Brush '#01000000'
$script:Win.Topmost = $true
$script:Win.ShowInTaskbar = $true
$script:Win.ResizeMode = [Windows.ResizeMode]::CanResize
try {
  $ico = [System.Drawing.Icon]::ExtractAssociatedIcon((Join-Path $env:WINDIR 'System32\perfmon.exe'))
  $script:Win.Icon = [Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ico.Handle, [Windows.Int32Rect]::Empty, [Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
} catch { Write-Log ('icon: {0}' -f $_.Exception.Message) }

# The taskbar button's badge, fill, tooltip and the buttons under the hover card. The
# buttons' glyphs are drawn as given, so dark on a light taskbar and white on a dark one.
$glyphInk = '#FFFFFF'
try { if ((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).SystemUsesLightTheme -eq 1) { $glyphInk = '#303030' } } catch {}
$ti = New-Object System.Windows.Shell.TaskbarItemInfo
foreach ($tb in @(
    @(0xE72C, 'Refresh now', $false, { Start-Fetch }),
    @(0xE9D2, 'Summary', $true, { Show-Summary }),
    @(0xE921, 'Show or hide the widget', $true, { Switch-Hidden }))) {
  $b = New-Object System.Windows.Shell.ThumbButtonInfo
  $b.ImageSource = New-IconImage ([string][char]$tb[0]) $glyphInk -Glyph
  $b.Description = $tb[1]
  $b.DismissWhenClicked = $tb[2]
  $b.CommandParameter = $tb[3]
  $b.Add_Click({ param($s, $e) try { & $s.CommandParameter } catch { Write-Log ('taskbar button: {0}' -f $_.Exception.Message) } })
  [void]$ti.ThumbButtonInfos.Add($b)
}
$script:Win.TaskbarItemInfo = $ti
$script:Thumb = $null
$script:Win.Add_SourceInitialized({
    if ($script:Native) { try { $script:Thumb = [UsageWidgetNative.Thumb]::new($script:Win) } catch { Write-Log ('hover card: {0}' -f $_.Exception.Message) } }
  })
# Win+Up would fill the screen with text six times its size: a widget is never maximized.
$script:Win.Add_StateChanged({ if ($script:Win.WindowState -eq [Windows.WindowState]::Maximized) { $script:Win.WindowState = [Windows.WindowState]::Normal } })
$script:Win.MinWidth = 150
$script:Win.MinHeight = 80
$script:Win.MaxWidth = 2400
$script:Win.MaxHeight = 2000
$script:Win.SizeToContent = [Windows.SizeToContent]::Manual
$script:Win.Width = $w0
$script:Win.Height = $h0
$script:Win.Title = 'Plan usage'
$script:Win.Content = $script:Frame

# A borderless window has no resize edges of its own; WindowChrome gives it all eight.
$chrome = New-Object System.Windows.Shell.WindowChrome
$chrome.CaptionHeight = 0
$chrome.ResizeBorderThickness = New-Thickness 8 8 8 8
$chrome.GlassFrameThickness = New-Thickness 0 0 0 0
$chrome.CornerRadius = New-Object Windows.CornerRadius(0)
$chrome.UseAeroCaptionButtons = $false
[System.Windows.Shell.WindowChrome]::SetWindowChrome($script:Win, $chrome)

# Last place it was left, if that is still on a screen; else the top right corner.
function Test-OnScreen([double]$L, [double]$T) {
  $vl = [Windows.SystemParameters]::VirtualScreenLeft; $vt = [Windows.SystemParameters]::VirtualScreenTop
  $vw = [Windows.SystemParameters]::VirtualScreenWidth; $vh = [Windows.SystemParameters]::VirtualScreenHeight
  return ($L -ge $vl - 200 -and $L -le $vl + $vw - 100 -and $T -ge $vt - 10 -and $T -le $vt + $vh - 60)
}
$wa = [Windows.SystemParameters]::WorkArea
$left = $wa.Right - $w0
$top = $wa.Top
if ($null -ne $script:State.left -and $null -ne $script:State.top) {
  $l = [double]$script:State.left; $t = [double]$script:State.top
  if (Test-OnScreen $l $t) { $left = $l; $top = $t }
}
$script:Win.WindowStartupLocation = [Windows.WindowStartupLocation]::Manual
$script:Win.Left = $left
$script:Win.Top = $top

$script:Frame.Add_MouseLeftButtonDown({
    param($s, $e)
    if ($e.ClickCount -eq 2) { Set-Compact (-not [bool]$script:State.compact); return }
    try { $script:Win.DragMove(); Save-State } catch {}
  })

function Set-BoxSize([double]$W, [double]$H) {
  $script:Win.Width = [math]::Max(150, [math]::Min(2400, [math]::Round($W)))
  $script:Win.Height = [math]::Max(80, [math]::Min(2000, [math]::Round($H)))
  $script:State.width = $script:Win.Width
  $script:State.height = $script:Win.Height
  Save-State
}

function Reset-Size { $nat = Get-NaturalSize; Set-BoxSize ([math]::Ceiling($nat.Width)) ([math]::Ceiling($nat.Height)); Fit-Text }

# The text is fitted on every step of a drag; the size is saved once the mouse is let go.
function Complete-Resize {
  if ([System.Windows.Forms.Control]::MouseButtons -ne [System.Windows.Forms.MouseButtons]::None) { return }
  $script:SizeTimer.Stop()
  $script:State.width = [math]::Round($script:Win.ActualWidth)
  $script:State.height = [math]::Round($script:Win.ActualHeight)
  Save-State
}
$script:SizeTimer = New-Object Windows.Threading.DispatcherTimer
$script:SizeTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$script:SizeTimer.Add_Tick({ try { Complete-Resize } catch { $script:SizeTimer.Stop(); Write-Log ('resize: {0}' -f $_.Exception.Message) } })
$script:Win.Add_SizeChanged({
    try { Fit-Text } catch { Write-Log ('fit: {0}' -f $_.Exception.Message) }
    $script:SizeTimer.Start()
  })

# Ctrl + wheel grows or shrinks the whole box a tenth a notch, and the text with it.
$script:Win.Add_PreviewMouseWheel({
    param($s, $e)
    if (([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control) -eq 0) { return }
    $e.Handled = $true
    $f = 1.1
    if ($e.Delta -lt 0) { $f = 1 / 1.1 }
    Set-BoxSize ($script:Win.ActualWidth * $f) ($script:Win.ActualHeight * $f)
  })

function New-MenuItem([string]$Header, [scriptblock]$Action) {
  $m = New-Object Windows.Controls.MenuItem
  $m.Header = $Header
  $m.Tag = $Action
  $m.Add_Click({ param($s, $e) try { & $s.Tag } catch { Write-Log ('menu: {0}' -f $_.Exception.Message) } })
  $m
}
$menu = New-Object Windows.Controls.ContextMenu
$script:MiCompact = New-MenuItem 'Compact view' { Set-Compact (-not [bool]$script:State.compact) }
$script:MiStartup = New-MenuItem 'Start at sign-in' { Set-StartAtSignIn (-not (Test-StartAtSignIn)) }
$script:MiUpdate = New-MenuItem 'Check for update' { if (Test-UpdateReady) { Start-Update } else { Start-UpdateCheck -Now } }
foreach ($m in (New-MenuItem 'Refresh now' { Start-Fetch }), (New-MenuItem 'Summary' { Show-Summary }), $script:MiCompact, (New-MenuItem 'Reset size' { Reset-Size }),
  (New-MenuItem 'Hide to taskbar' { $script:Win.WindowState = [Windows.WindowState]::Minimized }), $script:MiStartup,
  (New-MenuItem 'Open data folder' { Start-Process explorer.exe $script:DataDir }), $script:MiUpdate) { [void]$menu.Items.Add($m) }
[void]$menu.Items.Add((New-Object Windows.Controls.Separator))
[void]$menu.Items.Add((New-MenuItem 'Exit' { $script:Win.Close() }))
$menu.Add_Opened({
    $script:MiCompact.IsChecked = [bool]$script:State.compact; $script:MiStartup.IsChecked = (Test-StartAtSignIn)
    $script:MiUpdate.Header = Get-UpdateHeader; $script:MiUpdate.IsEnabled = -not $script:UpdateTask
  })
$script:Frame.ContextMenu = $menu

# One runspace a read (Start-Fetch), each kept from read to read: Grok's remembers its last read.
$script:Runspaces = @{}
foreach ($g in $script:FetchGroups) { $rs = [runspacefactory]::CreateRunspace(); $rs.Open(); $script:Runspaces[$g.name] = $rs }
$script:ModelRunspace = [runspacefactory]::CreateRunspace()
$script:ModelRunspace.Open()
$script:ModelPending = $null
$script:ModelCheck = New-Object Windows.Threading.DispatcherTimer
$script:ModelCheck.Interval = [TimeSpan]::FromSeconds(2)
$script:ModelCheck.Add_Tick({ Complete-ModelScan })
$script:Check = New-Object Windows.Threading.DispatcherTimer
$script:Check.Interval = [TimeSpan]::FromMilliseconds(400)
$script:Check.Add_Tick({ Complete-Fetch })
$script:Poll = New-Object Windows.Threading.DispatcherTimer
$script:Poll.Interval = [TimeSpan]::FromMinutes($script:PollMinutes)
$script:Poll.Add_Tick({ Start-Fetch })
$script:Clock = New-Object Windows.Threading.DispatcherTimer
$script:Clock.Interval = [TimeSpan]::FromSeconds(30)
$script:Clock.Add_Tick({ if (-not $script:Pending['plans']) { Update-View } })
$script:UpdateTimer = New-Object Windows.Threading.DispatcherTimer
$script:UpdateTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:UpdateTimer.Add_Tick({ try { Complete-UpdateCheck } catch { $script:UpdateTimer.Stop(); $script:UpdateTask = $null; Write-Log ('update check: {0}' -f $_.Exception.Message) } })
# The daily look rides on the poll: it reads only when a day has passed since the last.
$script:Poll.Add_Tick({ try { Start-UpdateCheck } catch { Write-Log ('update check: {0}' -f $_.Exception.Message) } })

# A second start's signal: back on a screen if it was left off one (a monitor unplugged),
# in front, and a fresh read, which shows "reading..." so the press is seen to work.
function Show-Widget {
  if ($script:Win.WindowState -eq [Windows.WindowState]::Minimized) { $script:Win.WindowState = [Windows.WindowState]::Normal }
  if (-not (Test-OnScreen $script:Win.Left $script:Win.Top)) {
    $wa = [Windows.SystemParameters]::WorkArea
    $script:Win.Left = $wa.Right - $script:Win.ActualWidth
    $script:Win.Top = $wa.Top
    Save-State
  }
  $script:Win.Topmost = $false; $script:Win.Topmost = $true
  [void]$script:Win.Activate()
  Start-Fetch
  Write-Log 'shown by a second start'
}
$script:Wake = New-Object Windows.Threading.DispatcherTimer
$script:Wake.Interval = [TimeSpan]::FromMilliseconds(500)
$script:Wake.Add_Tick({ if ($script:ShowEvent.WaitOne(0)) { try { Show-Widget } catch { Write-Log ('show: {0}' -f $_.Exception.Message) } } })

$script:Win.Add_Loaded({
    Fit-Text; Start-Fetch; $script:Poll.Start(); $script:Clock.Start(); $script:Wake.Start()
    try { Start-UpdateCheck } catch { Write-Log ('update check: {0}' -f $_.Exception.Message) }
    try { Set-ShortcutIds } catch { Write-Log ('taskbar ids: {0}' -f $_.Exception.Message) }
  })
$script:Win.Add_Closing({
    Save-State; Save-History; Save-Tracking
    if ($script:SumWin) { try { $script:SumWin.Close() } catch {} }
  })

Update-View
Write-Log 'widget started'
try { [void]$script:Win.ShowDialog() }
catch { Write-Log ('widget stopped: {0}' -f $_.Exception.Message) }
finally {
  foreach ($t in $script:Poll, $script:Clock, $script:Check, $script:Wake, $script:ModelCheck, $script:UpdateTimer) { try { $t.Stop() } catch {} }
  if ($script:ModelPending) { try { $script:ModelPending.ps.Stop() } catch {} }
  # Not waited for: a read still in a tool's call would hold the widget open.
  foreach ($rs in $script:Runspaces.Values) { try { [void]$rs.CloseAsync() } catch {} }
  try { $script:ModelRunspace.Close() } catch {}
  try { $script:ShowEvent.Dispose() } catch {}
  try { $script:Mutex.ReleaseMutex() } catch {}
  Write-Log 'widget closed'
}
#endregion
