import copy
import json
from pathlib import Path
import sys
import unittest

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from shared_eye_closures import PREFIX, constant, matrix, restore_eye_styles, scalar, share_closed_eyes


def transform(position, angle=0, scale=(100, 100)):
    return {'p': constant(position), 'a': constant([2, -3]), 's': constant(list(scale)),
            'r': constant(angle), 'o': constant(100), 'sk': constant(0), 'sa': constant(0)}


def fixture():
    shape = {'v': [[0, 0], [4, 0], [2, 1]], 'i': [[0, 0]] * 3, 'o': [[0, 0]] * 3, 'c': True}
    group = {'ty': 'gr', 'nm': 'eye', 'it': [
        {'ty': 'sh', 'nm': 'arch', 'ks': constant(shape)},
        {'ty': 'fl', 'nm': 'fill', 'r': 1, 'c': constant([0, 0, 0, 1]), 'o': constant(100)},
        {'ty': 'tr', 'nm': 'transform', **transform([0, 0])}]}
    names = ['Eyes Normal | art', 'Eyes Happy Night | art', 'Eyes Closed | art',
             'Eyes One-eye peek | Open', 'Eyes One-eye peek | Closed']
    layers = [{'nm': name, 'ks': transform([i * 3, i * 2], i * 9, (100 + i, 100 - i)),
               'shapes': [copy.deepcopy(group)]} for i, name in enumerate(names)]
    character = {'layers': layers, 'properties': {'original-opacity': {'base': [100]}}}
    layers[0]['shapes'][0]['it'][1]['o'] = {'$property': 'original-opacity'}
    owners = {name.split(' | ')[0] for name in names}
    clip = {'frames': 3, 'visibility': {name: [False] * 3 for name in owners},
            'depths': {name: [0, 0, 0] for name in owners},
            'tracks': {'alpha': [[75], [50], [100]]}, 'properties': {'original-opacity': 'alpha'}}
    clip['visibility']['Eyes Normal'] = [True, False, True]
    clip['visibility']['Eyes Closed'] = [False, True, False]
    clip['depths']['Eyes Closed'] = [7, 9, 11]
    return character, {'clip': clip}


class SharedEyeClosuresTests(unittest.TestCase):
    def test_preserves_style_alpha_and_uses_common_closure(self):
        character, clips = fixture()
        share_closed_eyes(character, clips)
        clip = clips['clip']
        for layer in character['layers']:
            owner = layer['nm'].split(' | ')[0]
            if owner == 'Eyes Closed':
                continue
            opacity = layer['shapes'][0]['it'][1]['o']
            self.assertEqual(scalar(character, clip, opacity, 1), 0)
            self.assertEqual(scalar(character, clip, opacity, 0), 75 if owner == 'Eyes Normal' else 100)
            self.assertEqual(clip['depths'][owner][1], 9)
            overlays = [g for g in layer['shapes'] if g['nm'].startswith(PREFIX)]
            if layer['nm'].endswith(' | Closed'):
                self.assertFalse(overlays)
            else:
                self.assertEqual(len(overlays), 1)
                group_transform = next(t for t in overlays[0]['it'] if t['ty'] == 'tr')
                self.assertEqual([scalar(character, clip, group_transform['o'], f) for f in range(3)], [0, 100, 0])

    def test_closure_geometry_follows_each_style_transform(self):
        character, clips = fixture()
        original = copy.deepcopy(character)
        share_closed_eyes(character, clips)
        clip = clips['clip']
        expected = matrix(original, clip, original['layers'][2]['ks'], 1) @ matrix(original, clip, original['layers'][2]['shapes'][0]['it'][-1], 1)
        for layer in character['layers']:
            for group in layer['shapes']:
                if not group['nm'].startswith(PREFIX):
                    continue
                actual = matrix(character, clip, layer['ks'], 1) @ matrix(character, clip, group['it'][-1], 1)
                np.testing.assert_allclose(actual, expected, atol=1e-9, rtol=0)

    def test_idempotent_and_original_artwork_can_be_restored(self):
        character, clips = fixture()
        original = copy.deepcopy(character['layers'])
        share_closed_eyes(character, clips)
        first = json.dumps([character, clips], sort_keys=True)
        share_closed_eyes(character, clips)
        self.assertEqual(json.dumps([character, clips], sort_keys=True), first)
        restore_eye_styles(character)
        self.assertEqual(character['layers'], original)

    def test_clip_without_closed_frames_keeps_its_style(self):
        character, clips = fixture()
        clips['clip']['visibility']['Eyes Closed'] = [False] * 3
        share_closed_eyes(character, clips)
        opacity = character['layers'][0]['shapes'][0]['it'][1]['o']
        self.assertEqual([scalar(character, clips['clip'], opacity, f) for f in range(3)], [75, 50, 100])


if __name__ == '__main__':
    unittest.main(argv=[sys.argv[0]])
