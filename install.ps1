[CmdletBinding()]
param([switch]$MenuOnly)
$ErrorActionPreference='Stop'
$Root=Split-Path -Parent $MyInvocation.MyCommand.Path
$Defaults=Get-Content (Join-Path $Root 'config\defaults.json') -Raw | ConvertFrom-Json
function Read-Choice([string]$Prompt,[string]$Default='N') { $v=Read-Host "$Prompt [Y/N, default $Default]"; if([string]::IsNullOrWhiteSpace($v)){$v=$Default}; return $v.Trim().ToUpperInvariant() -in @('Y','YES','Д','ДА') }
function Read-InstallRoot { $v=Read-Host "Installation folder [$($Defaults.defaultInstallRoot)]"; if([string]::IsNullOrWhiteSpace($v)){$v=$Defaults.defaultInstallRoot}; return [IO.Path]::GetFullPath($v) }
function Test-Admin { $id=[Security.Principal.WindowsIdentity]::GetCurrent(); (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
function Show-Status {
 Write-Host "`n--- Current components ---" -ForegroundColor Cyan
 foreach($n in @('zapret','CloudflareWARP')) { $s=Get-CimInstance Win32_Service -Filter "Name='$n'" -ErrorAction SilentlyContinue; if($s){[pscustomobject]@{Service=$s.Name;State=$s.State;StartMode=$s.StartMode;ImagePath=$s.PathName}}else{Write-Host "$n service not found"} }
 $w=Get-Command warp-cli.exe -ErrorAction SilentlyContinue; if(-not $w){$p=Join-Path ${env:ProgramFiles} 'Cloudflare\Cloudflare WARP\warp-cli.exe'; if(Test-Path $p){$w=[pscustomobject]@{Source=$p}}}; if($w){Write-Host "WARP CLI: $($w.Source)"; & $w.Source status; & $w.Source settings}else{Write-Host 'WARP CLI not found'}
}
function Install-Config([string]$Dest) {
 if(-not (Test-Admin)){throw 'Run this action from an elevated PowerShell window.'}
 if(-not (Test-Path $Dest)){New-Item -ItemType Directory -Path $Dest -Force|Out-Null}
 $backup=Join-Path $Root ('backups\config-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.zip')
 $existing=Get-CimInstance Win32_Service -Filter "Name='zapret'" -ErrorAction SilentlyContinue
 if($existing){$summary=[pscustomobject]@{Name=$existing.Name;PathName=$existing.PathName;StartMode=$existing.StartMode}; $summary|ConvertTo-Json -Depth 5|Set-Content (Join-Path $Root 'backups\last-zapret-service.json') -Encoding UTF8; Write-Host 'Existing Zapret service found; it will not be overwritten.' -ForegroundColor Yellow}
 Copy-Item (Join-Path $Root 'lists\zapret-hostlist.txt') (Join-Path $Dest 'zapret-hostlist.txt') -Force
 Write-Host "Lists staged in $Dest. This action did not install binaries or replace a service."
 if($existing){Write-Host 'To adopt a profile, review scripts\zapret-profile.args.txt and compare it with the current service binPath first.'}
 if(Read-Choice 'Install/upgrade Cloudflare WARP from the winget source now?' 'N'){
  if(-not (Get-Command winget.exe -ErrorAction SilentlyContinue)){throw 'winget is unavailable. Install App Installer from Microsoft Store first.'}
  & winget.exe show --id Cloudflare.Warp --exact --source winget
  if($LASTEXITCODE -ne 0){throw 'Could not verify the winget package metadata.'}
  if(Read-Choice 'Proceed with Cloudflare.Warp install using the displayed exact package?' 'N') { & winget.exe install --id Cloudflare.Warp --exact --source winget; if($LASTEXITCODE -ne 0){throw "winget failed: $LASTEXITCODE"} }
 }
 if(Read-Choice 'Fetch an official Zapret release archive for manual review? (download only; will not execute)' 'N') { & (Join-Path $Root 'scripts\fetch-zapret-release.ps1') }
 if(Read-Choice 'Create an independent WARP registration now? This changes the local WARP account state.' 'N') { Register-Warp }
}
function Register-Warp {
 if(-not (Test-Admin)){throw 'Run registration from an elevated PowerShell window.'}
 $cli=Join-Path ${env:ProgramFiles} 'Cloudflare\Cloudflare WARP\warp-cli.exe'; if(-not (Test-Path $cli)){throw 'warp-cli.exe not found; install WARP first.'}
 Write-Host 'The next command changes the local Cloudflare WARP registration. It does not export credentials.' -ForegroundColor Yellow
 if(Read-Choice 'Run warp-cli registration new?' 'N'){ & $cli registration new; if($LASTEXITCODE -ne 0){throw "WARP registration failed: $LASTEXITCODE"}; & $cli status }
}
function Restart-Link {
 if(-not (Test-Admin)){throw 'Run this action elevated.'}
 Show-Status
 if(Read-Choice 'Restart existing zapret service?' 'N'){Restart-Service -Name zapret -ErrorAction Stop; Get-Service zapret}
 $cli=Join-Path ${env:ProgramFiles} 'Cloudflare\Cloudflare WARP\warp-cli.exe'
 if((Test-Path $cli) -and (Read-Choice 'Connect WARP? This may change routing and public IP.' 'N')){& $cli connect; if($LASTEXITCODE -ne 0){throw "WARP connect failed: $LASTEXITCODE"}; & $cli status}
}
function Update-Lists { & (Join-Path $Root 'scripts\update-lists.ps1') }
function Remove-Install {
 if(-not (Test-Admin)){throw 'Run this action elevated.'}
 Write-Host 'This removes only this repository installation folder after the preview. It does NOT uninstall WARP or Zapret and does not delete their services.' -ForegroundColor Yellow
 $target=Read-InstallRoot; if(-not (Test-Path -LiteralPath $target)){Write-Host 'Target folder does not exist.';return}
 Get-ChildItem -LiteralPath $target -Force | Select-Object Name,Mode,Length | Format-Table
 if(Read-Choice "Delete the folder '$target' and all its contents?" 'N'){Remove-Item -LiteralPath $target -Recurse -Force; Write-Host 'Folder removed.'}
}
function Menu {
 do {
  Write-Host "`nWarp + Zapret setup helper" -ForegroundColor Cyan
  Write-Host '1) Install/configure (interactive)'
  Write-Host '2) Show status and optionally restart/connect'
  Write-Host '3) Review local domain lists (no automatic replacement or download)'
  Write-Host '4) New WARP registration'
  Write-Host '5) Remove selected installation folder only'
  Write-Host '0) Exit'
  $c=Read-Host 'Select'
  try { switch($c){
   '1' {$d=Read-InstallRoot; Install-Config $d}
   '2' {Show-Status; if(Read-Choice 'Restart/connect components?' 'N'){Restart-Link}}
   '3' {Update-Lists}
   '4' {Register-Warp}
   '5' {Remove-Install}
   '0' {return}
   default {Write-Host 'Unknown option.'}
  }} catch {Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red}
 } while($true)
}
Menu
