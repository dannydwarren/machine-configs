$repositories = Get-Content "$($PSScriptRoot)\repositories.txt"

$pending = @($repositories | Where-Object {
    $path = "C:\src\$_"

    (Test-Path (Join-Path $path ".git")) -and ((git -C $path config --local --get core.fsmonitor) -ne "true")
})

$pending.Count -eq 0
