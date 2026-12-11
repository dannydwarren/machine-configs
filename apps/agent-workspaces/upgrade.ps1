$destination = "C:\src"

Get-ChildItem -Path "$($PSScriptRoot)\*.code-workspace" | ForEach-Object {
    $target = Join-Path $destination $_.Name

    if ((Get-FileHash $_.FullName).Hash -ne (Get-FileHash $target).Hash) {
        Copy-Item -Path $_.FullName -Destination $target -Force
    }
}
