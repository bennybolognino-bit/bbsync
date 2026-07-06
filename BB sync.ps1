function Show-SplashScreen {
    try {
        $splash = [System.Windows.Forms.Form]::new()
        $splash.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
        $splash.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $splash.Size = [System.Drawing.Size]::new(460, 220)
        $splash.BackColor = [System.Drawing.Color]::White
        $splash.TopMost = $true
        $splash.ShowInTaskbar = $false

        $title = [System.Windows.Forms.Label]::new()
        $title.Text = "BB sync"
        $title.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 24, [System.Drawing.FontStyle]::Bold)
        $title.ForeColor = [System.Drawing.ColorTranslator]::FromHtml("#17202A")
        $title.Location = [System.Drawing.Point]::new(28, 34)
        $title.Size = [System.Drawing.Size]::new(260, 42)
        [void]$splash.Controls.Add($title)

        $sub = [System.Windows.Forms.Label]::new()
        $sub.Text = "Avvio applicazione..."
        $sub.Font = [System.Drawing.Font]::new("Segoe UI", 10)
        $sub.ForeColor = [System.Drawing.ColorTranslator]::FromHtml("#58626C")
        $sub.Location = [System.Drawing.Point]::new(30, 82)
        $sub.Size = [System.Drawing.Size]::new(220, 24)
        [void]$splash.Controls.Add($sub)

        $barBg = [System.Windows.Forms.Panel]::new()
        $barBg.BackColor = [System.Drawing.ColorTranslator]::FromHtml("#F7F1E8")
        $barBg.Location = [System.Drawing.Point]::new(30, 154)
        $barBg.Size = [System.Drawing.Size]::new(400, 14)
        [void]$splash.Controls.Add($barBg)

        $barFill = [System.Windows.Forms.Panel]::new()
        $barFill.BackColor = [System.Drawing.ColorTranslator]::FromHtml("#C97A2B")
        $barFill.Location = [System.Drawing.Point]::new(0, 0)
        $barFill.Size = [System.Drawing.Size]::new(12, 14)
        [void]$barBg.Controls.Add($barFill)

        $splash.Show()
        [System.Windows.Forms.Application]::DoEvents()

        for ($i = 0; $i -lt 24; $i++) {
            $barFill.Width = [Math]::Min(400, 16 + ($i * 16))
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 18
        }

        $splash.Close()
        $splash.Dispose()
    }
    catch {
    }
}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Security

[System.Windows.Forms.Application]::EnableVisualStyles()

$script:version = "2.1.1"
$script:appBase = if ($PSCommandPath) {
    Split-Path -Parent $PSCommandPath
} elseif ($MyInvocation.MyCommand.Path) {
    Split-Path -Parent $MyInvocation.MyCommand.Path
} else {
    [System.AppDomain]::CurrentDomain.BaseDirectory.TrimEnd("\")
}

$script:dataDir = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "BB sync"
$script:brandingDir = Join-Path $script:appBase "branding"
$script:logoPngPath = Join-Path $script:brandingDir "bb-sync-icon-256.png"
$script:logoIcoPath = Join-Path $script:brandingDir "bb-sync.ico"
$script:configPath = Join-Path $script:dataDir "config.json"
$script:statePath = Join-Path $script:dataDir "state.json"
$script:errorLogPath = Join-Path $script:dataDir "runtime-errors.log"
$script:logDir = Join-Path $script:dataDir "logs"
$script:alertHistoryPath = Join-Path $script:dataDir "alert-history.log"

New-Item -ItemType Directory -Force -Path $script:dataDir | Out-Null
New-Item -ItemType Directory -Force -Path $script:logDir | Out-Null

$script:syncTimer = [System.Windows.Forms.Timer]::new()
$script:syncTimer.Interval = 300000
$script:alertTimer = [System.Windows.Forms.Timer]::new()
$script:alertTimer.Interval = 60000

$script:isMonitoring = $false
$script:isRealExit = $false
$script:notifyIcon = $null
$script:trayIconResource = $null
$script:periodControls = New-Object System.Collections.ArrayList

$theme = @{
    AppBg   = [System.Drawing.ColorTranslator]::FromHtml("#ECE6DC")
    Header  = [System.Drawing.ColorTranslator]::FromHtml("#0F766E")
    Card    = [System.Drawing.ColorTranslator]::FromHtml("#FFFFFF")
    CardAlt = [System.Drawing.ColorTranslator]::FromHtml("#F7F1E8")
    Border  = [System.Drawing.ColorTranslator]::FromHtml("#D0C4B4")
    Accent  = [System.Drawing.ColorTranslator]::FromHtml("#0F766E")
    Accent2 = [System.Drawing.ColorTranslator]::FromHtml("#15803D")
    Accent3 = [System.Drawing.ColorTranslator]::FromHtml("#C97A2B")
    Text    = [System.Drawing.ColorTranslator]::FromHtml("#17202A")
    Muted   = [System.Drawing.ColorTranslator]::FromHtml("#58626C")
    White   = [System.Drawing.Color]::White
    Error   = [System.Drawing.ColorTranslator]::FromHtml("#B91C1C")
    Ready   = [System.Drawing.ColorTranslator]::FromHtml("#8B6B3F")
}

$fontTitle = [System.Drawing.Font]::new("Segoe UI Semibold", 22, [System.Drawing.FontStyle]::Bold)
$fontLabel = [System.Drawing.Font]::new("Segoe UI Semibold", 10)
$fontText = [System.Drawing.Font]::new("Segoe UI", 10)
$fontSmall = [System.Drawing.Font]::new("Segoe UI", 9)
$fontMono = [System.Drawing.Font]::new("Consolas", 9)
$fontMetric = [System.Drawing.Font]::new("Segoe UI Semibold", 14, [System.Drawing.FontStyle]::Bold)

trap {
    try {
        Add-Content -Path $script:errorLogPath -Value ("[{0}] {1}`r`n{2}`r`n" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $_.Exception.Message, $_.ScriptStackTrace) -ErrorAction SilentlyContinue
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "BB sync - errore")
    } catch {}
    break
}

function Protect-Secret {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return "" }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Value)
    $protected = [System.Security.Cryptography.ProtectedData]::Protect($bytes, $null, [System.Security.Cryptography.DataProtectionScope]::CurrentUser)
    return [Convert]::ToBase64String($protected)
}

function Unprotect-Secret {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return "" }
    try {
        $bytes = [Convert]::FromBase64String($Value)
        $plain = [System.Security.Cryptography.ProtectedData]::Unprotect($bytes, $null, [System.Security.Cryptography.DataProtectionScope]::CurrentUser)
        return [System.Text.Encoding]::UTF8.GetString($plain)
    } catch {
        return ""
    }
}

function Get-CurrentLogPath {
    return (Join-Path $script:logDir ("bb-sync-{0}.log" -f (Get-Date -Format "yyyy-MM-dd")))
}

function Append-LogToUi {
    param([string]$Line)

    if ($script:txtMiniLog) {
        $script:txtMiniLog.AppendText($Line + [Environment]::NewLine)
        $script:txtMiniLog.SelectionStart = $script:txtMiniLog.TextLength
        $script:txtMiniLog.ScrollToCaret()
    }

    if ($script:txtLog) {
        $script:txtLog.AppendText($Line + [Environment]::NewLine)
        $script:txtLog.SelectionStart = $script:txtLog.TextLength
        $script:txtLog.ScrollToCaret()
    }
}

function Write-Log {
    param([string]$Message)

    try {
        $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
        Add-Content -Path (Get-CurrentLogPath) -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
        Append-LogToUi -Line $line
    } catch {}
}

function Write-AlertHistory {
    param([string]$Message)

    try {
        Add-Content -Path $script:alertHistoryPath -Value ("[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message) -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch {}
}

function Refresh-LogDisplay {
    $path = Get-CurrentLogPath
    $content = ""
    if (Test-Path $path) {
        $content = Get-Content -Path $path -Raw
    }

    if ($script:lblCurrentLogFile) {
        $script:lblCurrentLogFile.Text = [System.IO.Path]::GetFileName($path)
    }

    if ($script:txtMiniLog) {
        $script:txtMiniLog.Text = $content
    }

    if ($script:txtLog) {
        $script:txtLog.Text = $content
    }
}

function Reset-ActivityLog {
    Set-Content -Path (Get-CurrentLogPath) -Value "" -Encoding UTF8
    if ($script:txtMiniLog) { $script:txtMiniLog.Clear() }
    if ($script:txtLog) { $script:txtLog.Clear() }
    Write-Log "Log attivita resettato."
}

function Save-ActivityLog {
    $current = Get-CurrentLogPath
    if (-not (Test-Path $current)) {
        [System.Windows.Forms.MessageBox]::Show("Nessun log da salvare.", "BB sync")
        return
    }

    $dialog = [System.Windows.Forms.SaveFileDialog]::new()
    $dialog.Filter = "File log (*.log)|*.log|Tutti i file (*.*)|*.*"
    $dialog.FileName = [System.IO.Path]::GetFileName($current)

    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        Copy-Item -Path $current -Destination $dialog.FileName -Force
        Set-Content -Path $current -Value "" -Encoding UTF8
        if ($script:txtMiniLog) { $script:txtMiniLog.Clear() }
        if ($script:txtLog) { $script:txtLog.Clear() }
        Write-Log ("Log salvato in: " + $dialog.FileName)
    }
}

function Open-LogFolder {
    Start-Process explorer.exe $script:logDir
}

function Get-State {
    if (-not (Test-Path $script:statePath)) {
        return @{
            sourceKey = ""
            lastModifiedUtc = ""
            lastSyncLocal = ""
            alertFlags = @{}
        }
    }

    try {
        $obj = Get-Content -Path $script:statePath -Raw | ConvertFrom-Json
        $flags = @{}
        if ($obj.alertFlags) {
            foreach ($p in $obj.alertFlags.PSObject.Properties) {
                $flags[$p.Name] = [string]$p.Value
            }
        }

        return @{
            sourceKey = [string]$obj.sourceKey
            lastModifiedUtc = [string]$obj.lastModifiedUtc
            lastSyncLocal = [string]$obj.lastSyncLocal
            alertFlags = $flags
        }
    } catch {
        return @{
            sourceKey = ""
            lastModifiedUtc = ""
            lastSyncLocal = ""
            alertFlags = @{}
        }
    }
}

function Save-StateObject {
    param([hashtable]$State)

    @{
        sourceKey = $State.sourceKey
        lastModifiedUtc = $State.lastModifiedUtc
        lastSyncLocal = $State.lastSyncLocal
        alertFlags = $State.alertFlags
    } | ConvertTo-Json -Depth 8 | Set-Content -Path $script:statePath -Encoding UTF8
}

function Save-State {
    param(
        [string]$SourceKey,
        [datetime]$LastModifiedUtc
    )

    Save-StateObject -State @{
        sourceKey = $SourceKey
        lastModifiedUtc = $LastModifiedUtc.ToString("o")
        lastSyncLocal = (Get-Date).ToString("o")
        alertFlags = @{}
    }
}

function Refresh-LastUpdateDisplay {
    $state = Get-State
    if ($state.lastSyncLocal) {
        try {
            $dt = [datetime]::Parse($state.lastSyncLocal)
            $script:lblLastUpdate.Text = $dt.ToString("dd/MM/yyyy HH:mm:ss")
            return
        } catch {}
    }
    $script:lblLastUpdate.Text = "Mai"
}

function Set-AirBadge {
    param([string]$State)

    switch ($State) {
        "active" {
            $script:lblAirBadge.Text = "ON AIR"
            $script:lblAirBadge.BackColor = $theme.Accent2
        }
        "checking" {
            $script:lblAirBadge.Text = "CHECKING"
            $script:lblAirBadge.BackColor = $theme.Accent3
        }
        "error" {
            $script:lblAirBadge.Text = "ERROR"
            $script:lblAirBadge.BackColor = $theme.Error
        }
        default {
            $script:lblAirBadge.Text = "READY"
            $script:lblAirBadge.BackColor = $theme.Ready
        }
    }
    $script:lblAirBadge.ForeColor = $theme.White
}

function Set-Status {
    param(
        [string]$Text,
        [System.Drawing.Color]$Color
    )

    $script:lblStatus.Text = $Text
    $script:lblStatus.BackColor = $Color
    $script:lblStatus.ForeColor = $theme.White
}

function Show-TrayTip {
    param(
        [string]$Title,
        [string]$Text
    )

    if ($script:notifyIcon) {
        $script:notifyIcon.BalloonTipTitle = $Title
        $script:notifyIcon.BalloonTipText = $Text
        $script:notifyIcon.ShowBalloonTip(1500)
    }
}

function Get-AppTrayIcon {
    try {
        $exePath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if ($exePath -and (Test-Path $exePath) -and $exePath.ToLower().EndsWith(".exe")) {
            return [System.Drawing.Icon]::ExtractAssociatedIcon($exePath)
        }
    } catch {}

    try {
        if (Test-Path $script:logoIcoPath) {
            return [System.Drawing.Icon]::new($script:logoIcoPath)
        }
    } catch {}

    return [System.Drawing.SystemIcons]::Application
}

function Restore-Window {
    $script:mainForm.ShowInTaskbar = $true
    $script:mainForm.Show()
    $script:mainForm.WindowState = [System.Windows.Forms.FormWindowState]::Normal
    $script:mainForm.Activate()
}

function Ensure-TrayIcon {
    if (-not $script:notifyIcon) {
        $script:notifyIcon = [System.Windows.Forms.NotifyIcon]::new()
        $script:notifyIcon.Text = "BB sync"
        $script:trayIconResource = Get-AppTrayIcon
        $script:notifyIcon.Icon = $script:trayIconResource

        $menu = [System.Windows.Forms.ContextMenuStrip]::new()
        [void]$menu.Items.Add("Apri BB sync")
        [void]$menu.Items.Add("Controlla ora")
        [void]$menu.Items.Add("Esci")

        $miOpen = $menu.Items[0]
        $miRun = $menu.Items[1]
        $miExit = $menu.Items[2]

        $miOpen.Add_Click({ Restore-Window })
        $miRun.Add_Click({ Invoke-Sync -SilentNoUpdate:$false })
        $miExit.Add_Click({
            $script:isRealExit = $true
            $script:notifyIcon.Visible = $false
            $script:mainForm.Close()
        })

        $script:notifyIcon.ContextMenuStrip = $menu
        $script:notifyIcon.Add_DoubleClick({ Restore-Window })
        $script:notifyIcon.Add_MouseClick({
            param($sender, $e)
            if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
                Restore-Window
            }
        })
    }

    $script:notifyIcon.Visible = $true
}

