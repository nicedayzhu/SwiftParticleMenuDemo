param(
    [string]$DefinitionPath = (Join-Path $PSScriptRoot "..\config\authoring\menu_definition.json"),
    [string]$OutputPath = (Join-Path $PSScriptRoot "..\config\runtime\menu_config.json"),
    [string]$ActionStubPath = (Join-Path $PSScriptRoot "..\build\menu-authoring\MenuActions.generated.cs.txt"),
    [switch]$NoOpen,
    [switch]$NoPreview
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required by the menu authoring tool."
    }

    $arguments = @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $PSCommandPath,
        "-DefinitionPath", $DefinitionPath,
        "-OutputPath", $OutputPath,
        "-ActionStubPath", $ActionStubPath
    )
    if ($NoOpen.IsPresent) { $arguments += "-NoOpen" }
    if ($NoPreview.IsPresent) { $arguments += "-NoPreview" }

    & $pwsh.Source @arguments
    exit $LASTEXITCODE
}

function Get-DefinitionValue {
    param(
        [object]$Object,
        [string]$Name,
        [object]$Default
    )

    if ($null -eq $Object) {
        return $Default
    }

    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return $Default
    }

    return $property.Value
}

function ConvertTo-ActionId {
    param(
        [string]$Value,
        [int]$FallbackIndex
    )

    $builder = [System.Text.StringBuilder]::new()
    $pendingSeparator = $false
    foreach ($character in $Value.ToLowerInvariant().ToCharArray()) {
        $codePoint = [int]$character
        if ($codePoint -le 127 -and [char]::IsLetterOrDigit($character)) {
            if ($pendingSeparator -and $builder.Length -gt 0) {
                [void]$builder.Append('_')
            }
            [void]$builder.Append($character)
            $pendingSeparator = $false
        }
        else {
            $pendingSeparator = $true
        }
    }

    $result = $builder.ToString().Trim('_')
    if ([string]::IsNullOrWhiteSpace($result)) {
        $result = "item_$FallbackIndex"
    }
    if ([char]::IsDigit($result[0])) {
        $result = "action_$result"
    }

    return $result
}

