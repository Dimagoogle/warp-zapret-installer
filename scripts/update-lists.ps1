[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
Write-Host 'Local domain lists are intentionally not overwritten.' -ForegroundColor Cyan
Write-Host 'This project does not scrape or silently import third-party lists.'
$files=Get-ChildItem (Join-Path $root 'lists') -Filter '*.txt' -File | Sort-Object Name
$files | ForEach-Object { [pscustomobject]@{List=$_.Name;Domains=(Get-Content $_.FullName | Where-Object { $_ -and -not $_.Trim().StartsWith('#') }).Count;Updated=$_.LastWriteTime} } | Format-Table -AutoSize
if((Read-Host 'Open the list folder to review/edit domains? [Y/N]') -match '^(Y|YES|Д|ДА)$') { Start-Process explorer.exe -ArgumentList (Join-Path $root 'lists') }
