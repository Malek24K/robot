#!/usr/bin/env python3
"""Actual ESP32 integration smoke test. No mock server. No third-party packages.
Read-only by default. --sync-time, --icon, --exercise-focus have real device effects.
VIMO_HOST=192.168.4.1 VIMO_KEY=<Serial key> python tools/live_smoke.py --sync-time --icon
"""
import argparse, datetime, ipaddress, json, os, sys, time, urllib.error, urllib.request, uuid

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sync-time', action='store_true')
    parser.add_argument('--icon', action='store_true', help='Show a real heart for five seconds')
    parser.add_argument('--exercise-focus', action='store_true', help='Start one minute, pause, resume, then CANCEL; refuses active sessions')
    args = parser.parse_args()
    host = os.environ.get('VIMO_HOST', os.environ.get('NUNO_HOST', '192.168.4.1'))
    key = os.environ.get('VIMO_KEY', os.environ.get('NUNO_KEY', ''))
    if not key: raise ValueError('Set VIMO_KEY in your environment; do not paste it into shared logs.')
    ip = ipaddress.ip_address(host)
    networks = [ipaddress.ip_network(s) for s in ['10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16']]
    if ip.version != 4 or not any(ip in net for net in networks): raise ValueError('Use a private IPv4 VIMO_HOST.')
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl): return None
    opener = urllib.request.build_opener(NoRedirect())
    def call(method, path, body=None, credential=key):
        data = None if body is None else json.dumps(body).encode('utf-8')
        req = urllib.request.Request(f'http://{host}{path}', data=data, method=method,
            headers={'Content-Type': 'application/json', 'X-Device-Key': credential})
        with opener.open(req, timeout=7) as response: result = json.load(response)
        if result.get('ok') is False: raise RuntimeError(f'Device rejected request: {result.get("error")}')
        return result
    try:
        call('GET', '/v1/state', credential='0' * 64)
        raise AssertionError('SECURITY FAILURE: wrong device key accepted')
    except urllib.error.HTTPError as e:
        if e.code != 401: raise
    print('PASS: wrong key rejected (401)')
    state = call('GET', '/v1/state')
    assert state['product'] == 'nuno' and state['protocol_version'] == 1
    print('PASS: real VIMO v1 state, hardware ID:', state['hardware_id'])
    print('OLED I2C detected:', state['display_ready'], '| clock ready:', state['clock_ready'])
    print('Focus state:', state['focus']['status'], '| cloud HTTP:', state['cloud']['http_status'])
    if args.sync_time or args.exercise_focus:
        offset = int(datetime.datetime.now().astimezone().utcoffset().total_seconds() // 60)
        call('POST', '/v1/time', {'epoch_ms': int(time.time()*1000), 'timezone_offset_minutes': offset})
        assert call('GET', '/v1/state')['clock_ready']
        print('PASS: device clock synchronized')
    if args.icon:
        call('POST', '/v1/expression', {'expression': 'heart'})
        print('Command accepted: visually confirm the heart on the OLED; software cannot verify pixels.')
    if args.exercise_focus:
        if state['focus']['status'] in ('running', 'paused', 'waiting_clock'):
            raise RuntimeError('An existing session is active; refusing to change it.')
        session_id = str(uuid.uuid4())
        body = {'action':'start', 'request_id': session_id, 'title':'Integration test', 'focus_seconds':60, 'break_seconds':0}
        started = False
        try:
            call('POST', '/v1/focus', body); started = True
            time.sleep(2)
            before = call('GET','/v1/state')['focus']['remaining_seconds']
            call('POST','/v1/focus',body)  # same command must not reset elapsed time
            after = call('GET','/v1/state')['focus']['remaining_seconds']
            assert after <= before
            def control(action):
                call('POST','/v1/focus',{'action':action,'request_id':str(uuid.uuid4()),'session_id':session_id})
            control('pause'); assert call('GET','/v1/state')['focus']['status'] == 'paused'
            control('resume'); assert call('GET','/v1/state')['focus']['status'] == 'running'
            print('PASS: actual start, duplicate retry, pause and resume')
        finally:
            if started:
                call('POST','/v1/focus',{'action':'cancel','request_id':str(uuid.uuid4()),'session_id':session_id})
                print('Test session cancelled on device.')
    print('Finished. Friend delivery, routine timing and recovery still require the acceptance checklist.')

if __name__ == '__main__':
    try: main()
    except (ValueError, AssertionError, RuntimeError, OSError, KeyError) as e:
        print(f'FAIL: {e}', file=sys.stderr); sys.exit(1)
