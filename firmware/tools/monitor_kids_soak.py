#!/usr/bin/env python3
"""Observe a real VIMO for four hours; never changes settings or sends inputs.

Example: python tools/monitor_kids_soak.py --url http://192.168.1.25
The existing device API key is read from VIMO_DEVICE_KEY or a hidden prompt.
This script was supplied for owner hardware testing, not run against a robot
by the author of this source package.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import getpass
import json
import math
import os
from pathlib import Path
import re
import statistics
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

FIELDS = (
    'utc', 'elapsed_seconds', 'ok', 'uptime_ms', 'free_heap', 'minimum_heap',
    'largest_free_block', 'minimum_largest_free_block', 'max_loop_gap_ms',
    'kids_frames', 'nvs_writes', 'active', 'locked_reason', 'reboot', 'error',
)
INTEGER_FIELDS = FIELDS[3:11]


def endpoint(url: str) -> str:
    parsed = urllib.parse.urlsplit(url)
    if (parsed.scheme != 'http' or not parsed.hostname or parsed.username or
            parsed.password or parsed.path not in ('', '/') or parsed.query or
            parsed.fragment):
        raise ValueError('Use the local robot URL only, such as http://192.168.1.25')
    if parsed.port is not None and not 1 <= parsed.port <= 65535:
        raise ValueError('Invalid port')
    return url.rstrip('/') + '/v1/kids/diagnostics'


def rebooted(previous: int | None, current: int) -> bool:
    # Normal uint32 millis wrap is not a reboot. Samples must be <24 days apart.
    return previous is not None and current < previous and previous - current < (1 << 31)


def validate(data: object) -> dict:
    if not isinstance(data, dict) or data.get('ok') is not True:
        raise ValueError('Device did not return a successful diagnostics object')
    for field in INTEGER_FIELDS:
        value = data.get(field)
        if type(value) is not int or not 0 <= value <= 0xFFFFFFFF:
            raise ValueError('Missing or invalid diagnostics field: ' + field)
    if type(data.get('active')) is not bool or data.get('locked_reason') not in {
        'none', 'storage', 'clock_required', 'bedtime', 'daily_limit', 'break',
    }:
        raise ValueError('Invalid KIDS mode/lock state')
    return data


def report(rows: list[dict], elapsed: float, requested: float, completed: bool) -> dict:
    good = [r for r in rows if r.get('ok')]
    count = max(1, len(good) // 4)
    heap_delta = None
    if len(good) >= 4:
        heap_delta = statistics.median(r['free_heap'] for r in good[-count:]) - statistics.median(r['free_heap'] for r in good[:count])
    return {
        'scope': 'Read-only observations of the device supplied by the operator; not an automated game-play test',
        'elapsed_seconds': round(elapsed, 2),
        'requested_seconds': requested,
        'completed_requested_duration': completed and elapsed >= requested,
        'exceeded_three_hours': elapsed > 10800,
        'samples': len(rows), 'successful_samples': len(good),
        'http_or_parse_errors': len(rows) - len(good),
        'observed_reboots': sum(bool(r.get('reboot')) for r in good),
        'minimum_observed_free_heap': min((r['free_heap'] for r in good), default=None),
        'minimum_observed_largest_block': min((r['largest_free_block'] for r in good), default=None),
        'maximum_reported_loop_gap_ms': max((r['max_loop_gap_ms'] for r in good), default=None),
        'last_quarter_minus_first_quarter_median_heap': heap_delta,
        'observed_lock_reasons': sorted({r['locked_reason'] for r in good}),
        'interpretation': 'No pass/fail or leak-free conclusion is inferred. Review the CSV, reboots, heap trend, UI, audio, and physical inputs together. Max loop gap is cumulative, not frame latency.',
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--url', required=True)
    parser.add_argument('--minutes', type=float, default=240)
    parser.add_argument('--interval', type=float, default=5)
    parser.add_argument('--output', type=Path, default=Path('kids_soak.csv'))
    args = parser.parse_args()
    if not math.isfinite(args.minutes) or not 1 <= args.minutes <= 1440:
        parser.error('--minutes must be between 1 and 1440')
    if not math.isfinite(args.interval) or not 2 <= args.interval <= 60:
        parser.error('--interval must be between 2 and 60 seconds')
    try:
        url = endpoint(args.url)
    except ValueError as exc:
        parser.error(str(exc))
    key = os.environ.get('VIMO_DEVICE_KEY') or getpass.getpass('Existing device API key (hidden): ').strip()
    if not re.fullmatch(r'[0-9a-f]{64}', key):
        parser.error('The existing device API key must be 64 lowercase hexadecimal characters')
    if args.output.suffix.lower() != '.csv':
        parser.error('--output must end in .csv')
    if args.output.exists() or args.output.with_suffix('.json').exists():
        parser.error('Choose a new --output filename; existing evidence will not be overwritten')
    args.output.parent.mkdir(parents=True, exist_ok=True)
    # Never forward a LAN device credential to an environment-configured proxy.
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    rows: list[dict] = []
    previous: int | None = None
    start = time.monotonic()
    duration = args.minutes * 60
    completed = False
    print('Read-only monitoring started. Play and operate the physical robot separately.')
    try:
        with args.output.open('x', encoding='utf-8', newline='') as handle:
            writer = csv.DictWriter(handle, fieldnames=FIELDS)
            writer.writeheader()
            while True:
                sampled = time.monotonic()
                row = {'utc': dt.datetime.now(dt.timezone.utc).isoformat(),
                       'elapsed_seconds': round(sampled - start, 2), 'ok': False, 'reboot': False}
                request = urllib.request.Request(url, headers={'X-Device-Key': key})
                try:
                    with opener.open(request, timeout=10) as response:
                        raw = response.read(16385)
                    if len(raw) > 16384:
                        raise ValueError('Diagnostics response too large')
                    data = validate(json.loads(raw))
                    row.update({k: data[k] for k in INTEGER_FIELDS})
                    row.update(ok=True, active=data['active'], locked_reason=data['locked_reason'])
                    row['reboot'] = rebooted(previous, data['uptime_ms'])
                    previous = data['uptime_ms']
                except (OSError, ValueError, urllib.error.URLError) as exc:
                    # Keep messages generic: no headers, URLs containing secrets, or response bodies.
                    row['error'] = type(exc).__name__
                    if isinstance(exc, urllib.error.HTTPError):
                        row['error'] += ':' + str(exc.code)
                writer.writerow(row)
                handle.flush()
                rows.append(row)
                if len(rows) == 1 or len(rows) % 60 == 0:
                    print(f"{row['elapsed_seconds']:.0f}s: samples={len(rows)}, successful={sum(bool(r['ok']) for r in rows)}", flush=True)
                if time.monotonic() - start >= duration:
                    completed = True
                    break
                wait = min(args.interval - (time.monotonic() - sampled), duration - (time.monotonic() - start))
                if wait > 0:
                    time.sleep(wait)
    except KeyboardInterrupt:
        print('\nStopped early; saving a partial report.')
    finally:
        elapsed = time.monotonic() - start
        summary = report(rows, elapsed, duration, completed)
        args.output.with_suffix('.json').write_text(json.dumps(summary, indent=2) + '\n', encoding='utf-8')
        print('CSV:', args.output)
        print('Report:', args.output.with_suffix('.json'))
    return 0 if completed and rows and all(r['ok'] for r in rows) else 1


if __name__ == '__main__':
    sys.exit(main())
