param(
  [string]$Flutter = 'flutter',
  [string]$Go = 'go',
  [string]$InstallerCompiler = '',
  [string]$WintunArchive = '',
  [switch]$BundleOnly,
  [switch]$Offline,
  [ValidateSet('amd64', 'arm64')][string]$Architecture = 'amd64',
  [switch]$SkipCoreBuild,
  [switch]$ReuseRelease,
  [string]$ReleaseDir = '',
  [string]$RuntimeDir = ''
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'release-bundle.ps1')
$versionLine = Get-Content -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') | Where-Object { $_ -match '^version:' } | Select-Object -First 1
$version = (($versionLine -replace '^version:\s*', '') -split '\+')[0]
if (-not $version) { throw 'Missing application version' }
$flutterArch = if ($Architecture -eq 'amd64') { 'x64' } else { 'arm64' }
if ($ReleaseDir -and -not $ReuseRelease) { throw '-ReleaseDir requires -ReuseRelease.' }
$bundle = if ($ReleaseDir) { [IO.Path]::GetFullPath($ReleaseDir) } else { Join-Path $projectRoot "build\windows\$flutterArch\runner\Release" }

if (-not $ReuseRelease) {
  $flutterCommand = Get-Command $Flutter -ErrorAction SilentlyContinue
  if (-not $flutterCommand) { throw 'Flutter SDK not found; pass -Flutter with flutter.bat path.' }
  $Flutter = $flutterCommand.Source
  $dart = Join-Path (Split-Path $Flutter -Parent) 'cache\dart-sdk\bin\dart.exe'
  if (-not (Test-Path -LiteralPath $dart)) { throw 'Dart SDK missing; run flutter doctor first.' }
  $hostArchitecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
  $expectedHost = if ($Architecture -eq 'amd64') { 'x64' } else { 'arm64' }
  if ($hostArchitecture -ne $expectedHost) { throw "Flutter Windows release must run on a native $expectedHost host; current host is $hostArchitecture." }
  if (-not $SkipCoreBuild) {
    & (Join-Path $PSScriptRoot 'build-core.ps1') -Go $Go -Architecture $Architecture
    if ($LASTEXITCODE -ne 0) { throw 'Core build failed' }
  }
  Push-Location $projectRoot
  try {
    [string[]]$pubOptions = if ($Offline) { '--offline' } else { @() }
    & $Flutter pub get @pubOptions
    if ($LASTEXITCODE -ne 0) { throw 'Dependency resolution failed' }
    # Analyze through Dart directly to avoid depending on the Flutter LSP transport.
    & $dart analyze --fatal-infos
    if ($LASTEXITCODE -ne 0) { throw 'Analysis failed' }
    $testLines = & $Flutter test --no-pub 2>&1 | ForEach-Object { [string]$_ }
    $testExit = $LASTEXITCODE
    if ($testExit -ne 0) {
      # Surface failing tests as annotations so release failures are diagnosable.
      $reported = 0
      foreach ($line in $testLines) {
        if ($line -match '\[E\]' -or $line -match 'Expected:|Actual:|Which:|TestFailure|Some tests failed') {
          $text = ($line -replace '[\r\n]', ' ').Trim()
          if ($text.Length -gt 0) {
            Write-Output ('::error title=flutter-test::' + $text)
            $reported++
            if ($reported -ge 8) { break }
          }
        }
      }
      $testLines | Select-Object -Last 15 | ForEach-Object { Write-Output $_ }
      throw 'Flutter tests failed'
    }
    & $Flutter build windows --release --no-pub "--dart-define=GULLIX_VERSION=$version"
    if ($LASTEXITCODE -ne 0) { throw 'Native Windows build failed; check flutter doctor -v and Visual Studio C++ workload' }
  } finally { Pop-Location }
} else {
  Write-Output 'ReuseRelease: skipping core build, Flutter analysis/tests, and Flutter build.'
}

if (-not (Test-Path -LiteralPath (Join-Path $bundle 'gullix_desktop.exe') -PathType Leaf)) {
  throw "Release bundle incomplete: missing gullix_desktop.exe in $bundle. Run flutter build windows --release or drop -ReuseRelease."
}

