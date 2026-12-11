$destination = "C:\src"

Get-ChildItem -Path "$($PSScriptRoot)\*.code-workspace" | Copy-Item -Destination $destination -Force
