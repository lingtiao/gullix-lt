param(
  [ValidatePattern('^\d{1,5}\.\d{1,5}(?:\.\d{1,5})?$')][string]$Version = '0.7.5',
  [string]$Go = 'go',
  [ValidateSet('linux-amd64','linux-arm64','linux-armv7','linux-x86','windows-amd64','windows-arm64','windows-x86')][string[]]$Targets = @('linux-amd64','linux-arm64','linux-armv7','linux-x86'),
  [string]$OutputDir = '',
  [string]$InstallerCompiler = '',
  [string]$WintunArchive = '',
  [switch]$WithoutWintun,
  [ValidateRange(0, 9999)][int]$V3sPackageRevision = 0
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$output = if ($OutputDir) { [IO.Path]::GetFullPath($OutputDir) } else { Join-Path $root 'dist/node' }
New-Item -ItemType Directory -Force -Path $output | Out-Null

if ($Targets -like 'windows-*') {
  if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'Build Windows installers on a Windows host.' }
  if (-not $InstallerCompiler) {
    $tool = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($tool) { $InstallerCompiler = $tool.Source }
    else {
      $InstallerCompiler = @("$env:LOCALAPPDATA/Programs/Inno Setup 6/ISCC.exe", "${env:ProgramFiles(x86)}/Inno Setup 6/ISCC.exe") |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    }
  }
  if (-not $InstallerCompiler) { throw 'Inno Setup 6 is required. Set -InstallerCompiler to ISCC.exe.' }
  if (-not $WithoutWintun) {
    $driverDir = Join-Path $output 'wintun-0.14.1'
    New-Item -ItemType Directory -Force -Path $driverDir | Out-Null
    $driverZip = Join-Path $driverDir 'wintun.zip'
    if ($WintunArchive) { Copy-Item -LiteralPath $WintunArchive -Destination $driverZip -Force }
    elseif (-not (Test-Path -LiteralPath $driverZip)) {
      Invoke-WebRequest -UseBasicParsing -TimeoutSec 45 -Uri 'https://www.wintun.net/builds/wintun-0.14.1.zip' -OutFile $driverZip
    }
    if ((Get-FileHash -LiteralPath $driverZip -Algorithm SHA256).Hash -ne '07c256185d6ee3652e09fa55c0b673e2624b565e02c4b9091c79ca7d2f24ef51') {
      throw 'Wintun archive digest mismatch. Pass a verified -WintunArchive.'
    }
    Expand-Archive -LiteralPath $driverZip -DestinationPath $driverDir -Force
  }
}

$previous = @{}
foreach ($key in @('GOOS','GOARCH','GOARM','CGO_ENABLED')) { $previous[$key] = [Environment]::GetEnvironmentVariable($key, 'Process') }
Push-Location $root
try {
  $env:CGO_ENABLED = '0'
  foreach ($platform in $Targets) {
    $os, $arch = $platform.Split('-')
    $env:GOOS = $os
    $env:GOARCH = switch ($arch) {
      'armv7' { 'arm' }
      'x86' { '386' }
      default { $arch }
    }
    $env:GOARM = if ($arch -eq 'armv7') { '7' } else { $null }
    $suffix = if ($os -eq 'windows') { '.exe' } else { '' }
    $name = if ($os -eq 'windows') { "Gullix-TUI-$Version-$platform" } else { "Gullix-node-$Version-$platform" }
    $stage = Join-Path $output $name
    New-Item -ItemType Directory -Force -Path $stage | Out-Null
    $binaries = @(@('gullix-core','.'), @('gullix-init','./cmd/init'), @('gullix-tui','./cmd'))
    if ($os -eq 'linux') { $binaries += ,@('gullix-web','./cmd/web') }
    foreach ($target in $binaries) {
      $flags = if ($target[0] -eq 'gullix-tui' -or $target[0] -eq 'gullix-web') { "-s -w -X main.version=$Version" } else { '-s -w' }
      & $Go build -trimpath -ldflags $flags -o (Join-Path $stage ($target[0] + $suffix)) $target[1]
      if ($LASTEXITCODE -ne 0) { throw "Build failed: $platform $($target[0])" }
    }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'README.md') -Destination $stage -Force
    foreach ($source in @('LICENSE','THIRD_PARTY_NOTICES.md')) {
      Copy-Item -LiteralPath (Join-Path $root "../../$source") -Destination $stage -Force
    }
    if ($os -eq 'windows') {
      if (-not $WithoutWintun) {
        Copy-Item -LiteralPath (Join-Path $driverDir "wintun/bin/$arch/wintun.dll") -Destination $stage -Force
        Copy-Item -LiteralPath (Join-Path $driverDir 'wintun/LICENSE.txt') -Destination (Join-Path $stage 'WINTUN-LICENSE.txt') -Force
      } else {
        foreach ($driver in @('wintun.dll','WINTUN-LICENSE.txt')) {
          $stagedDriver = Join-Path $stage $driver
          if (Test-Path -LiteralPath $stagedDriver -PathType Leaf) { Remove-Item -LiteralPath $stagedDriver }
        }
      }
      & $InstallerCompiler "/DAppVersion=$Version" "/DAppArchitecture=$arch" "/DReleaseRoot=$stage" "/DOutputRoot=$output" (Join-Path $PSScriptRoot 'Gullix-TUI.iss')
      if ($LASTEXITCODE -ne 0) { throw "Installer build failed: $platform" }
      $package = Join-Path $output "$name-Setup.exe"
    } else {
      Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'install.sh') -Destination $stage -Force
      Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'gullix-web.service') -Destination $stage -Force
      Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'gullix-core.service') -Destination $stage -Force
      if ($arch -eq 'armv7') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'install-v3s.sh'), (Join-Path $PSScriptRoot 'S95gullix') -Destination $stage -Force
      }
      $package = "$stage.tar.gz"
      & python (Join-Path $PSScriptRoot 'package.py') $stage $package
      if ($LASTEXITCODE -ne 0) { throw "Archive failed: $platform" }
    }
    $packages = @($package)
    if ($platform -eq 'linux-armv7') {
      $v3sVersion = if ($V3sPackageRevision -gt 0) { "$Version-$V3sPackageRevision" } else { $Version }
      $ipk = Join-Path $output "gullix-v3s_${v3sVersion}_v3s_armv7_glibc.ipk"
      & python (Join-Path $PSScriptRoot 'package-v3s.py') $stage $ipk --version $v3sVersion
      if ($LASTEXITCODE -ne 0) { throw 'V3s opkg package failed' }
      $v3sArchive = Join-Path $output "Gullix-V3S-$v3sVersion-linux-armv7.tar.gz"
      Copy-Item -LiteralPath $package -Destination $v3sArchive -Force
      $packages += @($ipk, $v3sArchive)
    }
    foreach ($file in $packages) {
      $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
      Set-Content -LiteralPath "$file.sha256" -Value "$hash  $([IO.Path]::GetFileName($file))" -Encoding ascii
      Write-Output $file
    }
  }
} finally {
  Pop-Location
  foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key, $previous[$key], 'Process') }
}
