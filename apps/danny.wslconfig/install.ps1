Copy-Item -Path "$($PSScriptRoot)\.wslconfig" -Destination "$HOME\.wslconfig" -Force

Write-Host "Restarting WSL to apply .wslconfig - this stops all running distros and containers." -ForegroundColor Yellow
wsl --shutdown
