$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Vehicles = Join-Path $Root "godot/assets/vehicles"
$Temp = Join-Path ([System.IO.Path]::GetTempPath()) ("ilyass-fast-vehicles-" + [guid]::NewGuid())
New-Item -ItemType Directory -Force -Path $Temp | Out-Null
try {
    $BugattiZip = Join-Path $Temp "bugatti.zip"
    $FordZip = Join-Path $Temp "ford.zip"
    Invoke-WebRequest -Uri "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/bugatti-veyron-racing-car-unityunreal.zip" -OutFile $BugattiZip
    Invoke-WebRequest -Uri "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/ford-gt-xrs-turbo-racing-car-3d-model.zip" -OutFile $FordZip
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path $Vehicles "bugatti"), (Join-Path $Vehicles "ford")
    New-Item -ItemType Directory -Force -Path (Join-Path $Vehicles "bugatti"), (Join-Path $Vehicles "ford") | Out-Null
    Expand-Archive -Path $BugattiZip -DestinationPath (Join-Path $Vehicles "bugatti") -Force
    Expand-Archive -Path $FordZip -DestinationPath (Join-Path $Vehicles "ford") -Force
    if (!(Test-Path (Join-Path $Vehicles "bugatti/source/Bugatti.fbx"))) { throw "Bugatti FBX was not found after extraction." }
    if (!(Test-Path (Join-Path $Vehicles "ford/source/FortGT.fbx"))) { throw "Ford FBX was not found after extraction." }
    Write-Host "Bugatti and Ford FBX models and texture folders are ready."
}
finally {
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Temp
}
