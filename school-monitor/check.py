#!/usr/bin/env python3
"""Look at the school systems the app depends on, without an account.

Each target is reduced to a few facts: whether it answers, the parts the app
relies on (form fields, element ids, API paths) and the names of its built
assets. Facts are compared with the last run's (state file); what changed is
written as a Markdown report for the workflow to post as an issue.

Usage: check.py --state state.json --report report.md
A first run (no state) only records. A status or reachability change has to
show on two runs in a row before it is reported, so a single timeout is quiet.
Only the standard library; about a dozen requests a run, paced.
"""

import argparse
import base64
import datetime
import http.cookiejar
import json
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request

AGENT = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36'
PAUSE = 2
# The app's SSO client sends these (DeviceUserAgent.sameOriginFetch).
SAME_ORIGIN = {
    'Accept': 'application/json, text/plain, */*',
    'Accept-Language': 'zh-TW,zh;q=0.9,en;q=0.8',
    'Sec-Fetch-Dest': 'empty',
    'Sec-Fetch-Mode': 'cors',
    'Sec-Fetch-Site': 'same-origin',
    'Origin': 'https://ccsys1.niu.edu.tw',
    'Referer': 'https://ccsys1.niu.edu.tw/SSO/',
}
# Angular's own constants, not the school's error codes.
FRAMEWORK_CODES = {'AFTER_NEXT_RENDER', 'ATTRIBUTE_NO_BINDING', 'CHANGE_DETECTION',
                   'INITIAL_VALUE', 'JSONP_CALLBACK', 'RESOURCE_URL'}
