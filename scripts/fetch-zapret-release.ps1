[CmdletBinding(SupportsShouldProcess=$true)]
param([string]$Repository='bol-van/zapret')
$ErrorActionPreference='Stop'
$api="https://api.github.com/repos/$Repository/releases/latest"
$headers=@{'Accept'='application/vnd.github+json';'User-Agent'='warp-zapret-installer'}
try { $release=Invoke-RestMethod -Uri $api -Headers $headers -Method Get } catch { throw "GitHub release query failed: $($_.Exception.Message)" }
if(-not $release.tag_name -or -not $release.html_url.StartsWith("https://github.com/$Repository/releases/")){throw 'Unexpected release metadata/URL.'}
$assets=@($release.assets | Where-Object { $_.name -match '\.(zip|7z)$' -and $_.browser_download_url.StartsWith("https://github.com/$Repository/releases/download/") })
if($assets.Count -eq 0){throw 'No supported archive asset found in the official release.'}
Write-Host "Official release: $($release.tag_name)"; Write-Host $release.html_url
for($i=0;$i -lt $assets.Count;$i++){Write-Host "[$($i+1)] $($assets[$i].name) size=$($assets[$i].size) digest=$($assets[$i].digest)"}
$n=0; if(-not [int]::TryParse((Read-Host 'Select an archive number to download only (0 cancels)'),[ref]$n) -or $n -lt 1 -or $n -gt $assets.Count){Write-Host 'Cancelled.'; return}
$a=$assets[$n-1]; if($a.size -gt 300MB){throw 'Asset exceeds the 300 MB safety limit.'}
$dir=Join-Path (Split-Path -Parent $PSScriptRoot) ('downloads\zapret-'+$release.tag_name)
if(Test-Path $dir){throw "Refusing to reuse existing download directory: $dir"}; New-Item -ItemType Directory -Path $dir -Force|Out-Null
$file=Join-Path $dir $a.name
if($PSCmdlet.ShouldProcess($a.browser_download_url,'Download official release archive only')){Invoke-WebRequest -Uri $a.browser_download_url -OutFile $file; $hash=(Get-FileHash $file -Algorithm SHA256).Hash.ToLowerInvariant(); Write-Host "Downloaded to $file"; Write-Host "SHA256 $hash"; if($a.digest -and $a.digest -match '^sha256:([a-fA-F0-9]{64})$' -and $Matches[1].ToLowerInvariant() -ne $hash){Remove-Item -LiteralPath $file -Force; throw 'Published GitHub SHA256 digest mismatch; archive was removed.'}; Write-Host 'Archive was not extracted or executed. Review source and archive contents before any use.'}
