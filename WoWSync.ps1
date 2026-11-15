# WoW Sync - keeps WoW Forever addons and settings in step between PCs via Gitea.
#
# Layout: this script lives at the root of a git clone of the settings repo.
#   forever\Interface\AddOns   <- mirror of the game's Interface\AddOns
#   forever\WTF                <- mirror of the game's WTF (minus per-PC files)
#
# Push = copy game -> repo, commit, upload.  Pull = download, copy repo -> game.
# Per-PC files (graphics/resolution in Config.wtf, controller files, *.old)
# are never copied in either direction.
#
# Run with no arguments for the window, or:  WoWSync.ps1 -Action push|pull [-Yes]

param(
    [ValidateSet('', 'push', 'pull')] [string]$Action = '',
    [switch]$Yes
)

$ErrorActionPreference = 'Stop'

$Core = @'
$script:Repo        = $sync.Repo
$script:Flavor      = 'forever'
$script:Data        = Join-Path $Repo $Flavor
$script:AppDir      = Join-Path $env:LOCALAPPDATA 'WoWSync'
$script:SettingsFile = Join-Path $AppDir 'settings.json'
$script:BackupRoot  = Join-Path $AppDir 'backups'
$script:Folders     = @('Interface\AddOns', 'WTF')
$script:WtfExclude  = @('Config.wtf', '*.old', '*.bak', 'cache.md5', 'GamePadConfig*.json', 'gamecontrollerdb.txt')
$script:GameProcs   = @('Wow', 'WowClassic', 'WowT', 'WowB')

function Log([string]$m) { $sync.Log.Enqueue($m) }

function Load-Settings {
    $s = @{ GameDir = $null; LastSync = $null; LastAction = $null }
    if (Test-Path $SettingsFile) {
        $j = Get-Content $SettingsFile -Raw | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) { $s[$p.Name] = $p.Value }
    }
    return $s
}

function Save-Settings($s) {
    New-Item -ItemType Directory -Force $AppDir | Out-Null
    ($s | ConvertTo-Json) | Set-Content $SettingsFile -Encoding UTF8
}

