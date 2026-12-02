[CmdletBinding()]
param([string]$ProfilePath = $PROFILE.CurrentUserAllHosts)
. (Join-Path $PSScriptRoot 'common.ps1')
$ErrorActionPreference = 'Stop'
try {
    Write-SkillNetMessage 'Install SkillNet CLI' Heading
    $path = [IO.Path]::GetFullPath($ProfilePath)
    $profileContent = Get-SkillNetProfileContent $path
    $newline = if ($profileContent.Text.Contains("`r`n") -or $profileContent.Text.Length -eq 0) { "`r`n" } else { "`n" }
    $lines = @($script:SkillNetProfileStart)
    foreach ($entry in @(
        @('Start-SkillNet', 'start.ps1'), @('Stop-SkillNet', 'stop.ps1'),
        @('Get-SkillNetStatus', 'status.ps1'), @('Restart-SkillNet', 'restart.ps1')
    )) {
        $scriptPath = Join-Path $PSScriptRoot $entry[1]
        if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) { throw "Required CLI script is missing: $($entry[1])." }
        $literal = $scriptPath.Replace("'", "''")
        $lines += ('function global:{0} {{ & ''{1}'' @args }}' -f $entry[0], $literal)
    }
    $lines += $script:SkillNetProfileEnd
    $block = ($lines -join $newline) + $newline
    if ($profileContent.HasBlock) {
        $text = [regex]::Replace($profileContent.Text, $profileContent.Pattern, [System.Text.RegularExpressions.MatchEvaluator]{ param($match) $block })
    }
    else {
        # Refuse to silently replace a same-named function owned by the user.
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($profileContent.Text, [ref]$tokens, [ref]$errors)
        $names = @('Start-SkillNet', 'Stop-SkillNet', 'Get-SkillNetStatus', 'Restart-SkillNet')
        $conflicts = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and (($node.Name -replace '^global:', '') -in $names) }, $true)
        if ($conflicts.Count -gt 0) { throw 'A SkillNet command is already defined outside the managed markers. Resolve the conflict manually; nothing was changed.' }
        $text = $profileContent.Text
        if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { $text += $newline }
        $text += $block
    }
    if ($text -ceq $profileContent.Text) { Write-SkillNetMessage 'SkillNet CLI is already installed at this repository location.' OK; exit 0 }
    Set-SkillNetProfileContent -Path $path -Text $text -Encoding $profileContent.Encoding
    Write-SkillNetMessage "SkillNet commands registered in $path" OK
    Write-SkillNetMessage 'Open a new Windows PowerShell terminal, or dot-source the selected profile manually. Existing profiles receive a .skillnet-backup-* backup.'
    exit 0
}
catch { Write-SkillNetMessage $_.Exception.Message FAILED; exit 1 }
