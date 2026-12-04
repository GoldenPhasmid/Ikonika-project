"""Preserve authored eye closures independently of the selected eye style.

The compact player deliberately overrides whole eye-layer visibility. Share the
Closed artwork through gated groups inside each style so existing portable
players retain a clip's closure timing too. Normal export sampling still uses
the original eye artwork; restore_eye_styles removes these generated groups.
"""
import argparse
import copy
import hashlib
import json
import math
from pathlib import Path
import zipfile

import numpy as np

PREFIX = 'shared-closed-eyes/'
ORIGINAL_OPACITY = 'originalEyeOpacity'


def constant(value):
    return {'a': 0, 'k': value}


def restore_eye_styles(character):
    definitions = character['properties']
    for layer in character['layers']:
        if not layer['nm'].startswith('Eyes '):
            continue
        layer['shapes'] = [group for group in layer['shapes']
                           if not group['nm'].startswith(PREFIX)]
        for group in layer['shapes']:
            for item in group['it']:
                if item['ty'] not in ('fl', 'st'):
                    continue
                definition = definitions.get(item['o'].get('$property', ''), {})
                if ORIGINAL_OPACITY in definition:
                    item['o'] = copy.deepcopy(definition[ORIGINAL_OPACITY])


def value(character, clip, prop, frame):
    identifier = prop.get('$property')
    if not identifier:
        if prop.get('a'):
            raise ValueError('Expected compact property, not a Lottie track')
        return prop['k']
    definition = character['properties'][identifier]
    base = definition['base']
    binding = clip.get('properties', {}).get(identifier) if clip else None
    if not binding:
        return base
    controls = np.asarray(clip['tracks'][binding][frame], dtype=float)
    basis = definition.get('basis')
    if not basis:
        return controls
    return np.asarray(base, dtype=float) + controls @ np.asarray(basis[:len(controls)], dtype=float)


def scalar(character, clip, prop, frame):
    return float(np.asarray(value(character, clip, prop, frame)).flat[0])


def matrix(character, clip, transform, frame):
    position = np.asarray(value(character, clip, transform['p'], frame), dtype=float)
    anchor = np.asarray(value(character, clip, transform['a'], frame), dtype=float)
    scale = np.asarray(value(character, clip, transform['s'], frame), dtype=float) / 100
    angle = math.radians(scalar(character, clip, transform['r'], frame))
    rotation = np.array([[math.cos(angle), -math.sin(angle)], [math.sin(angle), math.cos(angle)]])
    skew = math.radians(scalar(character, clip, transform.get('sk', constant(0)), frame))
    axis = math.radians(scalar(character, clip, transform.get('sa', constant(0)), frame))
    axes = np.array([[math.cos(axis), -math.sin(axis)], [math.sin(axis), math.cos(axis)]])
    linear = rotation @ axes @ np.array([[1, math.tan(-skew)], [0, 1]]) @ axes.T @ np.diag(scale)
    result = np.eye(3)
    result[:2, :2] = linear
    result[:2, 2] = position - linear @ anchor
    return result


def decompose(transform):
    linear = transform[:2, :2]
    horizontal = float(np.linalg.norm(linear[:, 0]))
    angle = math.atan2(linear[1, 0], linear[0, 0])
    rotation = np.array([[math.cos(angle), -math.sin(angle)], [math.sin(angle), math.cos(angle)]])
    local = rotation.T @ linear
    vertical = float(local[1, 1])
    if min(abs(horizontal), abs(vertical)) < 1e-9:
        raise ValueError('Singular eye transform')
    return {
        'p': transform[:2, 2].tolist(),
        'a': [0, 0],
        's': [horizontal * 100, vertical * 100],
        'r': [math.degrees(angle)],
        'sk': [-math.degrees(math.atan(local[0, 1] / vertical))],
        'sa': [0],
    }


def bind(character, clip, identifier, base, values, metadata=None):
    definition = {'base': base}
    if metadata:
        definition.update(metadata)
    character['properties'][identifier] = definition
    rows = np.round(np.asarray(values, dtype=float), 10).tolist()
    if all(row == base for row in rows):
        clip.setdefault('properties', {}).pop(identifier, None)
    else:
        digest = hashlib.sha256(json.dumps(rows, separators=(',', ':')).encode()).hexdigest()[:16]
        clip['tracks'][digest] = rows
        clip.setdefault('properties', {})[identifier] = digest
    return {'$property': identifier}


