$source = "$($PSScriptRoot)\.wslconfig"
$destination = "$HOME\.wslconfig"

if ((Get-FileHash $source).Hash -ne (Get-FileHash $destination).Hash) {
    Copy-Item -Path $source -Destination $destination -Force

    Write-Host "Restarting WSL to apply .wslconfig - this stops all running distros and containers." -ForegroundColor Yellow
    wsl --shutdown
}