function Invoke-Git {
    # Plain function on purpose: git flags like -q/-m must not bind as PowerShell parameters.
    $quiet = $false
    $gitArgs = @($args)
    if ($gitArgs.Count -and $gitArgs[0] -eq '-Quiet') { $quiet = $true; $gitArgs = @($gitArgs | Select-Object -Skip 1) }
    $eap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = & git -C $Repo -c core.autocrlf=false -c core.safecrlf=false -c core.longpaths=true `
            -c user.name=WoWSync -c "user.email=wowsync@$env:COMPUTERNAME" -c http.postBuffer=524288000 @gitArgs 2>&1
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $eap }
    $lines = @($out | ForEach-Object { "$_" } | Where-Object { $_ -and $_ -notmatch 'unencrypted HTTP|aka\.ms/gcm' })
    if (-not $quiet -or $code -ne 0) { foreach ($l in $lines) { Log "    $l" } }
    if ($code -ne 0) { throw "git $($gitArgs[0]) failed (exit $code)" }
    return $lines
}

function Test-Ref([string]$ref) {
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & git -C $Repo rev-parse --verify -q $ref *> $null
    $ok = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $eap
    return $ok
}

function Count-Commits([string]$range) { [int](Invoke-Git -Quiet rev-list --count $range | Select-Object -Last 1) }

function Assert-Ready {
    $running = Get-Process -Name $GameProcs -ErrorAction SilentlyContinue
    if ($running) { throw 'World of Warcraft is running. Close the game first (it rewrites settings when it exits).' }
    $s = Load-Settings
    if (-not $s.GameDir -or -not (Test-Path (Join-Path $s.GameDir 'Wow.exe'))) {
        throw 'The game folder is not set. Pick your _forever_ folder first.'
    }
    $script:Game = $s.GameDir
    return $s
}

# Copy one tree onto another, deleting extras. Per-PC files are excluded,
# and robocopy leaves excluded files alone at the destination too.
function Mirror([string]$from, [string]$to) {
    foreach ($sub in $Folders) {
        $src = Join-Path $from $sub
        $dst = Join-Path $to $sub
        if (-not (Test-Path $src)) { Log "  (skipping $sub - not found in source)"; continue }
        $a = @($src, $dst, '/MIR', '/R:1', '/W:1', '/MT:8', '/NFL', '/NDL', '/NJH', '/NJS', '/NP')
        if ($sub -eq 'WTF') { $a += '/XF'; $a += $WtfExclude }
        $out = & robocopy @a
        if ($LASTEXITCODE -ge 8) {
            $out | Where-Object { $_ } | Select-Object -Last 15 | ForEach-Object { Log "    $_" }
            throw "Copying $sub failed (robocopy code $LASTEXITCODE). If it says access denied, run WoW Sync as administrator."
        }
    }
}

function Snapshot([string]$message) {
    Mirror $Game $Data
    Invoke-Git -Quiet add -A -- $Flavor | Out-Null
    $changes = @(Invoke-Git -Quiet status --porcelain -- $Flavor)
    if ($changes.Count -gt 0) {
        Invoke-Git -Quiet commit -q -m $message | Out-Null
    }
    return $changes.Count
}

function Get-SyncState {
    $st = @{ HasRemote = (Test-Ref 'refs/remotes/origin/main'); RemoteAhead = 0; LocalAhead = 0; RemoteInfo = '' }
    $hasHead = Test-Ref 'HEAD'
    if ($st.HasRemote) {
        $st.RemoteInfo = (Invoke-Git -Quiet log -1 '--format=%s' origin/main | Select-Object -Last 1)
        if ($hasHead) {
            $st.RemoteAhead = Count-Commits 'HEAD..origin/main'
            $st.LocalAhead  = Count-Commits 'origin/main..HEAD'
        } else {
            $st.RemoteAhead = 1
        }
    } elseif ($hasHead) {
        $st.LocalAhead = Count-Commits 'HEAD'
    }
    return $st
}

function Stamp { Get-Date -Format 'yyyy-MM-dd HH:mm' }

function Phase-PushPrepare {
    $null = Assert-Ready
    Log 'Copying addons and settings from the game...'
    $n = Snapshot "Push from $env:COMPUTERNAME - $(Stamp)"
    if ($n -gt 0) { Log "  $n changed files saved." } else { Log '  Nothing changed since the last sync.' }
    Log 'Checking Gitea...'
    Invoke-Git -Quiet fetch origin | Out-Null
    $sync.State = Get-SyncState
}

function Phase-PushFinish {
    $s = Assert-Ready
    $st = $sync.State
    if ($st.RemoteAhead -gt 0) {
        Log 'Keeping this PC''s version over the newer one on Gitea...'
        Invoke-Git -Quiet merge -s ours --no-edit -m "Push from $env:COMPUTERNAME - $(Stamp) (replaces: $($st.RemoteInfo))" origin/main | Out-Null
    }
    Log 'Uploading to Gitea (the first upload is large and can take a few minutes)...'
    Invoke-Git push -u origin HEAD:main | Out-Null
    $s.LastSync = Stamp; $s.LastAction = 'push'
    Save-Settings $s
    Log 'Done. Gitea now has this PC''s addons and settings.'
}

function Phase-PullPrepare {
    $null = Assert-Ready
    Log 'Checking Gitea...'
    Invoke-Git -Quiet fetch origin | Out-Null
    if (-not (Test-Ref 'refs/remotes/origin/main')) {
        throw 'Gitea has nothing yet. Push from the PC that has your setup first.'
    }
    Log 'Checking this PC for unsynced changes...'
    $n = Snapshot "Snapshot from $env:COMPUTERNAME before pull - $(Stamp)"
    $sync.State = Get-SyncState
    $sync.State.LocalFiles = $n
}

function Phase-PullFinish {
    $s = Assert-Ready
    $st = $sync.State
    $first = -not $s.LastSync
    $stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
    $bk = Join-Path $BackupRoot $stamp
    Log "Backing up this PC's current settings to $bk ..."
    $parts = @('WTF'); if ($first) { $parts += 'Interface\AddOns' }
    foreach ($p in $parts) {
        $src = Join-Path $Game $p
        if (Test-Path $src) { $null = & robocopy $src (Join-Path $bk $p) /E /R:1 /W:1 /MT:8 /NFL /NDL /NJH /NJS /NP }
    }
    Get-ChildItem $BackupRoot -Directory | Sort-Object Name -Descending | Select-Object -Skip 10 |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    if ($st.LocalAhead -gt 0) { Invoke-Git -Quiet branch -f "backup/$stamp" HEAD | Out-Null }
    Log 'Downloading...'
    Invoke-Git -Quiet reset -q --hard origin/main | Out-Null
    Log 'Copying addons and settings into the game...'
    Mirror $Data $Game
    $s.LastSync = Stamp; $s.LastAction = 'pull'
    Save-Settings $s
    Log "Done. This PC now matches Gitea ($($st.RemoteInfo))."
}

function Run-Phase([string]$name) {
    $sync.Error = $null
    try { & $name } catch { $sync.Error = $_.Exception.Message; Log "ERROR: $($sync.Error)" }
}
'@

# ---------------------------------------------------------------- shared setup
$sync = [hashtable]::Synchronized(@{
    Repo  = $PSScriptRoot
    Log   = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    State = $null
    Error = $null
})
Invoke-Expression $Core

function Find-GameDir {
    $roots = @(${env:ProgramFiles(x86)}, $env:ProgramFiles) +
        (Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Root; Join-Path $_.Root 'Games' })
    foreach ($r in $roots) {
        if (-not $r) { continue }
        $d = Join-Path $r 'World of Warcraft\_forever_'
        if (Test-Path (Join-Path $d 'Wow.exe')) { return $d }
    }
    return $null
}

$settings = Load-Settings
if (-not $settings.GameDir) {
    $settings.GameDir = Find-GameDir
    if ($settings.GameDir) { Save-Settings $settings }
}

function Pull-Question($st, $s) {
    if (-not $s.LastSync) {
        return "First sync on this PC: its current addons and WTF settings will be replaced by the ones on Gitea.`n`nA backup is saved first. Continue?"
    }
    if ($st.LocalAhead -gt 0) {
        return "This PC has changes that were never pushed to Gitea (you probably played here since the last sync).`n`nPulling replaces them with Gitea's version ($($st.RemoteInfo)). A backup is saved first. Continue?"
    }
    return $null
}

function Push-Question($st) {
    if ($st.RemoteAhead -gt 0) {
        return "Gitea has newer changes from another PC that this PC never pulled:`n  $($st.RemoteInfo)`n`nPush anyway and replace them with this PC's version?"
    }
    return $null
}

