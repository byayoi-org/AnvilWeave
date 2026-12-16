"""AWX1 and AWX2 test authority. CLI arguments stand in for an authenticated channel.

Never run this CLI behind a listener. Anyone with access to the fixture directory
controls the test service. It accepts only test.* services and has no account API.
"""

import argparse
from contextlib import contextmanager
from dataclasses import astuple, dataclass, replace
from hashlib import sha256
from pathlib import Path
import re
import secrets
import sqlite3
import sys
import time

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey, Ed25519PublicKey

if __package__:
    from .cargo import Refusal, check, digest
else:
    from cargo import Refusal, check, digest


MANIFEST = sha256(b'1/BAR/INORGANIC:IRON/1/1/150/0/0').hexdigest()
TOKEN = re.compile(r'[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}')
HEX = re.compile(r'[0-9a-f]{64}')
SECOND = re.compile(r'[1-9][0-9]{0,9}')
REQUEST = {'debit': 'released', 'claim': 'claimed', 'receipt': 'complete',
           'query': 'query', 'freeze': 'frozen'}
REPLY = {'order': 'reserved', 'grant': 'released', 'permit': 'claimed',
         'confirmed': 'complete', 'frozen': 'frozen'}
STATES = frozenset(REPLY.values())
CARGO_REQUEST = dict(REQUEST, ready='ready')
CARGO_REPLY = dict(REPLY, offer='offered')


def check_service(service):
    check(TOKEN.fullmatch(service) and service.startswith('test.') and len(service) > 5,
          'test_service_required')


def check_delivery(sender, recipient, source, target, delivery, mod, direction):
    check(all(TOKEN.fullmatch(v) for v in (sender, recipient, mod)), 'invalid_id')
    check(all(HEX.fullmatch(v) for v in (source, target, delivery)), 'invalid_id')
    check(direction in ('forward', 'reverse'), 'invalid_direction')
    check(sender != recipient and source != target, 'wrong_endpoint')


@dataclass(frozen=True)
class Message:
    kind: str
    service: str
    kid: str
    mod: str
    delivery: str
    direction: str
    sender: str
    source: str
    recipient: str
    target: str
    manifest: str
    state: str
    issued: str
    expires: str
    session: str
    message: str
    sig: str = '-'
    version: str = 'AWX1'

    def encode(self):
        return '|'.join((self.version, *astuple(self)[:-1]))

    def payload(self):
        return self.encode().rsplit('|', 1)[0].encode('ascii')

    def route(self):
        # Exclude per-signature data such as the active key and session.
        return (self.service, self.mod, self.delivery, self.direction, self.sender,
                self.source, self.recipient, self.target, self.manifest)


def parse(wire, now, *, request=False):
    check(isinstance(wire, str) and wire.isascii() and len(wire) <= 1024, 'invalid_message')
    fields = wire.split('|')
    check(len(fields) == 18, 'invalid_message')
    check(fields[0] in ('AWX1', 'AWX2'), 'protocol_version')
    m = Message(*fields[1:], version=fields[0])
    batch = m.version == 'AWX2'
    # An AWX1 wire with a replaced version tag is never an AWX2 message.
    if batch:
        check(m.manifest != MANIFEST, 'protocol_version')
    requests, replies = (CARGO_REQUEST, CARGO_REPLY) if batch else (REQUEST, REPLY)
    check_service(m.service)
    check(TOKEN.fullmatch(m.kid), 'invalid_id')
    check_delivery(m.sender, m.recipient, m.source, m.target, m.delivery, m.mod, m.direction)
    check(HEX.fullmatch(m.manifest) if batch else m.manifest == MANIFEST, 'invalid_manifest')
    check(HEX.fullmatch(m.session) and HEX.fullmatch(m.message), 'invalid_id')
    if request:
        check(m.kind in requests and m.sig == '-', 'wrong_kind')
        check(m.state == requests[m.kind], 'invalid_state')
    else:
        check(m.kind in replies or m.kind == 'status', 'wrong_kind')
        check(m.state in replies.values() if m.kind == 'status' else m.state == replies[m.kind],
              'invalid_state')
        check(re.fullmatch(r'[0-9a-f]{128}', m.sig), 'bad_signature')
    check(SECOND.fullmatch(m.issued) and SECOND.fullmatch(m.expires), 'invalid_time')
    start, end = int(m.issued), int(m.expires)
    check(0 < end - start <= (15 if m.kind == 'permit' else 300), 'invalid_time')
    check(start <= now, 'not_yet_valid')
    check(now < end, 'expired')
    return m


