#!/usr/bin/env python3
"""Draw the Bob Recap app icon as an opaque PNG, with nothing but the standard library.

A record dot inside a ring above five sound bars, on a diagonal gradient. Three
variants for the asset catalogue: `light` (the default icon), `dark` and
`tinted` (a grey ramp the system recolours). The output is deterministic: the
same arguments always give the same bytes, so the icon can be redrawn any time
and a diff means the drawing changed.

The PNG is written as colour type 2 (RGB, no alpha): App Store Connect refuses
an icon that carries an alpha channel.

    python3 scripts/make-app-icon.py --variant dark --size 1024 --out AppIcon-Dark.png
"""

import argparse
import math
import struct
import sys
import zlib

PALETTES = {
    # background top-left, background bottom-right, ring, dot, bars
    'light': ((0x2B, 0x2F, 0x8F), (0x8A, 0x4B, 0xE8), (255, 255, 255), (0xFF, 0x5C, 0x4D), (255, 255, 255)),
    'dark': ((0x0B, 0x0C, 0x24), (0x2C, 0x18, 0x5E), (0xE9, 0xE7, 0xFF), (0xFF, 0x6B, 0x5C), (0xE9, 0xE7, 0xFF)),
    'tinted': ((0x18, 0x18, 0x18), (0x58, 0x58, 0x58), (255, 255, 255), (255, 255, 255), (230, 230, 230)),
}

RING_CENTER = (0.5, 0.40)
RING_RADIUS = 0.205
RING_STROKE = 0.024
DOT_RADIUS = 0.082
BAR_WIDTH = 0.050
BAR_STEP = 0.095
BAR_CENTER_Y = 0.755
BAR_HALF_HEIGHTS = (0.030, 0.062, 0.094, 0.062, 0.030)


def capsule_distance(px, py, cx, cy, half_height, radius):
    """Signed distance to a vertical capsule centred on (cx, cy)."""
    dy = max(abs(py - cy) - half_height, 0.0)
    return math.hypot(px - cx, dy) - radius


def coverage(distance, size):
    """Anti-aliased coverage from a signed distance in unit coordinates."""
    return min(1.0, max(0.0, 0.5 - distance * size))


def mix(base, colour, amount):
    return tuple(b + (c - b) * amount for b, c in zip(base, colour))


def pixel(x, y, size, palette):
    top, bottom, ring, dot, bars = palette
    px, py = (x + 0.5) / size, (y + 0.5) / size
    t = (px + py) / 2.0
    colour = tuple(a + (b - a) * t for a, b in zip(top, bottom))

    ring_distance = abs(math.hypot(px - RING_CENTER[0], py - RING_CENTER[1]) - RING_RADIUS) - RING_STROKE / 2
    colour = mix(colour, ring, coverage(ring_distance, size))

    dot_distance = math.hypot(px - RING_CENTER[0], py - RING_CENTER[1]) - DOT_RADIUS
    colour = mix(colour, dot, coverage(dot_distance, size))

    for index, half_height in enumerate(BAR_HALF_HEIGHTS):
        cx = 0.5 + (index - 2) * BAR_STEP
        distance = capsule_distance(px, py, cx, BAR_CENTER_Y, half_height, BAR_WIDTH / 2)
        colour = mix(colour, bars, coverage(distance, size))

    return bytes(min(255, max(0, int(round(channel)))) for channel in colour)


def chunk(kind: bytes, data: bytes) -> bytes:
    body = kind + data
    return struct.pack('>I', len(data)) + body + struct.pack('>I', zlib.crc32(body) & 0xFFFFFFFF)


def render(variant: str, size: int) -> bytes:
    palette = PALETTES[variant]
    rows = bytearray()
    for y in range(size):
        rows.append(0)  # filter type: none
        for x in range(size):
            rows += pixel(x, y, size, palette)
    header = struct.pack('>IIBBBBB', size, size, 8, 2, 0, 0, 0)
    return (
        b'\x89PNG\r\n\x1a\n'
        + chunk(b'IHDR', header)
        + chunk(b'IDAT', zlib.compress(bytes(rows), 9))
        + chunk(b'IEND', b'')
    )


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--variant', choices=sorted(PALETTES), default='light')
    parser.add_argument('--size', type=int, default=1024)
    parser.add_argument('--out', required=True)
    args = parser.parse_args(argv)
    if args.size < 16:
        print('make-app-icon: --size must be at least 16', file=sys.stderr)
        return 2
    with open(args.out, 'wb') as handle:
        handle.write(render(args.variant, args.size))
    return 0


if __name__ == '__main__':
    sys.exit(main())
