"""Read-only decode and motion checks for the exported aquarium GIFs."""
from pathlib import Path
import json
from PIL import Image, ImageChops

root = Path(__file__).resolve().parent.parent / 'output/concepts/aquarium-night/rank-5-v8'
master = Image.open(root / 'rank-5-aquarium-v8.gif')
assert master.n_frames == 800 and master.info.get('loop') == 0
regions = {
    'steam': (126, 914, 153, 949),
    'bottle': (164, 950, 185, 965),
    'hair': (88, 902, 96, 916),
    'flippers': (235, 1024, 322, 1071),
    'penguinTorso': (271, 1047, 287, 1071),
    'penguinHead': (258, 1008, 284, 1038),
    'mainTank': (0, 140, 576, 520),
    'jellies': (415, 584, 576, 656),
}
fixed_points = {'keeperHead': (64, 895), 'keeperTorso': (52, 957), 'keeperKnees': (86, 1037)}
first = master.convert('RGB').copy()
changed = dict.fromkeys(regions, 0)
colors = {key: set() for key in fixed_points}
duration = 0
for index in range(master.n_frames):
    master.seek(index)
    frame = master.convert('RGB')
    duration += master.info.get('duration', 0)
    for key, point in fixed_points.items():
        colors[key].add(frame.getpixel(point))
    for key, box in regions.items():
        if ImageChops.difference(first.crop(box), frame.crop(box)).getbbox():
            changed[key] += 1
assert duration == 40000
assert all(count > 600 for count in changed.values()), changed
assert all(len(values) == 1 for values in colors.values()), {key: len(values) for key, values in colors.items()}

detail = Image.open(root / 'rank-5-desk-penguin-detail-v8.gif')
detail_duration = 0
for index in range(detail.n_frames):
    detail.seek(index)
    detail.load()
    detail_duration += detail.info.get('duration', 0)
assert detail.n_frames == 800 and detail_duration == 40000 and detail.info.get('loop') == 0

report = {
    'decodedMasterFrames': master.n_frames,
    'decodedDetailFrames': detail.n_frames,
    'durationMs': duration,
    'loop': 0,
    'framesWithMotionByRegion': changed,
    'distinctColorsAtFixedKeeperInteriorPoints': {key: len(values) for key, values in colors.items()},
    'penguinFootAnchor': [278, 1090],
    'footMotionMethod': 'Body deformation reaches zero at the floor line; flipper roots follow the moving torso.',
    'deskShadowMethod': 'Original cabinet retained; only soft contact attenuation added to adjacent floor.',
}
(root / 'decoded-gif-verification.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(report, ensure_ascii=False))
