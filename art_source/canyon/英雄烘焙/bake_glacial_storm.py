"""Bake Anivia's PC particle textures for the fixed restaurant camera. Requires Pillow, NumPy and requests."""
from io import BytesIO
from pathlib import Path

import requests
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
SOURCE = 'https://raw.communitydragon.org/16.23/game/assets/characters/anivia/skins/base/particles/anivia_base_r_'
SIDE = 256
COUNT = 32


def texture(name):
    response = requests.get(SOURCE + name + '.png', timeout=20)
    response.raise_for_status()
    return Image.open(BytesIO(response.content)).convert('RGBA')


def sample_alpha(texture_data, u, v):
    rows, cols = texture_data.shape
    return texture_data[(np.clip(v, 0, .99999) * rows).astype(int), ((u % 1) * cols).astype(int)]


def main():
    ground = texture('ground_nocrack_v02').resize((224, 133), Image.Resampling.LANCZOS)
    storm = np.asarray(texture('storm_mult'))[:, :, 3] / 255.
    drift = np.asarray(texture('snowdrift'))[:, :, 3] / 255.
    flakes = texture('snow_white')
    sheet = Image.new('RGBA', (SIDE * 8, SIDE * 4))
    y, x = np.mgrid[:SIDE, :SIDE]
    dx = (x - 128) / 115
    rng = np.random.default_rng(34)
    snow = [(rng.random(), rng.uniform(.24, .94), rng.integers(6, 13), rng.integers(4)) for _ in range(26)]
    for index in range(COUNT):
        t = index / COUNT
        frame = Image.new('RGBA', (SIDE, SIDE))
        frame.alpha_composite(ground, (16, 85))
        # The flat storm strip wraps around the storm axis. A second, raised band
        # carries wind over the back edge. Feather both vertical ends of the strip.
        for height, radius_scale, layer, color, turns in [(7, .98, storm, (103, 183, 245), 2), (19, .86, drift, (194, 235, 255), 4)]:
            raised_y = (y - 151 + height) / 66
            distance = np.hypot(dx, raised_y)
            heading = np.arctan2(raised_y, dx) / (2 * np.pi)
            v = (radius_scale - distance) / .44
            envelope = np.sin(np.pi * np.clip(v, 0, 1)) ** .8
            mask = sample_alpha(layer, turns * heading - t + .15 * v, v) * envelope
            wind = Image.new('RGBA', (SIDE, SIDE), color)
            wind.putalpha(Image.fromarray(np.uint8(np.clip(mask * 246, 0, 255))))
            frame.alpha_composite(wind)
        for phase, orbit, length, tile in snow:
            spin = (phase + t) * 2 * np.pi
            lift = (1 - np.cos(spin * 2 + orbit * 8)) * 11
            center = (128 + 109 * orbit * np.cos(spin), 149 + 64 * orbit * np.sin(spin) - lift)
            sx, sy = (tile % 2) * 64, (tile // 2) * 64
            flake = flakes.crop((sx, sy, sx + 64, sy + 64)).resize((length, length), Image.Resampling.LANCZOS)
            frame.alpha_composite(flake, (round(center[0] - length / 2), round(center[1] - length / 2)))
        sheet.paste(frame, ((index % 8) * SIDE, (index // 8) * SIDE))
    sheet.save(ROOT / 'assets/abilities/glacial-storm.webp', lossless=True, method=6)


if __name__ == '__main__':
    main()
