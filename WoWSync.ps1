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
    # Give this clone its own identity and fast-forward-only pulls, so a manual
    # "git pull" never stops to ask for a name or tries to merge snapshots.
    & git -C $Repo config user.name WoWSync
    & git -C $Repo config user.email "wowsync@$env:COMPUTERNAME"
    & git -C $Repo config pull.ff only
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

function Rgb([string]$hex) { [System.Drawing.ColorTranslator]::FromHtml($hex) }
$C = @{
    Bg      = Rgb '#14161b'
    Card    = Rgb '#1d2027'
    CardHi  = Rgb '#252932'
    Line    = Rgb '#2c313b'
    Text    = Rgb '#e4e7ec'
    Muted   = Rgb '#8a93a3'
    Gold    = Rgb '#e8b04a'
    GoldHi  = Rgb '#f5c66a'
    Blue    = Rgb '#3d7be0'
    BlueHi  = Rgb '#5591f0'
    Green   = Rgb '#5fcf7f'
    Red     = Rgb '#f07171'
    LogBg   = Rgb '#0f1115'
}
function F([float]$size, [string]$style = 'Regular', [string]$family = 'Segoe UI') {
    New-Object System.Drawing.Font($family, $size, [System.Drawing.FontStyle]$style)
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'WoW Sync'
$form.ClientSize = New-Object System.Drawing.Size(720, 560)
$form.MinimumSize = New-Object System.Drawing.Size(600, 480)
$form.StartPosition = 'CenterScreen'
$form.BackColor = $C.Bg
$form.ForeColor = $C.Text
$form.Font = F 10
$form.AutoScaleMode = 'Dpi'
$form.Padding = New-Object System.Windows.Forms.Padding(20, 16, 20, 16)
$settingsNow = Load-Settings
if ($settingsNow.GameDir -and (Test-Path (Join-Path $settingsNow.GameDir 'Wow.exe'))) {
    try { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon((Join-Path $settingsNow.GameDir 'Wow.exe')) } catch {}
}

# Dark title bar (Windows 10 20H1+ / 11)
try {
    Add-Type -Namespace WoWSync -Name Dwm -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attr, ref int value, int size);
'@ -ErrorAction Stop
    $form.Add_HandleCreated({ $one = 1; [void][WoWSync.Dwm]::DwmSetWindowAttribute($form.Handle, 20, [ref]$one, 4) })
} catch {}

function New-Label([string]$text, $font, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Font = $font; $l.ForeColor = $color; $l.AutoSize = $true; $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}

function New-FlatButton([string]$text, $back, $hover, $fore) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.FlatAppearance.MouseOverBackColor = $hover
    $b.FlatAppearance.MouseDownBackColor = $back
    $b.BackColor = $back
    $b.ForeColor = $fore
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.UseVisualStyleBackColor = $false
    return $b
}

# -- header
$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 64
$title = New-Label 'WoW Sync' (F 20 'Bold') $C.Gold
$title.Location = '0,0'
$subtitle = New-Label 'World of Warcraft Forever  ·  addons && settings' (F 10) $C.Muted
$subtitle.Location = '3,38'
$pcBadge = New-Label "  $env:COMPUTERNAME  " (F 9 'Bold') $C.Text
$pcBadge.BackColor = $C.CardHi
$pcBadge.Padding = New-Object System.Windows.Forms.Padding(4)
$pcBadge.Anchor = 'Top,Right'
$header.Controls.AddRange(@($title, $subtitle, $pcBadge))
$header.Add_Resize({ $pcBadge.Location = New-Object System.Drawing.Point(($header.Width - $pcBadge.Width), 8) })

# -- status card
$card = New-Object System.Windows.Forms.Panel
$card.Dock = 'Top'; $card.Height = 92; $card.BackColor = $C.Card
$card.Padding = New-Object System.Windows.Forms.Padding(16, 12, 16, 12)
$card.Add_Paint({ param($s, $e)
    $pen = New-Object System.Drawing.Pen($C.Line); $e.Graphics.DrawRectangle($pen, 0, 0, $s.Width - 1, $s.Height - 1); $pen.Dispose()
    $brush = New-Object System.Drawing.SolidBrush($C.Gold); $e.Graphics.FillRectangle($brush, 0, 0, 3, $s.Height); $brush.Dispose()
})
$lblSyncCap = New-Label 'LAST SYNC' (F 8 'Bold') $C.Muted;   $lblSyncCap.Location = '16,12'
$lblSync    = New-Label '' (F 12 'Bold') $C.Text;            $lblSync.Location = '16,30'
$lblGameCap = New-Label 'GAME FOLDER' (F 8 'Bold') $C.Muted; $lblGameCap.Location = '16,60'
$lblGame    = New-Label '' (F 9) $C.Text;                    $lblGame.Location = '108,59'
$lnkGame = New-Object System.Windows.Forms.LinkLabel
$lnkGame.Text = 'Change'; $lnkGame.AutoSize = $true; $lnkGame.Font = F 9
$lnkGame.LinkColor = $C.Gold; $lnkGame.ActiveLinkColor = $C.GoldHi; $lnkGame.LinkBehavior = 'HoverUnderline'
$lnkGame.Anchor = 'Top,Right'
$card.Controls.AddRange(@($lblSyncCap, $lblSync, $lblGameCap, $lblGame, $lnkGame))
$card.Add_Resize({ $lnkGame.Location = New-Object System.Drawing.Point(($card.Width - $lnkGame.Width - 16), 59) })

