param(
  [Alias('Compiler', 'ISCC')][string]$InstallerCompiler = '',
  [string]$Version = '',
  [ValidateSet('amd64', 'arm64')][string]$Architecture = 'amd64',
  [Alias('ReleaseRoot')][string]$ReleaseDir = ''
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'release-bundle.ps1')

function Find-InnoCompiler {
  param([string]$Explicit)
  if ($Explicit) {
    if (-not (Test-Path -LiteralPath $Explicit -PathType Leaf)) {
      throw "Inno Setup compiler not found: $Explicit"
    }
    return (Resolve-Path -LiteralPath $Explicit).Path
  }
  $fromPath = Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue
  if ($fromPath) { return $fromPath.Source }
  $candidates = @(
    'D:\software\Inno Setup 7\ISCC.exe',
    'D:\software\Inno Setup 6\ISCC.exe'
  )
  if ($env:LOCALAPPDATA) {
    $candidates += Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 7\ISCC.exe'
    $candidates += Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'
  }
  if (${env:ProgramFiles(x86)}) {
    $candidates += Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 7\ISCC.exe'
    $candidates += Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
  }
  if ($env:ProgramFiles) {
    $candidates += Join-Path $env:ProgramFiles 'Inno Setup 7\ISCC.exe'
    $candidates += Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'
  }
  $software = 'D:\software'
  if (Test-Path -LiteralPath $software -PathType Container) {
    foreach ($dir in Get-ChildItem -LiteralPath $software -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^Inno Setup( [67])?$' }) {
      $candidates += Join-Path $dir.FullName 'ISCC.exe'
    }
  }
  foreach ($key in @(
      'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Inno Setup 6_is1',
      'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Inno Setup 6_is1',
      'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Inno Setup 7_is1',
      'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Inno Setup 7_is1',
      'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Inno Setup 6_is1',
      'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Inno Setup 7_is1'
    )) {
    if (Test-Path -LiteralPath $key) {
      $location = (Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue).InstallLocation
      if ($location) { $candidates += Join-Path $location 'ISCC.exe' }
    }
  }
  foreach ($candidate in $candidates) {
    if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $candidate }
  }
  throw 'Inno Setup compiler (ISCC.exe) not found. Install Inno Setup 6.7+ or 7, or pass -InstallerCompiler with its path.'
}

if (-not $Version) {
  $manifest = Get-Content -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Raw
  $match = [regex]::Match($manifest, '(?m)^version:\s*([^+\s]+)')
  if (-not $match.Success -or -not $match.Groups[1].Value) { throw 'Missing application version' }
  $Version = $match.Groups[1].Value
}
if ($Version -notmatch '^\d+\.\d+(?:\.\d+)?$') { throw "Invalid installer version: $Version" }

$flutterArch = if ($Architecture -eq 'amd64') { 'x64' } else { 'arm64' }
$bundle = if ($ReleaseDir) { [IO.Path]::GetFullPath($ReleaseDir) } else { Join-Path $projectRoot "build\windows\$flutterArch\runner\Release" }
Assert-GullixReleaseBundle -Bundle $bundle -Architecture $Architecture
$compiler = Find-InnoCompiler -Explicit $InstallerCompiler
Write-Output "Using Inno Setup compiler: $compiler"

$output = Join-Path $projectRoot 'dist'
New-Item -ItemType Directory -Path $output -Force | Out-Null
$canonical = Join-Path $output "Gullix-Windows-$Architecture-Setup.exe"
if (Test-Path -LiteralPath $canonical) { Remove-Item -LiteralPath $canonical -Force }
& $compiler "/DAppVersion=$Version" "/DReleaseRoot=$bundle" "/DOutputRoot=$output" "/DAppArchitecture=$Architecture" (Join-Path $projectRoot 'installer\Gullix.iss')
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed' }
if (-not (Test-Path -LiteralPath $canonical -PathType Leaf)) { throw "Installer output missing: $canonical" }
$versioned = Join-Path $output "Gullix-$Version-windows-$Architecture-Setup.exe"
if ($versioned -ne $canonical) {
  Copy-Item -LiteralPath $canonical -Destination $versioned -Force
}
foreach ($file in @($canonical, $versioned)) {
  $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
  Write-Output "$hash  $file"
}
Write-Output $canonical
