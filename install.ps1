<#
  Installs or updates the usage widget from the latest release of
  https://github.com/B2CPROS/usage-widget. The same command does both:

    irm https://github.com/B2CPROS/usage-widget/releases/latest/download/install.ps1 | iex

  It downloads UsageWidget.ps1 and this installer and checks both (each must parse as
  PowerShell and be what it says) before it touches anything. Only then does it close a
  running widget the way Exit does, so its size and place are kept, put both in
  %LOCALAPPDATA%\UsageWidget\app, set the Start menu and sign-in shortcuts and start it.
  A failed download stops with a message and leaves the running widget as it was. It
  changes no PC setting: the script policy is set for the widget's own process only.

  The copy kept beside the widget is what the widget's Update runs, with -Quiet: no
  output, and a problem shown in a message box, since that run has no console.
  USAGE_WIDGET_FROM, if set, is read in place of the release's address (a test against a
  local server). Plain ASCII on purpose, like the widget.
#>
param([switch]$Quiet)

& {
  param([bool]$Quiet)
  $ErrorActionPreference = 'Stop'
  $from = 'https://github.com/B2CPROS/usage-widget/releases/latest/download'
  if ($env:USAGE_WIDGET_FROM) { $from = $env:USAGE_WIDGET_FROM.TrimEnd('/') }
  $dir = Join-Path $env:LOCALAPPDATA 'UsageWidget\app'
  # Each file, the line that shows it is the right one, and where it goes.
  $files = @(
    @{ name = 'UsageWidget.ps1'; mark = '$script:Version = '; new = (Join-Path $dir 'UsageWidget.new.ps1') },
    @{ name = 'install.ps1'; mark = 'USAGE_WIDGET_FROM'; new = (Join-Path $dir 'install.new.ps1') })
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    New-Item -ItemType Directory -Force $dir | Out-Null
    $wc = New-Object Net.WebClient
    $wc.Headers['User-Agent'] = 'usage-widget-installer'
    try {
      foreach ($f in $files) {
        try { $wc.DownloadFile("$from/$($f.name)", $f.new) }
        catch { throw ('Could not download {0} ({1}). Nothing was changed.' -f $f.name, $_.Exception.GetBaseException().Message) }
      }
    } finally { $wc.Dispose() }

    foreach ($f in $files) {
      Unblock-File $f.new
      $errs = $null
      [void][Management.Automation.Language.Parser]::ParseFile($f.new, [ref]$null, [ref]$errs)
      if ($errs.Count -or (Get-Item $f.new).Length -lt 1000 -or -not (Select-String -Path $f.new -SimpleMatch -Quiet $f.mark)) {
        throw ('The downloaded {0} failed its check. Nothing was changed.' -f $f.name)
      }
    }

    # Close a running widget as Exit does (it saves its place and size), then wait for it.
    if (-not ('UsageWidgetInstall.Win' -as [type])) {
      Add-Type -Namespace UsageWidgetInstall -Name Win -MemberDefinition '[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t); [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);'
    }
    $h = [UsageWidgetInstall.Win]::FindWindow([NullString]::Value, 'Plan usage')
    if ($h -ne [IntPtr]::Zero) { [void][UsageWidgetInstall.Win]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
    $running = { @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' AND CommandLine LIKE '%UsageWidget.ps1%'") }
    $until = (Get-Date).AddSeconds(15)
    while (@(& $running).Count -and (Get-Date) -lt $until) { Start-Sleep -Milliseconds 500 }
    & $running | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

    # A running script is read whole when it starts, so this installer can replace itself.
    foreach ($f in $files) { Move-Item $f.new (Join-Path $dir $f.name) -Force }
    $out = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $dir 'UsageWidget.ps1') -Install
    if ($LASTEXITCODE) { throw ('The widget did not start: {0}' -f ($out -join ' ')) }
    if (-not $Quiet) { 'Usage widget installed and running.' }
  } catch {
    foreach ($f in $files) { if (Test-Path $f.new) { Remove-Item $f.new -Force -ErrorAction SilentlyContinue } }
    if (-not $Quiet) { throw }
    Add-Type -AssemblyName PresentationFramework
    [void][Windows.MessageBox]::Show($_.Exception.Message, 'Usage widget update', 'OK', 'Warning')
  }
} ([bool]$Quiet)
