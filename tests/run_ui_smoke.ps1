# UI smoke test (Windows / luau CLI, no Roblox needed)
#
#   powershell -ExecutionPolicy Bypass -File tests\run_ui_smoke.ps1
#
# Builds one temp .luau file: mock datamodel + gamedata + ui_lib source +
# main.lua + assertions, then runs it with the luau CLI from %TEMP%\luau-tool.

$ErrorActionPreference = "Stop"

$clientRoot = Split-Path -Parent $PSScriptRoot
$mockPath = Join-Path $PSScriptRoot "ui_mock.luau"
$assertPath = Join-Path $PSScriptRoot "ui_assert.luau"
$dataPath = Join-Path $clientRoot "gamedata.lua"
$uiPath = Join-Path $clientRoot "ui_lib.lua"
$mainPath = Join-Path $clientRoot "main.lua"
$target = Join-Path $env:TEMP "decayclient_ui_test.luau"

foreach ($path in @($mockPath, $assertPath, $dataPath, $uiPath, $mainPath)) {
    if (-not (Test-Path $path)) { throw "missing: $path" }
}

$mock = Get-Content $mockPath -Raw
$assert = Get-Content $assertPath -Raw
$data = Get-Content $dataPath -Raw
$ui = Get-Content $uiPath -Raw
$main = Get-Content $mainPath -Raw

$combined = $mock + "`n" +
    "__UI_LIB_SOURCE = [==[`n" + $ui + "`n]==]`n" +
    "local function __loadGameData()`n" + $data + "`nend`n" +
    "local GameData = __loadGameData()`n" +
    "getgenv().DecayGameData = GameData`n" +
    "local function __runMain()`n" + $main + "`nend`n" +
    "local client = __runMain()`n" + $assert

[System.IO.File]::WriteAllText($target, $combined, (New-Object System.Text.UTF8Encoding($false)))

$luau = Join-Path $env:TEMP "luau-tool\luau.exe"
if (-not (Test-Path $luau)) {
    $cmd = Get-Command luau -ErrorAction SilentlyContinue
    if ($cmd) { $luau = $cmd.Source } else { throw "luau.exe not found (expected $luau)" }
}

Write-Host "luau: $luau"
Write-Host "test: $target"
& $luau $target
exit $LASTEXITCODE
