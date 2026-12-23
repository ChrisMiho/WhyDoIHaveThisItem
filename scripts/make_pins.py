#!/usr/bin/env python3
"""Draws the map pin art into media/: white shapes on transparent, which the game tints.

    python scripts/make_pins.py

Writes pin-body.tga, pin-edge.tga and pin-badge.tga: 64 by 64, 32 bits with alpha,
uncompressed, rows from the top. Standard library only.
"""
import math
import os
import struct

SIZE = 64
SAMPLES = 4  # per pixel in each direction, for smooth edges

LEFT, TOP, RIGHT, BOTTOM, RADIUS = 10, 6, 54, 46, 9
TIP = (32, 60)
POINT_HALF = 10  # half the width of the point where it leaves the square
RING = 3
BADGE_RADIUS = 20


def arc(cx, cy, start, end, steps=12):
    for i in range(steps + 1):
        angle = math.radians(start + (end - start) * i / steps)
        yield (cx + RADIUS * math.cos(angle), cy + RADIUS * math.sin(angle))


def pin_outline():
    """The rounded square with its point, as one polygon, clockwise on screen (y down)."""
    middle = (LEFT + RIGHT) / 2
    points = []
    points += arc(RIGHT - RADIUS, TOP + RADIUS, -90, 0)
    points += arc(RIGHT - RADIUS, BOTTOM - RADIUS, 0, 90)
    points += [(middle + POINT_HALF, BOTTOM), TIP, (middle - POINT_HALF, BOTTOM)]
    points += arc(LEFT + RADIUS, BOTTOM - RADIUS, 90, 180)
    points += arc(LEFT + RADIUS, TOP + RADIUS, 180, 270)
    return points


OUTLINE = pin_outline()
EDGES = list(zip(OUTLINE, OUTLINE[1:] + OUTLINE[:1]))


def inside_pin(x, y):
    inside = False
    for (ax, ay), (bx, by) in EDGES:
        if (ay > y) != (by > y) and x < ax + (y - ay) * (bx - ax) / (by - ay):
            inside = not inside
    return inside


def to_outline(x, y):
    best = float("inf")
    for (ax, ay), (bx, by) in EDGES:
        dx, dy = bx - ax, by - ay
        length = dx * dx + dy * dy
        t = 0 if length == 0 else max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / length))
        best = min(best, math.hypot(x - ax - t * dx, y - ay - t * dy))
    return best


def in_ring(x, y):
    return inside_pin(x, y) and to_outline(x, y) <= RING


def in_badge(x, y):
    return math.hypot(x - SIZE / 2, y - SIZE / 2) <= BADGE_RADIUS


def write_tga(path, covered):
    # type 2 (uncompressed true color); descriptor 0x28: 8 alpha bits, first row at the top
    data = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28))
    for py in range(SIZE):
        for px in range(SIZE):
            hits = sum(
                covered(px + (i + 0.5) / SAMPLES, py + (j + 0.5) / SAMPLES)
                for i in range(SAMPLES)
                for j in range(SAMPLES)
            )
            # white everywhere, so smoothing in game never pulls in a dark fringe
            data += bytes((255, 255, 255, round(255 * hits / SAMPLES**2)))
    with open(path, "wb") as out:
        out.write(data)
    print("wrote", path)


def main():
    media = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "media")
    for name, covered in (("pin-body", inside_pin), ("pin-edge", in_ring), ("pin-badge", in_badge)):
        write_tga(os.path.normpath(os.path.join(media, name + ".tga")), covered)


if __name__ == "__main__":
    main()