function Minimize-ToTray {
    Ensure-TrayIcon
    $script:mainForm.ShowInTaskbar = $false
    $script:mainForm.Hide()
    Show-TrayTip -Title "BB sync" -Text "App minimizzata nel tray."
}

function Get-SelectedEmailMode {
    if ($script:cmbEmailMode.SelectedItem) {
        return [string]$script:cmbEmailMode.SelectedItem
    }
    return "SMTP standard"
}

function Update-EmailUi {
    $isGmail = (Get-SelectedEmailMode) -eq "Gmail per app"

    $script:rowSmtpHost.Visible = -not $isGmail
    $script:rowSmtpCreds.Visible = -not $isGmail
    $script:rowSmtpAddress.Visible = -not $isGmail
    $script:rowSmtpSsl.Visible = -not $isGmail

    $script:rowGmailCreds.Visible = $isGmail
    $script:rowGmailAddress.Visible = $isGmail

    if ($isGmail) {
        $script:lblEmailModeHint.Text = "Gmail per app usa smtp.gmail.com:587 con SSL/TLS."
    } else {
        $script:lblEmailModeHint.Text = "SMTP standard usa host, porta, credenziali e indirizzi configurati."
    }
}

function Validate-TimeRange {
    param(
        [string]$FromText,
        [string]$ToText
    )

    try {
        [void](Parse-TimeText $FromText)
        [void](Parse-TimeText $ToText)
        return $true
    } catch {
        return $false
    }
}

function Validate-NotificationSettings {
    $errors = @()

    if ($script:chkTelegramEnabled.Checked) {
        if ([string]::IsNullOrWhiteSpace($script:txtTelegramBotToken.Text)) { $errors += "Telegram Bot Token" }
        if ([string]::IsNullOrWhiteSpace($script:txtTelegramChatId.Text)) { $errors += "Telegram Chat ID" }
    }

    if ($script:chkEmailEnabled.Checked) {
        if ((Get-SelectedEmailMode) -eq "Gmail per app") {
            if ([string]::IsNullOrWhiteSpace($script:txtGmailFrom.Text)) { $errors += "Mittente Gmail" }
            if ([string]::IsNullOrWhiteSpace($script:txtGmailAppPassword.Text)) { $errors += "Password Gmail per app" }
            if ([string]::IsNullOrWhiteSpace($script:txtGmailTo.Text)) { $errors += "Destinatario Gmail" }
        } else {
            if ([string]::IsNullOrWhiteSpace($script:txtSmtpHost.Text)) { $errors += "SMTP Host" }
            if ([string]::IsNullOrWhiteSpace($script:txtEmailFrom.Text)) { $errors += "Email mittente" }
            if ([string]::IsNullOrWhiteSpace($script:txtEmailTo.Text)) { $errors += "Email destinatario" }
        }
    }

    if ($errors.Count -gt 0) {
        [System.Windows.Forms.MessageBox]::Show(
            "Configurazione notifiche incompleta:`r`n- " + ($errors -join "`r`n- "),
            "BB sync"
        )
        return $false
    }

    return $true
}

function Validate-Periods {
    $errors = @()

    foreach ($p in $script:periodControls) {
        if (-not $p.EnabledCheck.Checked) { continue }

        if (-not (Validate-TimeRange -FromText $p.FromText.Text.Trim() -ToText $p.ToText.Text.Trim())) {
            $errors += ($p.Name + ": orario non valido")
        }

        if (-not $p.TelegramCheck.Checked -and -not $p.EmailCheck.Checked) {
            $errors += ($p.Name + ": nessun canale selezionato")
        }
    }

    if ($errors.Count -gt 0) {
        [System.Windows.Forms.MessageBox]::Show(
            "Controlla i periodi:`r`n- " + ($errors -join "`r`n- "),
            "BB sync"
        )
        return $false
    }

    return $true
}

function Parse-TimeText {
    param([string]$Value)
    if ($Value -match '^([01]\d|2[0-3]):([0-5]\d)$') {
        return [TimeSpan]::Parse($Value)
    }
    throw "Orario non valido"
}

function Is-NowInWindow {
    param(
        [TimeSpan]$From,
        [TimeSpan]$To,
        [datetime]$Now
    )

    $nowTod = $Now.TimeOfDay
    if ($From -le $To) {
        return ($nowTod -ge $From -and $nowTod -le $To)
    }
    return ($nowTod -ge $From -or $nowTod -le $To)
}

function Get-WindowStartReference {
    param(
        [TimeSpan]$From,
        [TimeSpan]$To,
        [datetime]$Now
    )

    if ($From -le $To) {
        return $Now.Date.Add($From)
    }

    if ($Now.TimeOfDay -ge $From) {
        return $Now.Date.Add($From)
    }

    return $Now.Date.AddDays(-1).Add($From)
}

function Send-TelegramMessage {
    param([string]$Text)

    if (-not $script:chkTelegramEnabled.Checked) { return $false }

    $token = $script:txtTelegramBotToken.Text.Trim()
    $chatId = $script:txtTelegramChatId.Text.Trim()

    if ([string]::IsNullOrWhiteSpace($token) -or [string]::IsNullOrWhiteSpace($chatId)) {
        Write-Log "Telegram non configurato correttamente."
        return $false
    }

    try {
        $uri = "https://api.telegram.org/bot{0}/sendMessage" -f $token
        Invoke-RestMethod -Uri $uri -Method Post -Body @{ chat_id = $chatId; text = $Text } | Out-Null
        Write-Log "Messaggio Telegram inviato."
        return $true
    } catch {
        Write-Log ("Errore Telegram: " + $_.Exception.Message)
        return $false
    }
}

function Send-EmailMessage {
    param(
        [string]$Subject,
        [string]$Body
    )

    if (-not $script:chkEmailEnabled.Checked) { return $false }

    if ((Get-SelectedEmailMode) -eq "Gmail per app") {
        $smtpHost = "smtp.gmail.com"
        $smtpPort = 587
        $useSsl = $true
        $from = $script:txtGmailFrom.Text.Trim()
        $to = $script:txtGmailTo.Text.Trim()
        $username = $from
        $password = $script:txtGmailAppPassword.Text
    } else {
        $smtpHost = $script:txtSmtpHost.Text.Trim()
        $smtpPort = [int]$script:numSmtpPort.Value
        $useSsl = $script:chkSmtpSsl.Checked
        $from = $script:txtEmailFrom.Text.Trim()
        $to = $script:txtEmailTo.Text.Trim()
        $username = $script:txtSmtpUsername.Text.Trim()
        $password = $script:txtSmtpPassword.Text
    }

    if ([string]::IsNullOrWhiteSpace($smtpHost) -or [string]::IsNullOrWhiteSpace($from) -or [string]::IsNullOrWhiteSpace($to)) {
        Write-Log "Email non configurata correttamente."
        return $false
    }

    try {
        $client = New-Object System.Net.Mail.SmtpClient($smtpHost, $smtpPort)
        $client.EnableSsl = $useSsl
        if (-not [string]::IsNullOrWhiteSpace($username)) {
            $client.Credentials = New-Object System.Net.NetworkCredential($username, $password)
        }

        $mail = New-Object System.Net.Mail.MailMessage
        $mail.From = New-Object System.Net.Mail.MailAddress($from)
        [void]$mail.To.Add($to)
        $mail.Subject = $Subject
        $mail.Body = $Body
        $client.Send($mail)
        $mail.Dispose()
        $client.Dispose()

        Write-Log "Email inviata."
        return $true
    } catch {
        Write-Log ("Errore Email: " + $_.Exception.Message)
        return $false
    }
}

function Test-TelegramSettings {
    $ok = Send-TelegramMessage -Text ("BB sync {0}: test Telegram riuscito." -f $script:version)
    [System.Windows.Forms.MessageBox]::Show($(if ($ok) { "Messaggio Telegram inviato." } else { "Invio Telegram fallito. Controlla configurazione e log." }), "BB sync")
}

