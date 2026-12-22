#!/bin/bash
# Convert floorplan.dxf -> floorplan.dwg on the Mac.
# Usage: ./dxf-to-dwg.sh [path/to/floorplan.dxf]   (default: ./floorplan.dxf)
# Uses, in order: ODA File Converter (free), LibreDWG dwgwrite.
# Neither is installed on the iMac yet (checked 2026-12-22) — see README.
set -euo pipefail
DXF="${1:-floorplan.dxf}"
[ -f "$DXF" ] || { echo "Not found: $DXF"; exit 1; }
DIR="$(cd "$(dirname "$DXF")" && pwd)"
BASE="$(basename "$DXF" .dxf)"

if command -v ODAFileConverter >/dev/null 2>&1; then
  # ODAFileConverter <inDir> <outDir> <version> <type> <recurse> <audit> [filter]
  ODAFileConverter "$DIR" "$DIR" ACAD2018 DWG 0 1 "$BASE.dxf"
elif [ -x "/Applications/ODAFileConverter.app/Contents/MacOS/ODAFileConverter" ]; then
  "/Applications/ODAFileConverter.app/Contents/MacOS/ODAFileConverter" \
    "$DIR" "$DIR" ACAD2018 DWG 0 1 "$BASE.dxf"
elif command -v dwgwrite >/dev/null 2>&1; then
  # LibreDWG: dwgwrite reads DXF and writes DWG
  dwgwrite -o "$DIR/$BASE.dwg" "$DIR/$BASE.dxf"
else
  cat <<'EOF'
No DXF->DWG converter installed. Free options (install after the render finishes):
1. ODA File Converter (recommended, free): https://www.opendesign.com/guestfiles/oda_file_converter
   Download the macOS version, install, then rerun this script.
2. LibreDWG via Homebrew:  brew install libredwg   (provides dwgwrite)
   Note: Homebrew on this Intel iMac may compile from source - slow, do it
   when the machine is idle, not during a render.
DXF itself opens directly in AutoCAD, Bluebeam, LibreCAD, QCAD, FreeCAD -
DWG conversion is only needed if the recipient requires .dwg.
EOF
  exit 2
fi
echo "Wrote: $DIR/$BASE.dwg"
ls -l "$DIR/$BASE.dwg"