def verify(wire, now, service, trusted, *, body=None):
    m = parse(wire, now)
    if m.version == 'AWX2':
        check(body is not None, 'manifest_required')
        check(digest(body) == m.manifest, 'invalid_manifest')
    else:
        check(body is None, 'protocol_version')
    check(m.service == service, 'wrong_service')
    check(m.kid in trusted, 'untrusted_key')
    try:
        key = Ed25519PublicKey.from_public_bytes(bytes.fromhex(trusted[m.kid]))
        key.verify(bytes.fromhex(m.sig), m.payload())
    except (ValueError, InvalidSignature):
        raise Refusal('bad_signature') from None
    return m


def sign(key, m):
    return replace(m, sig=key.sign(m.payload()).hex()).encode()


_SCHEMA = (
    'CREATE TABLE config (service TEXT NOT NULL, kid TEXT PRIMARY KEY, secret BLOB NOT NULL, active INTEGER NOT NULL)',
    'CREATE TABLE endpoints (name TEXT PRIMARY KEY, device TEXT NOT NULL UNIQUE, fortress TEXT NOT NULL UNIQUE)',
    '''CREATE TABLE deliveries (
        delivery TEXT PRIMARY KEY, mod TEXT NOT NULL, direction TEXT NOT NULL,
        sender TEXT NOT NULL, source TEXT NOT NULL, recipient TEXT NOT NULL, target TEXT NOT NULL,
        manifest TEXT NOT NULL, state TEXT NOT NULL, issuer_session TEXT NOT NULL,
        claim_device TEXT, claim_session TEXT, claim_message TEXT, permit_time INTEGER)''',
    '''CREATE TABLE requests (
        message TEXT PRIMARY KEY, endpoint TEXT NOT NULL, delivery TEXT NOT NULL,
        kind TEXT NOT NULL, session TEXT NOT NULL)''',
    '''CREATE TABLE refusals (
        at INTEGER NOT NULL, reason TEXT NOT NULL, delivery TEXT)''',
)


@contextmanager
def transaction(root, *, create=False, delivery=None):
    """One decision at a time across processes, before returning any authority."""
    path = Path(root).resolve() / 'test-authority.sqlite3'
    if create:
        path.parent.mkdir(parents=True, exist_ok=True)
    check(create or path.is_file(), 'not_initialized')
    check(not path.is_symlink(), 'storage_error')
    db = sqlite3.connect(path.as_uri() + ('?mode=rwc' if create else '?mode=rw'),
                         uri=True, isolation_level=None, timeout=5)
    db.row_factory = sqlite3.Row
    try:
        db.execute('PRAGMA synchronous=FULL')
        db.execute('BEGIN IMMEDIATE')
        if create:
            check(not db.execute('SELECT 1 FROM sqlite_master LIMIT 1').fetchone(),
                  'already_initialized')
            for statement in _SCHEMA:
                db.execute(statement)
        db.execute('SAVEPOINT decision')
        try:
            yield db
        except Refusal as exc:
            db.execute('ROLLBACK TO decision')
            # Do not persist arbitrary input or a copy of a failed authority.
            db.execute('INSERT INTO refusals VALUES(?,?,?)',
                       (int(time.time()), str(exc), delivery))
            db.commit()
            raise
        db.commit()
    finally:
        db.close()


