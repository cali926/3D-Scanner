#!/usr/bin/env python3
"""dimensions.json -> real .skp (SketchUp 2017 format, inches).

Uses OpenSKP, a free open-source reverse-engineered SketchUp writer
(no Trimble SDK). Optional Mac route; in-app DAE import also works.
    pip install openskp
    ./json-to-skp.py dimensions.json [model.skp]
Verify the result in SketchUp before relying on it.
"""
import json
import math
import sys

try:
    import openskp
except ImportError:
    sys.exit("Install first: pip install openskp")

INCH = 39.3701
COLORS = {"wall": (220, 220, 220), "door": (26, 158, 75),
          "window": (26, 111, 212), "opening": (224, 123, 0)}
FACES = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
         (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)]


def norm(v, fallback):
    n = math.sqrt(sum(x * x for x in v))
    return [x / n for x in v] if n > 1e-6 else fallback


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1],
            a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0]]


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else "dimensions.json"
    dst = sys.argv[2] if len(sys.argv) > 2 else "model.skp"
    data = json.load(open(src))
    builder = openskp.create()
    materials = {k: builder.add_material(k.capitalize(), c)
                 for k, c in COLORS.items()}
    materials["object"] = builder.add_material("Object", (160, 130, 100))
    layers = {k: builder.add_layer(k.upper()) for k in materials}
    count = 0
    for group in ("walls", "doors", "windows", "openings", "objects"):
        for el in data.get(group, []):
            kind = group[:-1] if group != "objects" else "object"
            ax = norm(el.get("axisX") or [1, 0, 0], [1, 0, 0])
            ay = norm(el.get("axisY") or [0, 1, 0], [0, 1, 0])
            az = norm(cross(ax, ay), [0, 0, 1])
            ay = norm(cross(az, ax), [0, 1, 0])
            dims = [max(el["widthM"], 0.01), max(el["heightM"], 0.01),
                    max(el["depthM"], 0.10 if kind == "wall" else 0.05)]
            center = el["center"]
            corners = []
            signs = [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
                     (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]
            for sx, sy, sz in signs:
                p = [center[i] + ax[i] * sx * dims[0] / 2
                     + ay[i] * sy * dims[1] / 2
                     + az[i] * sz * dims[2] / 2 for i in range(3)]
                # Scan (x, y-up, z-south) -> SketchUp (x, -z, z-up), inches.
                corners.append((p[0] * INCH, -p[2] * INCH, p[1] * INCH))
            for face in FACES:
                builder.add_face([corners[i] for i in face],
                                 material=materials[kind],
                                 layer=layers[kind])
            count += 1
    builder.save(dst)
    print(f"Wrote {dst}: {count} elements, inches, SketchUp 2017 format")


if __name__ == "__main__":
    main()