def share_closed_eyes(character, clips):
    restore_eye_styles(character)
    layers = character['layers']
    closed = [layer for layer in layers if layer['nm'].split(' | ')[0] == 'Eyes Closed']
    if not closed:
        return
    if len(closed) != 1:
        raise ValueError('Expected one shared Closed eye layer')
    closed = closed[0]
    active_clips = [clip for clip in clips.values() if 'reference' not in clip]
    closure = {}
    for clip in active_clips:
        flags = clip['visibility'].get('Eyes Closed', [False] * clip['frames'])
        if len(flags) != clip['frames']:
            raise ValueError('Invalid Closed-eye timing')
        closure[id(clip)] = flags
        # Old generated bindings can be rebuilt deterministically from the
        # preserved original style opacities and the authored Closed channel.
        for identifier in list(clip.get('properties', {})):
            if identifier.startswith(PREFIX):
                del clip['properties'][identifier]

    closed_groups = copy.deepcopy(closed['shapes'])
    for group_index, group in enumerate(closed_groups):
        for item_index, item in enumerate(group['it']):
            if item['ty'] != 'sh' or '$property' in item['ks']:
                continue
            if item['ks'].get('a'):
                raise ValueError('Expected compact Closed-eye geometry')
            identifier = f'{PREFIX}geometry/{group_index}/{item_index}'
            character['properties'][identifier] = {'base': item['ks']['k']}
            item['ks'] = {'$property': identifier}

    for layer_index, layer in enumerate(layers):
        owner = layer['nm'].split(' | ')[0]
        if not owner.startswith('Eyes ') or owner == 'Eyes Closed':
            continue
        for group_index, group in enumerate(layer['shapes']):
            for item_index, item in enumerate(group['it']):
                if item['ty'] not in ('fl', 'st'):
                    continue
                original = copy.deepcopy(item['o'])
                base = [scalar(character, None, original, 0)]
                identifier = f'{PREFIX}{layer_index}/style/{group_index}/{item_index}'
                for clip in active_clips:
                    flags = closure[id(clip)]
                    values = [[0 if flags[f] else scalar(character, clip, original, f)]
                              for f in range(clip['frames'])]
                    bind(character, clip, identifier, base, values, {ORIGINAL_OPACITY: original})
                item['o'] = {'$property': identifier}

        # A one-eye peek comprises an open eye and an already-closed half.
        # Both halves are gated above; draw the full closure just once.
        if owner == 'Eyes One-eye peek' and layer['nm'].endswith(' | Closed'):
            continue
        relative = {}
        for clip in active_clips:
            flags = closure[id(clip)]
            if not any(flags):
                continue
            relative[id(clip)] = [np.linalg.inv(matrix(character, clip, layer['ks'], f))
                                  @ matrix(character, clip, closed['ks'], f)
                                  for f in range(clip['frames'])]
            # Preset selection and Closed artwork must use the same depth so
            # paw/face occlusion is unchanged while the eyelids are shut.
            for f, shut in enumerate(flags):
                if shut:
                    clip['depths'][owner][f] = clip['depths']['Eyes Closed'][f]

        for group_index, original_group in enumerate(closed_groups):
            group = copy.deepcopy(original_group)
            group['nm'] = f'{PREFIX}{layer_index}/closed/{group_index}'
            original_transform = next(item for item in original_group['it'] if item['ty'] == 'tr')
            transform = next(item for item in group['it'] if item['ty'] == 'tr')
            baseline = decompose(np.linalg.inv(matrix(character, None, layer['ks'], 0))
                                 @ matrix(character, None, closed['ks'], 0)
                                 @ matrix(character, None, original_transform, 0))
            prefix = f'{PREFIX}{layer_index}/group/{group_index}/'
            for clip in active_clips:
                flags = closure[id(clip)]
                states = [decompose(relative[id(clip)][f] @ matrix(character, clip, original_transform, f))
                          for f in range(clip['frames'])] if any(flags) else [baseline] * clip['frames']
                for component in ('p', 's', 'r', 'sk'):
                    transform[component] = bind(character, clip, prefix + component, baseline[component],
                                                [state[component] for state in states])
                opacity = [[scalar(character, clip, original_transform.get('o', constant(100)), f)
                            if shut else 0] for f, shut in enumerate(flags)]
                transform['o'] = bind(character, clip, prefix + 'opacity', [0], opacity)
            transform['a'] = constant([0, 0])
            transform['sa'] = constant(0)
            layer['shapes'].append(group)


def update_bundle(shared, bundle):
    shared = Path(shared)
    character_path = shared / 'character.json'
    character = json.loads(character_path.read_text(encoding='utf-8'))
    paths = [path for path in sorted(shared.glob('*.json')) if path.name != 'character.json']
    clips = {path.stem: json.loads(path.read_text(encoding='utf-8')) for path in paths}
    share_closed_eyes(character, clips)
    character_path.write_text(json.dumps(character, separators=(',', ':')), encoding='utf-8')
    for path in paths:
        path.write_text(json.dumps(clips[path.stem], separators=(',', ':')), encoding='utf-8')
    with zipfile.ZipFile(bundle, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as output:
        for path in sorted(shared.glob('*.json')):
            output.writestr(zipfile.ZipInfo(path.name, (1980, 1, 1, 0, 0, 0)), path.read_bytes(), zipfile.ZIP_DEFLATED, 9)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--shared', type=Path, required=True)
    parser.add_argument('--bundle', type=Path, required=True)
    arguments = parser.parse_args()
    update_bundle(arguments.shared, arguments.bundle)
