param(
    [string]$DefinitionPath = (Join-Path $PSScriptRoot "..\menu_definition.json"),
    [string]$OutputPath = (Join-Path $PSScriptRoot "..\menu_config.json"),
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

$rawOptions = @(Get-DefinitionValue $definition "options" @())
if ($rawOptions.Count -lt 1) {
    throw "Menu definition must contain at least one option."
}
if ($rawOptions.Count -gt 384) {
    throw "Menu definition supports at most 384 options (64 pages)."
}

$defaultAccent = [string](Get-DefinitionValue $definition "accent" "#E4AE39")
Assert-HexColor -Value $defaultAccent -Description "Default accent"

$usedActionIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$normalizedOptions = [System.Collections.Generic.List[object]]::new()

for ($optionIndex = 0; $optionIndex -lt $rawOptions.Count; $optionIndex++) {
    $rawOption = $rawOptions[$optionIndex]
    $optionNumber = $optionIndex + 1

    if ($rawOption -is [string]) {
        $optionTitle = [string]$rawOption
        $optionSubtitle = ""
        $optionAccent = $defaultAccent
        $explicitActionId = ""
    }
    else {
        $optionTitle = [string](Get-DefinitionValue $rawOption "title" "")
        $optionSubtitle = [string](Get-DefinitionValue $rawOption "subtitle" "")
        $optionAccent = [string](Get-DefinitionValue $rawOption "accent" $defaultAccent)
        $explicitActionId = [string](Get-DefinitionValue $rawOption "id" "")
    }

    if ([string]::IsNullOrWhiteSpace($optionTitle)) {
        throw "Option $optionNumber must have a non-empty title."
    }
    Assert-HexColor -Value $optionAccent -Description "Accent for option $optionNumber"

    if ([string]::IsNullOrWhiteSpace($explicitActionId)) {
        $baseActionId = ConvertTo-ActionId -Value $optionTitle -FallbackIndex $optionNumber
        $actionId = $baseActionId
        $suffix = 2
        while (!$usedActionIds.Add($actionId)) {
            $actionId = "${baseActionId}_$suffix"
            $suffix++
        }
    }
    else {
        if ($explicitActionId -notmatch '^[A-Za-z][A-Za-z0-9._-]*$') {
            throw "Option $optionNumber id '$explicitActionId' must start with a letter and contain only letters, digits, '.', '_' or '-'."
        }
        $actionId = $explicitActionId
        if (!$usedActionIds.Add($actionId)) {
            throw "Duplicate option id '$actionId'. Action IDs must be unique."
        }
    }

    $normalizedOptions.Add([pscustomobject][ordered]@{
        Id = $actionId
        Title = $optionTitle.Trim()
        Subtitle = $optionSubtitle.Trim()
        Accent = $optionAccent.ToUpperInvariant()
    })
}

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
$pageCount = [int][Math]::Ceiling($normalizedOptions.Count / [double]$pageSize)
$pages = [System.Collections.Generic.List[object]]::new()
for ($pageIndex = 0; $pageIndex -lt $pageCount; $pageIndex++) {
    $pageItems = [System.Collections.Generic.List[object]]::new()
    for ($slotIndex = 0; $slotIndex -lt $pageSize; $slotIndex++) {
        $flatIndex = ($pageIndex * $pageSize) + $slotIndex
        if ($flatIndex -lt $normalizedOptions.Count) {
            $option = $normalizedOptions[$flatIndex]
            $pageItems.Add([pscustomobject][ordered]@{
                id = $option.Id
                number = ($slotIndex + 1).ToString()
                title = $option.Title
                subtitle = $option.Subtitle
                accent = $option.Accent
                enabled = $true
            })
        }
        else {
            $pageItems.Add([pscustomobject][ordered]@{
                id = "__empty_page_$($pageIndex + 1)_item_$($slotIndex + 1)"
                number = ""
                title = ""
                subtitle = ""
                accent = $defaultAccent.ToUpperInvariant()
                enabled = $false
            })
        }
    }
    $pages.Add([pscustomobject][ordered]@{ items = @($pageItems) })
}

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
[void]$stub.AppendLine("// Paste the cases you want to implement into HandleMenuAction in src/MenuActions.cs.")
[void]$stub.AppendLine("switch (action.Id)")
[void]$stub.AppendLine("{")
foreach ($option in $normalizedOptions) {
    $escapedId = ConvertTo-CSharpStringLiteral $option.Id
    $escapedTitle = ConvertTo-CSharpStringLiteral $option.Title
    [void]$stub.AppendLine("    case `"$escapedId`":")
    [void]$stub.AppendLine("        // TODO: Handle $escapedTitle.")
    [void]$stub.AppendLine("        player.SendChat(`"[Menu] $escapedTitle is not implemented yet.`");")
    [void]$stub.AppendLine("        break;")
}
[void]$stub.AppendLine("    default:")
[void]$stub.AppendLine("        player.SendChat(`$`"[Menu] No handler registered for '{action.Id}'.`");")
[void]$stub.AppendLine("        break;")
[void]$stub.AppendLine("}")
[System.IO.File]::WriteAllText($actionStubFullPath, $stub.ToString(), $utf8NoBom)

Write-Host "Menu config: $outputFullPath"
Write-Host "Action handler stub: $actionStubFullPath"
Write-Host "Options: $($normalizedOptions.Count); pages: $pageCount; hidden padding slots: $(($pageCount * $pageSize) - $normalizedOptions.Count)"

if (!$NoPreview) {
    if ($NoOpen) {
        & (Join-Path $PSScriptRoot "preview_menu.ps1") -ConfigPath $outputFullPath -NoOpen
    }
    else {
        & (Join-Path $PSScriptRoot "preview_menu.ps1") -ConfigPath $outputFullPath
    }
}