function Test-EmailSettings {
    $ok = Send-EmailMessage -Subject ("BB sync {0} - test email" -f $script:version) -Body "Test email inviato da BB sync."
    [System.Windows.Forms.MessageBox]::Show($(if ($ok) { "Email di test inviata." } else { "Invio email fallito. Controlla configurazione e log." }), "BB sync")
}
function Save-Config {
    $config = @{
        sync = @{
            sourceType = [string]$script:cmbSourceType.SelectedItem
            sourcePath = $script:txtSourcePath.Text.Trim()
            ftpUsername = $script:txtUsername.Text.Trim()
            ftpPasswordProtected = Protect-Secret $script:txtPassword.Text
            folderPattern = $script:txtFolderPattern.Text.Trim()
            destinationFolder = $script:txtDestinationFolder.Text.Trim()
            destinationFileName = $script:txtDestinationFileName.Text.Trim()
            intervalMinutes = [int]$script:numInterval.Value
            minimizeToTray = $script:chkTray.Checked
        }
        telegram = @{
            enabled = $script:chkTelegramEnabled.Checked
            botTokenProtected = Protect-Secret $script:txtTelegramBotToken.Text
            chatId = $script:txtTelegramChatId.Text.Trim()
        }
        email = @{
            enabled = $script:chkEmailEnabled.Checked
            mode = Get-SelectedEmailMode
            smtpHost = $script:txtSmtpHost.Text.Trim()
            smtpPort = [int]$script:numSmtpPort.Value
            useSsl = $script:chkSmtpSsl.Checked
            usernameProtected = Protect-Secret $script:txtSmtpUsername.Text
            passwordProtected = Protect-Secret $script:txtSmtpPassword.Text
            from = $script:txtEmailFrom.Text.Trim()
            to = $script:txtEmailTo.Text.Trim()
            gmailFrom = $script:txtGmailFrom.Text.Trim()
            gmailAppPasswordProtected = Protect-Secret $script:txtGmailAppPassword.Text
            gmailTo = $script:txtGmailTo.Text.Trim()
        }
        periods = @()
    }

    foreach ($p in $script:periodControls) {
        $config.periods += @{
            name = $p.Name
            enabled = $p.EnabledCheck.Checked
            from = $p.FromText.Text.Trim()
            to = $p.ToText.Text.Trim()
            thresholdMinutes = [int]$p.Threshold.Value
            sendTelegram = $p.TelegramCheck.Checked
            sendEmail = $p.EmailCheck.Checked
            alertMode = [string]$p.ModeCombo.SelectedItem
            repeatEveryMinutes = [int]$p.RepeatEvery.Value
        }
    }

    $config | ConvertTo-Json -Depth 8 | Set-Content -Path $script:configPath -Encoding UTF8
}

function Load-Config {
    if (-not (Test-Path $script:configPath)) { return }

    try {
        $config = Get-Content -Path $script:configPath -Raw | ConvertFrom-Json

        if ($config.sync) {
            if ($config.sync.sourceType) { $script:cmbSourceType.SelectedItem = [string]$config.sync.sourceType }
            $script:txtSourcePath.Text = [string]$config.sync.sourcePath
            $script:txtUsername.Text = [string]$config.sync.ftpUsername
            $script:txtPassword.Text = Unprotect-Secret ([string]$config.sync.ftpPasswordProtected)
            $script:txtFolderPattern.Text = [string]$config.sync.folderPattern
            $script:txtDestinationFolder.Text = [string]$config.sync.destinationFolder
            $script:txtDestinationFileName.Text = [string]$config.sync.destinationFileName
            if ($config.sync.intervalMinutes) {
                $val = [decimal]$config.sync.intervalMinutes
                if ($val -lt $script:numInterval.Minimum) { $val = $script:numInterval.Minimum }
                if ($val -gt $script:numInterval.Maximum) { $val = $script:numInterval.Maximum }
                $script:numInterval.Value = $val
            }
            if ($null -ne $config.sync.minimizeToTray) {
                $script:chkTray.Checked = [bool]$config.sync.minimizeToTray
            }
        }

        if ($config.telegram) {
            $script:chkTelegramEnabled.Checked = [bool]$config.telegram.enabled
            $script:txtTelegramBotToken.Text = Unprotect-Secret ([string]$config.telegram.botTokenProtected)
            $script:txtTelegramChatId.Text = [string]$config.telegram.chatId
        }

        if ($config.email) {
            $script:chkEmailEnabled.Checked = [bool]$config.email.enabled
            if ($config.email.mode) { $script:cmbEmailMode.SelectedItem = [string]$config.email.mode }
            $script:txtSmtpHost.Text = [string]$config.email.smtpHost
            if ($config.email.smtpPort) {
                $port = [decimal]$config.email.smtpPort
                if ($port -lt $script:numSmtpPort.Minimum) { $port = $script:numSmtpPort.Minimum }
                if ($port -gt $script:numSmtpPort.Maximum) { $port = $script:numSmtpPort.Maximum }
                $script:numSmtpPort.Value = $port
            }
            $script:chkSmtpSsl.Checked = [bool]$config.email.useSsl
            $script:txtSmtpUsername.Text = Unprotect-Secret ([string]$config.email.usernameProtected)
            $script:txtSmtpPassword.Text = Unprotect-Secret ([string]$config.email.passwordProtected)
            $script:txtEmailFrom.Text = [string]$config.email.from
            $script:txtEmailTo.Text = [string]$config.email.to
            $script:txtGmailFrom.Text = [string]$config.email.gmailFrom
            $script:txtGmailAppPassword.Text = Unprotect-Secret ([string]$config.email.gmailAppPasswordProtected)
            $script:txtGmailTo.Text = [string]$config.email.gmailTo
        }

        if ($config.periods) {
            for ($i = 0; $i -lt [Math]::Min($config.periods.Count, $script:periodControls.Count); $i++) {
                $src = $config.periods[$i]
                $dst = $script:periodControls[$i]
                $dst.EnabledCheck.Checked = [bool]$src.enabled
                $dst.FromText.Text = [string]$src.from
                $dst.ToText.Text = [string]$src.to
                if ($src.thresholdMinutes) {
                    $v = [decimal]$src.thresholdMinutes
                    if ($v -lt $dst.Threshold.Minimum) { $v = $dst.Threshold.Minimum }
                    if ($v -gt $dst.Threshold.Maximum) { $v = $dst.Threshold.Maximum }
                    $dst.Threshold.Value = $v
                }
                $dst.TelegramCheck.Checked = [bool]$src.sendTelegram
                $dst.EmailCheck.Checked = [bool]$src.sendEmail
                if ($src.alertMode) { $dst.ModeCombo.SelectedItem = [string]$src.alertMode }
                if ($src.repeatEveryMinutes) {
                    $rv = [decimal]$src.repeatEveryMinutes
                    if ($rv -lt $dst.RepeatEvery.Minimum) { $rv = $dst.RepeatEvery.Minimum }
                    if ($rv -gt $dst.RepeatEvery.Maximum) { $rv = $dst.RepeatEvery.Maximum }
                    $dst.RepeatEvery.Value = $rv
                }
            }
        }
    } catch {
        Write-Log "Config non leggibile."
    }

    Update-EmailUi
}

function Refresh-Overview {
    $mode = [string]$script:cmbSourceType.SelectedItem
    if ([string]::IsNullOrWhiteSpace($mode)) { $mode = "Non impostata" }

    $src = $script:txtSourcePath.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($src)) { $src = "Non impostata" }

    $dst = $script:txtDestinationFolder.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($dst)) { $dst = "Non impostata" }

    $script:valMode.Text = $mode
    $script:valSource.Text = $src
    $script:valDestination.Text = $dst
    $script:valInterval.Text = ("{0} min" -f [int]$script:numInterval.Value)
}

function Update-SourceUi {
    $sourceType = [string]$script:cmbSourceType.SelectedItem
    $script:rowAuth.Visible = ($sourceType -eq "FTP")
    $script:rowFolder.Visible = ($sourceType -eq "Cartella")

    if ($sourceType -eq "FTP") {
        $script:lblSource.Text = "URL sorgente"
        $script:lblSourceHint.Text = "ftp://server/cartella/file.xml"
    } elseif ($sourceType -eq "Cartella") {
        $script:lblSource.Text = "Percorso sorgente"
        $script:lblSourceHint.Text = "Viene preso il file piu recente che corrisponde al filtro."
    } else {
        $script:lblSource.Text = "Percorso sorgente"
        $script:lblSourceHint.Text = "C:\Dati\file.xml oppure \\server\share\file.xml"
    }

    Refresh-Overview
}

function Require-Fields {
    $missing = @()

    if (-not $script:cmbSourceType.SelectedItem) { $missing += "Tipo sorgente" }
    if ([string]::IsNullOrWhiteSpace($script:txtSourcePath.Text)) { $missing += "Sorgente" }
    if ([string]::IsNullOrWhiteSpace($script:txtDestinationFolder.Text)) { $missing += "Destinazione" }
    if ([string]$script:cmbSourceType.SelectedItem -eq "FTP" -and [string]::IsNullOrWhiteSpace($script:txtUsername.Text)) { $missing += "Username FTP" }

    if ($missing.Count -gt 0) {
        [System.Windows.Forms.MessageBox]::Show(
            "Compila i campi mancanti:`r`n- " + ($missing -join "`r`n- "),
            "BB sync"
        )
        return $false
    }

    return $true
}

function New-FtpRequest {
    param(
        [string]$Url,
        [string]$Method,
        [string]$Username,
        [string]$Password
    )

    $request = [System.Net.FtpWebRequest]::Create($Url)
    $request.Method = $Method
    $request.Credentials = [System.Net.NetworkCredential]::new($Username, $Password)
    $request.UseBinary = $true
    $request.UsePassive = $true
    $request.KeepAlive = $false
    return $request
}

function Resolve-Source {
    $sourceType = [string]$script:cmbSourceType.SelectedItem
    $sourcePath = $script:txtSourcePath.Text.Trim()

    switch ($sourceType) {
        "FTP" {
            $request = New-FtpRequest -Url $sourcePath -Method ([System.Net.WebRequestMethods+Ftp]::GetDateTimestamp) -Username $script:txtUsername.Text.Trim() -Password $script:txtPassword.Text
            $response = $request.GetResponse()
            $lastModified = $response.LastModified.ToUniversalTime()
            $response.Close()

            $name = "downloaded.file"
            try {
                $uri = [Uri]$sourcePath
                $name = [System.IO.Path]::GetFileName($uri.AbsolutePath)
            } catch {}

            return @{
                Type = "FTP"
                SourceKey = $sourcePath
                LastModifiedUtc = $lastModified
                DisplayName = $name
            }
        }
        "File locale / rete" {
            if (-not (Test-Path -LiteralPath $sourcePath)) { throw "File sorgente non trovato." }

            $item = Get-Item -LiteralPath $sourcePath
            if ($item.PSIsContainer) { throw "Hai scelto una cartella. Usa il tipo Cartella." }

            return @{
                Type = "File"
                SourceKey = $item.FullName
                LastModifiedUtc = $item.LastWriteTimeUtc
                DisplayName = $item.Name
                FullPath = $item.FullName
            }
        }
        "Cartella" {
            if (-not (Test-Path -LiteralPath $sourcePath)) { throw "Cartella sorgente non trovata." }

            $item = Get-Item -LiteralPath $sourcePath
            if (-not $item.PSIsContainer) { throw "Per questo tipo devi scegliere una cartella." }

            $pattern = $script:txtFolderPattern.Text.Trim()
            if ([string]::IsNullOrWhiteSpace($pattern)) { $pattern = "*.xml" }

            $latest = Get-ChildItem -LiteralPath $item.FullName -File -Filter $pattern | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
            if (-not $latest) { throw "Nessun file trovato nella cartella con il filtro indicato." }

            return @{
                Type = "Folder"
                SourceKey = $latest.FullName
                LastModifiedUtc = $latest.LastWriteTimeUtc
                DisplayName = $latest.Name
                FullPath = $latest.FullName
            }
        }
        default {
            throw "Tipo sorgente non supportato."
        }
    }
}

