# Playwright Chromium prerequisite for AiBOS IIS releases (PowerShell 5.1 compatible).
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$PublishPath,
      [string]$BrowserPath="$env:ProgramData\AiBOS\ms-playwright",
      [string]$PoolName="",
      [switch]$Strict)
$ErrorActionPreference='Stop'
function Fail([string]$Message) {
  if($Strict){throw $Message}
  Write-Warning "[AiBOS Playwright] $Message"
  return
}
if(!(Test-Path -LiteralPath $PublishPath -PathType Container)){Fail "Publish path missing: $PublishPath";return}
# The verified ERP ZIP can include a separate optional local STT prerequisite.
# Do not fetch executable installer code from another host or execute anything for BrowserHost packages.
$sttHelper=Join-Path $PublishPath 'Install-AiBOSLocalStt.ps1'
if((Test-Path -LiteralPath (Join-Path $PublishPath 'Ecomm.dll') -PathType Leaf) -and (Test-Path -LiteralPath $sttHelper -PathType Leaf)){
  try { & $sttHelper -PublishPath $PublishPath -PoolName $PoolName }
  catch { Write-Warning "[AiBOS STT] Optional local model not ready: $($_.Exception.Message). ERP installation continues; runtime will require a successful smoke test before transcription." }
}
$installer=Get-ChildItem -LiteralPath $PublishPath -Recurse -Filter 'playwright.ps1' -File -ErrorAction SilentlyContinue|Select-Object -First 1
if(!$installer){Fail 'Published Playwright installer not found; package must include Microsoft.Playwright CLI assets (BrowserHost or ERP publish).';return}
$pwsh=Get-Command pwsh -ErrorAction SilentlyContinue
if(!$pwsh){Fail 'PowerShell 7 (pwsh.exe) is required to run playwright.ps1.';return}
New-Item -ItemType Directory -Force -Path $BrowserPath|Out-Null
$env:PLAYWRIGHT_BROWSERS_PATH=$BrowserPath
[Environment]::SetEnvironmentVariable('PLAYWRIGHT_BROWSERS_PATH',$BrowserPath,'Machine')
& $pwsh.Source -NoProfile -File $installer.FullName install chromium
if($LASTEXITCODE -ne 0){Fail "Chromium install returned exit code $LASTEXITCODE";return}
if($PoolName){
  $account="IIS AppPool\$PoolName"
  & icacls.exe $BrowserPath /grant "${account}:(OI)(CI)(RX)" /T /C | Out-Null
  if($LASTEXITCODE -ne 0){Fail "Unable to grant Chromium read permissions to $account";return}
}
Write-Host "[AiBOS Playwright] Chromium ready in $BrowserPath"