# ---------------------------------------------------------------- command line
if ($Action) {
    function Flush { $m = $null; while ($sync.Log.TryDequeue([ref]$m)) { Write-Host $m } }
    $prep = @{ push = 'Phase-PushPrepare'; pull = 'Phase-PullPrepare' }[$Action]
    $fin  = @{ push = 'Phase-PushFinish';  pull = 'Phase-PullFinish' }[$Action]
    Run-Phase $prep; Flush
    if ($sync.Error) { exit 1 }
    $st = $sync.State
    if ($Action -eq 'push' -and $st.LocalAhead -eq 0) {
        if ($st.RemoteAhead -gt 0) { Write-Host 'Gitea is ahead and this PC has nothing new. Pull instead.' } else { Write-Host 'Already up to date.' }
        exit 0
    }
    if ($Action -eq 'pull' -and $st.RemoteAhead -eq 0) { Write-Host 'Already up to date.'; exit 0 }
    $q = if ($Action -eq 'push') { Push-Question $st } else { Pull-Question $st (Load-Settings) }
    if ($q -and -not $Yes) { Write-Host "$q`n(re-run with -Yes to go ahead)"; exit 2 }
    Run-Phase $fin; Flush
    if ($sync.Error) { exit 1 } else { exit 0 }
}

# ---------------------------------------------------------------- window
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    [System.Windows.Forms.MessageBox]::Show("Git isn't installed. Install it with:`n`nwinget install --id Git.Git -e", 'WoW Sync') | Out-Null
    exit 1
}

