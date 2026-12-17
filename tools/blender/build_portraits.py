#!/usr/bin/env blender
"""Render original boss bust portraits with transparent backgrounds.

blender -b --python-exit-code 2 -t 4 -P tools/blender/build_portraits.py -- \
  --output assets/actors/portraits
"""
from __future__ import annotations

import argparse
from pathlib import Path
import subprocess
import sys
import tempfile

import bpy

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
from build_bosses import MAIN, CREATURES, Forge, Humanoid, bake, look, shade, sculpt_palette

# Lens target / camera position / orthographic frame width / rim and key RGB.
VIEWS = {
    'vulkan': ((0, .01, 4.17), (6, -17, 6.01), 3.60, (1., .35, .18), (1., .83, .65)),
    'mortis': ((.06, .02, 4.25), (-6, -17, 6.18), 3.52, (.24, .91, .78), (.86, .99, 1.)),
    'gromm': ((0, .04, 4.14), (5.4, -16, 5.84), 3.54, (1., .51, .16), (1., .88, .72)),
    'zevron': ((.09, .01, 4.19), (-5.7, -17, 5.85), 3.45, (.48, .65, 1.), (.84, .89, 1.)),
    'drakar': ((.02, -1.84, 3.45), (6.6, -16, 6.28), 3.78, (1., .37, .20), (1., .85, .70)),
    'glups': ((0, -.07, 2.26), (3.9, -15, 5.25), 4.20, (.53, 1., .60), (.92, 1., .83)),
}


def render(key: str, path: Path, samples: int, size: int):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    target, position, scale, rim, key_light = VIEWS[key]
    scene = bpy.context.scene
    forge = Forge(sculpt_palette())
    actor = CREATURES[key][0]() if key in CREATURES else Humanoid(key)
    rig = actor.build(key.title())
    MAIN[key](forge, actor, False)
    forge.mesh(key.title() + ' / portrait skin', rig)
    rig.animation_data.action = bake(actor, ['idle'])[0]
    scene.frame_set(15)
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.render.threads_mode = 'FIXED'
    scene.render.threads = 3
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'AgX'

    world = bpy.data.worlds.new('Portrait studio / ambient fill')
    world.use_nodes = True
    scene.world = world
    bg = world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value = (.09, .112, .16, 1)
    bg.inputs['Strength'].default_value = .58
    z = target[2]
    shade('Portrait broad key', (3.35, -5.2, z + 4.1), target, 1550, 4.8, key_light)
    shade('Neutral fill', (-4.6, -4.2, z + 1.45), target, 880, 4.2, (.61, .74, 1.))
    shade('Rim opposite key', (-4.95, 3.4, z + 1.85), target, 2300, 3.9, rim)
    shade('Soft back', (3.8, 3.65, z + 1.50), target, 1400, 4.1, (.74, .87, 1.))
    camera = bpy.data.cameras.new('Portrait lens')
    camera.type = 'ORTHO'
    camera.ortho_scale = scale
    lens = bpy.data.objects.new('Portrait lens', camera)
    scene.collection.objects.link(lens)
    scene.camera = lens
    lens.location = position
    look(lens, target)
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def cli():
    tail = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--actors', default=','.join(VIEWS))
    parser.add_argument('--output', type=Path, default=HERE.parent.parent / 'assets/actors/portraits')
    parser.add_argument('--samples', type=int, default=32)
    parser.add_argument('--size', type=int, default=320)
    args = parser.parse_args(tail)
    for key in args.actors.split(','):
        if key not in VIEWS:
            parser.error('unknown actor ' + key)
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='boss-portraits-') as d:
        for key in args.actors.split(','):
            source = Path(d) / (key + '.png')
            render(key, source, args.samples, args.size)
            output = args.output / (key + '.webp')
            subprocess.run(['convert', str(source), '-strip', '-define', 'webp:method=6',
                            '-define', 'webp:alpha-quality=100', '-quality', '91', str(output)],
                           check=True)
            print('FORGE-PORTRAIT', key, output.stat().st_size, flush=True)


if __name__ == '__main__':
    cli()
