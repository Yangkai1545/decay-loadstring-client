# gamedata.lua contract test (Windows / luau CLI, no Roblox needed)
#
#   powershell -File tests\run_gamedata_test.ps1
#
# Builds one temp .luau file: mock game tree + gamedata.lua wrapped in a
# function + assertions, then runs it with the luau CLI from %TEMP%\luau-tool.

$ErrorActionPreference = "Stop"

$clientRoot = Split-Path -Parent $PSScriptRoot
$mockPath = Join-Path $PSScriptRoot "gamedata_mock.luau"
$dataPath = Join-Path $clientRoot "gamedata.lua"
$assertPath = Join-Path $PSScriptRoot "gamedata_assert.luau"
$target = Join-Path $env:TEMP "decayclient_gamedata_test.luau"

foreach ($path in @($mockPath, $dataPath, $assertPath)) {
    if (-not (Test-Path $path)) { throw "missing: $path" }
}

$mock = Get-Content $mockPath -Raw
$data = Get-Content $dataPath -Raw
$assert = Get-Content $assertPath -Raw

$combined = $mock + "`n" +
    "local function __loadGameData()`n" + $data + "`nend`n" +
    "local GameData = __loadGameData()`n" + $assert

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
