[CmdletBinding()]
param([string]$SourcePath=$PSScriptRoot,[string]$InstallRoot='C:\ecomm',[switch]$OpenBrowserSetup)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($InstallRoot).TrimEnd('\')
$source=[IO.Path]::GetFullPath($SourcePath).TrimEnd('\')
$destination=[IO.Path]::GetFullPath((Join-Path $root 'AiBOS-Assistant'))
if(!$destination.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Assistant destination escaped the installation root.'}
$manifestFile=Join-Path $source 'manifest.json'
if(!(Test-Path -LiteralPath $manifestFile)){throw 'Packaged browser extension is missing.'}
$manifest=Get-Content -LiteralPath $manifestFile -Raw|ConvertFrom-Json
if($manifest.name -ne 'AiBOS Assistant' -or $manifest.manifest_version -ne 3){throw 'Unexpected browser extension package.'}
$incoming=[version]$manifest.version
$existingManifest=Join-Path $destination 'manifest.json'
if(Test-Path -LiteralPath $existingManifest){
  try{$installed=[version]((Get-Content -LiteralPath $existingManifest -Raw|ConvertFrom-Json).version)}catch{$installed=[version]'0.0.0'}
  if($installed -gt $incoming){Write-Host "[Assistant] Keeping newer shared extension $installed (package $incoming).";return}
}
New-Item -ItemType Directory -Force -Path $destination|Out-Null
if(((Get-Item -LiteralPath $destination).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Assistant destination cannot be a reparse point.'}
if(![string]::Equals($source,$destination,[StringComparison]::OrdinalIgnoreCase)){
  foreach($file in Get-ChildItem -LiteralPath $source -File -Recurse){
    if($file.Name -eq 'manifest.json' -and $file.DirectoryName -eq $source){continue}
    if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Extension package contains a reparse point.'}
    $relative=$file.FullName.Substring($source.Length).TrimStart('\')
    $target=[IO.Path]::GetFullPath((Join-Path $destination $relative))
    if(!$target.StartsWith($destination+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Invalid extension file path.'}
    New-Item -ItemType Directory -Force -Path (Split-Path $target -Parent)|Out-Null
    Copy-Item -LiteralPath $file.FullName -Destination $target -Force
  }
  # Publish manifest last; an open extension watches it to trigger runtime.reload().
  Copy-Item -LiteralPath $manifestFile -Destination $existingManifest -Force
}
$browsers=@(
  @{Name='Chrome';Exe='chrome.exe';Page='chrome://extensions';Fallback='Google\Chrome\Application\chrome.exe'},
  @{Name='Edge';Exe='msedge.exe';Page='edge://extensions';Fallback='Microsoft\Edge\Application\msedge.exe'}
)
$found=@()
foreach($browser in $browsers){
  $appPath="Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$($browser.Exe)"
  $exe=if(Test-Path $appPath){(Get-Item $appPath).GetValue('')}else{$null}
  if(!$exe){foreach($base in @($env:ProgramFiles,([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')),$env:LOCALAPPDATA)){
    if($base){$candidate=Join-Path $base $browser.Fallback;if(Test-Path -LiteralPath $candidate){$exe=$candidate;break}}
  }}
  if($exe -and (Test-Path -LiteralPath $exe)){
    $found+=$browser.Name
    $shell=New-Object -ComObject WScript.Shell
    $shortcut=$shell.CreateShortcut((Join-Path $destination ("Setup-"+$browser.Name+".lnk")))
    $shortcut.TargetPath=$exe;$shortcut.Arguments=$browser.Page;$shortcut.Description="Load AiBOS Assistant from $destination";$shortcut.Save()
    if($OpenBrowserSetup){Start-Process -FilePath $exe -ArgumentList $browser.Page}
  }
}
$folder=[System.Net.WebUtility]::HtmlEncode($destination)
@"
<!doctype html><html lang="fa" dir="rtl"><meta charset="utf-8"><title>AiBOS Assistant</title>
<body style="font-family:Tahoma;max-width:800px;margin:40px auto;line-height:2"><h1>AiBOS Assistant $incoming</h1>
<p>فایل‌های افزونه در این مسیر به‌روز شدند:</p><pre dir="ltr">$folder</pre>
<p>نصب اولیه: میانبر Setup مرورگر را باز کنید، Developer mode را فعال و Load unpacked را انتخاب کنید؛ سپس پوشه بالا را بدهید.</p>
<p>این پوشه را جابه‌جا نکنید. نصاب فایل‌ها را در همین مسیر به‌روز می‌کند. نسخه جدید افزونه در پنل باز، تغییر نسخه فایل محلی را بررسی و Reload می‌کند؛ برای نسخه‌های قدیمی یک بار Reload در صفحه extensions بزنید.</p>
<p>نصب بی‌صدا خارج از فروشگاه در ویندوز معمولی توسط سیاست مرورگر محدود است. این ابزار تنظیمات حفاظتی یا فایل پروفایل مرورگر را تغییر نمی‌دهد؛ استقرار سازمانی نیازمند بسته امضاشده و سیاست مدیریت مرورگر است.</p></body></html>
"@ | Set-Content -LiteralPath (Join-Path $destination 'SETUP.html') -Encoding UTF8
[ordered]@{Version=$incoming.ToString();Path=$destination;UpdatedUtc=[DateTime]::UtcNow.ToString('o');Browsers=$found;FirstInstall='LoadUnpackedOrManagedSignedPackage';ProfilesModified=$false}|
  ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $destination 'installation-status.json') -Encoding UTF8
Write-Host "[Assistant] $incoming synchronized to $destination. Chrome/Edge setup shortcuts and SETUP.html are ready."

