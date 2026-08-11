param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot "..\config\runtime\menu_config.json"),
    [switch]$SkipAssetGeneration,
    [switch]$NoOpen
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required by the offline menu preview."
    }

    $arguments = @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $PSCommandPath,
        "-ConfigPath", $ConfigPath
    )
    if ($SkipAssetGeneration.IsPresent) { $arguments += "-SkipAssetGeneration" }
    if ($NoOpen.IsPresent) { $arguments += "-NoOpen" }

    & $pwsh.Source @arguments
    exit $LASTEXITCODE
}

$projectRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))
$configFullPath = [System.IO.Path]::GetFullPath($ConfigPath)
$templatePath = Join-Path $PSScriptRoot "menu_preview\index.template.html"
$assetRootPath = Join-Path $projectRoot "resources_src\materials\swift_particle_menu"
$outputDirectory = Join-Path $projectRoot "build\menu-preview"
$outputPath = Join-Path $outputDirectory "index.html"

if (!(Test-Path -LiteralPath $configFullPath -PathType Leaf)) {
    throw "Menu config not found: $configFullPath"
}
if (!(Test-Path -LiteralPath $templatePath -PathType Leaf)) {
    throw "Menu preview template not found: $templatePath"
}

$configJson = [System.IO.File]::ReadAllText($configFullPath)
try {
    $config = $configJson | ConvertFrom-Json -Depth 100
}
catch {
    throw "Menu config is not valid JSON: $configFullPath`n$($_.Exception.Message)"
}

$pagesProperty = $config.PSObject.Properties["pages"]
$itemsProperty = $config.PSObject.Properties["items"]
$itemsPerPageProperty = $config.PSObject.Properties["itemsPerPage"]
if ($null -ne $itemsPerPageProperty -and [int]$itemsPerPageProperty.Value -ne 6) {
    throw "Menu preview requires itemsPerPage=6; found $($itemsPerPageProperty.Value)."
}
$pages = if ($null -ne $pagesProperty) { @($pagesProperty.Value) } else { @() }
if ($pages.Count -eq 0 -and $null -ne $itemsProperty) {
    $pages = @([pscustomobject]@{ items = @($itemsProperty.Value) })
}
if ($pages.Count -lt 1 -or $pages.Count -gt 64) {
    throw "Menu preview requires 1-64 pages; found $($pages.Count)."
}
for ($pageIndex = 0; $pageIndex -lt $pages.Count; $pageIndex++) {
    $pageItemsProperty = $pages[$pageIndex].PSObject.Properties["items"]
    $items = if ($null -ne $pageItemsProperty) { @($pageItemsProperty.Value) } else { @() }
    if ($items.Count -ne 6) {
        throw "Page $($pageIndex + 1) must contain exactly 6 items; found $($items.Count)."
    }

    for ($itemIndex = 0; $itemIndex -lt $items.Count; $itemIndex++) {
        $enabledProperty = $items[$itemIndex].PSObject.Properties["enabled"]
        $enabled = if ($null -eq $enabledProperty) { $true } else { $enabledProperty.Value }
        if ($enabled -isnot [bool]) {
            throw "Item $($itemIndex + 1) on page $($pageIndex + 1) must use a Boolean enabled value."
        }

        $titleProperty = $items[$itemIndex].PSObject.Properties["title"]
        $title = if ($null -eq $titleProperty) { "" } else { [string]$titleProperty.Value }
        if ($enabled -and [string]::IsNullOrWhiteSpace($title)) {
            throw "Enabled item $($itemIndex + 1) on page $($pageIndex + 1) must have a title."
        }
    }
}

if (!$SkipAssetGeneration) {
    Write-Host "Generating menu assets from $configFullPath ..."
    & (Join-Path $PSScriptRoot "generate_menu_assets.ps1") -ConfigPath $configFullPath
}

$requiredAssets = @(
    "menu_shell.png",
    "menu_page_total.png",
    "menu_highlight.png",
    "menu_cursor.png"
)
foreach ($assetName in $requiredAssets) {
    $assetPath = Join-Path $assetRootPath $assetName
    if (!(Test-Path -LiteralPath $assetPath -PathType Leaf)) {
        throw "Generated preview asset not found: $assetPath"
    }
}

$template = [System.IO.File]::ReadAllText($templatePath)
$safeConfigJson = $configJson.Replace("</script", "<\/script", [System.StringComparison]::OrdinalIgnoreCase)
$configDisplayName = [System.Net.WebUtility]::HtmlEncode([System.IO.Path]::GetFileName($configFullPath))
$html = $template.Replace(
    "{{MENU_CONFIG_JSON}}",
    $safeConfigJson,
    [System.StringComparison]::Ordinal)
$html = $html.Replace(
    "{{ASSET_ROOT}}",
    "../../resources_src/materials/swift_particle_menu/",
    [System.StringComparison]::Ordinal)
$html = $html.Replace(
    "{{CONFIG_NAME}}",
    $configDisplayName,
    [System.StringComparison]::Ordinal)

New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText($outputPath, $html, $utf8NoBom)

Write-Host "Offline menu preview: $outputPath"
if (!$NoOpen) {
    Start-Process -FilePath $outputPath
}