$runtimeDefault = Join-Path $projectRoot 'runtime'
$runtimeSource = $null
if ($RuntimeDir) {
  $runtimeSource = [IO.Path]::GetFullPath($RuntimeDir)
} elseif ((Test-Path -LiteralPath (Join-Path $runtimeDefault 'gullix-core.exe') -PathType Leaf) -and
          (Test-Path -LiteralPath (Join-Path $runtimeDefault 'gullix-init.exe') -PathType Leaf)) {
  $runtimeSource = $runtimeDefault
} elseif ($ReuseRelease -and
          (Test-Path -LiteralPath (Join-Path $bundle 'runtime\gullix-core.exe') -PathType Leaf) -and
          (Test-Path -LiteralPath (Join-Path $bundle 'runtime\gullix-init.exe') -PathType Leaf)) {
  $runtimeSource = Join-Path $bundle 'runtime'
  Write-Output 'ReuseRelease: using existing runtime binaries already present in the Release bundle.'
} else {
  throw "Runtime binaries missing: provide $runtimeDefault\gullix-core.exe and gullix-init.exe, pass -RuntimeDir, or reuse a Release bundle that already contains them."
}
foreach ($name in @('gullix-core.exe', 'gullix-init.exe')) {
  if (-not (Test-Path -LiteralPath (Join-Path $runtimeSource $name) -PathType Leaf)) {
    throw "Runtime binary missing: $(Join-Path $runtimeSource $name)."
  }
}
$runtime = Join-Path $bundle 'runtime'
if ([IO.Path]::GetFullPath($runtimeSource) -ne [IO.Path]::GetFullPath($runtime)) {
  if (Test-Path -LiteralPath $runtime) { Remove-Item -LiteralPath $runtime -Recurse -Force }
  New-Item -ItemType Directory -Path $runtime -Force | Out-Null
  foreach ($name in @('gullix-core.exe', 'gullix-init.exe')) {
    Copy-Item -LiteralPath (Join-Path $runtimeSource $name) -Destination (Join-Path $runtime $name) -Force
  }
} else {
  New-Item -ItemType Directory -Path $runtime -Force | Out-Null
}

# Official signed driver, selected by CPU and verified against the pinned digest.
$driverStage = Join-Path $projectRoot 'build/wintun-0.14.1'
New-Item -ItemType Directory -Path $driverStage -Force | Out-Null
$driverZip = Join-Path $driverStage 'wintun.zip'
$expectedWintunHash = '07c256185d6ee3652e09fa55c0b673e2624b565e02c4b9091c79ca7d2f24ef51'
if ($WintunArchive) {
  if ([IO.Path]::GetFullPath($WintunArchive) -ne [IO.Path]::GetFullPath($driverZip)) {
    Copy-Item -LiteralPath $WintunArchive -Destination $driverZip -Force
  }
} elseif (Test-Path -LiteralPath $driverZip -PathType Leaf) {
  $cachedHash = (Get-FileHash -LiteralPath $driverZip -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($cachedHash -ne $expectedWintunHash) { Remove-Item -LiteralPath $driverZip -Force }
}
if (-not (Test-Path -LiteralPath $driverZip -PathType Leaf)) {
  Invoke-WebRequest -Uri 'https://www.wintun.net/builds/wintun-0.14.1.zip' -OutFile $driverZip
}
$wintunHash = (Get-FileHash -LiteralPath $driverZip -Algorithm SHA256).Hash.ToLowerInvariant()
if ($wintunHash -ne $expectedWintunHash) { throw "Wintun archive digest mismatch: $wintunHash" }
Expand-Archive -LiteralPath $driverZip -DestinationPath $driverStage -Force
Copy-Item -LiteralPath (Join-Path $driverStage "wintun/bin/$Architecture/wintun.dll") -Destination (Join-Path $runtime 'wintun.dll') -Force
Copy-Item -LiteralPath (Join-Path $driverStage 'wintun/LICENSE.txt') -Destination (Join-Path $bundle 'WINTUN-LICENSE.txt') -Force
foreach ($name in @('LICENSE', 'THIRD_PARTY_NOTICES.md')) {
  Copy-Item -LiteralPath (Join-Path $projectRoot $name) -Destination (Join-Path $bundle $name) -Force
}

Assert-GullixReleaseBundle -Bundle $bundle -Architecture $Architecture
$distribution = Join-Path $projectRoot 'dist'
New-Item -ItemType Directory -Path $distribution -Force | Out-Null
$archive = Join-Path $distribution "Gullix-$version-windows-$Architecture.zip"
Compress-Archive -Path (Join-Path $bundle '*') -DestinationPath $archive -Force
if (-not $BundleOnly) {
  & (Join-Path $PSScriptRoot 'build-installer.ps1') -InstallerCompiler $InstallerCompiler -Version $version -Architecture $Architecture -ReleaseDir $bundle
  if ($Architecture -eq 'amd64') {
    Copy-Item -LiteralPath (Join-Path $distribution 'Gullix-Windows-amd64-Setup.exe') -Destination (Join-Path $distribution 'Gullix-Windows-Setup.exe') -Force
  }
}
Write-Output $archive
