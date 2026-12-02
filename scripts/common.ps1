# Shared implementation for Windows PowerShell 5.1. No actions run on import.
Set-StrictMode -Version 2.0

$script:SkillNetContainers = @('skillnet-db', 'skillnet-backend', 'skillnet-frontend')
$script:SkillNetFrontendUrl = 'http://localhost:8080'
$script:SkillNetBackendUrl = 'http://localhost:5095'
$script:SkillNetProfileStart = '# >>> SkillNet CLI >>>'
$script:SkillNetProfileEnd = '# <<< SkillNet CLI <<<'

function Write-SkillNetMessage {
    param([string]$Message, [ValidateSet('Heading', 'OK', 'STARTING', 'STOPPING', 'FAILED', 'Info')][string]$Kind = 'Info')
    $color = switch ($Kind) {
        'Heading' { 'Cyan' }; 'OK' { 'Green' }; 'FAILED' { 'Red' }
        'STARTING' { 'Yellow' }; 'STOPPING' { 'Yellow' }; default { 'Gray' }
    }
    $prefix = if ($Kind -in @('Heading', 'Info')) { '' } else { "[$Kind] " }
    Write-Host ($prefix + $Message) -ForegroundColor $color
}

function Assert-SkillNetDockerCli {
    if (-not (Get-Command docker.exe -CommandType Application -ErrorAction SilentlyContinue)) {
        throw 'Docker CLI was not found. Install Docker Desktop and open a new PowerShell terminal.'
    }
}

function ConvertTo-SkillNetNativeArgument {
    param([AllowEmptyString()][string]$Value)
    # Windows native argument quoting: escape quotes and the backslashes before them.
    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') { return $Value }
    return '"' + (($Value -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}

function Invoke-SkillNetDocker {
    param([string[]]$Arguments, [ValidateRange(1, 600)][int]$TimeoutSeconds = 10)
    $command = Get-Command docker.exe -CommandType Application -ErrorAction Stop
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $command.Source
    $info.Arguments = ($Arguments | ForEach-Object { ConvertTo-SkillNetNativeArgument $_ }) -join ' '
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $info
    try {
        [void]$process.Start()
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        $errorTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            # Kill only our timed-out Docker CLI process, never Docker Desktop/Engine.
            try { $process.Kill() } catch { }
            return [pscustomobject]@{ ExitCode = 124; Output = '' }
        }
        $process.WaitForExit()
        $output = $outputTask.GetAwaiter().GetResult()
        [void]$errorTask.GetAwaiter().GetResult()
        # Raw Docker stderr is deliberately not printed or returned to the caller.
        return [pscustomobject]@{ ExitCode = $process.ExitCode; Output = $output.Trim() }
    }
    finally { $process.Dispose() }
}

function Test-SkillNetEngine {
    param([int]$TimeoutSeconds = 5)
    $result = Invoke-SkillNetDocker -Arguments @('info', '--format', '{{.ServerVersion}}') -TimeoutSeconds $TimeoutSeconds
    return ($result.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($result.Output))
}

function Get-SkillNetDesktopPath {
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe' }
    if ($env:LOCALAPPDATA) { $candidates += Join-Path $env:LOCALAPPDATA 'Docker\Docker Desktop.exe' }
    foreach ($candidate in $candidates) { if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate } }
    return $null
}

function Start-SkillNetDesktop {
    if (-not (Get-Process -Name 'Docker Desktop' -ErrorAction SilentlyContinue)) {
        $path = Get-SkillNetDesktopPath
        if (-not $path) { throw 'Docker Desktop executable was not found. Start Docker Desktop manually and retry.' }
        Write-SkillNetMessage 'Launching Docker Desktop.' STARTING
        Start-Process -FilePath $path -WindowStyle Hidden -ErrorAction Stop | Out-Null
    }
    else { Write-SkillNetMessage 'Docker Desktop is running; waiting for its engine.' STARTING }
}

function Wait-SkillNetCheck {
    param([scriptblock]$Check, [int]$TimeoutSeconds, [string]$Description)
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $remaining = [Math]::Max(1, [int][Math]::Ceiling($TimeoutSeconds - $timer.Elapsed.TotalSeconds))
        if (& $Check $remaining) { return }
        $delay = [Math]::Min(1000, [Math]::Max(0, [int](($TimeoutSeconds - $timer.Elapsed.TotalSeconds) * 1000)))
        if ($delay -gt 0) { Start-Sleep -Milliseconds $delay }
    }
    throw "Timed out waiting for $Description ($TimeoutSeconds seconds)."
}

