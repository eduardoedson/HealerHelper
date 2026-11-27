# Builds the CurseForge release zip for the HealerHelper addon.
# Usage (from any folder):
#   powershell -ExecutionPolicy Bypass -File script\build-zip.ps1
#   powershell -ExecutionPolicy Bypass -File script\build-zip.ps1 -Source "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\HealerHelper"
# The zip is written to <repository>\dist\HealerHelper-<version>.zip and contains a single
# HealerHelper\ folder, which is the layout CurseForge and the WoW AddOns folder expect.

param(
    # Folder with the addon files. Defaults to the repository root (the parent of this script folder).
    [string]$Source = (Split-Path -Parent $PSScriptRoot),
    # Folder where the zip is written. Defaults to <repository>\dist.
    [string]$Output = (Join-Path (Split-Path -Parent $PSScriptRoot) "dist")
)

$ErrorActionPreference = "Stop"
$AddonName = "HealerHelper"

# Files and folders that belong in the release, relative to the source folder.
$IncludeFiles = @("LICENSE", "README.md")
$IncludeFolders = @("Media")

$Source = (Resolve-Path -LiteralPath $Source).Path
$TocPath = Join-Path $Source "$AddonName.toc"
if (-not (Test-Path -LiteralPath $TocPath)) {
    throw "Could not find $AddonName.toc in $Source"
}

# Read the version and the Lua file list from the .toc so both live in one place.
$TocLines = Get-Content -LiteralPath $TocPath
$VersionLine = $TocLines | Where-Object { $_ -match '^##\s*Version:\s*(.+)$' } | Select-Object -First 1
if (-not $VersionLine) { throw "The .toc file has no '## Version:' line." }
$Version = ([regex]::Match($VersionLine, '^##\s*Version:\s*(.+)$').Groups[1].Value).Trim()

$TocFiles = $TocLines |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ -ne "" -and -not $_.StartsWith("#") }

$Files = New-Object System.Collections.Generic.List[string]
$Files.Add("$AddonName.toc")
foreach ($file in $TocFiles) { $Files.Add($file) }
foreach ($file in $IncludeFiles) { $Files.Add($file) }
foreach ($folder in $IncludeFolders) {
    $folderPath = Join-Path $Source $folder
    if (-not (Test-Path -LiteralPath $folderPath)) { throw "Missing folder: $folderPath" }
    Get-ChildItem -LiteralPath $folderPath -Recurse -File | ForEach-Object {
        $Files.Add($_.FullName.Substring($Source.Length).TrimStart('\', '/'))
    }
}

# Every listed file must exist; a missing Lua file would break the addon in game.
foreach ($file in $Files) {
    $path = Join-Path $Source $file
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing file: $path" }
}

New-Item -ItemType Directory -Force -Path $Output | Out-Null
$ZipPath = Join-Path (Resolve-Path -LiteralPath $Output).Path "$AddonName-$Version.zip"
if (Test-Path -LiteralPath $ZipPath) { Remove-Item -LiteralPath $ZipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

# Build the archive by hand so entry names use forward slashes and sit under HealerHelper/.
$zip = [System.IO.Compression.ZipFile]::Open($ZipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in ($Files | Select-Object -Unique)) {
        $entryName = "$AddonName/" + ($file -replace '\\', '/')
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, (Join-Path $Source $file), $entryName,
            [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
    }
}
finally {
    $zip.Dispose()
}

Write-Host "Created $ZipPath"
Write-Host "Version: $Version"
Write-Host "Files:"
$Files | Select-Object -Unique | ForEach-Object { Write-Host "  $AddonName/$($_ -replace '\\', '/')" }

# Keep the CurseForge description and changelog in sync with every build.
& (Join-Path $PSScriptRoot "build-description.ps1") -Output $Output