NAMES = {
    'sso': '校務 SSO 登入頁', 'sso-api': '校務 SSO API', 'parking': '停車位申請',
    'moodle': 'M 園區', 'library': '圖書館館藏查詢', 'acade': '教務系統（選課試排資料）',
    'ccsys': '校務系統 ccsys',
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def fetch(url, headers=None, follow=True, opener=None):
    """(status, body, location); status is 'error: …' when there is no answer."""
    time.sleep(PAUSE)
    opener = opener or (urllib.request.build_opener() if follow else urllib.request.build_opener(NoRedirect))
    request = urllib.request.Request(url, headers={'User-Agent': AGENT, **(headers or {})})
    try:
        with opener.open(request, timeout=30) as response:
            return str(response.status), response.read().decode('utf-8', 'replace'), ''
    except urllib.error.HTTPError as error:
        body = error.read().decode('utf-8', 'replace')
        return str(error.code), body, error.headers.get('Location', '')
    except Exception as error:  # timeouts, resets, DNS
        return f'error: {type(error).__name__}', '', ''


def assets(source, pattern):
    return ' '.join(sorted(set(re.findall(pattern, source)))) or '(none)'


def has(facts, prefix, source, needles):
    for label, needle in needles.items():
        facts[f'{prefix}.has.{label}'] = 'yes' if needle in source else 'NO'


def sso():
    root = 'https://ccsys1.niu.edu.tw/SSO/'
    facts = {}
    status, page, _ = fetch(root + 'login')
    facts['sso.status'] = status
    if status != '200':
        return facts
    facts['sso.asset.page'] = assets(page, r'(?:src|href)="((?:main|polyfills|styles)-[A-Za-z0-9_-]+\.(?:js|css))"')
    facts['sso.has.turnstile'] = 'yes' if 'challenges.cloudflare.com/turnstile' in page else 'NO'
    main = re.search(r'src="(main-[A-Za-z0-9_-]+\.js)"', page)
    if not main:
        facts['sso.has.main-bundle'] = 'NO'
        return facts
    status, bundle, _ = fetch(root + main.group(1))
    facts['sso.main.status'] = status
    codes = set(re.findall(r'`([A-Z][A-Z0-9]*_[A-Z0-9_]{3,})`', bundle)) - FRAMEWORK_CODES
    facts['sso.error-codes'] = ' '.join(sorted(codes)) or '(none)'
    has(facts, 'sso.main', bundle, {
        'qrcode-ticket': '/Authorization/qrcode-ticket',
        'refresh-token': '/Login/refreshToken',
        'app-list': 'AppList',
        'swal2-popup': 'swal2-popup',
        'UNSUPPORTED_BROWSER': 'UNSUPPORTED_BROWSER',
    })
    login = re.search(r'path:`login`,loadComponent:\(\)=>import\(`\./(chunk-[A-Za-z0-9_-]+\.js)`\)', bundle)
    facts['sso.asset.login'] = login.group(1) if login else '(not found)'
    if login:
        status, chunk, _ = fetch(root + login.group(1))
        facts['sso.login.status'] = status
        # The selectors school_login_scripts.dart fills and clicks.
        has(facts, 'sso.login', chunk, {
            '#username': '`id`,`username`',
            '#password': '`id`,`password`',
            'form.login-form': 'login-form',
            'submit-button': '`type`,`submit`',
            'turnstile': 'turnstile',
        })
    return facts


def sso_api():
    # Without a token this is 401; a 403 here means requests are refused
    # before sign-in is even looked at, the way UNSUPPORTED_BROWSER was.
    status, body, _ = fetch('https://ccsys1.niu.edu.tw/SSO/API/Authorization/info', SAME_ORIGIN)
    facts = {'sso-api.status': status}
    code = re.search(r'"code"\s*:\s*"([^"]+)"', body)
    facts['sso-api.code'] = code.group(1) if code else '(none)'
    return facts


def parking():
    status, page, _ = fetch('https://ccsys1.niu.edu.tw/ParkingV2/')
    facts = {'parking.status': status}
    if status == '200':
        facts['parking.asset.page'] = assets(page, r'(?:src|href)="((?:main|polyfills|styles)-[A-Za-z0-9_-]+\.(?:js|css))"')
    return facts


def moodle():
    status, page, _ = fetch('https://euni.niu.edu.tw/login/index.php')
    facts = {'moodle.status': status}
    if status == '200':
        has(facts, 'moodle.form', page, {
            'username': 'name="username"', 'password': 'name="password"', 'logintoken': 'name="logintoken"',
        })
        theme = re.search(r'"theme":"([^"]+)"', page)
        facts['moodle.theme'] = theme.group(1) if theme else '(none)'
        rev = re.search(r'"themerev":"?(\d+)', page)
        facts['moodle.asset.themerev'] = rev.group(1) if rev else '(none)'
    return facts


def library():
    status, page, _ = fetch('https://webpacx.niu.edu.tw/')
    facts = {'library.status': status}
    if status == '200':
        build = re.search(r'/_next/static/([A-Za-z0-9_-]+)/_buildManifest\.js', page)
        facts['library.asset.build'] = build.group(1) if build else '(none)'
    return facts


def acade():
    page = '/Application/TKE/TKE32/TKE3210_01.aspx'
    key = base64.b64encode(page.encode('utf-16-le')).decode()
    entry = 'https://acade.niu.edu.tw/NIU/outside.aspx?' + urllib.parse.urlencode({'mainPage': key})
    # outside.aspx sets the session cookie the page itself needs.
    jar = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
    status, _, _ = fetch(entry, opener=opener)
    facts = {'acade.status': status}
    if status != '200':
        return facts
    status, html, _ = fetch('https://acade.niu.edu.tw/NIU' + page, {'Referer': entry}, opener=opener)
    facts['acade.page.status'] = status
    # The controls course-data/scripts/scrape.py posts to.
    has(facts, 'acade.tke3210', html, {
        'Q_CLSSRM_BUILD': 'id="Q_CLSSRM_BUILD"', 'Q_CLSSRM_ID': 'id="Q_CLSSRM_ID"',
        'QUERY_BTN4': 'QUERY_BTN4', 'ScriptManager1': 'ScriptManager1',
    })
    return facts


def ccsys():
    status, _, location = fetch('https://ccsys.niu.edu.tw/SSO/Std002.aspx', follow=False)
    return {'ccsys.status': status, 'ccsys.redirect': urllib.parse.urlsplit(location).path or '(none)'}


TARGETS = [sso, sso_api, parking, moodle, library, acade, ccsys]


def kind(key):
    if '.asset.' in key:
        return 'deploy'
    if key.endswith('status') or key.endswith('.redirect'):
        return 'status'
    return 'content'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--state', required=True)
    parser.add_argument('--report', required=True)
    args = parser.parse_args()

    try:
        with open(args.state) as f:
            state = json.load(f)
    except (FileNotFoundError, json.JSONDecodeError):
        state = {}
    known = state.get('facts', {})
    pending = state.get('pending', {})

    facts = {}
    for target in TARGETS:
        facts.update(target())
    print(' '.join(f'{k.removesuffix(".status")}={v}' for k, v in sorted(facts.items()) if k.endswith('.status')))

    changes = {'content': [], 'status': [], 'deploy': []}
    settled = dict(known)
    next_pending = {}
    for key in sorted(set(facts) | set(known)):
        old, new = known.get(key, '(absent)'), facts.get(key, '(absent)')
        if old == new:
            continue
        if not known:
            settled[key] = new
            continue
        # Reachability flaps; a content fact disappearing because its page
        # did not load is the same flap, not a change.
        target = key.split('.')[0]
        unreachable = facts.get(f'{target}.status', '200') not in ('200', known.get(f'{target}.status'))
        if kind(key) == 'status' or (new == '(absent)' and unreachable):
            if pending.get(key) == new:
                changes[kind(key)].append((key, old, new))
                settled[key] = new
            else:
                next_pending[key] = new
            continue
        changes[kind(key)].append((key, old, new))
        settled[key] = new

    now = datetime.datetime.now(datetime.timezone.utc).astimezone(datetime.timezone(datetime.timedelta(hours=8)))
    with open(args.state, 'w') as f:
        json.dump({'checked': now.isoformat(timespec='minutes'), 'facts': settled, 'pending': next_pending},
                  f, ensure_ascii=False, indent=1, sort_keys=True)

    if os.path.exists(args.report):
        os.remove(args.report)
    if not any(changes.values()):
        print('no change' if known else f'recorded {len(facts)} facts')
        return

    sections = [
        ('status', '連線狀態改變（連續兩次相同才回報）'),
        ('content', 'App 依賴的內容改變'),
        ('deploy', '前端重新部署'),
    ]
    touched = sorted({key.split('.')[0] for items in changes.values() for key, _, _ in items})
    lines = [f'檢查時間：{now:%Y-%m-%d %H:%M}（台北）', '']
    for name, title in sections:
        if not changes[name]:
            continue
        lines += [f'### {title}', '', '| 項目 | 原本 | 現在 |', '|---|---|---|']
        lines += [f'| `{k}` | `{o}` | `{n}` |' for k, o, n in changes[name]]
        lines.append('')
    if changes['content'] or any(n != '200' and k.endswith('.status') for k, _, n in changes['status']):
        lines.append('App 的登入或功能可能受影響：先用真實帳號在裝置上試一次，再決定要不要改 App。')
    with open(args.report, 'w') as f:
        f.write('\n'.join(lines) + '\n')
    serious = bool(changes['content'] or changes['status'])
    with open(args.report + '.title', 'w') as f:
        f.write(('學校系統異動：' if serious else '學校前端更新：') + '、'.join(NAMES.get(t, t) for t in touched))
    print(open(args.report).read())


if __name__ == '__main__':
    main()