function Copy-FromResolvedSource {
    param(
        $Resolved,
        [string]$DestinationPath
    )

    $tempPath = "$DestinationPath.download"

    try {
        switch ($Resolved.Type) {
            "FTP" {
                $request = New-FtpRequest -Url $script:txtSourcePath.Text.Trim() -Method ([System.Net.WebRequestMethods+Ftp]::DownloadFile) -Username $script:txtUsername.Text.Trim() -Password $script:txtPassword.Text
                $response = $request.GetResponse()
                $stream = $response.GetResponseStream()
                $fileStream = [System.IO.File]::Create($tempPath)
                $stream.CopyTo($fileStream)
                $fileStream.Close()
                $stream.Close()
                $response.Close()
            }
            "File" {
                Copy-Item -LiteralPath $Resolved.FullPath -Destination $tempPath -Force
            }
            "Folder" {
                Copy-Item -LiteralPath $Resolved.FullPath -Destination $tempPath -Force
            }
        }

        Move-Item -Path $tempPath -Destination $DestinationPath -Force
    } catch {
        if (Test-Path -LiteralPath $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}

function Invoke-Sync {
    param([bool]$SilentNoUpdate = $false)

    if (-not (Require-Fields)) { return }

    $destinationFolder = $script:txtDestinationFolder.Text.Trim()
    New-Item -ItemType Directory -Force -Path $destinationFolder | Out-Null
    Save-Config

    try {
        Set-AirBadge -State "checking"
        Set-Status -Text "Checking" -Color $theme.Accent3
        Write-Log "Verifica aggiornamenti."

        $resolved = Resolve-Source
        $destinationName = $script:txtDestinationFileName.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($destinationName)) { $destinationName = $resolved.DisplayName }
        if ([string]::IsNullOrWhiteSpace($destinationName)) { $destinationName = "synced.file" }

        $destinationPath = Join-Path $destinationFolder $destinationName
        $state = Get-State
        $previousTime = $null
        if ($state.lastModifiedUtc) {
            try { $previousTime = [datetime]::Parse($state.lastModifiedUtc).ToUniversalTime() } catch {}
        }

        $mustUpdate = $false
        if (-not (Test-Path -LiteralPath $destinationPath)) {
            $mustUpdate = $true
        } elseif (-not $previousTime) {
            $mustUpdate = $true
        } elseif ($resolved.SourceKey -ne [string]$state.sourceKey) {
            $mustUpdate = $true
        } elseif ($resolved.LastModifiedUtc -gt $previousTime) {
            $mustUpdate = $true
        }

        if ($mustUpdate) {
            Copy-FromResolvedSource -Resolved $resolved -DestinationPath $destinationPath
            Save-State -SourceKey $resolved.SourceKey -LastModifiedUtc $resolved.LastModifiedUtc
            Refresh-LastUpdateDisplay
            Write-Log ("File aggiornato: " + $destinationPath)
            Show-TrayTip -Title "BB sync" -Text "File aggiornato correttamente."
        } elseif (-not $SilentNoUpdate) {
            Write-Log "Nessun aggiornamento rilevato."
        }

        if ($script:isMonitoring) {
            Set-AirBadge -State "active"
            Set-Status -Text "Monitor attivo" -Color $theme.Accent2
        } else {
            Set-AirBadge -State "ready"
            Set-Status -Text "Ready" -Color $theme.Accent
        }
    } catch {
        Set-AirBadge -State "error"
        Set-Status -Text "Errore" -Color $theme.Error
        Write-Log ("Errore: " + $_.Exception.Message)
        Show-TrayTip -Title "BB sync" -Text "Errore durante il controllo."
    }

    Refresh-Overview
}

function Check-InactivityAlerts {
    $state = Get-State
    $flags = if ($state.alertFlags) { $state.alertFlags } else { @{} }
    $now = Get-Date

    $lastSync = $null
    if ($state.lastSyncLocal) {
        try { $lastSync = [datetime]::Parse($state.lastSyncLocal) } catch {}
    }

    foreach ($period in $script:periodControls) {
        if (-not $period.EnabledCheck.Checked) { continue }

        try {
            $from = Parse-TimeText $period.FromText.Text.Trim()
            $to = Parse-TimeText $period.ToText.Text.Trim()
        } catch {
            continue
        }

        if (-not (Is-NowInWindow -From $from -To $to -Now $now)) { continue }

        $reference = if ($lastSync) { $lastSync } else { Get-WindowStartReference -From $from -To $to -Now $now }
        if ((($now - $reference).TotalMinutes) -lt [int]$period.Threshold.Value) { continue }

        $syncToken = if ($state.lastSyncLocal) { $state.lastSyncLocal } else { "none" }
        $baseKey = "{0}|{1}|{2}" -f $period.Name, $now.ToString("yyyy-MM-dd"), $syncToken
        $mode = [string]$period.ModeCombo.SelectedItem
        $shouldSend = $false

        if ($mode -eq "Ripeti ogni X minuti") {
            $lastSentKey = $baseKey + "|lastSent"
            $repeatEvery = [int]$period.RepeatEvery.Value
            $lastSent = $null
            if ($flags.ContainsKey($lastSentKey)) {
                try { $lastSent = [datetime]::Parse($flags[$lastSentKey]) } catch {}
            }

            if (-not $lastSent) {
                $shouldSend = $true
            } elseif ((($now - $lastSent).TotalMinutes) -ge $repeatEvery) {
                $shouldSend = $true
            }
        } else {
            $onceKey = $baseKey + "|once"
            if (-not $flags.ContainsKey($onceKey)) {
                $shouldSend = $true
            }
        }

        if (-not $shouldSend) { continue }

        $lastSyncText = if ($lastSync) { $lastSync.ToString("dd/MM/yyyy HH:mm:ss") } else { "mai" }
        $message = "BB sync {0}: nessun aggiornamento nel {1} tra {2} e {3}. Ultimo aggiornamento: {4}." -f $script:version, $period.Name, $period.FromText.Text.Trim(), $period.ToText.Text.Trim(), $lastSyncText

        $sent = $false
        if ($period.TelegramCheck.Checked) {
            if (Send-TelegramMessage -Text $message) { $sent = $true }
        }
        if ($period.EmailCheck.Checked) {
            if (Send-EmailMessage -Subject ("BB sync alert - " + $period.Name) -Body $message) { $sent = $true }
        }

        if ($sent) {
            if ($mode -eq "Ripeti ogni X minuti") {
                $flags[$baseKey + "|lastSent"] = (Get-Date).ToString("o")
            } else {
                $flags[$baseKey + "|once"] = (Get-Date).ToString("o")
            }

            $state.alertFlags = $flags
            Save-StateObject -State $state
            Write-Log ("Alert inattivita inviato per " + $period.Name)
            Write-AlertHistory ("ALERT " + $period.Name + " inviato")
        }
    }
}

function Start-Monitoring {
    if (-not (Require-Fields)) { return }
    if (-not (Validate-Periods)) { return }
    if (-not (Validate-NotificationSettings)) { return }

    Save-Config
    $script:syncTimer.Interval = [int]$script:numInterval.Value * 60 * 1000
    $script:syncTimer.Start()
    $script:alertTimer.Start()
    $script:isMonitoring = $true
    $script:btnStart.Enabled = $false
    $script:btnStop.Enabled = $true
    Set-AirBadge -State "active"
    Set-Status -Text "Monitor attivo" -Color $theme.Accent2
    Write-Log ("Monitoraggio avviato. Controllo ogni {0} minuti." -f [int]$script:numInterval.Value)
    Invoke-Sync -SilentNoUpdate:$true
}

function Stop-Monitoring {
    $script:syncTimer.Stop()
    $script:alertTimer.Stop()
    $script:isMonitoring = $false
    $script:btnStart.Enabled = $true
    $script:btnStop.Enabled = $false
    Set-AirBadge -State "ready"
    Set-Status -Text "Ready" -Color $theme.Accent
    Write-Log "Monitoraggio fermato."
}

function New-Card {
    param([System.Drawing.Color]$Color)
    $panel = [System.Windows.Forms.Panel]::new()
    $panel.BackColor = $Color
    $panel.Margin = [System.Windows.Forms.Padding]::new(0)
    return $panel
}

function New-TextBox {
    $tb = [System.Windows.Forms.TextBox]::new()
    $tb.Dock = [System.Windows.Forms.DockStyle]::Fill
    $tb.Font = $fontText
    $tb.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    return $tb
}

function New-ActionButton {
    param(
        [string]$Text,
        [System.Drawing.Color]$BackColor,
        [System.Drawing.Color]$ForeColor
    )

    $btn = [System.Windows.Forms.Button]::new()
    $btn.Text = $Text
    $btn.Height = 36
    $btn.Width = 145
    $btn.Font = $fontLabel
    $btn.BackColor = $BackColor
    $btn.ForeColor = $ForeColor
    $btn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btn.FlatAppearance.BorderSize = 0
    return $btn
}

function New-PeriodPanel {
    param([int]$Index)

    $group = [System.Windows.Forms.GroupBox]::new()
    $group.Text = "Periodo $Index"
    $group.Dock = [System.Windows.Forms.DockStyle]::Top
    $group.Height = 132
    $group.Font = $fontLabel
    $group.ForeColor = $theme.Text

    $layout = [System.Windows.Forms.TableLayoutPanel]::new()
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.Padding = [System.Windows.Forms.Padding]::new(8)
    $layout.ColumnCount = 10
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 72))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 76))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 24))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 76))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 170))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 92))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 84))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 110))
    [void]$layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
    $layout.RowCount = 3
    [void]$layout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 34))
    [void]$layout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 34))
    [void]$layout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 30))
    [void]$group.Controls.Add($layout)

    $chkEnabled = [System.Windows.Forms.CheckBox]::new()
    $chkEnabled.Text = "Attivo"
    $chkEnabled.Dock = [System.Windows.Forms.DockStyle]::Fill
    [void]$layout.Controls.Add($chkEnabled, 0, 0)

    $txtFrom = New-TextBox
    $txtFrom.Text = "08:00"
    [void]$layout.Controls.Add($txtFrom, 1, 0)

    $dash = [System.Windows.Forms.Label]::new()
    $dash.Text = "-"
    $dash.Dock = [System.Windows.Forms.DockStyle]::Fill
    $dash.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    [void]$layout.Controls.Add($dash, 2, 0)

    $txtTo = New-TextBox
    $txtTo.Text = "12:00"
    [void]$layout.Controls.Add($txtTo, 3, 0)

    $threshold = [System.Windows.Forms.NumericUpDown]::new()
    $threshold.Minimum = 1
    $threshold.Maximum = 1440
    $threshold.Value = 60
    $threshold.Dock = [System.Windows.Forms.DockStyle]::Fill
    [void]$layout.Controls.Add($threshold, 4, 0)

    $modeCombo = [System.Windows.Forms.ComboBox]::new()
    $modeCombo.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    $modeCombo.Dock = [System.Windows.Forms.DockStyle]::Fill
    [void]$modeCombo.Items.Add("Una sola volta")
    [void]$modeCombo.Items.Add("Ripeti ogni X minuti")
    $modeCombo.SelectedIndex = 0
    [void]$layout.Controls.Add($modeCombo, 5, 0)

    $chkTelegram = [System.Windows.Forms.CheckBox]::new()
    $chkTelegram.Text = "Telegram"
    $chkTelegram.Dock = [System.Windows.Forms.DockStyle]::Fill
    [void]$layout.Controls.Add($chkTelegram, 6, 0)

    $chkEmail = [System.Windows.Forms.CheckBox]::new()
    $chkEmail.Text = "Email"
    $chkEmail.Dock = [System.Windows.Forms.DockStyle]::Fill
    [void]$layout.Controls.Add($chkEmail, 7, 0)

    $repeatLabel = [System.Windows.Forms.Label]::new()
    $repeatLabel.Text = "Ripeti ogni (min)"
    $repeatLabel.Font = $fontSmall
    $repeatLabel.ForeColor = $theme.Muted
    $repeatLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    [void]$layout.Controls.Add($repeatLabel, 8, 0)

    $topHint = [System.Windows.Forms.Label]::new()
    $topHint.Text = "Soglia inattivita in minuti"
    $topHint.Font = $fontSmall
    $topHint.ForeColor = $theme.Muted
    $topHint.Dock = [System.Windows.Forms.DockStyle]::Fill
    $topHint.AutoEllipsis = $true
    [void]$layout.Controls.Add($topHint, 9, 0)

    $repeatEvery = [System.Windows.Forms.NumericUpDown]::new()
    $repeatEvery.Minimum = 1
    $repeatEvery.Maximum = 1440
    $repeatEvery.Value = 5
    $repeatEvery.Dock = [System.Windows.Forms.DockStyle]::Fill
    [void]$layout.Controls.Add($repeatEvery, 8, 1)

    $repeatHint = [System.Windows.Forms.Label]::new()
    $repeatHint.Text = "Usato solo con 'Ripeti ogni X minuti'"
    $repeatHint.Font = $fontSmall
    $repeatHint.ForeColor = $theme.Muted
    $repeatHint.Dock = [System.Windows.Forms.DockStyle]::Fill
    $repeatHint.AutoEllipsis = $true
    [void]$layout.Controls.Add($repeatHint, 9, 1)

    $bottomHint = [System.Windows.Forms.Label]::new()
    $bottomHint.Text = "Seleziona Telegram e/o Email per gli alert di questo periodo."
    $bottomHint.Font = $fontSmall
    $bottomHint.ForeColor = $theme.Muted
    $bottomHint.AutoSize = $true
    $bottomHint.MaximumSize = [System.Drawing.Size]::new(1100, 0)
    [void]$layout.Controls.Add($bottomHint, 0, 2)
    $layout.SetColumnSpan($bottomHint, 10)

    return [PSCustomObject]@{
        Name = "Periodo $Index"
        Group = $group
        EnabledCheck = $chkEnabled
        FromText = $txtFrom
        ToText = $txtTo
        Threshold = $threshold
        ModeCombo = $modeCombo
        RepeatEvery = $repeatEvery
        TelegramCheck = $chkTelegram
        EmailCheck = $chkEmail
    }
}

