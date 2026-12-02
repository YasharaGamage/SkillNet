[CmdletBinding()]
param([string]$ProfilePath = $PROFILE.CurrentUserAllHosts)
. (Join-Path $PSScriptRoot 'common.ps1')
$ErrorActionPreference = 'Stop'
try {
    Write-SkillNetMessage 'Uninstall SkillNet CLI' Heading
    $path = [IO.Path]::GetFullPath($ProfilePath)
    $profileContent = Get-SkillNetProfileContent $path
    if (-not $profileContent.HasBlock) { Write-SkillNetMessage 'No managed SkillNet profile configuration is installed.' OK; exit 0 }
    $text = [regex]::Replace($profileContent.Text, $profileContent.Pattern, '')
    Set-SkillNetProfileContent -Path $path -Text $text -Encoding $profileContent.Encoding
    Write-SkillNetMessage 'Removed only the managed SkillNet profile block.' OK
    Write-SkillNetMessage 'Open a new terminal to remove the functions from your session. Containers, repository files and runtime configuration were preserved.'
    exit 0
}
catch { Write-SkillNetMessage $_.Exception.Message FAILED; exit 1 }