$font = New-Object System.Drawing.Font('Segoe UI', 10)
$form = New-Object System.Windows.Forms.Form
$form.Text = 'WoW Sync - Forever'
$form.Size = New-Object System.Drawing.Size(720, 520)
$form.MinimumSize = New-Object System.Drawing.Size(560, 400)
$form.StartPosition = 'CenterScreen'
$form.Font = $font

$lblGame = New-Object System.Windows.Forms.Label
$lblGame.Text = 'Game folder:'; $lblGame.AutoSize = $true; $lblGame.Location = '12,16'
$txtGame = New-Object System.Windows.Forms.TextBox
$txtGame.ReadOnly = $true; $txtGame.Location = '110,12'; $txtGame.Width = 480; $txtGame.Anchor = 'Top,Left,Right'
$btnGame = New-Object System.Windows.Forms.Button
$btnGame.Text = 'Change...'; $btnGame.Location = '600,10'; $btnGame.Width = 92; $btnGame.Anchor = 'Top,Right'

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.AutoSize = $true; $lblStatus.Location = '12,48'

$btnPush = New-Object System.Windows.Forms.Button
$btnPush.Text = "Push`n(upload this PC's setup)"; $btnPush.Location = '12,76'; $btnPush.Size = '220,56'
$btnPull = New-Object System.Windows.Forms.Button
$btnPull.Text = "Pull`n(download to this PC)"; $btnPull.Location = '244,76'; $btnPull.Size = '220,56'
$btnBackups = New-Object System.Windows.Forms.Button
$btnBackups.Text = 'Open backups'; $btnBackups.Location = '576,76'; $btnBackups.Size = '116,56'; $btnBackups.Anchor = 'Top,Right'

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true; $txtLog.ReadOnly = $true; $txtLog.ScrollBars = 'Vertical'
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLog.Location = '12,144'; $txtLog.Size = '680,320'; $txtLog.Anchor = 'Top,Bottom,Left,Right'
$txtLog.BackColor = [System.Drawing.Color]::White

$form.Controls.AddRange(@($lblGame, $txtGame, $btnGame, $lblStatus, $btnPush, $btnPull, $btnBackups, $txtLog))

function Refresh-Ui {
    $s = Load-Settings
    $txtGame.Text = if ($s.GameDir) { $s.GameDir } else { '(not found - click Change...)' }
    $lblStatus.Text = if ($s.LastSync) { "Last sync on this PC: $($s.LastSync) ($($s.LastAction))" } else { 'This PC has never synced.' }
}

function Set-Busy([bool]$busy) {
    foreach ($b in @($btnPush, $btnPull, $btnGame)) { $b.Enabled = -not $busy }
    $form.UseWaitCursor = $busy
}

function Ask([string]$q) {
    return ([System.Windows.Forms.MessageBox]::Show($form, $q, 'WoW Sync', 'YesNo', 'Warning') -eq 'Yes')
}

$script:job = $null
$script:onDone = $null

