# _common.ps1 — Shared PowerShell helpers for Swift Particle Menu toolchain.
#
# This module eliminates duplicated code across generate_menu_assets.ps1,
# generate_particle_text_assets.ps1, and other PS1 scripts.  All functions
# are designed to work in scripts that use 'Set-StrictMode -Off' (default).
#
# Dot-sourced by generate_menu_assets.ps1, generate_particle_text_assets.ps1,
# and other toolchain scripts.  Usage:

# ---------------------------------------------------------------------------
# Get-JsonValue  —  safely read a property from a parsed JSON object
# ---------------------------------------------------------------------------
function Get-JsonValue {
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

# ---------------------------------------------------------------------------
# Save-TextFileIfChanged  —  write UTF-8 (no BOM) only when content differs
# ---------------------------------------------------------------------------
# Two-phase comparison:
#   1. Fast binary-equality check (avoids unnecessary disk writes).
#   2. Canonical text comparison (ignores EOL style and trailing whitespace)
#      so that regenerated files whose only change is host line-ending
#      convention do not dirty the worktree.
function Save-TextFileIfChanged {
    param(
        [string]$Content,
        [string]$Path
    )

    $encoding = [System.Text.UTF8Encoding]::new($false)
    $generated = $encoding.GetBytes($Content)
    if (Test-Path -LiteralPath $Path) {
        $existing = [System.IO.File]::ReadAllBytes($Path)
        if ($existing.Length -eq $generated.Length) {
            $isSame = $true
            for ($i = 0; $i -lt $generated.Length; $i++) {
                if ($existing[$i] -ne $generated[$i]) {
                    $isSame = $false
                    break
                }
            }
            if ($isSame) {
                return
            }
        }

        # Source 2 ignores EOL choice and trailing horizontal whitespace.
        $existingText = $encoding.GetString($existing)
        $generatedText = $encoding.GetString($generated)
        $canonicalExisting = $existingText.Replace("`r`n", "`n").Replace("`r", "`n")
        $canonicalGenerated = $generatedText.Replace("`r`n", "`n").Replace("`r", "`n")
        $canonicalExisting = [regex]::Replace($canonicalExisting, '[ \t]+(?=\n|$)', '').TrimEnd("`n")
        $canonicalGenerated = [regex]::Replace($canonicalGenerated, '[ \t]+(?=\n|$)', '').TrimEnd("`n")
        if ($canonicalExisting -ceq $canonicalGenerated) {
            return
        }
    }

    [System.IO.File]::WriteAllBytes($Path, $generated)
}

# ---------------------------------------------------------------------------
# Expand-Template  —  replace {{PLACEHOLDER}} tokens in a template file
# ---------------------------------------------------------------------------
# The caller must define a script-scoped variable that points to the
# templates directory.  Accepted names (checked in order):
#   $TemplateRoot, $templateRoot
function Expand-Template {
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath,
        [hashtable]$Values = @{}
    )

    $root = $null
    foreach ($varName in @('TemplateRoot', 'templateRoot')) {
        $var = Get-Variable -Name $varName -ErrorAction SilentlyContinue
        if ($var) {
            $root = $var.Value
            break
        }
    }
    if ($null -eq $root) {
        throw "Expand-Template requires a caller-scoped `$TemplateRoot or `$templateRoot variable pointing to the templates directory."
    }

    $templatePath = Join-Path $root $RelativePath
    if (!(Test-Path -LiteralPath $templatePath)) {
        throw "Template not found: $templatePath"
    }

    $content = Get-Content -Raw -LiteralPath $templatePath
    foreach ($entry in $Values.GetEnumerator()) {
        $content = $content.Replace(
            "{{$($entry.Key)}}",
            [string]$entry.Value,
            [System.StringComparison]::Ordinal)
    }

    $unresolved = @(
        [regex]::Matches($content, '\{\{[A-Z0-9_]+\}\}') |
            ForEach-Object Value |
            Sort-Object -Unique
    )
    if ($unresolved.Count -gt 0) {
        throw "Template '$RelativePath' has unresolved value(s): $($unresolved -join ', ')"
    }

    $content = $content.Replace("`r`n", "`n").Replace("`r", "`n")
    $content = $content.Replace("`n", [System.Environment]::NewLine)
    return $content.TrimEnd("`r", "`n")
}
