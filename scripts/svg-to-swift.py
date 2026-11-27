#!/usr/bin/env python3
"""Convert Lucide SVG icons (24x24, ISC) into a Swift source file of path data.

Lucide ships each icon as an SVG with <path>, <rect>, <circle>, <line> and
<polyline> children. SwiftUI has no SVG parser, so every shape is normalised to
SVG path-data and emitted as a dictionary the app parses at runtime.
"""

import math
import pathlib
import sys
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
ICON_DIR = ROOT / "Resources" / "icons"
OUT = ROOT / "Sources" / "Corvid" / "UI" / "LucidePaths.swift"


def fmt(value: float) -> str:
    text = f"{value:.4f}".rstrip("0").rstrip(".")
    return text if text not in ("", "-0") else "0"


def arc_path(cx, cy, rx, ry, start, end):
    """Cubic approximation of a circular arc (rx == ry helper)."""
    return f"A{fmt(rx)} {fmt(ry)} 0 0 1 {fmt(end[0])} {fmt(end[1])}"


def circle_d(cx, cy, r):
    k = 0.5522847498 * r
    return (
        f"M{fmt(cx + r)} {fmt(cy)}"
        f"C{fmt(cx + r)} {fmt(cy + k)} {fmt(cx + k)} {fmt(cy + r)} {fmt(cx)} {fmt(cy + r)}"
        f"C{fmt(cx - k)} {fmt(cy + r)} {fmt(cx - r)} {fmt(cy + k)} {fmt(cx - r)} {fmt(cy)}"
        f"C{fmt(cx - r)} {fmt(cy - k)} {fmt(cx - k)} {fmt(cy - r)} {fmt(cx)} {fmt(cy - r)}"
        f"C{fmt(cx + k)} {fmt(cy - r)} {fmt(cx + r)} {fmt(cy - k)} {fmt(cx + r)} {fmt(cy)}Z"
    )


def rect_d(x, y, w, h, rx, ry):
    if rx <= 0 and ry <= 0:
        return (
            f"M{fmt(x)} {fmt(y)}H{fmt(x + w)}V{fmt(y + h)}H{fmt(x)}Z"
        )
    rx = rx or ry
    ry = ry or rx
    rx = min(rx, w / 2)
    ry = min(ry, h / 2)
    k = 0.5522847498
    return (
        f"M{fmt(x + rx)} {fmt(y)}"
        f"H{fmt(x + w - rx)}"
        f"C{fmt(x + w - rx + rx * k)} {fmt(y)} {fmt(x + w)} {fmt(y + ry - ry * k)} {fmt(x + w)} {fmt(y + ry)}"
        f"V{fmt(y + h - ry)}"
        f"C{fmt(x + w)} {fmt(y + h - ry + ry * k)} {fmt(x + w - rx + rx * k)} {fmt(y + h)} {fmt(x + w - rx)} {fmt(y + h)}"
        f"H{fmt(x + rx)}"
        f"C{fmt(x + rx - rx * k)} {fmt(y + h)} {fmt(x)} {fmt(y + h - ry + ry * k)} {fmt(x)} {fmt(y + h - ry)}"
        f"V{fmt(y + ry)}"
        f"C{fmt(x)} {fmt(y + ry - ry * k)} {fmt(x + rx - rx * k)} {fmt(y)} {fmt(x + rx)} {fmt(y)}Z"
    )


