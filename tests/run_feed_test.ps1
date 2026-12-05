# datafeed.lua contract test (Windows / luau CLI, no Roblox needed)
#
#   powershell -File tests\run_feed_test.ps1
#
# Builds one temp .luau file: mock executor env + datafeed.lua wrapped in a
# function + assertions, then runs it with the luau CLI from %TEMP%\luau-tool.

$ErrorActionPreference = "Stop"

$clientRoot = Split-Path -Parent $PSScriptRoot
$mockPath = Join-Path $PSScriptRoot "feed_mock.luau"
$feedPath = Join-Path $clientRoot "datafeed.lua"
$assertPath = Join-Path $PSScriptRoot "feed_assert.luau"
$target = Join-Path $env:TEMP "decayfeed_test.luau"

foreach ($path in @($mockPath, $feedPath, $assertPath)) {
    if (-not (Test-Path $path)) { throw "missing: $path" }
}

$mock = Get-Content $mockPath -Raw
$feed = Get-Content $feedPath -Raw
$assert = Get-Content $assertPath -Raw

$combined = $mock + "`n" +
    "local function __loadFeed()`n" + $feed + "`nend`n" +
    "local Feed = __loadFeed()`n" + $assert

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
