$destination = "C:\src"
$missing = @(Get-ChildItem -Path "$($PSScriptRoot)\*.code-workspace" | Where-Object { -not (Test-Path (Join-Path $destination $_.Name)) })

$missing.Count -eq 0