def arc_to_cubics(x1, y1, rx, ry, phi_deg, large_arc, sweep, x2, y2):
    """Flatten one SVG endpoint arc into absolute cubic segments."""
    if rx == 0 or ry == 0:
        return [("L", x2, y2)]
    rx, ry = abs(rx), abs(ry)
    if x1 == x2 and y1 == y2:
        return []
    phi = math.radians(phi_deg)
    cos_phi, sin_phi = math.cos(phi), math.sin(phi)
    dx2, dy2 = (x1 - x2) / 2.0, (y1 - y2) / 2.0
    x1p = cos_phi * dx2 + sin_phi * dy2
    y1p = -sin_phi * dx2 + cos_phi * dy2

    lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
    if lam > 1:
        scale = math.sqrt(lam)
        rx *= scale
        ry *= scale

    num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
    den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
    coef = math.sqrt(max(0.0, num / den)) if den else 0.0
    if large_arc == sweep:
        coef = -coef
    cxp = coef * (rx * y1p / ry)
    cyp = coef * -(ry * x1p / rx)
    cx = cos_phi * cxp - sin_phi * cyp + (x1 + x2) / 2.0
    cy = sin_phi * cxp + cos_phi * cyp + (y1 + y2) / 2.0

    def angle(ux, uy, vx, vy):
        dot = ux * vx + uy * vy
        length = math.hypot(ux, uy) * math.hypot(vx, vy)
        if length == 0:
            return 0.0
        value = max(-1.0, min(1.0, dot / length))
        sign = -1.0 if (ux * vy - uy * vx) < 0 else 1.0
        return sign * math.acos(value)

    ux, uy = (x1p - cxp) / rx, (y1p - cyp) / ry
    vx, vy = (-x1p - cxp) / rx, (-y1p - cyp) / ry
    start = angle(1, 0, ux, uy)
    delta = angle(ux, uy, vx, vy)
    if not sweep and delta > 0:
        delta -= 2 * math.pi
    elif sweep and delta < 0:
        delta += 2 * math.pi

    count = max(1, int(math.ceil(abs(delta) / (math.pi / 2))))
    step = delta / count
    out = []
    theta = start

    def pt(t):
        x, y = rx * math.cos(t), ry * math.sin(t)
        return (cos_phi * x - sin_phi * y + cx, sin_phi * x + cos_phi * y + cy)

    def deriv(t):
        x, y = -rx * math.sin(t), ry * math.cos(t)
        return (cos_phi * x - sin_phi * y, sin_phi * x + cos_phi * y)

    for _ in range(count):
        nxt = theta + step
        alpha = 4.0 / 3.0 * math.tan(step / 4)
        p0, p1 = pt(theta), pt(nxt)
        d0, d1 = deriv(theta), deriv(nxt)
        out.append(
            (
                "C",
                p0[0] + alpha * d0[0],
                p0[1] + alpha * d0[1],
                p1[0] - alpha * d1[0],
                p1[1] - alpha * d1[1],
                p1[0],
                p1[1],
            )
        )
        theta = nxt
    return out


def flatten_arcs(d):
    """Rewrite SVG path data so every arc becomes absolute cubics."""
    tokens = []
    current = ""
    for ch in d:
        if ch.isalpha():
            if current:
                tokens.append(current)
                current = ""
            tokens.append(ch)
        elif ch in ", \t\n\r":
            if current:
                tokens.append(current)
                current = ""
        elif ch in "-+":
            if current and not current.endswith(("e", "E")):
                tokens.append(current)
                current = ""
            current += ch
        elif ch == ".":
            if "." in current:
                tokens.append(current)
                current = "."
            else:
                current += ch
        else:
            current += ch
    if current:
        tokens.append(current)

    out = []
    i = 0
    cmd = None
    cur = (0.0, 0.0)
    start = (0.0, 0.0)

    def num():
        nonlocal i
        value = float(tokens[i])
        i += 1
        return value

    def flag():
        nonlocal i
        token = tokens[i]
        if token and token[0] in "01":
            rest = token[1:]
            if rest:
                tokens[i] = rest
            else:
                i += 1
            return token[0] == "1"
        return num() != 0

    def has_num():
        return i < len(tokens) and not (len(tokens[i]) == 1 and tokens[i].isalpha())

    while i < len(tokens):
        if len(tokens[i]) == 1 and tokens[i].isalpha():
            cmd = tokens[i]
            i += 1
        elif not has_num():
            i += 1
            continue

        rel = cmd.islower()
        ox, oy = cur if rel else (0.0, 0.0)
        c = cmd.lower()

        if c == "z":
            out.append("Z")
            cur = start
            continue
        if c == "m":
            x, y = ox + num(), oy + num()
            out.append(f"M{fmt(x)} {fmt(y)}")
            cur = start = (x, y)
            cmd = "l" if rel else "L"
        elif c == "l":
            x, y = ox + num(), oy + num()
            out.append(f"L{fmt(x)} {fmt(y)}")
            cur = (x, y)
        elif c == "h":
            x = ox + num()
            out.append(f"L{fmt(x)} {fmt(cur[1])}")
            cur = (x, cur[1])
        elif c == "v":
            y = oy + num()
            out.append(f"L{fmt(cur[0])} {fmt(y)}")
            cur = (cur[0], y)
        elif c == "c":
            vals = [num() for _ in range(6)]
            pts = [ox + vals[0], oy + vals[1], ox + vals[2], oy + vals[3], ox + vals[4], oy + vals[5]]
            out.append("C" + " ".join(fmt(v) for v in pts))
            cur = (pts[4], pts[5])
        elif c == "s":
            vals = [num() for _ in range(4)]
            pts = [ox + vals[0], oy + vals[1], ox + vals[2], oy + vals[3]]
            out.append("S" + " ".join(fmt(v) for v in pts))
            cur = (pts[2], pts[3])
        elif c == "q":
            vals = [num() for _ in range(4)]
            pts = [ox + vals[0], oy + vals[1], ox + vals[2], oy + vals[3]]
            out.append("Q" + " ".join(fmt(v) for v in pts))
            cur = (pts[2], pts[3])
        elif c == "t":
            x, y = ox + num(), oy + num()
            out.append(f"T{fmt(x)} {fmt(y)}")
            cur = (x, y)
        elif c == "a":
            rx, ry = num(), num()
            rot = num()
            large = flag()
            sweep = flag()
            x, y = ox + num(), oy + num()
            for piece in arc_to_cubics(cur[0], cur[1], rx, ry, rot, large, sweep, x, y):
                if piece[0] == "L":
                    out.append(f"L{fmt(piece[1])} {fmt(piece[2])}")
                else:
                    out.append("C" + " ".join(fmt(v) for v in piece[1:]))
            cur = (x, y)
        else:
            i += 1
    return " ".join(out)


