# Vehicle model import (Godot 4.8)

The project uses native Godot 4.8 import for both formats:
- Mercedes-AMG GT3: GLB, already stored in `godot/assets/vehicles/`.
- Bugatti Veyron: FBX, downloaded from the repository's `Mercedes` release.
- Ford GT XRS: FBX, downloaded from the same release.

## Windows

Open PowerShell at the repository root and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\fetch_vehicle_assets.ps1
```

Then open the `godot` folder in Godot 4.8 and allow the editor to import the FBX files. Keep the extracted `source` and `textures` folders together; the FBX files may refer to those relative texture paths.

## macOS / Linux / Git Bash

```bash
bash scripts/fetch_vehicle_assets.sh
```

The Godot validation workflow runs the downloader, imports the project headlessly, and checks that all three models load as `PackedScene` resources.

The FBX source archives are intentionally kept in GitHub Releases rather than committed to Git, avoiding the repository's large-file limit. Imported model orientation, scale, and material appearance should still be visually checked in the editor before a final game build.