function Get-SkillNetContainer {
    param([ValidateSet('skillnet-db', 'skillnet-backend', 'skillnet-frontend')][string]$Name, [int]$TimeoutSeconds = 10)
    # Select state and ports only. Never inspect Config.Env or dump a container object.
    $format = '{"Running":{{.State.Running}},"Status":"{{.State.Status}}","StartedAt":"{{.State.StartedAt}}","Health":"{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}","Ports":{{if .State.Running}}{{json .NetworkSettings.Ports}}{{else}}{{json .HostConfig.PortBindings}}{{end}}}'
    $result = Invoke-SkillNetDocker -Arguments @('container', 'inspect', '--format', $format, $Name) -TimeoutSeconds $TimeoutSeconds
    if ($result.ExitCode -ne 0) { throw "Cannot inspect $Name. Verify that the existing container is present and Docker is accessible (exit $($result.ExitCode))." }
    try { return $result.Output | ConvertFrom-Json -ErrorAction Stop }
    catch { throw "Docker returned unexpected state information for $Name." }
}

function Start-SkillNetContainer {
    param([string]$Name)
    $state = Get-SkillNetContainer $Name
    if ($state.Status -in @('paused', 'removing', 'dead')) { throw "$Name is $($state.Status); resolve that state manually before starting." }
    if ($state.Running) { Write-SkillNetMessage "$Name is already running." OK; return }
    Write-SkillNetMessage $Name STARTING
    $result = Invoke-SkillNetDocker -Arguments @('container', 'start', $Name) -TimeoutSeconds 30
    if ($result.ExitCode -ne 0) { throw "Could not start $Name (exit $($result.ExitCode))." }
}

function Test-SkillNetSql {
    param([int]$TimeoutSeconds = 10)
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $state = Get-SkillNetContainer 'skillnet-db' -TimeoutSeconds $TimeoutSeconds
    if (-not $state.Running) { return $false }
    if ($state.Health -ne 'none') { return ($state.Health -eq 'healthy') }
    $remaining = [Math]::Max(1, $TimeoutSeconds - [int][Math]::Ceiling($timer.Elapsed.TotalSeconds))
    # Readiness signal only: no SQL login, environment inspection, or credential reads.
    # The official SQL Server image has bash, grep and timeout.
    $probe = 'grep -qF "SQL Server is now ready for client connections" /var/opt/mssql/log/errorlog && timeout 3 /bin/bash -c "echo > /dev/tcp/127.0.0.1/1433"'
    $result = Invoke-SkillNetDocker -Arguments @('exec', 'skillnet-db', '/bin/bash', '-c', $probe) -TimeoutSeconds $remaining
    return ($result.ExitCode -eq 0)
}

function Get-SkillNetHttp {
    param([string]$Url, [int]$TimeoutSeconds = 3)
    $response = $null
    try {
        $request = [System.Net.HttpWebRequest]::Create($Url)
        $request.Method = 'GET'
        $request.Proxy = $null
        $request.AllowAutoRedirect = $false
        $request.Timeout = $TimeoutSeconds * 1000
        $request.ReadWriteTimeout = $TimeoutSeconds * 1000
        try { $response = $request.GetResponse() }
        catch [System.Net.WebException] { $response = $_.Exception.Response }
        if ($null -eq $response) { return [pscustomobject]@{ Code = 0; Bearer = $false; Html = $false } }
        return [pscustomobject]@{
            Code = [int]$response.StatusCode
            Bearer = ($response.Headers['WWW-Authenticate'] -match '(?i)\bBearer\b')
            Html = ($response.ContentType -match '(?i)^text/html\b')
        }
    }
    catch { return [pscustomobject]@{ Code = 0; Bearer = $false; Html = $false } }
    finally { if ($null -ne $response) { $response.Close() } }
}

function Test-SkillNetApi {
    param([string]$BaseUrl, [int]$TimeoutSeconds = 3)
    $http = Get-SkillNetHttp -Url ($BaseUrl + '/api/auth/me') -TimeoutSeconds $TimeoutSeconds
    return ($http.Code -eq 401 -and $http.Bearer)
}