Show-SplashScreen
$script:mainForm = [System.Windows.Forms.Form]::new()
$form = $script:mainForm
$form.Text = "BB sync " + $script:version
$form.StartPosition = "CenterScreen"
$form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
$form.MinimumSize = [System.Drawing.Size]::new(1340, 920)
$form.BackColor = $theme.AppBg

$root = [System.Windows.Forms.TableLayoutPanel]::new()
$root.Dock = [System.Windows.Forms.DockStyle]::Fill
$root.Padding = [System.Windows.Forms.Padding]::new(18)
$root.RowCount = 2
[void]$root.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 100))
[void]$root.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$form.Controls.Add($root)

$header = New-Card -Color $theme.Header
$header.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$root.Controls.Add($header, 0, 0)

$headerLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$headerLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$headerLayout.Padding = [System.Windows.Forms.Padding]::new(18, 12, 18, 12)
$headerLayout.ColumnCount = 3
[void]$headerLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 90))
[void]$headerLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$headerLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 320))
[void]$header.Controls.Add($headerLayout)

$headerLogo = [System.Windows.Forms.PictureBox]::new()
$headerLogo.Dock = [System.Windows.Forms.DockStyle]::Fill
$headerLogo.SizeMode = "Zoom"
if (Test-Path $script:logoPngPath) {
    $headerLogo.Image = [System.Drawing.Image]::FromFile($script:logoPngPath)
}
[void]$headerLayout.Controls.Add($headerLogo, 0, 0)

$headerText = [System.Windows.Forms.TableLayoutPanel]::new()
$headerText.Dock = [System.Windows.Forms.DockStyle]::Fill
$headerText.RowCount = 2
[void]$headerText.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 38))
[void]$headerText.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$headerLayout.Controls.Add($headerText, 1, 0)

$lblTitle = [System.Windows.Forms.Label]::new()
$lblTitle.Text = "BB sync " + $script:version
$lblTitle.Font = $fontTitle
$lblTitle.ForeColor = $theme.White
$lblTitle.Dock = [System.Windows.Forms.DockStyle]::Fill
$lblTitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
[void]$headerText.Controls.Add($lblTitle, 0, 0)

$lblSub = [System.Windows.Forms.Label]::new()
$lblSub.Text = "Sync file, log giornalieri, Telegram, SMTP e Gmail per app."
$lblSub.Font = $fontText
$lblSub.ForeColor = [System.Drawing.Color]::FromArgb(240,255,255,255)
$lblSub.Dock = [System.Windows.Forms.DockStyle]::Fill
$lblSub.TextAlign = [System.Drawing.ContentAlignment]::TopLeft
[void]$headerText.Controls.Add($lblSub, 0, 1)

$statusFlow = [System.Windows.Forms.FlowLayoutPanel]::new()
$statusFlow.Dock = [System.Windows.Forms.DockStyle]::Fill
$statusFlow.WrapContents = $false
$statusFlow.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
$statusFlow.Padding = [System.Windows.Forms.Padding]::new(0, 16, 0, 0)
[void]$headerLayout.Controls.Add($statusFlow, 2, 0)

$script:lblAirBadge = [System.Windows.Forms.Label]::new()
$script:lblAirBadge.Size = [System.Drawing.Size]::new(120, 36)
$script:lblAirBadge.Font = $fontLabel
$script:lblAirBadge.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$script:lblAirBadge.Margin = [System.Windows.Forms.Padding]::new(0,0,12,0)
[void]$statusFlow.Controls.Add($script:lblAirBadge)

$script:lblStatus = [System.Windows.Forms.Label]::new()
$script:lblStatus.Size = [System.Drawing.Size]::new(175, 36)
$script:lblStatus.Font = $fontLabel
$script:lblStatus.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
[void]$statusFlow.Controls.Add($script:lblStatus)

$tabs = [System.Windows.Forms.TabControl]::new()
$tabs.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$root.Controls.Add($tabs, 0, 1)

$tabSync = [System.Windows.Forms.TabPage]::new("Sync")
$tabAlerts = [System.Windows.Forms.TabPage]::new("Alert inattivita")
$tabLogs = [System.Windows.Forms.TabPage]::new("Log")
$tabSync.AutoScroll = $true
$tabAlerts.AutoScroll = $true
$tabLogs.AutoScroll = $true
[void]$tabs.TabPages.Add($tabSync)
[void]$tabs.TabPages.Add($tabAlerts)
[void]$tabs.TabPages.Add($tabLogs)

# Sync tab
$syncLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$syncLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$syncLayout.Padding = [System.Windows.Forms.Padding]::new(18)
$syncLayout.ColumnCount = 2
$syncLayout.RowCount = 2
[void]$syncLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 62))
[void]$syncLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 38))
[void]$syncLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 72))
[void]$syncLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 28))
[void]$tabSync.Controls.Add($syncLayout)

$configCard = New-Card -Color $theme.Card
$configCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$configCard.Padding = [System.Windows.Forms.Padding]::new(20)
[void]$syncLayout.Controls.Add($configCard, 0, 0)

$overviewCard = New-Card -Color $theme.CardAlt
$overviewCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$overviewCard.Padding = [System.Windows.Forms.Padding]::new(20)
[void]$syncLayout.Controls.Add($overviewCard, 1, 0)

$miniLogCard = New-Card -Color $theme.Card
$miniLogCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$miniLogCard.Padding = [System.Windows.Forms.Padding]::new(18)
[void]$syncLayout.Controls.Add($miniLogCard, 0, 1)

$lastCard = New-Card -Color $theme.CardAlt
$lastCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$lastCard.Padding = [System.Windows.Forms.Padding]::new(18)
[void]$syncLayout.Controls.Add($lastCard, 1, 1)

$cfg = [System.Windows.Forms.TableLayoutPanel]::new()
$cfg.Dock = [System.Windows.Forms.DockStyle]::Fill
$cfg.RowCount = 10
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 32))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 34))
[void]$cfg.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$configCard.Controls.Add($cfg)

$cfgTitle = [System.Windows.Forms.Label]::new()
$cfgTitle.Text = "Configurazione Sync"
$cfgTitle.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 15, [System.Drawing.FontStyle]::Bold)
$cfgTitle.ForeColor = $theme.Text
[void]$cfg.Controls.Add($cfgTitle, 0, 0)

$rowType = [System.Windows.Forms.TableLayoutPanel]::new()
$rowType.Dock = [System.Windows.Forms.DockStyle]::Fill
$rowType.ColumnCount = 3
[void]$rowType.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$rowType.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 260))
[void]$rowType.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$cfg.Controls.Add($rowType, 0, 1)

$lblType = [System.Windows.Forms.Label]::new()
$lblType.Text = "Tipo sorgente"
$lblType.Font = $fontLabel
$lblType.ForeColor = $theme.Muted
$lblType.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$rowType.Controls.Add($lblType, 0, 0)

$script:cmbSourceType = [System.Windows.Forms.ComboBox]::new()
$script:cmbSourceType.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:cmbSourceType.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
[void]$script:cmbSourceType.Items.Add("FTP")
[void]$script:cmbSourceType.Items.Add("File locale / rete")
[void]$script:cmbSourceType.Items.Add("Cartella")
$script:cmbSourceType.SelectedIndex = 0
[void]$rowType.Controls.Add($script:cmbSourceType, 1, 0)

$rowSource = [System.Windows.Forms.TableLayoutPanel]::new()
$rowSource.Dock = [System.Windows.Forms.DockStyle]::Fill
$rowSource.ColumnCount = 3
[void]$rowSource.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$rowSource.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$rowSource.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 92))
[void]$cfg.Controls.Add($rowSource, 0, 2)

$script:lblSource = [System.Windows.Forms.Label]::new()
$script:lblSource.Text = "URL sorgente"
$script:lblSource.Font = $fontLabel
$script:lblSource.ForeColor = $theme.Muted
$script:lblSource.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$rowSource.Controls.Add($script:lblSource, 0, 0)

$script:txtSourcePath = New-TextBox
[void]$rowSource.Controls.Add($script:txtSourcePath, 1, 0)

$script:btnBrowseSource = New-ActionButton -Text "Sfoglia" -BackColor $theme.Accent -ForeColor $theme.White
$script:btnBrowseSource.Width = 88
[void]$rowSource.Controls.Add($script:btnBrowseSource, 2, 0)

$script:lblSourceHint = [System.Windows.Forms.Label]::new()
$script:lblSourceHint.Font = $fontSmall
$script:lblSourceHint.ForeColor = $theme.Muted
$script:lblSourceHint.AutoSize = $true
$script:lblSourceHint.MaximumSize = [System.Drawing.Size]::new(820, 0)
[void]$cfg.Controls.Add($script:lblSourceHint, 0, 3)

$script:rowAuth = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowAuth.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:rowAuth.ColumnCount = 4
[void]$script:rowAuth.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$script:rowAuth.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$script:rowAuth.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowAuth.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$cfg.Controls.Add($script:rowAuth, 0, 4)

$lblUser = [System.Windows.Forms.Label]::new()
$lblUser.Text = "Username FTP"
$lblUser.Font = $fontLabel
$lblUser.ForeColor = $theme.Muted
$lblUser.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$script:rowAuth.Controls.Add($lblUser, 0, 0)

$script:txtUsername = New-TextBox
[void]$script:rowAuth.Controls.Add($script:txtUsername, 1, 0)

$lblPass = [System.Windows.Forms.Label]::new()
$lblPass.Text = "Password FTP"
$lblPass.Font = $fontLabel
$lblPass.ForeColor = $theme.Muted
$lblPass.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$script:rowAuth.Controls.Add($lblPass, 2, 0)

$script:txtPassword = New-TextBox
$script:txtPassword.UseSystemPasswordChar = $true
[void]$script:rowAuth.Controls.Add($script:txtPassword, 3, 0)

