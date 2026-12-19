function Assert-GullixReleaseBundle {
  param(
    [Parameter(Mandatory = $true)][string]$Bundle,
    [ValidateSet('amd64', 'arm64')][string]$Architecture = 'amd64'
  )
  $bundlePath = [IO.Path]::GetFullPath($Bundle)
  if (-not (Test-Path -LiteralPath $bundlePath -PathType Container)) {
    throw "Release bundle not found: $bundlePath"
  }
  $required = @(
    'gullix_desktop.exe',
    'gullix_startup.exe',
    'gullix_core_startup.exe',
    'flutter_windows.dll',
    'LICENSE',
    'THIRD_PARTY_NOTICES.md',
    'WINTUN-LICENSE.txt',
    'data\icudtl.dat',
    'data\app.so',
    'runtime\gullix-core.exe',
    'runtime\gullix-init.exe',
    'runtime\wintun.dll'
  )
  foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $bundlePath $relative) -PathType Leaf)) {
      throw "Release bundle incomplete: missing $relative"
    }
  }
  $forbiddenExtensions = @(
    '.pdb', '.ilk', '.lib', '.exp', '.log', '.zip', '.7z', '.rar', '.bak', '.old', '.tmp',
    '.key', '.pem', '.pfx', '.p12', '.env', '.secret', '.token', '.db', '.sqlite', '.sqlite3'
  )
  $forbiddenNames = @('Thumbs.db', '.DS_Store')
  $badFiles = @(Get-ChildItem -LiteralPath $bundlePath -Recurse -File -Force | Where-Object {
    ($forbiddenExtensions -contains $_.Extension.ToLowerInvariant()) -or
    ($forbiddenNames -contains $_.Name) -or
    ($_.Name -match '^unins\d+\.')
  })
  if ($badFiles.Count -gt 0) {
    $list = ($badFiles | ForEach-Object { $_.FullName }) -join [Environment]::NewLine
    throw "Release bundle contains files that must not be distributed:`n$list"
  }
  $expectedMachine = if ($Architecture -eq 'arm64') { 0xAA64 } else { 0x8664 }
  foreach ($file in Get-ChildItem -LiteralPath $bundlePath -Recurse -File | Where-Object { $_.Extension -in @('.exe', '.dll') }) {
    $stream = [IO.File]::OpenRead($file.FullName)
    $reader = [IO.BinaryReader]::new($stream)
    try {
      $stream.Position = 0x3c
      $peOffset = $reader.ReadUInt32()
      $stream.Position = $peOffset
      if ($reader.ReadUInt32() -ne 0x00004550 -or $reader.ReadUInt16() -ne $expectedMachine) {
        throw "Wrong architecture in Windows $Architecture package: $($file.FullName)"
      }
    } finally {
      $reader.Dispose()
      $stream.Dispose()
    }
  }
}