function ConvertTo-CSharpStringLiteral {
    param([string]$Value)

    return $Value.Replace("\", "\\").Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n').Replace("`t", '\t')
}

function Assert-HexColor {
    param(
        [string]$Value,
        [string]$Description
    )

    if ($Value -notmatch '^#[0-9A-Fa-f]{6}$') {
        throw "$Description must use #RRGGBB; found '$Value'."
    }
}

$definitionFullPath = [System.IO.Path]::GetFullPath($DefinitionPath)
$outputFullPath = [System.IO.Path]::GetFullPath($OutputPath)
$actionStubFullPath = [System.IO.Path]::GetFullPath($ActionStubPath)

if (!(Test-Path -LiteralPath $definitionFullPath -PathType Leaf)) {
    throw "Menu definition not found: $definitionFullPath"
}

$definitionJson = [System.IO.File]::ReadAllText($definitionFullPath)
try {
    $definition = $definitionJson | ConvertFrom-Json -Depth 100
}
catch {
    throw "Menu definition is not valid JSON: $definitionFullPath`n$($_.Exception.Message)"
}

$title = [string](Get-DefinitionValue $definition "title" "")
if ([string]::IsNullOrWhiteSpace($title)) {
    throw "Menu definition must contain a non-empty 'title'."
}

$defaultAccent = [string](Get-DefinitionValue $definition "accent" "#E4AE39")
Assert-HexColor -Value $defaultAccent -Description "Default accent"

$usedActionIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$optionOrdinal = 0
$leafOptions = [System.Collections.Generic.List[object]]::new()

function Normalize-MenuOptions {
    param([object[]]$RawOptions, [string]$Path = "options")

    $result = [System.Collections.Generic.List[object]]::new()
    for ($index = 0; $index -lt $RawOptions.Count; $index++) {
        $rawOption = $RawOptions[$index]
        $script:optionOrdinal++
        $optionNumber = $script:optionOrdinal
        $optionPath = "$Path[$($index + 1)]"

        if ($rawOption -is [string]) {
            $optionTitle = [string]$rawOption
            $optionSubtitle = ""
            $optionAccent = $defaultAccent
            $explicitActionId = ""
            $rawChildren = @()
        }
        else {
            $optionTitle = [string](Get-DefinitionValue $rawOption "title" "")
            $optionSubtitle = [string](Get-DefinitionValue $rawOption "subtitle" "")
            $optionAccent = [string](Get-DefinitionValue $rawOption "accent" $defaultAccent)
            $explicitActionId = [string](Get-DefinitionValue $rawOption "id" "")
            $rawChildren = @(Get-DefinitionValue $rawOption "children" @())
        }

        if ([string]::IsNullOrWhiteSpace($optionTitle)) { throw "$optionPath must have a non-empty title." }
        Assert-HexColor -Value $optionAccent -Description "Accent for $optionPath"
        if ([string]::IsNullOrWhiteSpace($explicitActionId)) {
            $baseActionId = ConvertTo-ActionId -Value $optionTitle -FallbackIndex $optionNumber
            $actionId = $baseActionId; $suffix = 2
            while (!$usedActionIds.Add($actionId)) { $actionId = "${baseActionId}_$suffix"; $suffix++ }
        }
        else {
            if ($explicitActionId -notmatch '^[A-Za-z][A-Za-z0-9._-]*$') { throw "$optionPath id '$explicitActionId' is invalid." }
            $actionId = $explicitActionId
            if (!$usedActionIds.Add($actionId)) { throw "Duplicate option id '$actionId'. Action IDs must be unique." }
        }

        $children = if ($rawChildren.Count -gt 0) { Normalize-MenuOptions -RawOptions $rawChildren -Path "$optionPath.children" } else { @() }
        $node = [pscustomobject][ordered]@{ Id = $actionId; Title = $optionTitle.Trim(); Subtitle = $optionSubtitle.Trim(); Accent = $optionAccent.ToUpperInvariant(); Children = @($children) }
        if ($node.Children.Count -eq 0) { $leafOptions.Add($node) }
        $result.Add($node)
    }
    return @($result)
}

$rawOptions = @(Get-DefinitionValue $definition "options" @())
if ($rawOptions.Count -lt 1) { throw "Menu definition must contain at least one option." }
$normalizedOptions = @(Normalize-MenuOptions -RawOptions $rawOptions)

$style = [ordered]@{
    panelTopAlpha = 248
    panelBottomAlpha = 245
    panelTopColor = "#343532"
    panelBottomColor = "#282927"
    panelShadowAlpha = 0
    panelLeftAccentWidth = 5
    rowBackgroundAlpha = 30
    rowBackgroundColor = "#F1EEE7"
    backgroundTextureOpacity = 0.0
    backgroundTextureTileSize = 576
    backgroundTextureTint = "#D6D0C4"
}
$customStyle = Get-DefinitionValue $definition "style" $null
if ($null -ne $customStyle) {
    foreach ($property in $customStyle.PSObject.Properties) {
        $style[$property.Name] = $property.Value
    }
}

$pageSize = 6
$pages = [System.Collections.Generic.List[object]]::new()

function Add-MenuPages {
    param([object[]]$Options, [string]$MenuId, [Nullable[int]]$ParentPage = $null)

    $firstPage = $pages.Count
    $pageCount = [int][Math]::Ceiling($Options.Count / [double]$pageSize)
    for ($localPage = 0; $localPage -lt $pageCount; $localPage++) {
        $pageItems = [System.Collections.Generic.List[object]]::new()
        for ($slotIndex = 0; $slotIndex -lt $pageSize; $slotIndex++) {
            $flatIndex = ($localPage * $pageSize) + $slotIndex
            if ($flatIndex -lt $Options.Count) {
                $option = $Options[$flatIndex]
                $pageItems.Add([pscustomobject][ordered]@{
                    id = $option.Id; number = ($slotIndex + 1).ToString(); title = $option.Title; subtitle = $option.Subtitle
                    accent = $option.Accent; enabled = $true; targetPage = $null; _children = @($option.Children)
                })
            }
            else {
                $pageItems.Add([pscustomobject][ordered]@{
                    id = "__empty_page_$($pages.Count + 1)_item_$($slotIndex + 1)"; number = ""; title = ""; subtitle = ""
                    accent = $defaultAccent.ToUpperInvariant(); enabled = $false; targetPage = $null; _children = @()
                })
            }
        }
        $previous = if ($localPage -gt 0) { $pages.Count } elseif ($null -ne $ParentPage) { $ParentPage + 1 } else { $null }
        $pages.Add([pscustomobject][ordered]@{ menuId = $MenuId; previousPage = $previous; nextPage = $null; items = @($pageItems) })
    }

    for ($localPage = 0; $localPage -lt $pageCount; $localPage++) {
        $pageIndex = $firstPage + $localPage
        if ($localPage -lt $pageCount - 1) { $pages[$pageIndex].nextPage = $pageIndex + 2 }
        foreach ($item in @($pages[$pageIndex].items)) {
            if ($item._children.Count -gt 0) {
                $item.targetPage = (Add-MenuPages -Options @($item._children) -MenuId $item.id -ParentPage $pageIndex) + 1
            }
            $item.PSObject.Properties.Remove("_children")
        }
    }
    return $firstPage
}

[void](Add-MenuPages -Options $normalizedOptions -MenuId "root")
$pageCount = $pages.Count
if ($pageCount -gt 64) { throw "Menu definition expands to $pageCount pages; the particle layout supports at most 64." }

$menuConfig = [ordered]@{
    title = $title.Trim()
    eyebrow = [string](Get-DefinitionValue $definition "eyebrow" "SERVER MENU")
    closeGlyph = [string](Get-DefinitionValue $definition "closeGlyph" "X")
    hint = [string](Get-DefinitionValue $definition "hint" "MOUSE AIM   E SELECT   R / ESC CLOSE")
    footer = [string](Get-DefinitionValue $definition "footer" $title.Trim().ToUpperInvariant())
    itemsPerPage = $pageSize
    style = [pscustomobject]$style
    pages = @($pages)
}

$outputDirectory = Split-Path -Parent $outputFullPath
$actionStubDirectory = Split-Path -Parent $actionStubFullPath
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
New-Item -ItemType Directory -Force -Path $actionStubDirectory | Out-Null

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$outputJson = $menuConfig | ConvertTo-Json -Depth 100
[System.IO.File]::WriteAllText($outputFullPath, "$outputJson`n", $utf8NoBom)

$stub = [System.Text.StringBuilder]::new()
[void]$stub.AppendLine("// Generated from $([System.IO.Path]::GetFileName($definitionFullPath)).")
[void]$stub.AppendLine("// Paste the registrations you want into RegisterMenuHandlers in src/MenuActions.cs.")
foreach ($option in $leafOptions) {
    $escapedId = ConvertTo-CSharpStringLiteral $option.Id
    $escapedTitle = ConvertTo-CSharpStringLiteral $option.Title
    [void]$stub.AppendLine("RegisterMenuAction(`"$escapedId`", (player, action) =>")
    [void]$stub.AppendLine("    player.SendChat(`"[Menu] $escapedTitle is not implemented yet.`"));")
}
[System.IO.File]::WriteAllText($actionStubFullPath, $stub.ToString(), $utf8NoBom)

Write-Host "Menu config: $outputFullPath"
Write-Host "Action handler stub: $actionStubFullPath"
Write-Host "Leaf actions: $($leafOptions.Count); pages: $pageCount; hidden padding slots: $(($pageCount * $pageSize) - $optionOrdinal)"

if (!$NoPreview) {
    if ($NoOpen) {
        & (Join-Path $PSScriptRoot "preview_menu.ps1") -ConfigPath $outputFullPath -NoOpen
    }
    else {
        & (Join-Path $PSScriptRoot "preview_menu.ps1") -ConfigPath $outputFullPath
    }
}
