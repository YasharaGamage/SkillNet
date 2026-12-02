# Dependency-free isolated tests. Never invokes a real Docker client or user profile.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$source = Split-Path -Parent $PSScriptRoot
$sandbox = Join-Path $PSScriptRoot (".sandbox space's-" + [guid]::NewGuid().ToString('N'))
$passed = 0
$savedFunctions = @{}
foreach ($name in @('Start-SkillNet', 'Stop-SkillNet', 'Get-SkillNetStatus', 'Restart-SkillNet')) {
    $existingFunction = Get-Item -LiteralPath ('Function:\' + $name) -ErrorAction SilentlyContinue
    if ($existingFunction) { $savedFunctions[$name] = $existingFunction.ScriptBlock }
}
$savedMock = Get-Variable -Name SkillNetMock -Scope Global -ErrorAction SilentlyContinue
$savedSentinel = Get-Variable -Name SkillNetProfileSentinel -Scope Global -ErrorAction SilentlyContinue

function Assert-True { param([bool]$Value, [string]$Message) if (-not $Value) { throw $Message } }
function Reset-Mock {
    $global:SkillNetMock = @{
        Engine = $true; LaunchEngine = $true; DesktopLaunches = 0; BrowserOpens = 0
        Missing = ''; StopFailure = ''; SqlReady = $true; BackendReady = $true
        FrontendReady = $true; ProxyReady = $true; Health = 'none'
        States = @{ 'skillnet-db' = 'exited'; 'skillnet-backend' = 'exited'; 'skillnet-frontend' = 'exited' }
        Calls = (New-Object System.Collections.ArrayList)
    }
}
function Invoke-Entry {
    param([string]$Name, [hashtable]$Parameters = @{})
    & (Join-Path $sandbox $Name) @Parameters
    return $LASTEXITCODE
}
function Check {
    param([string]$Name, [scriptblock]$Body)
    Reset-Mock
    & $Body
    $script:passed++
    Write-Host "[OK] $Name" -ForegroundColor Green
}
function Mutation-Calls { return @($global:SkillNetMock.Calls | Where-Object { $_ -match '^container (start|stop) ' }) }

try {
    [void][IO.Directory]::CreateDirectory($sandbox)
    foreach ($file in Get-ChildItem -LiteralPath $source -Filter '*.ps1' -File) {
        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $sandbox $file.Name)
    }
    # Append replacements only to a disposable copy. Entry scripts still execute normally,
    # with the same parameter binding, exit behavior and shared helper import.
    $mocks = @'

function Assert-SkillNetDockerCli { }
function Write-SkillNetMessage { param($Message, $Kind = 'Info') }
function Start-SkillNetDesktop {
    $global:SkillNetMock.DesktopLaunches++
    if ($global:SkillNetMock.LaunchEngine) { $global:SkillNetMock.Engine = $true }
}
function Open-SkillNetBrowser { $global:SkillNetMock.BrowserOpens++ }
function Start-Sleep { param($Milliseconds) [Threading.Thread]::Sleep(5) }
function Out-Host { param([Parameter(ValueFromPipeline = $true)]$InputObject) process { } }
function Get-SkillNetHttp {
    param($Url, $TimeoutSeconds = 3)
    if ($Url -eq 'http://localhost:8080') {
        return [pscustomobject]@{ Code = $(if ($global:SkillNetMock.FrontendReady) { 200 } else { 503 }); Html = $true; Bearer = $false }
    }
    if ($Url -eq 'http://localhost:5095/api/auth/me') { $ready = $global:SkillNetMock.BackendReady }
    elseif ($Url -eq 'http://localhost:8080/api/auth/me') { $ready = $global:SkillNetMock.ProxyReady }
    else { throw 'Unexpected HTTP URL in isolated test.' }
    return [pscustomobject]@{ Code = $(if ($ready) { 401 } else { 200 }); Html = (-not $ready); Bearer = $ready }
}
function Invoke-SkillNetDocker {
    param([string[]]$Arguments, [int]$TimeoutSeconds = 10)
    [void]$global:SkillNetMock.Calls.Add(($Arguments -join ' '))
    if ($Arguments[0] -eq 'info') {
        return [pscustomobject]@{ ExitCode = $(if ($global:SkillNetMock.Engine) { 0 } else { 1 }); Output = $(if ($global:SkillNetMock.Engine) { 'test-engine' } else { '' }) }
    }
    if ($Arguments[0] -eq 'exec') {
        if ($Arguments[1] -ne 'skillnet-db') { throw 'Attempt to exec an unrelated container.' }
        return [pscustomobject]@{ ExitCode = $(if ($global:SkillNetMock.SqlReady) { 0 } else { 1 }); Output = '' }
    }
    if ($Arguments[0] -ne 'container') { throw 'Unexpected Docker command; real Docker is forbidden.' }
    $name = $Arguments[-1]
    if ($name -notin @('skillnet-db', 'skillnet-backend', 'skillnet-frontend')) { throw 'Attempt to operate an unrelated container.' }
    if ($Arguments[1] -eq 'inspect') {
        if ($Arguments[2] -ne '--format' -or $Arguments[3] -match '\.Config') { throw 'Unsafe container inspection.' }
        if ($name -eq $global:SkillNetMock.Missing) { return [pscustomobject]@{ ExitCode = 1; Output = '' } }
        return [pscustomobject]@{ ExitCode = 0; Output = (@{
            Running = ($global:SkillNetMock.States[$name] -eq 'running')
            Status = $global:SkillNetMock.States[$name]; Health = $global:SkillNetMock.Health
            StartedAt = [DateTimeOffset]::UtcNow.AddMinutes(-5).ToString('o')
            Ports = @{ '8080/tcp' = @(@{ HostIp = '127.0.0.1'; HostPort = '5095' }) }
        } | ConvertTo-Json -Depth 5 -Compress) }
    }
    if ($Arguments[1] -eq 'start') { $global:SkillNetMock.States[$name] = 'running' }
    elseif ($Arguments[1] -eq 'stop') {
        if ($name -eq $global:SkillNetMock.StopFailure) { return [pscustomobject]@{ ExitCode = 1; Output = '' } }
        $global:SkillNetMock.States[$name] = 'exited'
    }
    else { throw 'Unexpected Docker mutation; real Docker is forbidden.' }
    return [pscustomobject]@{ ExitCode = 0; Output = $name }
}
'@
    [IO.File]::AppendAllText((Join-Path $sandbox 'common.ps1'), $mocks, [Text.Encoding]::UTF8)

    Check 'Startup follows dependencies and opens the browser once' {
        Assert-True ((Invoke-Entry 'start.ps1') -eq 0) 'Startup failed.'
        Assert-True (((Mutation-Calls) -join '|') -eq 'container start skillnet-db|container start skillnet-backend|container start skillnet-frontend') 'Wrong startup order.'
        Assert-True ($global:SkillNetMock.BrowserOpens -eq 1) 'Browser was not opened.'
    }
    Check 'Already running containers are not restarted; NoBrowser is honored' {
        foreach ($name in @($global:SkillNetMock.States.Keys)) { $global:SkillNetMock.States[$name] = 'running' }
        Assert-True ((Invoke-Entry 'start.ps1' @{ NoBrowser = $true }) -eq 0) 'Startup failed.'
        Assert-True (@(Mutation-Calls).Count -eq 0) 'Running containers were changed.'
        Assert-True ($global:SkillNetMock.BrowserOpens -eq 0) 'Browser opened unexpectedly.'
    }
    Check 'All container presence checks happen before mutation' {
        $global:SkillNetMock.Missing = 'skillnet-frontend'
        Assert-True ((Invoke-Entry 'start.ps1') -eq 1) 'Missing container was accepted.'
        Assert-True (@(Mutation-Calls).Count -eq 0) 'Partial startup happened before preflight completed.'
    }
    Check 'Unavailable engine triggers Desktop launch' {
        $global:SkillNetMock.Engine = $false
        Assert-True ((Invoke-Entry 'start.ps1' @{ NoBrowser = $true }) -eq 0) 'Desktop launch recovery failed.'
        Assert-True ($global:SkillNetMock.DesktopLaunches -eq 1) 'Desktop launch not attempted.'
    }
    Check 'Engine wait times out without starting containers' {
        $global:SkillNetMock.Engine = $false; $global:SkillNetMock.LaunchEngine = $false
        Assert-True ((Invoke-Entry 'start.ps1' @{ EngineTimeoutSeconds = 1 }) -eq 1) 'Engine timeout was ignored.'
        Assert-True (@(Mutation-Calls).Count -eq 0) 'Container startup continued.'
    }
    Check 'SQL readiness timeout stops before backend startup' {
        $global:SkillNetMock.SqlReady = $false
        Assert-True ((Invoke-Entry 'start.ps1' @{ SqlTimeoutSeconds = 1 }) -eq 1) 'SQL timeout was ignored.'
        Assert-True (((Mutation-Calls) -join '|') -eq 'container start skillnet-db') 'Backend started before SQL readiness.'
    }
    Check 'Configured healthy database healthcheck avoids exec fallback' {
        $global:SkillNetMock.Health = 'healthy'
        Assert-True ((Invoke-Entry 'start.ps1' @{ NoBrowser = $true }) -eq 0) 'Healthy healthcheck failed.'
        Assert-True (@($global:SkillNetMock.Calls | Where-Object { $_ -like 'exec *' }).Count -eq 0) 'Unnecessary exec probe.'
    }
    Check 'SPA HTML does not count as backend readiness' {
        $global:SkillNetMock.BackendReady = $false
        Assert-True ((Invoke-Entry 'start.ps1' @{ HttpTimeoutSeconds = 1 }) -eq 1) 'HTML response passed as API readiness.'
        Assert-True ($global:SkillNetMock.States['skillnet-frontend'] -eq 'exited') 'Frontend started after backend probe failure.'
    }
    Check 'Broken proxy fails startup and does not open the browser' {
        $global:SkillNetMock.ProxyReady = $false
        Assert-True ((Invoke-Entry 'start.ps1' @{ HttpTimeoutSeconds = 1 }) -eq 1) 'Proxy failure was ignored.'
        Assert-True ($global:SkillNetMock.BrowserOpens -eq 0) 'Browser opened after failed checks.'
    }
    Check 'Shutdown uses reverse dependency order' {
        foreach ($name in @($global:SkillNetMock.States.Keys)) { $global:SkillNetMock.States[$name] = 'running' }
        Assert-True ((Invoke-Entry 'stop.ps1') -eq 0) 'Shutdown failed.'
        Assert-True (((Mutation-Calls) -join '|') -eq 'container stop --time 30 skillnet-frontend|container stop --time 30 skillnet-backend|container stop --time 30 skillnet-db') 'Wrong shutdown order.'
    }
    Check 'Already stopped containers need no stop command' {
        Assert-True ((Invoke-Entry 'stop.ps1') -eq 0) 'Idempotent stop failed.'
        Assert-True (@(Mutation-Calls).Count -eq 0) 'Stopped containers were changed.'
    }
    Check 'Failed shutdown prevents dependency stop and restart startup' {
        foreach ($name in @($global:SkillNetMock.States.Keys)) { $global:SkillNetMock.States[$name] = 'running' }
        $global:SkillNetMock.StopFailure = 'skillnet-frontend'
        Assert-True ((Invoke-Entry 'restart.ps1') -eq 1) 'Failed shutdown was ignored.'
        Assert-True (@(Mutation-Calls).Count -eq 1) 'Restart continued after shutdown failed.'
    }
    Check 'Successful restart reuses stop and start and forwards NoBrowser' {
        foreach ($name in @($global:SkillNetMock.States.Keys)) { $global:SkillNetMock.States[$name] = 'running' }
        Assert-True ((Invoke-Entry 'restart.ps1' @{ NoBrowser = $true }) -eq 0) 'Restart failed.'
        Assert-True (@(Mutation-Calls).Count -eq 6) 'Restart did not reuse both workflows.'
        Assert-True ($global:SkillNetMock.BrowserOpens -eq 0) 'Restart did not forward NoBrowser.'
    }
    Check 'Status is read-only and reports stopped services through exit code' {
        Assert-True ((Invoke-Entry 'status.ps1') -eq 1) 'Stopped status should return 1.'
        Assert-True (@(Mutation-Calls).Count -eq 0) 'Status mutated containers.'
        foreach ($name in @($global:SkillNetMock.States.Keys)) { $global:SkillNetMock.States[$name] = 'running' }
        Assert-True ((Invoke-Entry 'status.ps1') -eq 0) 'Running status failed.'
        $global:SkillNetMock.Engine = $false
        Assert-True ((Invoke-Entry 'status.ps1') -eq 1) 'Offline engine status was ignored.'
        Assert-True ($global:SkillNetMock.DesktopLaunches -eq 0) 'Status launched Desktop.'
    }
    Check 'Install/uninstall preserve UTF-16 profile and are idempotent' {
        $profileFile = Join-Path $sandbox 'profile.ps1'
        $original = "# Existing profile`r`n`$global:SkillNetProfileSentinel = 'keep'`r`n"
        [IO.File]::WriteAllText($profileFile, $original, [Text.Encoding]::Unicode)
        Assert-True ((Invoke-Entry 'install-cli.ps1' @{ ProfilePath = $profileFile }) -eq 0) 'Install failed.'
        $installed = [Convert]::ToBase64String([IO.File]::ReadAllBytes($profileFile))
        Assert-True ((Invoke-Entry 'install-cli.ps1' @{ ProfilePath = $profileFile }) -eq 0) 'Repeated install failed.'
        Assert-True ($installed -ceq [Convert]::ToBase64String([IO.File]::ReadAllBytes($profileFile))) 'Install changed an already installed profile.'
        $tokens = $null; $errors = $null
        [void][Management.Automation.Language.Parser]::ParseFile($profileFile, [ref]$tokens, [ref]$errors)
        Assert-True ($errors.Count -eq 0) 'Generated profile has invalid quoting.'
        . $profileFile
        Push-Location $source
        try { Start-SkillNet -NoBrowser; Assert-True ($LASTEXITCODE -eq 0) 'Installed command failed from a different directory.' }
        finally { Pop-Location }
        Assert-True ((Invoke-Entry 'uninstall-cli.ps1' @{ ProfilePath = $profileFile }) -eq 0) 'Uninstall failed.'
        Assert-True ([IO.File]::ReadAllText($profileFile) -ceq $original) 'Existing profile content was changed.'
        $bytes = [IO.File]::ReadAllBytes($profileFile)
        Assert-True ($bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) 'Profile encoding was not preserved.'
        Assert-True ((Invoke-Entry 'uninstall-cli.ps1' @{ ProfilePath = $profileFile }) -eq 0) 'Repeated uninstall failed.'
    }
    Check 'Malformed managed markers are rejected without changing the profile' {
        $profileFile = Join-Path $sandbox 'malformed.ps1'
        $original = "# >>> SkillNet CLI >>>`r`n# incomplete block`r`n"
        [IO.File]::WriteAllText($profileFile, $original)
        Assert-True ((Invoke-Entry 'install-cli.ps1' @{ ProfilePath = $profileFile }) -eq 1) 'Malformed block accepted.'
        Assert-True ((Invoke-Entry 'uninstall-cli.ps1' @{ ProfilePath = $profileFile }) -eq 1) 'Malformed block removed.'
        Assert-True ([IO.File]::ReadAllText($profileFile) -ceq $original) 'Malformed profile was modified.'
    }
    Check 'Existing user-owned function is not overwritten' {
        $profileFile = Join-Path $sandbox 'conflict.ps1'
        $original = "function Start-SkillNet { 'user-owned' }`r`n"
        [IO.File]::WriteAllText($profileFile, $original)
        Assert-True ((Invoke-Entry 'install-cli.ps1' @{ ProfilePath = $profileFile }) -eq 1) 'User-owned function was overwritten.'
        Assert-True ([IO.File]::ReadAllText($profileFile) -ceq $original) 'Conflicting profile was modified.'
    }
    Check 'New profile is created without requiring an existing profile directory' {
        $profileFile = Join-Path $sandbox 'new-profile\profile.ps1'
        Assert-True ((Invoke-Entry 'install-cli.ps1' @{ ProfilePath = $profileFile }) -eq 0) 'First install failed.'
        Assert-True (Test-Path -LiteralPath $profileFile) 'Profile was not created.'
        Assert-True ((Invoke-Entry 'uninstall-cli.ps1' @{ ProfilePath = $profileFile }) -eq 0) 'New profile uninstall failed.'
    }
    Check 'Native argument quoting covers empty values, spaces, quotes and trailing backslashes' {
        . (Join-Path $sandbox 'common.ps1')
        Assert-True ((ConvertTo-SkillNetNativeArgument '') -ceq '""') 'Empty argument was lost.'
        Assert-True ((ConvertTo-SkillNetNativeArgument 'simple') -ceq 'simple') 'Simple argument was changed.'
        Assert-True ((ConvertTo-SkillNetNativeArgument 'two words') -ceq '"two words"') 'Space quoting failed.'
        Assert-True ((ConvertTo-SkillNetNativeArgument 'a"b') -ceq '"a\"b"') 'Embedded quote escaping failed.'
        Assert-True ((ConvertTo-SkillNetNativeArgument 'two words\') -ceq '"two words\\"') 'Trailing backslash escaping failed.'
    }
    Check 'HTTP probes reject 401 without Bearer, redirects and non-HTML frontend content' {
        . (Join-Path $sandbox 'common.ps1')
        function Get-SkillNetHttp { param($Url, $TimeoutSeconds) [pscustomobject]@{ Code = 401; Bearer = $false; Html = $false } }
        Assert-True (-not (Test-SkillNetApi -BaseUrl 'http://localhost:5095')) '401 without Bearer was accepted.'
        function Get-SkillNetHttp { param($Url, $TimeoutSeconds) [pscustomobject]@{ Code = 302; Bearer = $true; Html = $true } }
        Assert-True (-not (Test-SkillNetApi -BaseUrl 'http://localhost:5095')) 'Redirect was accepted as readiness.'
        function Get-SkillNetHttp { param($Url, $TimeoutSeconds) [pscustomobject]@{ Code = 200; Bearer = $false; Html = $false } }
        Assert-True (-not (Test-SkillNetFrontend)) 'Non-HTML frontend response was accepted.'
    }
    Write-Host "[OK] $passed isolated CLI tests passed. No real Docker, browser or user-profile operations ran." -ForegroundColor Green
    exit 0
}
catch { Write-Host ('[FAILED] ' + $_.Exception.Message) -ForegroundColor Red; exit 1 }
finally {
    foreach ($name in @('Start-SkillNet', 'Stop-SkillNet', 'Get-SkillNetStatus', 'Restart-SkillNet')) {
        if ($savedFunctions.ContainsKey($name)) { Set-Item -LiteralPath ('Function:\global:' + $name) -Value $savedFunctions[$name] }
        else { Remove-Item -LiteralPath ('Function:\' + $name) -ErrorAction SilentlyContinue }
    }
    if ($savedMock) { Set-Variable -Name SkillNetMock -Scope Global -Value $savedMock.Value }
    else { Remove-Variable -Name SkillNetMock -Scope Global -ErrorAction SilentlyContinue }
    if ($savedSentinel) { Set-Variable -Name SkillNetProfileSentinel -Scope Global -Value $savedSentinel.Value }
    else { Remove-Variable -Name SkillNetProfileSentinel -Scope Global -ErrorAction SilentlyContinue }
    # Guard the resolved scratch path before recursive removal on Windows.
    $resolved = [IO.Path]::GetFullPath($sandbox)
    $allowed = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\') + '\'
    if ($resolved.StartsWith($allowed, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $resolved).StartsWith('.sandbox ')) {
        if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
    }
}
