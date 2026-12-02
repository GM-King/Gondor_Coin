param([string]$AddOns = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
$destination = (Resolve-Path -LiteralPath $AddOns).Path
foreach ($addon in @('Gondor_Coin', 'Gondor_Coin_Exchange')) {
    $source = Join-Path $PSScriptRoot $addon
    $target = Join-Path $destination $addon
    $null = New-Item -ItemType Directory -Path $target -Force
    foreach ($item in Get-ChildItem -LiteralPath $source) {
        Copy-Item -LiteralPath $item.FullName -Destination $target -Recurse -Force
    }
}