def convert(svg_path: pathlib.Path):
    tree = ET.parse(svg_path)
    root = tree.getroot()
    out = []
    for el in root.iter():
        tag = el.tag.split("}")[-1]
        if tag == "path" and el.get("d"):
            out.append(flatten_arcs(" ".join(el.get("d").split())))
        elif tag == "circle":
            out.append(
                circle_d(
                    float(el.get("cx", 0)),
                    float(el.get("cy", 0)),
                    float(el.get("r", 0)),
                )
            )
        elif tag == "rect":
            out.append(
                rect_d(
                    float(el.get("x", 0)),
                    float(el.get("y", 0)),
                    float(el.get("width", 0)),
                    float(el.get("height", 0)),
                    float(el.get("rx", 0) or 0),
                    float(el.get("ry", 0) or 0),
                )
            )
        elif tag == "line":
            out.append(
                f"M{fmt(float(el.get('x1', 0)))} {fmt(float(el.get('y1', 0)))}"
                f"L{fmt(float(el.get('x2', 0)))} {fmt(float(el.get('y2', 0)))}"
            )
        elif tag in ("polyline", "polygon"):
            pts = [float(n) for n in (el.get("points") or "").replace(",", " ").split()]
            if len(pts) >= 4:
                d = f"M{fmt(pts[0])} {fmt(pts[1])}"
                for i in range(2, len(pts) - 1, 2):
                    d += f"L{fmt(pts[i])} {fmt(pts[i + 1])}"
                if tag == "polygon":
                    d += "Z"
                out.append(d)
    return out


def main():
    icons = {}
    for svg in sorted(ICON_DIR.glob("*.svg")):
        name = svg.stem
        paths = convert(svg)
        if paths:
            icons[name] = paths
        else:
            print(f"warn: no drawable shapes in {svg.name}", file=sys.stderr)

    lines = [
        "// Generated by scripts/svg-to-swift.py from the SVGs in Resources/icons.",
        "// Do not edit by hand: rerun the script after changing Resources/icons.",
        "",
        "enum LucidePaths {",
        "    static let byName: [String: [String]] = [",
    ]
    for name, paths in icons.items():
        lines.append(f'        "{name}": [')
        for d in paths:
            lines.append(f'            "{d}",')
        lines.append("        ],")
    lines += ["    ]", "}", ""]
    OUT.write_text("\n".join(lines))
    print(f"wrote {OUT.relative_to(ROOT)} with {len(icons)} icons")


if __name__ == "__main__":
    main()
