"""Run with python -B relay/test_relay.py --work <empty or disposable test directory>."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from dataclasses import replace
import json
from pathlib import Path
import secrets
import sqlite3
import sys
from tempfile import TemporaryDirectory
from threading import Barrier
import unittest
from unittest.mock import patch

from adapter import poll, setup
from issuer import Authority, Refusal, parse, transaction, verify


WORK = None


class RelayTest(unittest.TestCase):
    def setUp(self):
        self.temp = TemporaryDirectory(dir=WORK)
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name)
        self.root = self.path / 'service'
        self.now = 1800000000
        self.restart()
        self.key = self.srv.init('test.local', 'k1')
        self.trust = {'k1': self.key}
        for who in 'abc':
            self.srv.bind(who, 'device.' + who, who * 64)
        self.order = self.verify(self.srv.order('parcel', '1'*64, 'forward', 'a', 'b', 'd'*64))

    def restart(self):
        self.srv = Authority(self.root, clock=lambda: self.now)

    def verify(self, wire):
        return verify(wire, self.now, 'test.local', self.trust)

    def request(self, kind, *, order=None, mid=None, session=None):
        states = {'debit':'released', 'receipt':'complete', 'claim':'claimed',
                  'query':'query', 'freeze':'frozen'}
        return replace(order or self.order, kind=kind, state=states[kind], sig='-',
                       session=session or secrets.token_hex(32), message=mid or secrets.token_hex(32),
                       issued=str(self.now), expires=str(self.now + 300)).encode()

    def send(self, who, wire):
        return self.verify(self.srv.request(who, 'device.'+who, wire))

    def reject(self, code, fn, *args):
        with self.assertRaises(Refusal) as err:
            fn(*args)
        self.assertEqual(str(err.exception), code)

    def test_restart_grant_renew_permit_and_lost_confirmation(self):
        debit = self.request('debit')
        first = self.send('a', debit)
        self.assertEqual(first.kind, 'grant')
        self.restart()
        self.assertEqual(first, self.send('a', debit))
        self.now += 301
        self.reject('expired', self.send, 'a', debit)
        new = self.send('a', self.request('debit'))
        self.assertEqual(first.route(), new.route())
        self.assertEqual(new.kind, 'grant')
        claim = self.request('claim')
        permit = self.send('b', claim)
        self.assertEqual(permit.kind, 'permit')
        self.assertEqual(permit.message, parse(claim, self.now, request=True).message)
        self.now += 10
        self.assertEqual(self.send('b', claim), permit)
        self.restart()
        self.now += 6
        self.reject('claim_expired', self.send, 'b', claim)
        self.reject('claim_conflict', self.send, 'b', self.request('claim'))
        receipt = self.request('receipt')
        confirmed = self.send('b', receipt)
        self.assertEqual(confirmed.kind, 'confirmed')
        self.restart()
        self.assertEqual(confirmed, self.send('b', receipt))
        self.now += 600
        self.assertEqual(self.send('b', self.request('receipt')).kind, 'confirmed')
        self.assertEqual(self.send('a', self.request('query')).state, 'complete')
        self.reject('committed', self.send, 'b', self.request('claim'))
        self.reject('committed', self.send, 'a', self.request('debit'))

    def test_reverse_direction_and_mod_collision(self):
        # Display names such as AR0001 are not delivery IDs.
        self.reject('invalid_id', self.srv.order, 'parcel', 'AR0001', 'forward', 'a', 'b', 'd'*64)
        same = self.verify(self.srv.order('parcel', '1'*64, 'forward', 'a', 'b', 'd'*64))
        self.assertEqual(self.order.route(), same.route())
        self.reject('session_conflict', self.srv.order, 'parcel', '1'*64, 'forward', 'a', 'b', 'e'*64)
        for mod, direction, target in [('other','forward','b'), ('parcel','reverse','b'),
                                       ('parcel','forward','c')]:
            self.reject('operation_conflict', self.srv.order, mod, '1'*64, direction, 'a', target, 'd'*64)
        back = self.verify(self.srv.order('parcel', '2'*64, 'reverse', 'b', 'a', 'e'*64))
        for order in [self.order, back]:
            self.assertEqual(self.send(order.sender, self.request('debit', order=order)).kind, 'grant')
            self.assertEqual(self.send(order.recipient, self.request('claim', order=order)).kind,
                             'permit')
            self.assertEqual(self.send(order.recipient, self.request('receipt', order=order)).kind,
                             'confirmed')
        with transaction(self.root) as db:
            self.assertEqual(db.execute("SELECT count(*) FROM deliveries WHERE state='complete'").fetchone()[0], 2)
            self.assertEqual(db.execute("SELECT count(*) FROM refusals WHERE reason='operation_conflict'").fetchone()[0], 3)

    def test_authenticated_route_state_and_id_checks(self):
        self.reject('wrong_kind', self.send, 'a', self.order.encode())
        self.reject('not_released', self.send, 'b', self.request('claim'))
        self.reject('claim_required', self.send, 'b', self.request('receipt'))
        for who in ('b', 'c'):
            self.reject('wrong_endpoint', self.send, who, self.request('debit'))
        wire = self.request('debit')
        self.reject('wrong_endpoint', self.srv.request, 'a', 'device.c', wire)
        self.reject('protocol_version', self.send, 'a', wire.replace('AWX1', 'AWX2'))
        self.reject('wrong_service', self.send, 'a', wire.replace('test.local','test.hijacked'))
        self.reject('invalid_manifest', self.send, 'a', wire.replace(self.order.manifest,'0'*64))
        for field, replacement in [('mod','other'),('direction','reverse'),('source','f'*64),
                                    ('recipient','c'),('target','c'*64)]:
            impostor = replace(self.order, **{field:replacement})
            self.reject('operation_conflict', self.send, 'a', self.request('debit',order=impostor))
        self.assertEqual(self.send('b', self.request('query')).state, 'reserved')
        reply = self.send('a', wire)
        self.reject('message_conflict', self.send, 'a', self.request('query',mid=reply.message))
        self.reject('message_conflict', self.send, 'a', self.request('debit',mid=reply.message))

    def test_two_sessions_race_and_copied_fortress(self):
        self.assertEqual(self.srv.bind('a', 'device.a', 'a'*64), 'bound')
        for args in [('other','device.copy','b'*64), ('b','device.copy','b'*64),
                     ('a','device.a','f'*64), ('other','device.b','f'*64)]:
            self.reject('binding_conflict', self.srv.bind, *args)
        self.send('a', self.request('debit'))
        start = Barrier(2, timeout=5)
        claims = [self.request('claim'), self.request('claim')]

        def compete(wire):
            start.wait()
            try:
                return self.send('b', wire).kind
            except Refusal as exc:
                return str(exc)

        with ThreadPoolExecutor(max_workers=2) as pool:
            outcomes = list(pool.map(compete, claims))
        self.assertCountEqual(outcomes, ['permit', 'claim_conflict'])
        self.restart()
        self.now += 20
        self.reject('claim_conflict', self.send, 'b', claims[outcomes.index('claim_conflict')])
        self.assertEqual(self.send('b', self.request('query')).state, 'claimed')

    def test_freeze_durable_even_when_first_notification_is_lost(self):
        debit = self.request('debit')
        claim = self.request('claim')
        self.send('a', debit)
        self.send('b', claim)
        freeze = self.request('freeze')
        self.assertEqual(self.send('a', freeze).kind, 'frozen')
        self.restart()
        for who, wire in [('a',freeze), ('a',debit), ('b',claim), ('b',self.request('receipt')),
                          ('b',self.request('query')), ('a',self.request('query'))]:
            self.assertEqual(self.send(who, wire).kind, 'frozen')

    def test_freeze_already_complete_preserves_claim(self):
        self.send('a', self.request('debit'))
        self.send('b', self.request('claim'))
        self.send('b', self.request('receipt'))
        self.assertEqual(self.send('b', self.request('freeze')).kind, 'frozen')
        self.assertEqual(self.send('a', self.request('query')).kind, 'frozen')
        with transaction(self.root) as db:
            self.assertEqual(db.execute("SELECT count(*) FROM requests WHERE kind='receipt'").fetchone()[0], 1)
            self.assertEqual(db.execute("SELECT claim_device FROM deliveries").fetchone()[0], 'device.b')

    def test_key_retirement_and_test_scope(self):
        self.reject('test_service_required', self.srv.init, 'live', 'k1')
        self.reject('already_initialized', self.srv.init, 'test.local', 'k1')
        self.reject('key_conflict', self.srv.rotate, 'k1')
        self.trust = {'k2':self.srv.rotate('k2')}
        self.reject('untrusted_key', self.verify, self.order.encode())
        self.reject('untrusted_key', self.send, 'a', self.request('debit'))
        changed = replace(self.order, kid='k2')
        self.assertEqual(self.send('a', self.request('debit', order=changed)).kind, 'grant')
        self.assertEqual(self.trust['k2'], self.srv.public())
        self.reject('key_conflict', self.srv.rotate, 'k1')

    def test_refuse_lost_database(self):
        self.reject('not_initialized', Authority(self.root/'gone').public)
        path = self.root / 'test-authority.sqlite3'
        path.write_bytes(b'broken' * 64)
        with self.assertRaises(sqlite3.DatabaseError):
            self.srv.public()
        self.assertEqual(path.read_bytes(), b'broken' * 64)

    def test_uncommitted_reply_is_rolled_back(self):
        self.send('a', self.request('debit'))
        claim = self.request('claim')
        with patch('issuer.sign', side_effect=OSError('failure before commit')):
            with self.assertRaises(OSError):
                self.send('b', claim)
        self.restart()
        self.assertEqual(self.send('a', self.request('query')).state, 'released')
        self.assertEqual(self.send('b', claim).kind, 'permit')
        self.assertEqual(self.send('a', self.request('query')).state, 'claimed')

    def test_public_interoperability_vectors(self):
        data = json.loads(Path(__file__).with_name('vectors.json').read_text('ascii'))
        args = (data['now'],data['service'],{data['kid']:data['public_key']})
        self.assertEqual(len(data['valid']), 11)
        for kind, text in data['valid'].items():
            m = parse(text,data['now'],request=True) if kind in data['requests'] else verify(text,*args)
            self.assertEqual(m.kind,kind)
            self.assertEqual(m.encode(),text)
        for row in data['reject_as_signed']:
            self.reject(row['error'],verify,row['wire'],*args)
        expected = verify(data['valid']['grant'],*args)
        for row in data['mismatched_grants']:
            m = verify(row['wire'],*args)
            self.assertNotEqual(getattr(m,row['mismatch']),getattr(expected,row['mismatch']))

    def channels(self, mod='inbox'):
        channels = []
        for name in 'ab':
            base = self.path / ('game ' + name)
            base.mkdir()
            channels.append((mod, name, 'device.'+name, base))
        return setup(self.root, channels)

    def test_freeze_slot_retry_after_dropped_notice_and_ack(self):
        a,b = self.channels('parcel')
        self.send('a', self.request('debit'))
        wire = self.request('freeze')
        a.path('freeze').write_bytes(wire.encode('ascii'))
        # The very first notice is lost before it reaches the authority.
        self.assertEqual(poll(self.root,[b],lambda:self.now), [])
        self.assertEqual(self.send('b', self.request('query')).state, 'released')
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), [])
        self.assertEqual(self.verify(a.path('frozen').read_text()).kind, 'frozen')
        a.path('frozen').unlink()
        self.restart()
        self.assertEqual(self.send('b', self.request('query')).kind, 'frozen')
        self.assertEqual(self.send('b', self.request('claim')).kind, 'frozen')
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), [])
        reply = self.verify(a.path('frozen').read_text())
        self.assertEqual(reply.message,parse(wire,self.now,request=True).message)
        self.assertEqual(a.path('freeze').read_text(),wire)
        with transaction(self.root) as db:
            self.assertEqual(db.execute("SELECT count(*) FROM requests WHERE kind='freeze'").fetchone()[0], 1)

    def test_freeze_slot_scope_type_and_expiration(self):
        a,b = self.channels('parcel')
        wire = self.request('freeze')
        for bad,code in [(wire.replace('parcel','other'),'wrong_mod'),
                         (wire.replace('test.local','test.different'),'wrong_service'),
                         (wire.replace('a'*64,'c'*64),'wrong_endpoint'),
                         (self.request('debit'),'wrong_kind')]:
            a.path('freeze').write_bytes(bad.encode('ascii'))
            self.assertEqual(poll(self.root,[a,b],lambda:self.now), [code])
            self.assertFalse(a.path('frozen').exists())
        self.now += 300
        a.path('freeze').write_bytes(wire.encode('ascii'))
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), ['expired'])
        self.assertFalse(a.path('frozen').exists())
        self.assertEqual(self.send('b', self.request('query')).state, 'reserved')
        a.path('freeze').unlink()
        b.path('freeze').write_bytes(self.request('freeze').encode('ascii'))
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), [])
        self.assertEqual(self.verify(b.path('frozen').read_text()).kind, 'frozen')

    def test_message_restart_duplicate_offline_and_no_protocol_escalation(self):
        a,b = self.channels()
        mid = '3'*64
        # The text of a valid AWX1 request is still just mailbox data.
        raw = self.request('debit').encode('ascii').hex()
        out = f'AWM1|test.local|inbox|a|{"a"*64}|b|-|{mid}|{self.now}|{self.now+300}|{raw}'
        a.path('out').write_bytes(out.encode('ascii'))
        self.assertEqual(poll(self.root,[a],lambda:self.now), [])
        self.assertEqual(a.path('ack').read_text(), f'AWM1|{mid}|acked')
        self.assertEqual((a.base/'aw-relay-online.txt').read_text(), f'test.local|a|{self.now}')
        self.assertFalse(b.path('in').exists())
        self.restart()
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), [])
        self.assertEqual(b.path('in').read_text(),out.replace('|-|','|'+'b'*64+'|'))
        self.assertEqual(self.send('a', self.request('query')).state, 'reserved')
        a.path('ack').unlink()
        b.path('in').unlink()
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), [])
        self.assertFalse(b.path('in').exists())
        self.assertEqual(a.path('ack').read_text(), f'AWM1|{mid}|acked')
        a.path('out').write_bytes(out.replace(raw,'42').encode('ascii'))
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), ['message_conflict'])
        self.assertFalse(b.path('in').exists())

    def test_mailbox_bounds_endpoint_and_slot(self):
        a,b = self.channels()
        wire = f'AWM1|test.local|inbox|a|{"a"*64}|b|-|{"1"*64}|{self.now}|{self.now+300}|41'
        for broken,code in ((wire.replace('inbox','someone'), 'wrong_endpoint'),
                            (wire.replace('a'*64,'0'*64), 'wrong_endpoint'),
                            (wire.replace('AWM1','AWX1'), 'invalid_message'),
                            (wire+'a','invalid_body'), (wire+'aa'*4096, 'invalid_body')):
            a.path('out').write_bytes(broken.encode('ascii'))
            self.assertEqual(poll(self.root,[a,b],lambda:self.now), [code])
            self.assertFalse(b.path('in').exists())
            self.assertFalse(a.path('ack').exists())
        a.path('out').write_bytes(wire.encode('ascii'))
        b.path('in').write_bytes(b'occupied')
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), [])
        self.assertEqual(b.path('in').read_bytes(),b'occupied')
        self.now += 301
        b.path('in').unlink()
        self.assertEqual(poll(self.root,[a,b],lambda:self.now), ['expired'])
        self.assertFalse(b.path('in').exists())


if __name__ == '__main__':
    cmd = argparse.ArgumentParser(description=__doc__)
    cmd.add_argument('--work', type=Path)
    opts, extra = cmd.parse_known_args()
    WORK = opts.work
    if WORK:
        WORK.mkdir(parents=True, exist_ok=True)
    unittest.main(argv=[sys.argv[0], *extra], verbosity=2)
