"""Canonical AWX2 manifests. Business JSON is never signed or used as a permit."""

from hashlib import sha256
import json


MAX_BYTES = 512
MAX_ROWS = 5
MAX_OBJECTS = 8
PROFILES = {
    ('BAR', 'INORGANIC:BRASS'): 150,
    ('BAR', 'INORGANIC:BRONZE'): 150,
    ('BAR', 'INORGANIC:COPPER'): 150,
    ('BAR', 'INORGANIC:GOLD'): 150,
    ('BAR', 'INORGANIC:IRON'): 150,
    ('BAR', 'INORGANIC:LEAD'): 150,
    ('BAR', 'INORGANIC:NICKEL'): 150,
    ('BAR', 'INORGANIC:PLATINUM'): 150,
    ('BAR', 'INORGANIC:SILVER'): 150,
    ('BAR', 'INORGANIC:STEEL'): 150,
    ('BAR', 'INORGANIC:TIN'): 150,
    ('BAR', 'INORGANIC:ZINC'): 150,
    ('BOULDER', 'INORGANIC:BASALT'): 1,
    ('BOULDER', 'INORGANIC:GALENA'): 1,
    ('BOULDER', 'INORGANIC:GRANITE'): 1,
    ('BOULDER', 'INORGANIC:HEMATITE'): 1,
    ('BOULDER', 'INORGANIC:LIMESTONE'): 1,
    ('BOULDER', 'INORGANIC:LIMONITE'): 1,
    ('BOULDER', 'INORGANIC:MAGNETITE'): 1,
    ('BOULDER', 'INORGANIC:MALACHITE'): 1,
    ('BOULDER', 'INORGANIC:MARBLE'): 1,
    ('BOULDER', 'INORGANIC:SLATE'): 1,
    ('ROUGH', 'INORGANIC:EMERALD'): 1,
    ('ROUGH', 'INORGANIC:RUBY'): 1,
    ('ROUGH', 'INORGANIC:SAPPHIRE'): 1,
    ('WOOD', 'PLANT:BIRCH:WOOD'): 1,
    ('WOOD', 'PLANT:MAPLE:WOOD'): 1,
    ('WOOD', 'PLANT:OAK:WOOD'): 1,
    ('WOOD', 'PLANT:PINE:WOOD'): 1,
    ('WOOD', 'PLANT:WILLOW:WOOD'): 1,
}


class Refusal(ValueError):
    """Stable error code without private data."""


def check(condition, reason):
    if not condition:
        raise Refusal(reason)


def _distinct(pairs):
    obj = {}
    for key, value in pairs:
        check(key not in obj, 'invalid_manifest')
        obj[key] = value
    return obj


def canonical(text):
    """Convert a bounded business JSON document to the body used by AWX2."""
    check(isinstance(text, str) and len(text) <= 4096 and text.isascii(), 'invalid_manifest')
    try:
        data = json.loads(text, object_pairs_hook=_distinct)
    except (ValueError, RecursionError):
        raise Refusal('invalid_manifest') from None
    check(isinstance(data, dict) and set(data) == {'lines'}, 'invalid_manifest')
    lines = data['lines']
    check(isinstance(lines, list) and 1 <= len(lines) <= MAX_ROWS, 'invalid_quantity')
    totals = {}
    total = 0
    for line in lines:
        required = {'type', 'material', 'objects'}
        check(isinstance(line, dict) and required <= line.keys(), 'invalid_manifest')
        profile = (line['type'], line['material'])
        check(all(isinstance(v, str) for v in profile) and profile in PROFILES, 'invalid_manifest')
        spec = {'unitsPerObject': 1, 'dimensionPerObject': PROFILES[profile], 'quality': 0, 'wear': 0}
        check(line.keys() <= required | spec.keys(), 'invalid_manifest')
        for key, value in spec.items():
            check(key not in line or type(line[key]) is int and line[key] == value,
                  'invalid_manifest')
        qty = line['objects']
        check(type(qty) is int and 1 <= qty <= MAX_OBJECTS - total, 'invalid_quantity')
        total += qty
        totals[profile] = totals.get(profile, 0) + qty
    body = '2;' + ';'.join(f'{item}/{mat}/{qty}/1/{PROFILES[item, mat]}/0/0'
                          for (item, mat), qty in sorted(totals.items()))
    check(len(body) <= MAX_BYTES, 'invalid_manifest')
    return body


def digest(body):
    """Reject any noncanonical body before hashing its original ASCII bytes."""
    check(isinstance(body, str) and body and len(body) <= MAX_BYTES and body.isascii(),
          'invalid_manifest')
    version, *lines = body.split(';')
    check(version == '2' and 1 <= len(lines) <= MAX_ROWS, 'invalid_manifest')
    previous = None
    count = 0
    for line in lines:
        fields = line.split('/')
        check(len(fields) == 7, 'invalid_manifest')
        item, material, objects, units, dimension, quality, wear = fields
        profile = (item, material)
        check(profile in PROFILES and (previous is None or previous < profile),
              'invalid_manifest')
        check(len(objects) == 1 and objects.isdigit() and 1 <= int(objects) <= MAX_OBJECTS,
              'invalid_manifest')
        check((units, dimension, quality, wear) == ('1', str(PROFILES[profile]), '0', '0'),
              'invalid_manifest')
        count += int(objects)
        check(count <= MAX_OBJECTS, 'invalid_manifest')
        previous = profile
    return sha256(body.encode('ascii')).hexdigest()
