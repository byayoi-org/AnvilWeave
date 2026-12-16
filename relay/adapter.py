"""Opt-in AWM1 local test courier, run in its own Python process.

Only the separate freeze slot can contact the AWX1/AWX2 authority. Ordinary
messages are opaque data and can never authorize physical delivery.
"""

import argparse
from dataclasses import dataclass
from hashlib import sha256
import os
from pathlib import Path
import re
import secrets
import sqlite3
import sys
import time

from issuer import (HEX, SECOND, TOKEN, Authority, Refusal, active, check,
                    identity, parse, transaction)


@dataclass(frozen=True)
class Channel:
    service: str
    mod: str
    endpoint: str
    device: str
    fortress: str
    base: Path

    def path(self, suffix):
        key = '|'.join(('AWM1', self.service, self.mod, self.endpoint, self.fortress))
        return self.base / ('awm-' + sha256(key.encode('ascii')).hexdigest() + '.' + suffix)


def setup(root, channels):
    result = []
    roots = {}
    identities = {}
    with transaction(root) as db:
        service = active(db)['service']
        for mod, endpoint, device, directory in channels:
            check(TOKEN.fullmatch(mod), 'invalid_id')
            base = Path(directory).resolve(strict=True)
            check(base.is_dir(), 'invalid_directory')
            check(roots.setdefault(base, endpoint) == endpoint and
                  identities.setdefault(endpoint, base) == base, 'binding_conflict')
            fortress = identity(db, endpoint, device)
            result.append(Channel(service, mod, endpoint, device, fortress, base))
        check(0 < len(result) <= 64 and len(set(result)) == len(result), 'invalid_channel')
        db.execute('''CREATE TABLE IF NOT EXISTS mailbox (
            service TEXT NOT NULL, mod TEXT NOT NULL, sender TEXT NOT NULL,
            recipient TEXT NOT NULL, id TEXT NOT NULL, wire TEXT NOT NULL,
            expires INTEGER NOT NULL, state TEXT NOT NULL,
            PRIMARY KEY(service,mod,sender,id))''')
        db.execute('CREATE INDEX IF NOT EXISTS inbox ON mailbox(service,mod,recipient,state)')
    return result