$gap1 = New-Object System.Windows.Forms.Panel; $gap1.Dock = 'Top'; $gap1.Height = 14

# -- action buttons
$actions = New-Object System.Windows.Forms.TableLayoutPanel
$actions.Dock = 'Top'; $actions.Height = 78
$actions.ColumnCount = 2; $actions.RowCount = 1
[void]$actions.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 50)))
[void]$actions.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 50)))
$actions.Margin = '0,0,0,0'; $actions.Padding = '0,0,0,0'

$script:fBtn = F 14 'Bold'; $script:fBtnSub = F 9
$btnPush = New-FlatButton '' $C.Blue $C.BlueHi ([System.Drawing.Color]::White)
$btnPull = New-FlatButton '' $C.Gold $C.GoldHi (Rgb '#1a1305')
foreach ($pair in @(@($btnPush, '↑  Push', 'Upload this PC''s setup'), @($btnPull, '↓  Pull', 'Download to this PC'))) {
    $b = $pair[0]; $b.Dock = 'Fill'
    $b.Tag = @{ Title = $pair[1]; Sub = $pair[2] }
    $b.Add_Paint({ param($s, $e)
        $g = $e.Graphics
        $g.TextRenderingHint = 'ClearTypeGridFit'
        $alpha = if ($s.Enabled) { 255 } else { 110 }
        $fg = [System.Drawing.Color]::FromArgb($alpha, $s.ForeColor)
        $r1 = New-Object System.Drawing.Rectangle(0, 10, $s.Width, 30)
        $r2 = New-Object System.Drawing.Rectangle(0, 40, $s.Width, 22)
        $fmt = [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, SingleLine'
        [System.Windows.Forms.TextRenderer]::DrawText($g, $s.Tag.Title, $script:fBtn, $r1, $fg, $fmt)
        [System.Windows.Forms.TextRenderer]::DrawText($g, $s.Tag.Sub, $script:fBtnSub, $r2, [System.Drawing.Color]::FromArgb([int]($alpha * 0.8), $s.ForeColor), $fmt)
    })
}
$btnPush.Margin = '0,0,7,0'; $btnPull.Margin = '7,0,0,0'
$actions.Controls.Add($btnPush, 0, 0); $actions.Controls.Add($btnPull, 1, 0)

$gap2 = New-Object System.Windows.Forms.Panel; $gap2.Dock = 'Top'; $gap2.Height = 14

# -- activity caption
$logHead = New-Object System.Windows.Forms.Panel
$logHead.Dock = 'Top'; $logHead.Height = 24
$lblLogCap = New-Label 'ACTIVITY' (F 8 'Bold') $C.Muted; $lblLogCap.Location = '0,4'
$lblBusy = New-Label '' (F 9 'Bold') $C.Gold; $lblBusy.Anchor = 'Top,Right'
$logHead.Controls.AddRange(@($lblLogCap, $lblBusy))
$logHead.Add_Resize({ $lblBusy.Location = New-Object System.Drawing.Point(($logHead.Width - 120), 2) })

# -- log
$logWrap = New-Object System.Windows.Forms.Panel
$logWrap.Dock = 'Fill'; $logWrap.BackColor = $C.LogBg
$logWrap.Padding = New-Object System.Windows.Forms.Padding(12, 10, 6, 10)
$txtLog = New-Object System.Windows.Forms.RichTextBox
$txtLog.Dock = 'Fill'; $txtLog.ReadOnly = $true; $txtLog.BorderStyle = 'None'
$txtLog.BackColor = $C.LogBg; $txtLog.ForeColor = $C.Text
$txtLog.Font = F 9.5 'Regular' 'Consolas'
$txtLog.DetectUrls = $false
$logWrap.Controls.Add($txtLog)

# -- footer
$footer = New-Object System.Windows.Forms.Panel
$footer.Dock = 'Bottom'; $footer.Height = 30
$lnkBackups = New-Object System.Windows.Forms.LinkLabel
$lnkBackups.Text = 'Open backups'; $lnkBackups.AutoSize = $true; $lnkBackups.Location = '0,10'
$lnkBackups.LinkColor = $C.Muted; $lnkBackups.ActiveLinkColor = $C.Text; $lnkBackups.LinkBehavior = 'HoverUnderline'
$lblHint = New-Label 'Close WoW before syncing' (F 9) $C.Muted; $lblHint.Anchor = 'Top,Right'
$footer.Controls.AddRange(@($lnkBackups, $lblHint))
$footer.Add_Resize({ $lblHint.Location = New-Object System.Drawing.Point(($footer.Width - $lblHint.Width), 10) })

# Docking order: Fill first, then Bottom, then Tops from lowest to highest.
$form.Controls.Add($logWrap)
$form.Controls.Add($footer)
foreach ($ctl in @($logHead, $gap2, $actions, $gap1, $card, $header)) { $form.Controls.Add($ctl) }

function Write-Log([string]$m) {
    $color = $C.Text
    if ($m -match '^ERROR') { $color = $C.Red }
    elseif ($m -match '^Done') { $color = $C.Green }
    elseif ($m -match '^===') { $color = $C.Gold }
    elseif ($m -match '^\s{3,}' -or $m -match 'cancelled|up to date') { $color = $C.Muted }
    $txtLog.SelectionStart = $txtLog.TextLength
    $txtLog.SelectionLength = 0
    $txtLog.SelectionColor = $color
    $txtLog.AppendText($m + "`n")
    $txtLog.SelectionColor = $txtLog.ForeColor
    $txtLog.ScrollToCaret()
}

function Refresh-Ui {
    $s = Load-Settings
    if ($s.LastSync) {
        $verb = if ($s.LastAction -eq 'push') { 'pushed' } else { 'pulled' }
        $lblSync.Text = "$($s.LastSync)  ·  $verb"
        $lblSync.ForeColor = $C.Text
    } else {
        $lblSync.Text = 'Never synced on this PC'
        $lblSync.ForeColor = $C.Gold
    }
    if ($s.GameDir) { $lblGame.Text = $s.GameDir; $lblGame.ForeColor = $C.Text }
    else { $lblGame.Text = 'Not found - click Change'; $lblGame.ForeColor = $C.Red }
}

$script:busyTick = 0
function Set-Busy([bool]$busy) {
    foreach ($b in @($btnPush, $btnPull)) { $b.Enabled = -not $busy; $b.Invalidate() }
    $lnkGame.Enabled = -not $busy
    $form.UseWaitCursor = $busy
    if (-not $busy) { $lblBusy.Text = '' }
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
    while ($sync.Log.TryDequeue([ref]$m)) { Write-Log $m }
    if ($script:job) {
        $script:busyTick++
        $lblBusy.Text = 'Working' + ('.' * (1 + [int]($script:busyTick / 4) % 3))
    }
    if ($script:job -and $script:job.Handle.IsCompleted) {
        try { $script:job.PS.EndInvoke($script:job.Handle) | Out-Null } catch { $sync.Error = $_.Exception.Message; Write-Log "ERROR: $($sync.Error)" }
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
    Write-Log ''
    Write-Log "=== Push  $(Get-Date -Format 'HH:mm')"
    Start-Phase 'Phase-PushPrepare' {
        $st = $sync.State
        if ($st.LocalAhead -eq 0) {
            if ($st.RemoteAhead -gt 0) { Write-Log 'Gitea has newer changes and this PC has nothing new. Use Pull.' }
            else { Write-Log 'Already up to date - nothing to push.' }
            return
        }
        $q = Push-Question $st
        if ($q -and -not (Ask $q)) { Write-Log 'Push cancelled.'; return }
        Start-Phase 'Phase-PushFinish' $null
    }
})

$btnPull.Add_Click({
    Write-Log ''
    Write-Log "=== Pull  $(Get-Date -Format 'HH:mm')"
    Start-Phase 'Phase-PullPrepare' {
        $st = $sync.State
        if ($st.RemoteAhead -eq 0) { Write-Log 'Already up to date - this PC matches Gitea.'; return }
        $q = Pull-Question $st (Load-Settings)
        if ($q -and -not (Ask $q)) { Write-Log 'Pull cancelled.'; return }
        Start-Phase 'Phase-PullFinish' $null
    }
})

$lnkGame.Add_LinkClicked({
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

$lnkBackups.Add_LinkClicked({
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
Write-Log 'Push on the PC you just played on.  Pull on the PC you''re about to play on.'
if ($env:WOWSYNC_SCREENSHOT) {
    $form.Add_Shown({
        $form.Refresh(); [System.Windows.Forms.Application]::DoEvents()
        $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
        $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
        $bmp.Save($env:WOWSYNC_SCREENSHOT); $bmp.Dispose(); $form.Close()
    })
}
[void]$form.ShowDialog()
