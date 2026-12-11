$repositories = Get-Content "$($PSScriptRoot)\repositories.txt"

$repositories | ForEach-Object {
    $path = "C:\src\$_"

    if (Test-Path (Join-Path $path ".git")) {
        git -C $path config core.fsmonitor true
        Write-Host "core.fsmonitor enabled: $_" -ForegroundColor Green
    }
}