$script:rowFolder = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowFolder.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:rowFolder.ColumnCount = 4
[void]$script:rowFolder.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$script:rowFolder.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 180))
[void]$script:rowFolder.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 110))
[void]$script:rowFolder.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$cfg.Controls.Add($script:rowFolder, 0, 5)

$lblPattern = [System.Windows.Forms.Label]::new()
$lblPattern.Text = "Filtro cartella"
$lblPattern.Font = $fontLabel
$lblPattern.ForeColor = $theme.Muted
$lblPattern.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$script:rowFolder.Controls.Add($lblPattern, 0, 0)

$script:txtFolderPattern = New-TextBox
$script:txtFolderPattern.Text = "*.xml"
[void]$script:rowFolder.Controls.Add($script:txtFolderPattern, 1, 0)

$lblPatternExample = [System.Windows.Forms.Label]::new()
$lblPatternExample.Text = "Esempi"
$lblPatternExample.Font = $fontLabel
$lblPatternExample.ForeColor = $theme.Muted
[void]$script:rowFolder.Controls.Add($lblPatternExample, 2, 0)

$lblPatternHint = [System.Windows.Forms.Label]::new()
$lblPatternHint.Text = "*.xml   *.csv   *.*"
$lblPatternHint.Font = $fontSmall
$lblPatternHint.ForeColor = $theme.Muted
[void]$script:rowFolder.Controls.Add($lblPatternHint, 3, 0)

$rowDest = [System.Windows.Forms.TableLayoutPanel]::new()
$rowDest.Dock = [System.Windows.Forms.DockStyle]::Fill
$rowDest.ColumnCount = 3
[void]$rowDest.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$rowDest.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$rowDest.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 92))
[void]$cfg.Controls.Add($rowDest, 0, 6)

$lblDest = [System.Windows.Forms.Label]::new()
$lblDest.Text = "Cartella destinazione"
$lblDest.Font = $fontLabel
$lblDest.ForeColor = $theme.Muted
$lblDest.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$rowDest.Controls.Add($lblDest, 0, 0)

$script:txtDestinationFolder = New-TextBox
[void]$rowDest.Controls.Add($script:txtDestinationFolder, 1, 0)

$script:btnBrowseDest = New-ActionButton -Text "Sfoglia" -BackColor $theme.Accent -ForeColor $theme.White
$script:btnBrowseDest.Width = 88
[void]$rowDest.Controls.Add($script:btnBrowseDest, 2, 0)

$rowName = [System.Windows.Forms.TableLayoutPanel]::new()
$rowName.Dock = [System.Windows.Forms.DockStyle]::Fill
$rowName.ColumnCount = 6
[void]$rowName.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$rowName.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 220))
[void]$rowName.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$rowName.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 90))
[void]$rowName.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$rowName.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$cfg.Controls.Add($rowName, 0, 7)

$lblFileName = [System.Windows.Forms.Label]::new()
$lblFileName.Text = "Nome file destinazione"
$lblFileName.Font = $fontLabel
$lblFileName.ForeColor = $theme.Muted
$lblFileName.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$rowName.Controls.Add($lblFileName, 0, 0)

$script:txtDestinationFileName = New-TextBox
[void]$rowName.Controls.Add($script:txtDestinationFileName, 1, 0)

$lblInterval = [System.Windows.Forms.Label]::new()
$lblInterval.Text = "Controllo ogni"
$lblInterval.Font = $fontLabel
$lblInterval.ForeColor = $theme.Muted
$lblInterval.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$rowName.Controls.Add($lblInterval, 2, 0)

$script:numInterval = [System.Windows.Forms.NumericUpDown]::new()
$script:numInterval.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:numInterval.Minimum = 1
$script:numInterval.Maximum = 1440
$script:numInterval.Value = 5
[void]$rowName.Controls.Add($script:numInterval, 3, 0)

$lblMin = [System.Windows.Forms.Label]::new()
$lblMin.Text = "min"
$lblMin.Font = $fontLabel
$lblMin.ForeColor = $theme.Muted
$lblMin.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$rowName.Controls.Add($lblMin, 4, 0)

$rowOptions = [System.Windows.Forms.Panel]::new()
$rowOptions.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$cfg.Controls.Add($rowOptions, 0, 8)

$script:chkTray = [System.Windows.Forms.CheckBox]::new()
$script:chkTray.Text = "Minimizza nel tray"
$script:chkTray.AutoSize = $true
$script:chkTray.Checked = $true
$script:chkTray.ForeColor = $theme.Muted
$script:chkTray.Font = $fontSmall
$script:chkTray.Location = [System.Drawing.Point]::new(0, 6)
[void]$rowOptions.Controls.Add($script:chkTray)

$buttonRow = [System.Windows.Forms.FlowLayoutPanel]::new()
$buttonRow.Dock = [System.Windows.Forms.DockStyle]::Top
$buttonRow.Height = 44
$buttonRow.WrapContents = $false
[void]$cfg.Controls.Add($buttonRow, 0, 9)

$script:btnSave = New-ActionButton -Text "Salva config" -BackColor $theme.Border -ForeColor $theme.Text
$script:btnCheck = New-ActionButton -Text "Controlla ora" -BackColor $theme.Accent3 -ForeColor $theme.White
$script:btnStart = New-ActionButton -Text "Avvia monitoraggio" -BackColor $theme.Accent2 -ForeColor $theme.White
$script:btnStart.Width = 190
$script:btnStop = New-ActionButton -Text "Ferma" -BackColor $theme.Ready -ForeColor $theme.White
$script:btnStop.Width = 110
$script:btnStop.Enabled = $false
[void]$buttonRow.Controls.Add($script:btnSave)
[void]$buttonRow.Controls.Add($script:btnCheck)
[void]$buttonRow.Controls.Add($script:btnStart)
[void]$buttonRow.Controls.Add($script:btnStop)

$overviewLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$overviewLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$overviewLayout.RowCount = 5
[void]$overviewLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 34))
[void]$overviewLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 44))
[void]$overviewLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 106))
[void]$overviewLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 106))
[void]$overviewLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$overviewCard.Controls.Add($overviewLayout)

$overviewTitle = [System.Windows.Forms.Label]::new()
$overviewTitle.Text = "Panoramica"
$overviewTitle.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 15, [System.Drawing.FontStyle]::Bold)
$overviewTitle.ForeColor = $theme.Text
[void]$overviewLayout.Controls.Add($overviewTitle, 0, 0)

$overviewHint = [System.Windows.Forms.Label]::new()
$overviewHint.Text = "Stato corrente della sincronizzazione."
$overviewHint.Font = $fontSmall
$overviewHint.ForeColor = $theme.Muted
$overviewHint.AutoSize = $true
$overviewHint.MaximumSize = [System.Drawing.Size]::new(360, 0)
[void]$overviewLayout.Controls.Add($overviewHint, 0, 1)

$metricCard = New-Card -Color $theme.Card
$metricCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$metricCard.Padding = [System.Windows.Forms.Padding]::new(16, 14, 16, 14)
[void]$overviewLayout.Controls.Add($metricCard, 0, 2)

$metricLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$metricLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$metricLayout.ColumnCount = 2
$metricLayout.RowCount = 2
[void]$metricLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$metricLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$metricLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 22))
[void]$metricLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$metricCard.Controls.Add($metricLayout)

$m1 = [System.Windows.Forms.Label]::new()
$m1.Text = "Modalita"
$m1.Font = $fontSmall
$m1.ForeColor = $theme.Muted
[void]$metricLayout.Controls.Add($m1, 0, 0)

$m2 = [System.Windows.Forms.Label]::new()
$m2.Text = "Intervallo"
$m2.Font = $fontSmall
$m2.ForeColor = $theme.Muted
[void]$metricLayout.Controls.Add($m2, 1, 0)

$script:valMode = [System.Windows.Forms.Label]::new()
$script:valMode.Font = $fontMetric
$script:valMode.ForeColor = $theme.Text
[void]$metricLayout.Controls.Add($script:valMode, 0, 1)

$script:valInterval = [System.Windows.Forms.Label]::new()
$script:valInterval.Font = $fontMetric
$script:valInterval.ForeColor = $theme.Accent3
[void]$metricLayout.Controls.Add($script:valInterval, 1, 1)

$sourceCard = New-Card -Color $theme.Card
$sourceCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$sourceCard.Padding = [System.Windows.Forms.Padding]::new(16, 14, 16, 14)
[void]$overviewLayout.Controls.Add($sourceCard, 0, 3)

$sourceLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$sourceLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$sourceLayout.RowCount = 2
[void]$sourceLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 22))
[void]$sourceLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$sourceCard.Controls.Add($sourceLayout)

$srcTitle = [System.Windows.Forms.Label]::new()
$srcTitle.Text = "Sorgente"
$srcTitle.Font = $fontSmall
$srcTitle.ForeColor = $theme.Muted
[void]$sourceLayout.Controls.Add($srcTitle, 0, 0)

$script:valSource = [System.Windows.Forms.Label]::new()
$script:valSource.Font = $fontLabel
$script:valSource.ForeColor = $theme.Text
$script:valSource.AutoEllipsis = $true
[void]$sourceLayout.Controls.Add($script:valSource, 0, 1)

$destCard = New-Card -Color $theme.Card
$destCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$destCard.Padding = [System.Windows.Forms.Padding]::new(16, 14, 16, 14)
[void]$overviewLayout.Controls.Add($destCard, 0, 4)

$destLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$destLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$destLayout.RowCount = 2
[void]$destLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 22))
[void]$destLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$destCard.Controls.Add($destLayout)

$destTitle = [System.Windows.Forms.Label]::new()
$destTitle.Text = "Destinazione"
$destTitle.Font = $fontSmall
$destTitle.ForeColor = $theme.Muted
[void]$destLayout.Controls.Add($destTitle, 0, 0)

$script:valDestination = [System.Windows.Forms.Label]::new()
$script:valDestination.Font = $fontLabel
$script:valDestination.ForeColor = $theme.Text
$script:valDestination.AutoEllipsis = $true
[void]$destLayout.Controls.Add($script:valDestination, 0, 1)

$miniLogLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$miniLogLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$miniLogLayout.RowCount = 2
[void]$miniLogLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 28))
[void]$miniLogLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$miniLogCard.Controls.Add($miniLogLayout)

$miniTitle = [System.Windows.Forms.Label]::new()
$miniTitle.Text = "Log rapido"
$miniTitle.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 13, [System.Drawing.FontStyle]::Bold)
$miniTitle.ForeColor = $theme.Text
[void]$miniLogLayout.Controls.Add($miniTitle, 0, 0)

$script:txtMiniLog = [System.Windows.Forms.TextBox]::new()
$script:txtMiniLog.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:txtMiniLog.Multiline = $true
$script:txtMiniLog.ReadOnly = $true
$script:txtMiniLog.ScrollBars = "Vertical"
$script:txtMiniLog.Font = $fontMono
[void]$miniLogLayout.Controls.Add($script:txtMiniLog, 0, 1)

$lastLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$lastLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$lastLayout.RowCount = 3
[void]$lastLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 24))
[void]$lastLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 44))
[void]$lastLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$lastCard.Controls.Add($lastLayout)

$lastTitle = [System.Windows.Forms.Label]::new()
$lastTitle.Text = "Ultimo aggiornamento"
$lastTitle.Font = $fontSmall
$lastTitle.ForeColor = $theme.Muted
[void]$lastLayout.Controls.Add($lastTitle, 0, 0)

$script:lblLastUpdate = [System.Windows.Forms.Label]::new()
$script:lblLastUpdate.Text = "Mai"
$script:lblLastUpdate.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 12, [System.Drawing.FontStyle]::Bold)
$script:lblLastUpdate.ForeColor = $theme.Accent2
$script:lblLastUpdate.AutoSize = $true
$script:lblLastUpdate.MaximumSize = [System.Drawing.Size]::new(360, 0)
[void]$lastLayout.Controls.Add($script:lblLastUpdate, 0, 1)