def active(db):
    rows = db.execute('SELECT * FROM config WHERE active=1').fetchall()
    check(len(rows) == 1, 'storage_error')
    check_service(rows[0]['service'])
    return rows[0]


def install_key(db, service, kid):
    check(TOKEN.fullmatch(kid), 'invalid_id')
    check(not db.execute('SELECT 1 FROM config WHERE kid=?', (kid,)).fetchone(), 'key_conflict')
    key = Ed25519PrivateKey.generate()
    db.execute("UPDATE config SET active=0, secret=X''")
    db.execute('INSERT INTO config VALUES(?,?,?,1)', (service, kid, key.private_bytes_raw()))
    return key.public_key().public_bytes_raw().hex()


def identity(db, endpoint, device=None):
    row = db.execute('SELECT * FROM endpoints WHERE name=?', (endpoint,)).fetchone()
    check(row and (device is None or row['device'] == device), 'wrong_endpoint')
    return row['fortress']


def check_unfrozen(db, mod, sender, recipient):
    """Never work around a suspended transfer with a new number or version."""
    frozen = db.execute("SELECT 1 FROM deliveries WHERE state='frozen' AND mod=? "
                        "AND (sender IN (?,?) OR recipient IN (?,?)) LIMIT 1",
                        (mod, sender, recipient, sender, recipient)).fetchone()
    check(not frozen, 'frozen')


def cargo_record(db, delivery, manifest):
    row = db.execute('SELECT * FROM cargo WHERE delivery=?', (delivery,)).fetchone()
    check(row, 'manifest_required')
    check(digest(row['body']) == manifest, 'invalid_manifest')
    return row