function Test-SkillNetFrontend {
    param([int]$TimeoutSeconds = 3)
    $http = Get-SkillNetHttp -Url $script:SkillNetFrontendUrl -TimeoutSeconds $TimeoutSeconds
    return ($http.Code -eq 200 -and $http.Html)
}

function Open-SkillNetBrowser {
    $chrome = $null
    foreach ($key in @('HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe')) {
        $entry = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if ($entry) {
            $defaultValue = $entry.PSObject.Properties['(default)']
            if ($defaultValue -and $defaultValue.Value -and (Test-Path -LiteralPath $defaultValue.Value -PathType Leaf)) { $chrome = $defaultValue.Value; break }
        }
    }
    if (-not $chrome) {
        foreach ($root in @($env:LOCALAPPDATA, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
            if ($root) {
                $path = Join-Path $root 'Google\Chrome\Application\chrome.exe'
                if (Test-Path -LiteralPath $path -PathType Leaf) { $chrome = $path; break }
            }
        }
    }
    if ($chrome) {
        try { Start-Process -FilePath $chrome -ArgumentList $script:SkillNetFrontendUrl -ErrorAction Stop | Out-Null; return }
        catch { Write-SkillNetMessage 'Chrome could not open; trying the default browser.' STARTING }
    }
    try { Start-Process -FilePath $script:SkillNetFrontendUrl -ErrorAction Stop | Out-Null }
    catch { Write-SkillNetMessage "Services are available, but the browser could not open. Visit $script:SkillNetFrontendUrl manually." STARTING }
}

function Get-SkillNetProfileContent {
    param([string]$Path)
    $encoding = New-Object System.Text.UTF8Encoding($true)
    $text = ''
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path -Force
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'The profile must be a regular file, not a directory or symbolic link.' }
        $reader = New-Object System.IO.StreamReader($Path, [System.Text.Encoding]::Default, $true)
        try { $text = $reader.ReadToEnd(); $encoding = $reader.CurrentEncoding }
        finally { $reader.Dispose() }
        # BOM-less UTF-8 is common. Preserve it if valid; otherwise retain Windows ANSI.
        $bytes = [IO.File]::ReadAllBytes($Path)
        if ($bytes.Length -gt 0 -and $bytes[0] -ne 0xEF -and $bytes[0] -ne 0xFF -and $bytes[0] -ne 0xFE -and $bytes[0] -ne 0) {
            try {
                $utf8 = New-Object System.Text.UTF8Encoding($false, $true)
                $text = $utf8.GetString($bytes); $encoding = $utf8
            } catch { }
        }
    }
    $startCount = [regex]::Matches($text, '(?m)^# >>> SkillNet CLI >>>\r?$').Count
    $endCount = [regex]::Matches($text, '(?m)^# <<< SkillNet CLI <<<\r?$').Count
    if ($startCount -ne $endCount -or $startCount -gt 1) { throw 'The SkillNet profile markers are incomplete or duplicated. Review the profile manually; nothing was changed.' }
    $pattern = '(?ms)^# >>> SkillNet CLI >>>\r?\n.*?^# <<< SkillNet CLI <<<\r?(?:\n|$)'
    if ($startCount -eq 1 -and -not [regex]::IsMatch($text, $pattern)) { throw 'The SkillNet profile markers are out of order. Nothing was changed.' }
    return [pscustomobject]@{ Text = $text; Encoding = $encoding; Pattern = $pattern; HasBlock = ($startCount -eq 1) }
}

function Set-SkillNetProfileContent {
    param([string]$Path, [string]$Text, [System.Text.Encoding]$Encoding)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) { [void][IO.Directory]::CreateDirectory($directory) }
    $temporary = Join-Path $directory ('.skillnet-profile-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($temporary, $Text, $Encoding)
        if (Test-Path -LiteralPath $Path) {
            $backup = $Path + '.skillnet-backup-' + [guid]::NewGuid().ToString('N')
            [IO.File]::Replace($temporary, $Path, $backup)
        }
        else { [IO.File]::Move($temporary, $Path) }
    }
    finally { if (Test-Path -LiteralPath $temporary) { [IO.File]::Delete($temporary) } }
}