$lastHint = [System.Windows.Forms.Label]::new()
$lastHint.Text = "Si aggiorna solo quando avviene davvero una copia o un download."
$lastHint.Font = $fontSmall
$lastHint.ForeColor = $theme.Text
$lastHint.AutoSize = $true
$lastHint.MaximumSize = [System.Drawing.Size]::new(360, 0)
[void]$lastLayout.Controls.Add($lastHint, 0, 2)

# Alert tab
$alertOuter = [System.Windows.Forms.FlowLayoutPanel]::new()
$alertOuter.Dock = [System.Windows.Forms.DockStyle]::Top
$alertOuter.AutoSize = $true
$alertOuter.FlowDirection = [System.Windows.Forms.FlowDirection]::TopDown
$alertOuter.WrapContents = $false
$alertOuter.Padding = [System.Windows.Forms.Padding]::new(18)
[void]$tabAlerts.Controls.Add($alertOuter)

$telegramCard = New-Card -Color $theme.Card
$telegramCard.Width = 1180
$telegramCard.Height = 160
$telegramCard.Padding = [System.Windows.Forms.Padding]::new(18)
[void]$alertOuter.Controls.Add($telegramCard)

$telegramLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$telegramLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
$telegramLayout.RowCount = 4
$telegramLayout.ColumnCount = 3
[void]$telegramLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$telegramLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$telegramLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 110))
[void]$telegramCard.Controls.Add($telegramLayout)

$tgTitle = [System.Windows.Forms.Label]::new()
$tgTitle.Text = "Telegram"
$tgTitle.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 15, [System.Drawing.FontStyle]::Bold)
$tgTitle.ForeColor = $theme.Text
[void]$telegramLayout.Controls.Add($tgTitle, 0, 0)

$script:chkTelegramEnabled = [System.Windows.Forms.CheckBox]::new()
$script:chkTelegramEnabled.Text = "Abilita Telegram"
$script:chkTelegramEnabled.AutoSize = $true
$script:chkTelegramEnabled.Font = $fontLabel
[void]$telegramLayout.Controls.Add($script:chkTelegramEnabled, 1, 0)

$script:btnTestTelegram = New-ActionButton -Text "Test invio" -BackColor $theme.Accent3 -ForeColor $theme.White
$script:btnTestTelegram.Width = 96
[void]$telegramLayout.Controls.Add($script:btnTestTelegram, 2, 0)

$tgBot = [System.Windows.Forms.Label]::new()
$tgBot.Text = "Bot Token"
$tgBot.Font = $fontLabel
$tgBot.ForeColor = $theme.Muted
[void]$telegramLayout.Controls.Add($tgBot, 0, 1)

$script:txtTelegramBotToken = New-TextBox
$script:txtTelegramBotToken.UseSystemPasswordChar = $true
[void]$telegramLayout.Controls.Add($script:txtTelegramBotToken, 1, 1)

$tgChat = [System.Windows.Forms.Label]::new()
$tgChat.Text = "Chat ID"
$tgChat.Font = $fontLabel
$tgChat.ForeColor = $theme.Muted
[void]$telegramLayout.Controls.Add($tgChat, 0, 2)

$script:txtTelegramChatId = New-TextBox
[void]$telegramLayout.Controls.Add($script:txtTelegramChatId, 1, 2)

$tgHint = [System.Windows.Forms.Label]::new()
$tgHint.Text = "Inserisci bot token e chat id. Il token viene salvato protetto con Windows."
$tgHint.Font = $fontSmall
$tgHint.ForeColor = $theme.Muted
$tgHint.AutoSize = $true
$tgHint.MaximumSize = [System.Drawing.Size]::new(980, 0)
[void]$telegramLayout.Controls.Add($tgHint, 1, 3)

$emailCard = New-Card -Color $theme.Card
$emailCard.Width = 1180
$emailCard.AutoScroll = $true
$emailCard.Height = 380
$emailCard.AutoScroll = $true
$emailCard.Padding = [System.Windows.Forms.Padding]::new(18)
[void]$alertOuter.Controls.Add($emailCard)

$emailLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$emailLayout.AutoSize = $true
$emailLayout.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
$emailLayout.Dock = [System.Windows.Forms.DockStyle]::Top
$emailLayout.RowCount = 7
$emailLayout.ColumnCount = 1
[void]$emailLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 36))
[void]$emailLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$emailLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$emailLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$emailLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$emailLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 40))
[void]$emailLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 50))
[void]$emailCard.Controls.Add($emailLayout)

$emailTop = [System.Windows.Forms.TableLayoutPanel]::new()
$emailTop.Dock = [System.Windows.Forms.DockStyle]::Fill
$emailTop.ColumnCount = 4
[void]$emailTop.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 110))
[void]$emailTop.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 150))
[void]$emailTop.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 180))
[void]$emailTop.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$emailLayout.Controls.Add($emailTop, 0, 0)

$emailTitle = [System.Windows.Forms.Label]::new()
$emailTitle.Text = "Email"
$emailTitle.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 15, [System.Drawing.FontStyle]::Bold)
$emailTitle.ForeColor = $theme.Text
[void]$emailTop.Controls.Add($emailTitle, 0, 0)

$script:chkEmailEnabled = [System.Windows.Forms.CheckBox]::new()
$script:chkEmailEnabled.Text = "Abilita Email"
$script:chkEmailEnabled.AutoSize = $true
$script:chkEmailEnabled.Font = $fontLabel
[void]$emailTop.Controls.Add($script:chkEmailEnabled, 1, 0)

$script:cmbEmailMode = [System.Windows.Forms.ComboBox]::new()
$script:cmbEmailMode.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:cmbEmailMode.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
[void]$script:cmbEmailMode.Items.Add("SMTP standard")
[void]$script:cmbEmailMode.Items.Add("Gmail per app")
$script:cmbEmailMode.SelectedIndex = 0
[void]$emailTop.Controls.Add($script:cmbEmailMode, 2, 0)

$script:btnTestEmail = New-ActionButton -Text "Test invio" -BackColor $theme.Accent3 -ForeColor $theme.White
$script:btnTestEmail.Width = 96
[void]$emailTop.Controls.Add($script:btnTestEmail, 3, 0)

$script:lblEmailModeHint = [System.Windows.Forms.Label]::new()
$script:lblEmailModeHint.Font = $fontSmall
$script:lblEmailModeHint.ForeColor = $theme.Muted
$script:lblEmailModeHint.AutoSize = $true
$script:lblEmailModeHint.MaximumSize = [System.Drawing.Size]::new(980, 0)
[void]$emailLayout.Controls.Add($script:lblEmailModeHint, 0, 1)

$script:rowSmtpHost = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowSmtpHost.Dock = [System.Windows.Forms.DockStyle]::Top
$script:rowSmtpHost.ColumnCount = 4
[void]$script:rowSmtpHost.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowSmtpHost.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$script:rowSmtpHost.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowSmtpHost.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$emailLayout.Controls.Add($script:rowSmtpHost, 0, 2)

$smtpHostLbl = [System.Windows.Forms.Label]::new()
$smtpHostLbl.Text = "SMTP Host"
$smtpHostLbl.Font = $fontLabel
$smtpHostLbl.ForeColor = $theme.Muted
[void]$script:rowSmtpHost.Controls.Add($smtpHostLbl, 0, 0)

$script:txtSmtpHost = New-TextBox
[void]$script:rowSmtpHost.Controls.Add($script:txtSmtpHost, 1, 0)

$smtpPortLbl = [System.Windows.Forms.Label]::new()
$smtpPortLbl.Text = "Porta"
$smtpPortLbl.Font = $fontLabel
$smtpPortLbl.ForeColor = $theme.Muted
[void]$script:rowSmtpHost.Controls.Add($smtpPortLbl, 2, 0)

$script:numSmtpPort = [System.Windows.Forms.NumericUpDown]::new()
$script:numSmtpPort.Minimum = 1
$script:numSmtpPort.Maximum = 65535
$script:numSmtpPort.Value = 587
$script:numSmtpPort.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$script:rowSmtpHost.Controls.Add($script:numSmtpPort, 3, 0)

$script:rowSmtpCreds = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowSmtpCreds.Dock = [System.Windows.Forms.DockStyle]::Top
$script:rowSmtpCreds.ColumnCount = 4
[void]$script:rowSmtpCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowSmtpCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$script:rowSmtpCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowSmtpCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$emailLayout.Controls.Add($script:rowSmtpCreds, 0, 3)

$smtpUserLbl = [System.Windows.Forms.Label]::new()
$smtpUserLbl.Text = "Username"
$smtpUserLbl.Font = $fontLabel
$smtpUserLbl.ForeColor = $theme.Muted
[void]$script:rowSmtpCreds.Controls.Add($smtpUserLbl, 0, 0)

$script:txtSmtpUsername = New-TextBox
[void]$script:rowSmtpCreds.Controls.Add($script:txtSmtpUsername, 1, 0)

$smtpPassLbl = [System.Windows.Forms.Label]::new()
$smtpPassLbl.Text = "Password"
$smtpPassLbl.Font = $fontLabel
$smtpPassLbl.ForeColor = $theme.Muted
[void]$script:rowSmtpCreds.Controls.Add($smtpPassLbl, 2, 0)

$script:txtSmtpPassword = New-TextBox
$script:txtSmtpPassword.UseSystemPasswordChar = $true
[void]$script:rowSmtpCreds.Controls.Add($script:txtSmtpPassword, 3, 0)

$script:rowSmtpAddress = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowSmtpAddress.Dock = [System.Windows.Forms.DockStyle]::Top
$script:rowSmtpAddress.ColumnCount = 4
[void]$script:rowSmtpAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowSmtpAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$script:rowSmtpAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowSmtpAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$emailLayout.Controls.Add($script:rowSmtpAddress, 0, 4)

$smtpFromLbl = [System.Windows.Forms.Label]::new()
$smtpFromLbl.Text = "Mittente"
$smtpFromLbl.Font = $fontLabel
$smtpFromLbl.ForeColor = $theme.Muted
[void]$script:rowSmtpAddress.Controls.Add($smtpFromLbl, 0, 0)

$script:txtEmailFrom = New-TextBox
[void]$script:rowSmtpAddress.Controls.Add($script:txtEmailFrom, 1, 0)

$smtpToLbl = [System.Windows.Forms.Label]::new()
$smtpToLbl.Text = "Destinatario"
$smtpToLbl.Font = $fontLabel
$smtpToLbl.ForeColor = $theme.Muted
[void]$script:rowSmtpAddress.Controls.Add($smtpToLbl, 2, 0)

$script:txtEmailTo = New-TextBox
[void]$script:rowSmtpAddress.Controls.Add($script:txtEmailTo, 3, 0)

$script:rowSmtpSsl = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowSmtpSsl.Dock = [System.Windows.Forms.DockStyle]::Top
$script:rowSmtpSsl.ColumnCount = 2
[void]$script:rowSmtpSsl.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowSmtpSsl.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$emailLayout.Controls.Add($script:rowSmtpSsl, 0, 5)

$smtpSslLbl = [System.Windows.Forms.Label]::new()
$smtpSslLbl.Text = "Sicurezza"
$smtpSslLbl.Font = $fontLabel
$smtpSslLbl.ForeColor = $theme.Muted
[void]$script:rowSmtpSsl.Controls.Add($smtpSslLbl, 0, 0)

$script:chkSmtpSsl = [System.Windows.Forms.CheckBox]::new()
$script:chkSmtpSsl.Text = "Usa SSL/TLS"
$script:chkSmtpSsl.AutoSize = $true
$script:chkSmtpSsl.Font = $fontLabel
[void]$script:rowSmtpSsl.Controls.Add($script:chkSmtpSsl, 1, 0)