class Authority:
    def __init__(self, root, clock=time.time):
        self.root = root
        self.clock = clock

    def init(self, service, kid):
        check_service(service)
        check(TOKEN.fullmatch(kid), 'invalid_id')
        with transaction(self.root, create=True) as db:
            return install_key(db, service, kid)

    def rotate(self, kid):
        with transaction(self.root) as db:
            return install_key(db, active(db)['service'], kid)

    def public(self):
        with transaction(self.root) as db:
            key = Ed25519PrivateKey.from_private_bytes(active(db)['secret'])
            return key.public_key().public_bytes_raw().hex()

    def bind(self, endpoint, device, fortress):
        check(TOKEN.fullmatch(endpoint) and TOKEN.fullmatch(device) and HEX.fullmatch(fortress),
              'invalid_id')
        with transaction(self.root) as db:
            active(db)
            previous = db.execute('SELECT * FROM endpoints WHERE name=? OR device=? OR fortress=?',
                                  (endpoint, device, fortress)).fetchall()
            if previous:
                check(len(previous) == 1 and tuple(previous[0]) == (endpoint, device, fortress),
                      'binding_conflict')
            else:
                db.execute('INSERT INTO endpoints VALUES(?,?,?)', (endpoint, device, fortress))
            return 'bound'

    def order(self, mod, delivery, direction, sender, recipient, session):
        return self._start(mod, delivery, direction, sender, recipient, session, None)

    def offer(self, mod, delivery, direction, sender, recipient, session, body):
        check(body is not None, 'manifest_required')
        return self._start(mod, delivery, direction, sender, recipient, session, body)

    def _start(self, mod, delivery, direction, sender, recipient, session, body):
        check(HEX.fullmatch(session) and HEX.fullmatch(delivery), 'invalid_id')
        batch = body is not None
        manifest = digest(body) if batch else MANIFEST
        initial = 'offered' if batch else 'reserved'
        with transaction(self.root, delivery=delivery) as db:
            cfg = active(db)
            src, dst = identity(db, sender), identity(db, recipient)
            check_delivery(sender, recipient, src, dst, delivery, mod, direction)
            route = (delivery, mod, direction, sender, src, recipient, dst, manifest)
            now = int(self.clock())
            nonce = secrets.token_hex(32)
            previous = db.execute('SELECT * FROM deliveries WHERE delivery=?', (delivery,)).fetchone()
            if previous:
                check(tuple(previous)[:8] == route, 'operation_conflict')
                check(previous['state'] in (initial, 'reserved'), 'committed')
                check(previous['issuer_session'] == session, 'session_conflict')
                check_unfrozen(db, mod, sender, recipient)
                if batch:
                    row = cargo_record(db, delivery, manifest)
                    check(row['body'] == body, 'operation_conflict')
                    if now < row['expires']:
                        check(row['expires'] - 300 <= now, 'invalid_time')
                        now, nonce = row['expires'] - 300, row['nonce']
                    else:
                        db.execute('UPDATE cargo SET nonce=?,expires=? WHERE delivery=?',
                                   (nonce, now + 300, delivery))
            else:
                check_unfrozen(db, mod, sender, recipient)
                db.execute('INSERT INTO deliveries VALUES(?,?,?,?,?,?,?,?,?,?,NULL,NULL,NULL,NULL)',
                           (*route, initial, session))
                if batch:
                    # Additive migration. Existing delivery rows, request IDs,
                    # old claims, endpoint bindings and keys stay untouched.
                    db.execute('''CREATE TABLE IF NOT EXISTS cargo (
                        delivery TEXT PRIMARY KEY, body TEXT NOT NULL,
                        nonce TEXT NOT NULL UNIQUE, expires INTEGER NOT NULL)''')
                    db.execute('INSERT INTO cargo VALUES(?,?,?,?)',
                               (delivery, body, nonce, now + 300))
            m = Message('offer' if batch else 'order', cfg['service'], cfg['kid'], mod,
                        delivery, direction, sender, src, recipient, dst, manifest, initial,
                        str(now), str(now + 300), session, nonce,
                        version='AWX2' if batch else 'AWX1')
            return sign(Ed25519PrivateKey.from_private_bytes(cfg['secret']), m)

    def body(self, endpoint, device, delivery):
        check(HEX.fullmatch(delivery), 'invalid_id')
        with transaction(self.root, delivery=delivery) as db:
            active(db)
            fortress = identity(db, endpoint, device)
            d = db.execute('SELECT * FROM deliveries WHERE delivery=?', (delivery,)).fetchone()
            check(d, 'not_found')
            check((endpoint, fortress) in ((d['sender'], d['source']),
                                           (d['recipient'], d['target'])), 'wrong_endpoint')
            check(d['manifest'] != MANIFEST, 'protocol_version')
            return cargo_record(db, delivery, d['manifest'])['body']

    def request(self, endpoint, device, wire):
        # Include valid-looking delivery IDs in refusals even if the message
        # has a tampered manifest. Never log the raw wire or a device ID.
        fields = wire.split('|', 6) if isinstance(wire, str) and len(wire) <= 1024 else ()
        delivery = fields[5] if len(fields)>5 and HEX.fullmatch(fields[5]) else None
        with transaction(self.root, delivery=delivery) as db:
            now = int(self.clock())
            m = parse(wire, now, request=True)
            return self._decide(db, endpoint, device, now, m)

    @staticmethod
    def _decide(db, endpoint, device, now, m):
        cfg = active(db)
        check(m.service == cfg['service'], 'wrong_service')
        check(m.kid == cfg['kid'], 'untrusted_key')
        here = identity(db, endpoint, device)
        d = db.execute('SELECT * FROM deliveries WHERE delivery=?', (m.delivery,)).fetchone()
        check(d, 'not_found')
        check(m.route() == (cfg['service'], d['mod'], d['delivery'], d['direction'], d['sender'],
                            d['source'], d['recipient'], d['target'], d['manifest']), 'operation_conflict')
        sender = endpoint == d['sender'] and here == d['source']
        target = endpoint == d['recipient'] and here == d['target']
        check((sender and m.kind not in ('ready', 'claim', 'receipt')) or (target and m.kind != 'debit'),
              'wrong_endpoint')
        seen = db.execute('SELECT * FROM requests WHERE message=?', (m.message,)).fetchone()
        request = (m.message, endpoint, m.delivery, m.kind, m.session)
        if seen:
            check(tuple(seen) == request, 'message_conflict')
        else:
            db.execute('INSERT INTO requests VALUES(?,?,?,?,?)', request)

        # Duplicate requests are checked against CURRENT state. A stale grant
        # or permit must never escape after a freeze, even if its reply was lost.
        state = d['state']
        when = now
        session = m.session
        expires = now + 300
        # Freezing and querying must remain possible even if a manifest is lost.
        if m.version == 'AWX2' and state != 'frozen' and m.kind not in ('freeze', 'query'):
            batch = cargo_record(db, m.delivery, m.manifest)
        # A related freeze blocks authorization in both versions, including
        # retries. Queries, freeze notices and receipts must still be delivered.
        if state != 'frozen' and m.kind in ('ready', 'debit', 'claim'):
            check_unfrozen(db, m.mod, m.sender, m.recipient)
        if state == 'frozen' or m.kind == 'freeze':
            kind, state = 'frozen', 'frozen'
        elif m.kind == 'query':
            kind = 'status'
        elif m.kind == 'ready':
            check(state in ('offered', 'reserved'), 'committed')
            check(m.message == batch['nonce'], 'preflight_mismatch')
            check(batch['expires'] - 300 <= now < batch['expires'], 'expired')
            kind, state = 'order', 'reserved'
            session = d['issuer_session']
            expires = batch['expires']
        elif m.kind == 'debit':
            check(state != 'offered', 'preflight_required')
            check(state in ('reserved', 'released'), 'committed')
            kind, state = 'grant', 'released'
        elif m.kind == 'claim':
            if state == 'released':
                db.execute('UPDATE deliveries SET claim_device=?,claim_session=?,claim_message=?,'
                           'permit_time=? WHERE delivery=?', (device, m.session, m.message, now, m.delivery))
            else:
                check(state == 'claimed', 'not_released' if state in ('offered', 'reserved') else 'committed')
                check((device, m.session, m.message) == (d['claim_device'], d['claim_session'],
                                                         d['claim_message']), 'claim_conflict')
                # A retry can recover the same still-valid response, never
                # extend its lifetime or mint a replacement for a lost device.
                when = d['permit_time']
                check(when <= now < when + 15, 'claim_expired')
            kind, state = 'permit', 'claimed'
            expires = when + 15
        elif m.kind == 'receipt':
            check(state in ('claimed', 'complete') and d['claim_device'] == device,
                  'claim_required')
            # The reloaded fortress must be able to confirm after expiry.
            kind, state = 'confirmed', 'complete'
        else:
            raise Refusal('wrong_kind')
        if state != d['state']:
            db.execute('UPDATE deliveries SET state=? WHERE delivery=?', (state, m.delivery))
        result = replace(m, kind=kind, state=state, issued=str(when),
                         session=session, expires=str(expires))
        return sign(Ed25519PrivateKey.from_private_bytes(cfg['secret']), result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', required=True, type=Path, help='local test authority directory')
    cmds = parser.add_subparsers(dest='verb', required=True)
    for name, fields in (
            ('init', 'service kid'), ('rotate', 'kid'), ('public', ''),
            ('bind', 'endpoint device fortress'),
            ('order', 'mod delivery direction sender recipient session'),
            ('offer', 'mod delivery direction sender recipient session body'),
            ('body', 'endpoint device delivery'),
            ('request', 'endpoint device wire')):
        sub = cmds.add_parser(name)
        for field in fields.split():
            sub.add_argument(field)
    args = vars(parser.parse_args())
    issuer = Authority(args.pop('root'))
    action = args.pop('verb')
    try:
        print(getattr(issuer, action)(**args))
        return 0
    except Refusal as exc:
        print(str(exc), file=sys.stderr)
    except (OSError, sqlite3.Error, ValueError):
        print('storage_error', file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main())
