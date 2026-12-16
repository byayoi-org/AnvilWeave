"""Offline AWX2 relay conformance tests. No game or network required."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from dataclasses import replace
import json
from pathlib import Path
import secrets
import sys
from tempfile import TemporaryDirectory
from threading import Barrier
import unittest
from unittest.mock import patch

from adapter import poll, setup
from hashlib import sha256
from cargo import PROFILES, canonical, digest
from issuer import Authority, Refusal, parse, transaction, verify


WORK = None
MIX = '2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0'
IRON = '2;BAR/INORGANIC:IRON/3/1/150/0/0'
FULL = MIX + ';BOULDER/INORGANIC:GRANITE/1/1/1/0/0;ROUGH/INORGANIC:RUBY/1/1/1/0/0;WOOD/PLANT:OAK:WOOD/1/1/1/0/0'


class Vectors(unittest.TestCase):
    def test_catalog_round_trip(self):
        self.assertEqual(len(PROFILES), 30)
        for (kind, token), dim in PROFILES.items():
            body = f'2;{kind}/{token}/1/1/{dim}/0/0'
            self.assertEqual(canonical(json.dumps({'lines': [
                {'type': kind, 'material': token, 'objects': 1}]})), body)
            self.assertEqual(digest(body), sha256(body.encode()).hexdigest())

    def test_business_json_normalization_and_bounds(self):
        iron = dict(type='BAR', material='INORGANIC:IRON', objects=3)
        copper = dict(type='BAR', material='INORGANIC:COPPER', objects=2, unitsPerObject=1,
                      dimensionPerObject=150, quality=0, wear=0)
        for lines in ([iron, copper], [copper, iron],
                      [dict(iron, objects=1), copper, dict(iron, objects=2)]):
            self.assertEqual(canonical(json.dumps({'lines': lines})), MIX)
        all_lines = [iron, dict(type='ROUGH', material='INORGANIC:RUBY', objects=1),
                     dict(type='BOULDER', material='INORGANIC:GRANITE', objects=1),
                     dict(type='WOOD', material='PLANT:OAK:WOOD', objects=1), copper]
        self.assertEqual(canonical(json.dumps({'lines': all_lines})), FULL)
        self.assertEqual(canonical(json.dumps({'lines': [iron]})), IRON)
        for bad in [0, -1, 9, 1.0, 1.5, '1', None, True, 2**64]:
            with self.assertRaisesRegex(Refusal, 'invalid_quantity'):
                canonical(json.dumps({'lines': [dict(iron, objects=bad)]}))
        for bad in [dict(copper, quality=True), dict(iron, dimensionPerObject=1),
                    dict(iron, item_id=4), dict(iron, type=[]), dict(iron, material=None),
                    dict(copper, unitsPerObject=1.0), dict(copper, wear=1)]:
            with self.assertRaisesRegex(Refusal, 'invalid_manifest'):
                canonical(json.dumps({'lines': [bad]}))
        for lines in [[], [iron, iron, iron], [dict(iron, objects=1)]*6]:
            with self.assertRaisesRegex(Refusal, 'invalid_quantity'):
                canonical(json.dumps({'lines': lines}))
        line = json.dumps(iron)
        for bad in ['{"lines":[],"lines":[' + line + ']}',
                    '{"lines":[{"objects":4,' + line[1:] + ']}',
                    '{"lines":[' + line + '],"extra":1}', ' '*4097, '[['*1200]:
            with self.assertRaisesRegex(Refusal, 'invalid_manifest'):
                canonical(bad)

    def test_public_vectors(self):
        v = json.loads(Path(__file__).with_name('cargo-vectors.json').read_bytes())
        args = v['now'], v['service'], {v['kid']: v['public_key']}
        self.assertEqual(v['body'], MIX)
        self.assertEqual(digest(MIX), v['manifest'])
        self.assertEqual(len(v['valid']), 13)
        for kind, wire in v['valid'].items():
            with self.subTest(kind=kind):
                m = parse(wire, v['now'], request=True) if kind in v['requests'] else verify(
                    wire, *args, body=MIX)
                self.assertEqual((m.version, m.kind, m.manifest), ('AWX2', kind, v['manifest']))
        for row in v['reject_as_signed']:
            with self.assertRaisesRegex(Refusal, '^' + row['error'] + '$'):
                verify(row['wire'], *args, body=MIX)
        grant = v['valid']['grant']
        with self.assertRaisesRegex(Refusal, 'manifest_required'):
            verify(grant, *args)
        for body in v['reject_bodies']:
            with self.assertRaisesRegex(Refusal, 'invalid_manifest'):
                digest(body)
        for body in v['wrong_bodies']:
            self.assertNotEqual(digest(body), v['manifest'])
            with self.assertRaisesRegex(Refusal, 'invalid_manifest'):
                verify(grant, *args, body=body)
        expected = verify(grant, *args, body=MIX)
        for row in v['mismatched_grants']:
            wrong = verify(row['wire'], *args, body=MIX)
            self.assertNotEqual(expected.route(), wrong.route())
            self.assertNotEqual(getattr(expected, row['mismatch']), getattr(wrong, row['mismatch']))
        for row in v['additional'].values():
            self.assertEqual(verify(row['wire'], *args, body=row['body']).manifest, row['manifest'])


class CargoTest(unittest.TestCase):
    def setUp(self):
        self.temp = TemporaryDirectory(dir=WORK)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name) / 'authority'
        self.now = 1800000000
        self.restart()
        self.trust = {'k1': self.srv.init('test.cargo', 'k1')}
        for name in 'abc':
            self.srv.bind(name, 'dev.' + name, name*64)
        self.params = ('shipment', '1'*64, 'forward', 'a', 'b', 'd'*64)
        self.offer = self.verify(self.srv.offer(*self.params, MIX))

    def restart(self):
        self.srv = Authority(self.root, clock=lambda: self.now)

    def verify(self, wire, body=MIX):
        return verify(wire, self.now, 'test.cargo', self.trust, body=body)

    def reject(self, code, fn, *args):
        with self.assertRaisesRegex(Refusal, '^' + code + '$'):
            fn(*args)

    def request(self, kind, *, offer=None, mid=None, session=None):
        states = {'ready': 'ready', 'debit': 'released', 'claim': 'claimed',
                  'receipt': 'complete', 'query': 'query', 'freeze': 'frozen'}
        src = offer or self.offer
        message = src.message if kind == 'ready' else secrets.token_hex(32)
        return replace(src, kind=kind, state=states[kind], message=mid or message,
                       issued=str(self.now), expires=str(self.now + 300),
                       session=session or secrets.token_hex(32), sig='-').encode()

    def send(self, name, payload, body=MIX):
        return self.verify(self.srv.request(name, 'dev.' + name, payload), body)

    def preflight(self):
        result = self.send('b', self.request('ready'))
        self.assertEqual((result.kind, result.state, result.session, result.message),
                         ('order', 'reserved', self.offer.session, self.offer.message))
        return result

    def test_three_iron_mix_and_maximum_replay(self):
        for i, body in enumerate([IRON, MIX, FULL], 2):
            with self.subTest(body=body):
                m = self.verify(self.srv.offer('shipment', str(i)*64, 'forward',
                                               'a', 'b', 'd'*64, body), body)
                self.assertEqual(self.srv.body('b', 'dev.b', m.delivery), body)
                self.assertEqual(self.srv.body('a', 'dev.a', m.delivery), body)
                for actor, kind, result in [('b', 'ready', 'order'), ('a', 'debit', 'grant'),
                                            ('b', 'claim', 'permit'), ('b', 'receipt', 'confirmed')]:
                    req = self.request(kind, offer=m)
                    res = self.send(actor, req, body)
                    self.assertEqual((res.kind, res.route()), (result, m.route()))
                    self.restart()
                    self.assertEqual(self.send(actor, req, body), res)
                self.now += 500
                self.assertEqual(self.send('b', self.request('receipt', offer=m), body).kind,
                                 'confirmed')
                self.assertEqual(self.send('a', self.request('query', offer=m), body).state,
                                 'complete')

    def test_recipient_preflight_required(self):
        self.reject('preflight_required', self.send, 'a', self.request('debit'))
        self.reject('not_released', self.send, 'b', self.request('claim'))
        self.reject('preflight_mismatch', self.send, 'b', self.request('ready', mid='0'*64))
        self.reject('wrong_endpoint', self.send, 'a', self.request('ready'))
        self.reject('wrong_endpoint', self.send, 'c', self.request('ready'))
        self.reject('wrong_endpoint', self.srv.request, 'b', 'dev.a', self.request('ready'))
        self.assertEqual(self.send('a', self.request('query')).state, 'offered')
        self.now += 5
        self.assertEqual(self.preflight().expires, self.offer.expires)
        self.assertEqual(self.send('b', self.request('query')).state, 'reserved')
        self.reject('message_conflict', self.send, 'b', self.request('ready'))

    def test_offer_expiry_and_resumption(self):
        self.now += 100
        self.assertEqual(self.verify(self.srv.offer(*self.params, MIX)), self.offer)
        self.now += 200
        self.reject('expired', self.send, 'b', self.request('ready'))
        self.reject('session_conflict', self.srv.offer, *self.params[:-1], 'f'*64, MIX)
        refreshed = self.verify(self.srv.offer(*self.params, MIX))
        self.assertEqual(self.offer.route(), refreshed.route())
        self.assertNotEqual(self.offer.message, refreshed.message)
        self.reject('preflight_mismatch', self.send, 'b', self.request('ready'))
        self.offer = refreshed
        self.preflight()
        self.now += 700  # A has saved and reloaded into a new session.
        self.assertEqual(self.send('a', self.request('debit')).kind, 'grant')

    def test_body_id_and_context_isolation(self):
        self.reject('manifest_required', self.srv.offer, *self.params, None)
        self.reject('invalid_manifest', self.srv.offer, *self.params, '2;')
        self.reject('operation_conflict', self.srv.offer, *self.params, IRON)
        self.reject('operation_conflict', self.srv.order, *self.params)
        self.reject('wrong_endpoint', self.srv.body, 'c', 'dev.c', self.offer.delivery)
        self.reject('wrong_endpoint', self.srv.body, 'b', 'dev.a', self.offer.delivery)
        for field, value in [('manifest', digest(IRON)), ('sender', 'c'), ('recipient', 'c'),
                             ('mod', 'other'), ('target', '5'*64), ('direction', 'reverse')]:
            bad = replace(self.offer, **{field: value})
            self.reject('operation_conflict', self.send, 'b', self.request('ready', offer=bad))
        self.assertEqual(self.srv.body('b', 'dev.b', self.offer.delivery), MIX)
        self.preflight()

    def test_competing_sessions_and_permit_deadline(self):
        self.preflight()
        self.send('a', self.request('debit'))
        claims = [self.request('claim') for _ in range(2)]
        barrier = Barrier(2)

        def race(wire):
            barrier.wait(5)
            try:
                return self.send('b', wire).kind
            except Refusal as e:
                return str(e)

        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(race, claims))
        self.assertCountEqual(results, ['permit', 'claim_conflict'])
        claim = claims[results.index('permit')]
        first = self.send('b', claim)
        self.assertEqual(int(first.expires)-int(first.issued), 15)
        self.now += 14
        self.restart()
        self.assertEqual(self.send('b', claim), first)
        self.now += 1
        self.reject('claim_expired', self.send, 'b', claim)
        self.reject('claim_conflict', self.send, 'b', self.request('claim'))
        self.reject('wrong_endpoint', self.srv.request, 'b', 'dev.c', claim)
        self.assertEqual(self.send('b', self.request('receipt')).kind, 'confirmed')

    def test_failure_before_commit_does_not_leak_claim(self):
        self.preflight()
        self.send('a', self.request('debit'))
        with patch('issuer.sign', side_effect=OSError('stop before commit')):
            with self.assertRaises(OSError):
                self.send('b', self.request('claim'))
        self.restart()
        self.assertEqual(self.send('a', self.request('query')).state, 'released')
        self.assertEqual(self.send('b', self.request('claim')).kind, 'permit')

    def test_batch_freeze_blocks_legacy_inflight_and_renewal(self):
        def order(n):
            return self.verify(self.srv.order('shipment', str(n)*64, 'forward',
                                              'a', 'c', 'd'*64), None)
        reserved, released, claimed = (order(i) for i in (2, 3, 4))
        for m in (released, claimed):
            self.send('a', self.request('debit', offer=m), None)
        claim = self.request('claim', offer=claimed)
        self.send('c', claim, None)
        self.send('b', self.request('freeze'))
        self.restart()
        for name, frame in [('a', self.request('debit', offer=reserved)),
                            ('a', self.request('debit', offer=released)),
                            ('c', self.request('claim', offer=released)), ('c', claim)]:
            with self.subTest(kind=frame.split('|')[1], delivery=frame.split('|')[5][:1]):
                self.reject('frozen', self.send, name, frame, None)
        self.reject('frozen', order, 2)
        for m, state in [(reserved, 'reserved'), (released, 'released'), (claimed, 'claimed')]:
            self.assertEqual(self.send('c', self.request('query', offer=m), None).state, state)
        # Permit holders may still report the result of a completed physical action.
        self.assertEqual(self.send('c', self.request('receipt', offer=claimed), None).kind, 'confirmed')
        self.assertEqual(self.send('a', self.request('freeze', offer=reserved), None).kind, 'frozen')

    def test_legacy_freeze_blocks_batch_renewal_and_ready(self):
        legacy = self.verify(self.srv.order('shipment', '2'*64, 'forward',
                                            'c', 'b', 'd'*64), None)
        self.send('c', self.request('freeze', offer=legacy), None)
        self.restart()
        self.reject('frozen', self.srv.offer, *self.params, MIX)
        self.reject('frozen', self.send, 'b', self.request('ready'))
        self.assertEqual(self.send('b', self.request('query')).state, 'offered')
        self.assertEqual(self.srv.body('b', 'dev.b', self.offer.delivery), MIX)

    def test_freeze_is_durable_after_completed_receipt(self):
        self.preflight()
        for kind, who in [('debit', 'a'), ('claim', 'b'), ('receipt', 'b'), ('freeze', 'a')]:
            self.send(who, self.request(kind))
        self.restart()
        for kind, who in [('query', 'a'), ('debit', 'a'), ('query', 'b'),
                          ('claim', 'b'), ('receipt', 'b')]:
            self.assertEqual(self.send(who, self.request(kind)).kind, 'frozen')
        self.reject('frozen', self.srv.offer, 'shipment', '2'*64, 'forward', 'a', 'c', 'd'*64, MIX)
        self.reject('frozen', self.srv.order, 'shipment', '2'*64, 'reverse', 'c', 'b', 'd'*64)
        self.assertEqual(self.verify(self.srv.offer('other', '3'*64, 'forward', 'a',
                                                   'c', 'd'*64, MIX)).kind, 'offer')
        with transaction(self.root) as db:
            d = db.execute('SELECT * FROM deliveries WHERE delivery=?',
                           (self.offer.delivery,)).fetchone()
            self.assertEqual(d['state'], 'frozen')
            self.assertEqual(d['claim_device'], 'dev.b')
            self.assertTrue(d['permit_time'])

    def test_corrupt_or_missing_body_only_allows_query_and_freeze(self):
        self.preflight()
        with transaction(self.root) as db:
            db.execute('UPDATE cargo SET body=?', (IRON,))
        self.reject('invalid_manifest', self.send, 'a', self.request('debit'))
        self.reject('invalid_manifest', self.srv.body, 'b', 'dev.b', self.offer.delivery)
        with transaction(self.root) as db:
            db.execute('DELETE FROM cargo')
        self.reject('manifest_required', self.send, 'a', self.request('debit'))
        self.assertEqual(self.send('a', self.request('query')).state, 'reserved')
        self.assertEqual(self.send('a', self.request('freeze')).kind, 'frozen')
        self.assertEqual(self.send('b', self.request('query')).state, 'frozen')

    def test_freeze_slot_and_ordinary_messages_are_separate(self):
        channels = []
        for who in 'ab':
            root = Path(self.temp.name) / who
            root.mkdir()
            channels.append(('shipment', who, 'dev.' + who, root))
        a, b = setup(self.root, channels)
        freeze = self.request('freeze')
        wire = '|'.join(('AWM1', 'test.cargo', 'shipment', 'a', 'a'*64, 'b', '-', 'e'*64,
                         str(self.now), str(self.now + 300), freeze.encode().hex()))
        a.path('out').write_text(wire, encoding='ascii')
        self.assertEqual(poll(self.root, [a, b], lambda: self.now), [])
        self.assertEqual(self.send('b', self.request('query')).state, 'offered')
        a.path('freeze').write_text(freeze, encoding='ascii')
        self.assertEqual(poll(self.root, [b], lambda: self.now), [])
        self.assertFalse(a.path('frozen').exists())
        self.assertEqual(poll(self.root, [a, b], lambda: self.now), [])
        a.path('frozen').unlink()  # Simulate a lost response.
        self.restart()
        self.assertEqual(poll(self.root, [a, b], lambda: self.now), [])
        self.assertEqual(self.verify(a.path('frozen').read_text()).kind, 'frozen')
        self.assertEqual(self.send('b', self.request('query')).state, 'frozen')

    def test_awx1_claim_survives_additive_migration(self):
        self.root = Path(self.temp.name) / 'legacy'
        self.restart()
        self.trust = {'k1': self.srv.init('test.cargo', 'k1')}
        for who in 'ab':
            self.srv.bind(who, 'dev.' + who, who*64)
        old = self.verify(self.srv.order(*self.params), None)
        self.send('a', self.request('debit', offer=old), None)
        claim = self.request('claim', offer=old)
        original = self.send('b', claim, None)
        with transaction(self.root) as db:
            self.assertFalse(db.execute("SELECT 1 FROM sqlite_master WHERE name='cargo'").fetchone())
        self.reject('operation_conflict', self.srv.offer, *self.params, MIX)
        self.reject('protocol_version', self.srv.body, 'a', 'dev.a', old.delivery)
        self.offer = self.verify(self.srv.offer('shipment', '2'*64, 'reverse',
                                               'b', 'a', 'd'*64, MIX))
        self.restart()
        self.assertEqual(original, self.send('b', claim, None))
        self.assertEqual(self.send('b', self.request('receipt', offer=old), None).kind, 'confirmed')
        self.assertEqual(self.send('a', self.request('ready')).kind, 'order')
        self.assertEqual(self.send('b', self.request('debit')).kind, 'grant')


if __name__ == '__main__':
    cmd = argparse.ArgumentParser(description=__doc__)
    cmd.add_argument('--work', type=Path)
    opts, extra = cmd.parse_known_args()
    WORK = opts.work
    if WORK:
        WORK.mkdir(parents=True, exist_ok=True)
    unittest.main(argv=[sys.argv[0], *extra], verbosity=2)