$script:rowGmailCreds = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowGmailCreds.Dock = [System.Windows.Forms.DockStyle]::Top
$script:rowGmailCreds.ColumnCount = 4
[void]$script:rowGmailCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowGmailCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$script:rowGmailCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowGmailCreds.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$emailLayout.Controls.Add($script:rowGmailCreds, 0, 6)

$gmailFromLbl = [System.Windows.Forms.Label]::new()
$gmailFromLbl.Text = "Mittente Gmail"
$gmailFromLbl.Font = $fontLabel
$gmailFromLbl.ForeColor = $theme.Muted
[void]$script:rowGmailCreds.Controls.Add($gmailFromLbl, 0, 0)

$script:txtGmailFrom = New-TextBox
[void]$script:rowGmailCreds.Controls.Add($script:txtGmailFrom, 1, 0)

$gmailPassLbl = [System.Windows.Forms.Label]::new()
$gmailPassLbl.Text = "Password per app"
$gmailPassLbl.Font = $fontLabel
$gmailPassLbl.ForeColor = $theme.Muted
[void]$script:rowGmailCreds.Controls.Add($gmailPassLbl, 2, 0)

$script:txtGmailAppPassword = New-TextBox
$script:txtGmailAppPassword.UseSystemPasswordChar = $true
[void]$script:rowGmailCreds.Controls.Add($script:txtGmailAppPassword, 3, 0)

$script:rowGmailAddress = [System.Windows.Forms.TableLayoutPanel]::new()
$script:rowGmailAddress.Dock = [System.Windows.Forms.DockStyle]::Top
$script:rowGmailAddress.ColumnCount = 4
[void]$script:rowGmailAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowGmailAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$script:rowGmailAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 120))
[void]$script:rowGmailAddress.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
[void]$emailLayout.Controls.Add($script:rowGmailAddress, 0, 7)

$gmailBlank = [System.Windows.Forms.Label]::new()
$gmailBlank.Text = ""
[void]$script:rowGmailAddress.Controls.Add($gmailBlank, 0, 0)

$gmailHint = [System.Windows.Forms.Label]::new()
$gmailHint.Text = "smtp.gmail.com e porta 587 vengono usati automaticamente."
$gmailHint.Font = $fontSmall
$gmailHint.ForeColor = $theme.Muted
[void]$script:rowGmailAddress.Controls.Add($gmailHint, 1, 0)

$gmailToLbl = [System.Windows.Forms.Label]::new()
$gmailToLbl.Text = "Destinatario"
$gmailToLbl.Font = $fontLabel
$gmailToLbl.ForeColor = $theme.Muted
[void]$script:rowGmailAddress.Controls.Add($gmailToLbl, 2, 0)

$script:txtGmailTo = New-TextBox
[void]$script:rowGmailAddress.Controls.Add($script:txtGmailTo, 3, 0)

$periodsCard = New-Card -Color $theme.CardAlt
$periodsCard.Width = 1180
$periodsCard.Height = 470
$periodsCard.Padding = [System.Windows.Forms.Padding]::new(18)
[void]$alertOuter.Controls.Add($periodsCard)

$periodsLayout = [System.Windows.Forms.TableLayoutPanel]::new()
$periodsLayout.Dock = [System.Windows.Forms.DockStyle]::Top
$periodsLayout.AutoSize = $true
$periodsLayout.RowCount = 5
[void]$periodsLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 34))
[void]$periodsLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 34))
[void]$periodsLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 136))
[void]$periodsLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 136))
[void]$periodsLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 136))
[void]$periodsCard.Controls.Add($periodsLayout)

$periodsTitle = [System.Windows.Forms.Label]::new()
$periodsTitle.Text = "Periodi di inattivita"
$periodsTitle.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 15, [System.Drawing.FontStyle]::Bold)
$periodsTitle.ForeColor = $theme.Text
[void]$periodsLayout.Controls.Add($periodsTitle, 0, 0)

$periodsHint = [System.Windows.Forms.Label]::new()
$periodsHint.Text = "Se dentro un periodo non arriva nessun aggiornamento entro la soglia, parte l'alert."
$periodsHint.Font = $fontSmall
$periodsHint.ForeColor = $theme.Muted
$periodsHint.AutoSize = $true
$periodsHint.MaximumSize = [System.Drawing.Size]::new(980, 0)
[void]$periodsLayout.Controls.Add($periodsHint, 0, 1)

for ($i = 1; $i -le 3; $i++) {
    $period = New-PeriodPanel -Index $i
    [void]$script:periodControls.Add($period)
    [void]$periodsLayout.Controls.Add($period.Group, 0, $i + 1)
}

# Log tab
$logOuter = [System.Windows.Forms.TableLayoutPanel]::new()
$logOuter.Dock = [System.Windows.Forms.DockStyle]::Fill
$logOuter.Padding = [System.Windows.Forms.Padding]::new(18)
$logOuter.RowCount = 2
[void]$logOuter.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 42))
[void]$logOuter.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
[void]$tabLogs.Controls.Add($logOuter)

$logHeader = [System.Windows.Forms.Panel]::new()
$logHeader.Dock = [System.Windows.Forms.DockStyle]::Fill
[void]$logOuter.Controls.Add($logHeader, 0, 0)

$logTitle = [System.Windows.Forms.Label]::new()
$logTitle.Text = "Log attivita"
$logTitle.Font = [System.Drawing.Font]::new("Segoe UI Semibold", 14, [System.Drawing.FontStyle]::Bold)
$logTitle.ForeColor = $theme.Text
$logTitle.Dock = [System.Windows.Forms.DockStyle]::Left
$logTitle.Width = 180
[void]$logHeader.Controls.Add($logTitle)

$script:lblCurrentLogFile = [System.Windows.Forms.Label]::new()
$script:lblCurrentLogFile.Font = $fontSmall
$script:lblCurrentLogFile.ForeColor = $theme.Muted
$script:lblCurrentLogFile.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:lblCurrentLogFile.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
[void]$logHeader.Controls.Add($script:lblCurrentLogFile)

$logActions = [System.Windows.Forms.FlowLayoutPanel]::new()
$logActions.Dock = [System.Windows.Forms.DockStyle]::Right
$logActions.Width = 340
$logActions.WrapContents = $false
[void]$logHeader.Controls.Add($logActions)

$script:btnOpenLogFolder = New-ActionButton -Text "Apri cartella" -BackColor $theme.Accent -ForeColor $theme.White
$script:btnOpenLogFolder.Width = 110
[void]$logActions.Controls.Add($script:btnOpenLogFolder)

$script:btnSaveLog = New-ActionButton -Text "Salva log" -BackColor $theme.Accent3 -ForeColor $theme.White
$script:btnSaveLog.Width = 100
[void]$logActions.Controls.Add($script:btnSaveLog)

$script:btnResetLog = New-ActionButton -Text "Reset log" -BackColor $theme.Border -ForeColor $theme.Text
$script:btnResetLog.Width = 100
[void]$logActions.Controls.Add($script:btnResetLog)

$logCard = New-Card -Color $theme.Card
$logCard.Dock = [System.Windows.Forms.DockStyle]::Fill
$logCard.Padding = [System.Windows.Forms.Padding]::new(18)
[void]$logOuter.Controls.Add($logCard, 0, 1)

$script:txtLog = [System.Windows.Forms.TextBox]::new()
$script:txtLog.Dock = [System.Windows.Forms.DockStyle]::Fill
$script:txtLog.Multiline = $true
$script:txtLog.ReadOnly = $true
$script:txtLog.ScrollBars = "Vertical"
$script:txtLog.Font = $fontMono
[void]$logCard.Controls.Add($script:txtLog)

# Events
$script:cmbSourceType.Add_SelectedIndexChanged({ Update-SourceUi })
$script:cmbEmailMode.Add_SelectedIndexChanged({ Update-EmailUi })
$script:txtSourcePath.Add_TextChanged({ Refresh-Overview })
$script:txtDestinationFolder.Add_TextChanged({ Refresh-Overview })
$script:numInterval.Add_ValueChanged({ Refresh-Overview })

$script:btnBrowseSource.Add_Click({
    switch ([string]$script:cmbSourceType.SelectedItem) {
        "FTP" {
            [System.Windows.Forms.MessageBox]::Show("Inserisci manualmente l'URL FTP completo del file.", "BB sync")
        }
        "File locale / rete" {
            $dialog = [System.Windows.Forms.OpenFileDialog]::new()
            $dialog.Filter = "Tutti i file (*.*)|*.*"
            if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $script:txtSourcePath.Text = $dialog.FileName
                if ([string]::IsNullOrWhiteSpace($script:txtDestinationFileName.Text)) {
                    $script:txtDestinationFileName.Text = [System.IO.Path]::GetFileName($dialog.FileName)
                }
            }
        }
        "Cartella" {
            $dialog = [System.Windows.Forms.FolderBrowserDialog]::new()
            if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $script:txtSourcePath.Text = $dialog.SelectedPath
            }
        }
    }
})

$script:btnBrowseDest.Add_Click({
    $dialog = [System.Windows.Forms.FolderBrowserDialog]::new()
    if (-not [string]::IsNullOrWhiteSpace($script:txtDestinationFolder.Text) -and (Test-Path $script:txtDestinationFolder.Text)) {
        $dialog.SelectedPath = $script:txtDestinationFolder.Text
    }
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:txtDestinationFolder.Text = $dialog.SelectedPath
    }
})

$script:btnSave.Add_Click({
    if (-not (Validate-Periods)) { return }
    if (-not (Validate-NotificationSettings)) { return }
    Save-Config
    Write-Log "Configurazione salvata."
})

$script:btnCheck.Add_Click({ Invoke-Sync -SilentNoUpdate:$false })
$script:btnStart.Add_Click({ Start-Monitoring })
$script:btnStop.Add_Click({ Stop-Monitoring })
$script:btnOpenLogFolder.Add_Click({ Open-LogFolder })
$script:btnSaveLog.Add_Click({ Save-ActivityLog })
$script:btnResetLog.Add_Click({ Reset-ActivityLog })
$script:btnTestTelegram.Add_Click({ Test-TelegramSettings })
$script:btnTestEmail.Add_Click({ Test-EmailSettings })

$script:syncTimer.Add_Tick({ Invoke-Sync -SilentNoUpdate:$true })
$script:alertTimer.Add_Tick({ Check-InactivityAlerts })

$form.Add_Shown({
    Ensure-TrayIcon
    Set-AirBadge -State "ready"
    Set-Status -Text "Ready" -Color $theme.Accent
})

$form.Add_Resize({
    if ($script:chkTray.Checked -and $form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) {
        Minimize-ToTray
    }
})

$form.Add_FormClosing({
    param($sender, $e)

    if (-not $script:isRealExit -and $script:chkTray.Checked) {
        $e.Cancel = $true
        Minimize-ToTray
        return
    }

    Save-Config
    $script:syncTimer.Stop()
    $script:alertTimer.Stop()

    if ($headerLogo.Image) { $headerLogo.Image.Dispose() }

    if ($script:notifyIcon) {
        $script:notifyIcon.Visible = $false
        $script:notifyIcon.Dispose()
    }

    if ($script:trayIconResource) {
        try { $script:trayIconResource.Dispose() } catch {}
    }
})

$script:txtDestinationFolder.Text = Join-Path $script:appBase "download"
$script:chkSmtpSsl.Checked = $true

Load-Config
Update-SourceUi
Update-EmailUi
Refresh-Overview
Refresh-LastUpdateDisplay
Refresh-LogDisplay
Write-Log ("BB sync " + $script:version + " pronto.")
Set-AirBadge -State "ready"
Set-Status -Text "Ready" -Color $theme.Accent

[System.Windows.Forms.Application]::Run($form)





