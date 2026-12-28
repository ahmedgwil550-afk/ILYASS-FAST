$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Vehicles = Join-Path $Root "godot/assets/vehicles"
$Temp = Join-Path ([System.IO.Path]::GetTempPath()) ("ilyass-fast-vehicles-" + [guid]::NewGuid())

try {
    New-Item -ItemType Directory -Force -Path $Temp, $Vehicles | Out-Null

    # Use the exact Mercedes asset filename published in the GitHub Release.
    $MercedesZip = Join-Path $Temp "mercedes.zip"
    $MercedesExtract = Join-Path $Temp "mercedes"
    Invoke-WebRequest -Uri "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/mercedes-amg-gt3-red-bull-racing.zip" -OutFile $MercedesZip
    New-Item -ItemType Directory -Force -Path $MercedesExtract | Out-Null
    Expand-Archive -Path $MercedesZip -DestinationPath $MercedesExtract -Force
    $MercedesGlb = Get-ChildItem -Path $MercedesExtract -Filter "*.glb" -Recurse | Select-Object -First 1
    if ($null -eq $MercedesGlb) { throw "Mercedes archive did not contain a GLB model." }
    Copy-Item -Path $MercedesGlb.FullName -Destination (Join-Path $Vehicles "mercedes_benz_amg_gt3_red_bull.glb") -Force
    if (!(Test-Path (Join-Path $Vehicles "mercedes_benz_amg_gt3_red_bull.glb"))) {
        throw "Mercedes GLB was not copied to the Godot vehicle directory."
    }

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

    Write-Host "All three vehicle archives downloaded and extracted successfully."
}
finally {
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Temp
}