function Start-Phase([string]$name, [scriptblock]$then) {
    Set-Busy $true
    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $sync)
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript("`$ErrorActionPreference = 'Stop'`n$Core`nRun-Phase '$name'")
    $script:job = @{ PS = $ps; Handle = $ps.BeginInvoke() }
    $script:onDone = $then
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 100
$timer.Add_Tick({
    $m = $null
    while ($sync.Log.TryDequeue([ref]$m)) { $txtLog.AppendText($m + "`r`n") }
    if ($script:job -and $script:job.Handle.IsCompleted) {
        try { $script:job.PS.EndInvoke($script:job.Handle) | Out-Null } catch { $sync.Error = $_.Exception.Message; $txtLog.AppendText("ERROR: $($sync.Error)`r`n") }
        $script:job.PS.Runspace.Close(); $script:job.PS.Dispose()
        $script:job = $null
        $next = $script:onDone; $script:onDone = $null
        Set-Busy $false
        Refresh-Ui
        if ($sync.Error) {
            [System.Windows.Forms.MessageBox]::Show($form, $sync.Error, 'WoW Sync', 'OK', 'Error') | Out-Null
        } elseif ($next) { & $next }
    }
})
$timer.Start()

$btnPush.Add_Click({
    $txtLog.AppendText("`r`n=== Push $(Get-Date -Format 'HH:mm') ===`r`n")
    Start-Phase 'Phase-PushPrepare' {
        $st = $sync.State
        if ($st.LocalAhead -eq 0) {
            if ($st.RemoteAhead -gt 0) { $txtLog.AppendText("Gitea has newer changes and this PC has nothing new. Use Pull.`r`n") }
            else { $txtLog.AppendText("Already up to date - nothing to push.`r`n") }
            return
        }
        $q = Push-Question $st
        if ($q -and -not (Ask $q)) { $txtLog.AppendText("Push cancelled.`r`n"); return }
        Start-Phase 'Phase-PushFinish' $null
    }
})

$btnPull.Add_Click({
    $txtLog.AppendText("`r`n=== Pull $(Get-Date -Format 'HH:mm') ===`r`n")
    Start-Phase 'Phase-PullPrepare' {
        $st = $sync.State
        if ($st.RemoteAhead -eq 0) { $txtLog.AppendText("Already up to date - this PC matches Gitea.`r`n"); return }
        $q = Pull-Question $st (Load-Settings)
        if ($q -and -not (Ask $q)) { $txtLog.AppendText("Pull cancelled.`r`n"); return }
        Start-Phase 'Phase-PullFinish' $null
    }
})

$btnGame.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Pick the World of Warcraft\_forever_ folder (the one with Wow.exe)'
    if ($dlg.ShowDialog($form) -eq 'OK') {
        if (-not (Test-Path (Join-Path $dlg.SelectedPath 'Wow.exe'))) {
            [System.Windows.Forms.MessageBox]::Show($form, "That folder has no Wow.exe. Pick the _forever_ folder.", 'WoW Sync') | Out-Null
            return
        }
        $s = Load-Settings; $s.GameDir = $dlg.SelectedPath; Save-Settings $s
        Refresh-Ui
    }
})

$btnBackups.Add_Click({
    New-Item -ItemType Directory -Force $BackupRoot | Out-Null
    Start-Process explorer.exe $BackupRoot
})

# Desktop shortcut on first run
$lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'WoW Sync.lnk'
if (-not (Test-Path $lnk)) {
    try {
        $sh = New-Object -ComObject WScript.Shell
        $sc = $sh.CreateShortcut($lnk)
        $sc.TargetPath = 'powershell.exe'
        $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
        $sc.WorkingDirectory = $PSScriptRoot
        $sc.IconLocation = if ($settings.GameDir) { "$(Join-Path $settings.GameDir 'Wow.exe'),0" } else { 'shell32.dll,238' }
        $sc.Save()
    } catch {}
}

Refresh-Ui
$txtLog.AppendText("Close WoW before pushing or pulling.`r`nPush on the PC you just played on; Pull on the PC you're about to play on.`r`n")
[void]$form.ShowDialog()
