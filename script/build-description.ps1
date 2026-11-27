# Generates the CurseForge texts from the README.md changelog, the .toc version and Core.lua.
# Usage:
#   powershell -ExecutionPolicy Bypass -File script\build-description.ps1
# Output (in <repository>\dist):
#   curseforge-description.html     Full project description, with every changelog entry.
#   curseforge-changelog-<ver>.html  Changelog of the current version only, for the Add File form.
# In the CurseForge editor, click the "</>" (source code) button and paste the HTML there.

param(
    # Repository root. Defaults to the parent of this script folder.
    [string]$Root = (Split-Path -Parent $PSScriptRoot),
    # Folder where the files are written. Defaults to <repository>\dist.
    [string]$Output = (Join-Path (Split-Path -Parent $PSScriptRoot) "dist")
)

$ErrorActionPreference = "Stop"
$Root = (Resolve-Path -LiteralPath $Root).Path
$TemplatePath = Join-Path $PSScriptRoot "curseforge-description.template.html"
$ReadmePath = Join-Path $Root "README.md"
$TocPath = Join-Path $Root "HealerHelper.toc"
$CorePath = Join-Path $Root "Core.lua"

foreach ($path in @($TemplatePath, $ReadmePath, $TocPath, $CorePath)) {
    if (-not (Test-Path -LiteralPath $path)) { throw "Missing file: $path" }
}

function ConvertTo-Html([string]$text) {
    return $text.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;").Replace('"', "&quot;")
}

# Escapes a Markdown changelog line and converts `code` and **bold** to HTML.
function ConvertFrom-Markdown([string]$text) {
    $html = ConvertTo-Html $text
    $html = [regex]::Replace($html, '`([^`]+)`', '<code>$1</code>')
    $html = [regex]::Replace($html, '\*\*([^*]+)\*\*', '<strong>$1</strong>')
    return $html
}

# Version from the .toc file.
$versionMatch = Select-String -LiteralPath $TocPath -Pattern '^##\s*Version:\s*(.+)$' | Select-Object -First 1
if (-not $versionMatch) { throw "The .toc file has no '## Version:' line." }
$Version = $versionMatch.Matches[0].Groups[1].Value.Trim()

# Default prefix from Core.lua, so the description always shows the real one.
$prefixMatch = Select-String -LiteralPath $CorePath -Pattern '^local DEFAULT_PREFIX = "(.*)"' | Select-Object -First 1
if (-not $prefixMatch) { throw "Could not find DEFAULT_PREFIX in Core.lua." }
$Prefix = $prefixMatch.Matches[0].Groups[1].Value

# Parse the "## Changelog" section of README.md:
#   "### <version>" starts a release, "- " starts an item,
#   indented lines continue the previous item, and the next "## " heading ends the section.
$lines = Get-Content -LiteralPath $ReadmePath
$start = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -cmatch '^##\s+Changelog\s*$') { $start = $i + 1; break }
}
if ($start -lt 0) { throw "Could not find the '## Changelog' section in README.md." }

$releases = New-Object System.Collections.Generic.List[object]
$current = $null
for ($i = $start; $i -lt $lines.Count; $i++) {
    $line = $lines[$i]
    if ($line -match '^##\s') { break }
    if ($line -match '^###\s+(\d+\.\d+\.\d+)\s*$') {
        $current = [pscustomobject]@{ Version = $Matches[1]; Items = New-Object System.Collections.Generic.List[string] }
        $releases.Add($current)
    }
    elseif ($line -match '^[-*]\s+(.*)$') {
        if (-not $current) { throw "Changelog item before any version: $line" }
        $current.Items.Add($Matches[1].Trim())
    }
    elseif ($line -match '^\s+(\S.*)$' -and $current -and $current.Items.Count -gt 0) {
        $last = $current.Items.Count - 1
        $current.Items[$last] = $current.Items[$last] + " " + $Matches[1].Trim()
    }
}
if ($releases.Count -eq 0) { throw "The README changelog has no versions." }

function Get-ReleaseHtml($release, [bool]$withHeading) {
    $builder = New-Object System.Text.StringBuilder
    if ($withHeading) { [void]$builder.AppendLine("<h4>$(ConvertTo-Html $release.Version)</h4>") }
    [void]$builder.AppendLine("<ul>")
    foreach ($item in $release.Items) { [void]$builder.AppendLine("<li>$(ConvertFrom-Markdown $item)</li>") }
    [void]$builder.Append("</ul>")
    return $builder.ToString()
}

$changelogHtml = ($releases | ForEach-Object { Get-ReleaseHtml $_ $true }) -join "`r`n"

$currentRelease = $releases | Where-Object { $_.Version -eq $Version } | Select-Object -First 1
if (-not $currentRelease) { throw "README.md has no changelog entry for version $Version." }
$currentHtml = Get-ReleaseHtml $currentRelease $false

$description = Get-Content -LiteralPath $TemplatePath -Raw
$description = $description.Replace("{{CHANGELOG}}", $changelogHtml)
$description = $description.Replace("{{VERSION}}", (ConvertTo-Html $Version))
$description = $description.Replace("{{PREFIX}}", (ConvertTo-Html $Prefix))

New-Item -ItemType Directory -Force -Path $Output | Out-Null
$Output = (Resolve-Path -LiteralPath $Output).Path
$utf8 = New-Object System.Text.UTF8Encoding($false)
$descriptionPath = Join-Path $Output "curseforge-description.html"
$changelogPath = Join-Path $Output "curseforge-changelog-$Version.html"
[System.IO.File]::WriteAllText($descriptionPath, $description, $utf8)
[System.IO.File]::WriteAllText($changelogPath, $currentHtml, $utf8)

Write-Host "Created $descriptionPath"
Write-Host "Created $changelogPath"
Write-Host "Version: $Version  Prefix: $Prefix  Releases in changelog: $($releases.Count)"