def publish(path, data, *, replace=True):
    """Publish only complete files. Never replace the inbound slot."""
    tmp = path.with_name(path.name + '.' + secrets.token_hex(12) + '.tmp')
    try:
        with tmp.open('xb') as file:
            file.write(data.encode('ascii'))
            file.flush()
            os.fsync(file.fileno())
        if replace:
            os.replace(tmp, path)
        else:
            os.link(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


def read(path):
    check(not path.is_symlink(), 'invalid_path')
    try:
        with path.open('rb') as file:
            data = file.read(9217)
    except FileNotFoundError:
        return None
    check(len(data) <= 9216 and data.isascii(), 'invalid_message')
    return data.decode('ascii')


def accept(db, channel, wire, now):
    fields = wire.split('|')
    check(len(fields) == 11 and fields[0] == 'AWM1', 'invalid_message')
    _, service, mod, sender, source, recipient, target, mid, issued, expires, body = fields
    check((service, mod, sender, source) == (channel.service, channel.mod,
                                          channel.endpoint, channel.fortress), 'wrong_endpoint')
    check(TOKEN.fullmatch(recipient) and target == '-' and HEX.fullmatch(mid), 'invalid_id')
    check(SECOND.fullmatch(issued) and SECOND.fullmatch(expires), 'invalid_time')
    check(0 < int(expires) - int(issued) <= 86400, 'invalid_time')
    check(int(issued) <= now < int(expires), 'expired')
    check(2 <= len(body) <= 8192 and len(body) % 2 == 0 and re.fullmatch('[0-9a-f]+', body),
          'invalid_body')
    fields[6] = identity(db, recipient)
    payload = '|'.join(fields)
    prev = db.execute('SELECT wire FROM mailbox WHERE service=? AND mod=? AND sender=? AND id=?',
                      (service, mod, sender, mid)).fetchone()
    if prev:
        check(prev['wire'] == payload, 'message_conflict')
    else:
        count = db.execute("SELECT count(*) FROM mailbox WHERE service=? AND mod=? "
                           "AND recipient=? AND state!='done' AND expires>?",
                           (service, mod, recipient, now)).fetchone()[0]
        check(count < 128, 'queue_full')
        db.execute("INSERT INTO mailbox VALUES(?,?,?,?,?,?,?,'queued')",
                   (service, mod, sender, recipient, mid, payload, int(expires)))
    return 'AWM1|' + mid + '|acked'


def dispatch(db, channel, now):
    target = (channel.service, channel.mod, channel.endpoint)
    path = channel.path('in')
    # A crash between publishing the file and committing the DB can repeat
    # a delivery. The receiver's persistent ID check closes that gap.
    if read(path) is not None:
        return
    db.execute("UPDATE mailbox SET state='done' WHERE service=? AND mod=? AND recipient=? "
               "AND (state='present' OR (state='queued' AND expires<=?))", (*target, now))
    row = db.execute("SELECT rowid,wire FROM mailbox WHERE service=? AND mod=? AND recipient=? "
                     "AND state='queued' ORDER BY rowid LIMIT 1", target).fetchone()
    if row:
        publish(path, row['wire'], replace=False)
        db.execute("UPDATE mailbox SET state='present' WHERE rowid=?", (row['rowid'],))


def forward_freeze(authority, channel, now):
    """Only the dedicated freeze slot can request a change in service state."""
    wire = read(channel.path('freeze'))
    if wire is None:
        return
    msg = parse(wire, now, request=True)
    check(msg.kind == 'freeze', 'wrong_kind')
    check(msg.service == channel.service, 'wrong_service')
    check(msg.mod == channel.mod, 'wrong_mod')
    check((channel.endpoint, channel.fortress) in
          ((msg.sender, msg.source), (msg.recipient, msg.target)), 'wrong_endpoint')
    # The reply is published strictly after SQLite has committed the freeze.
    # A lost reply only causes the same request to be processed again.
    reply = authority.request(channel.endpoint, channel.device, wire)
    path = channel.path('frozen')
    if read(path) != reply:
        publish(path, reply)


def poll(root, channels, clock=time.time):
    now = int(clock())
    failures = []
    with transaction(root) as db:
        for c in channels:
            check(c.service == active(db)['service'] and
                  c.fortress == identity(db, c.endpoint, c.device), 'binding_conflict')
        # AWM1 content becomes invalid after expiry. Keep the ID tombstone
        # but do not hold a second copy of a private message indefinitely.
        db.execute("UPDATE mailbox SET wire='',state='done' WHERE expires<=? AND wire!=''", (now,))
    # Handle freezes independently of an occupied or invalid ordinary slot.
    authority = Authority(root, clock)
    for c in channels:
        try:
            forward_freeze(authority, c, now)
        except Refusal as exc:
            failures.append(str(exc))
        except OSError:
            failures.append('storage_error')
    # All senders commit before any ACK or recipient can see the new message.
    for c in channels:
        try:
            wire = read(c.path('out'))
            if wire is not None:
                with transaction(root) as db:
                    reply = accept(db, c, wire, now)
                if read(c.path('ack')) != reply:
                    publish(c.path('ack'), reply)
        except Refusal as exc:
            failures.append(str(exc))
        except OSError:
            failures.append('storage_error')
    seen = set()
    for c in channels:
        try:
            with transaction(root) as db:
                dispatch(db, c, now)
            if c.base not in seen:
                heartbeat = c.base / 'aw-relay-online.txt'
                beat = f'{c.service}|{c.endpoint}|{now}'
                if read(heartbeat) != beat:
                    publish(heartbeat, beat)
                seen.add(c.base)
        except Refusal as exc:
            failures.append(str(exc))
        except OSError:
            failures.append('storage_error')
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--channel', nargs=4, action='append', required=True,
                        metavar=('MOD', 'ENDPOINT', 'DEVICE', 'GAME_DIRECTORY'))
    parser.add_argument('--watch', action='store_true', help='poll until interrupted')
    args = parser.parse_args()
    try:
        channels = setup(args.root, args.channel)
        previous = None
        while True:
            errors = poll(args.root, channels)
            if errors and errors != previous:
                print(' '.join(errors), file=sys.stderr, flush=True)
            previous = errors
            if not args.watch:
                return 2 if errors else 0
            time.sleep(0.2)
    except KeyboardInterrupt:
        return 0
    except Refusal as exc:
        print(str(exc), file=sys.stderr)
    except (OSError, sqlite3.Error):
        print('storage_error', file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main())
