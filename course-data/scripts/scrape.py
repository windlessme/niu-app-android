#!/usr/bin/env python3
"""Build one term's course list from the school's public pages.

1. TKE3210 (教師教室班級課表查詢), opened the way outside.aspx opens it for
   anyone: every building's classrooms, each room's week. A cell names the
   class, the course (with its syllabus key) and the teacher, and its place
   in the grid gives the day, period and room.
2. PRG1100_02 (課程大綱), once per course: code, credits, 必選修, limits.

Usage: scrape.py 1152 [--out course-data/terms/1152.json]
Only the standard library; polite pacing between requests.
"""

import argparse
import base64
import datetime
import html
import http.cookiejar
import json
import re
import sys
import time
import urllib.parse
import urllib.request

ROOT = 'https://acade.niu.edu.tw/NIU/'
AGENT = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36'
PERIODS = {
    '特早課': '0', '第一節': '1', '第二節': '2', '第三節': '3', '第四節': '4',
    '第五節': '5', '第六節': '6', '第七節': '7', '第八節': '8', '第九節': '9',
    '第A節': 'A', '第B節': 'B', '第C節': 'C', '第D節': 'D',
}
PAUSE = 0.25


def outside(page):
    """outside.aspx takes the page as base64 of its UTF-16LE path."""
    key = base64.b64encode(page.encode('utf-16-le')).decode()
    return ROOT + 'outside.aspx?' + urllib.parse.urlencode({'mainPage': key})


class Site:
    def __init__(self, term):
        self.term = term
        self.page = ROOT + f'Application/TKE/TKE32/TKE3210_01.aspx?ayearsms={term}'
        jar = http.cookiejar.CookieJar()
        self.http = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
        self.http.addheaders = [('User-Agent', AGENT)]
        entry = outside(f'/Application/TKE/TKE32/TKE3210_01.aspx?ayearsms={term}')
        self.get(entry)
        self.fields = {}
        self.html = self.get(self.page, referer=entry)
        self.take(self.html)

    def get(self, url, referer=None):
        time.sleep(PAUSE)
        request = urllib.request.Request(url, headers={'Referer': referer} if referer else {})
        return self.http.open(request, timeout=60).read().decode('utf-8', 'replace')

    def take(self, source):
        for m in re.finditer(r'<input[^>]*>', source):
            tag = m.group(0)
            name = re.search(r'name="([^"]+)"', tag)
            kind = re.search(r'type="([^"]+)"', tag)
            value = re.search(r'value="([^"]*)"', tag)
            if name and kind and kind.group(1).lower() in ('hidden', 'text'):
                self.fields[name.group(1)] = html.unescape(value.group(1)) if value else ''
        for m in re.finditer(r'<select name="([^"]+)"[^>]*>(.*?)</select>', source, re.S):
            chosen = (re.search(r'<option selected="selected" value="([^"]*)"', m.group(2))
                      or re.search(r'<option value="([^"]*)"', m.group(2)))
            self.fields[m.group(1)] = chosen.group(1) if chosen else ''

    def post(self, target, values):
        """An ASP.NET AJAX partial post-back; returns the panel's HTML."""
        body = dict(self.fields)
        body.update(values)
        body['ScriptManager1'] = 'AjaxPanel|' + target
        body['__ASYNCPOST'] = 'true'
        body.setdefault('__EVENTTARGET', target)
        time.sleep(PAUSE)
        request = urllib.request.Request(
            self.page,
            urllib.parse.urlencode(body).encode(),
            headers={
                'Referer': self.page,
                'X-MicrosoftAjax': 'Delta=true',
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
            },
        )
        delta = self.http.open(request, timeout=60).read().decode('utf-8', 'replace')
        panel = ''
        i = 0
        while i < len(delta):
            a = delta.index('|', i)
            size = int(delta[i:a])
            b = delta.index('|', a + 1)
            kind = delta[a + 1:b]
            c = delta.index('|', b + 1)
            key = delta[b + 1:c]
            content = delta[c + 1:c + 1 + size]
            i = c + 1 + size + 1
            if kind == 'hiddenField':
                self.fields[key] = content
            elif kind == 'updatePanel':
                panel += content
            elif kind in ('error', 'pageRedirect'):
                raise RuntimeError(f'{kind}: {content[:200]}')
        self.take(panel)
        return panel

    def syllabus(self, pkno):
        return self.get(ROOT + f'Application/TKE/PRG/PRG1100_02.aspx?OP=Y&PKNO={pkno}', referer=self.page)


def options(source, select_id):
    m = re.search(r'<select[^>]*id="' + select_id + r'"[^>]*>(.*?)</select>', source, re.S)
    if not m:
        return []
    return [(v, html.unescape(t).strip()) for v, t in
            re.findall(r'<option[^>]*value="([^"]*)"[^>]*>([^<]*)', m.group(1)) if v.strip()]


def week(source):
    """Rows of the DataGrid: (period id, time, [cell HTML for 一…日])."""
    i = source.find('id="DataGrid"')
    if i < 0:
        return []
    grid = source[i:source.find('</table>', i)]
    rows = []
    for tr in re.findall(r'<tr.*?</tr>', grid, re.S):
        cells = re.findall(r'<td[^>]*>(.*?)</td>', tr, re.S)
        if len(cells) < 9:
            continue
        label = re.sub(r'<[^>]+>', '', cells[0]).strip()
        if label in PERIODS:
            rows.append((PERIODS[label], re.sub(r'<[^>]+>', '', cells[1]).strip(), cells[2:9]))
    return rows


def entries(cell):
    """Each course in a cell: class, syllabus key, name, teacher."""
    found = []
    for m in re.finditer(
        r"([^<>]*?)<a[^>]*fn_open\('([A-Z0-9]+)'\)[^>]*>(?:<br\s*/?>)?(.*?)</a>\s*<br\s*/?>([^<]*)",
        cell, re.S | re.I,
    ):
        found.append({
            'class': html.unescape(m.group(1)).strip(),
            'pkno': m.group(2),
            'name': html.unescape(re.sub(r'<[^>]+>', '', m.group(3))).strip(),
            'teacher': html.unescape(m.group(4)).replace('老師', '').strip(),
        })
    return found


def span(source, key):
    m = re.search(r'<span id="' + key + r'"[^>]*>(.*?)</span>', source, re.S)
    if not m:
        return ''
    text = re.sub(r'<br\s*/?>', '\n', m.group(1), flags=re.I)
    return html.unescape(re.sub(r'<[^>]+>', '', text)).replace('\xa0', ' ').strip()


def first(text):
    """Many spans add the English after a line break."""
    return text.split('\n')[0].strip()


def number(text):
    try:
        value = float(text)
    except ValueError:
        return None
    return int(value) if value.is_integer() else value


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('term', help='e.g. 1152')
    parser.add_argument('--out')
    parser.add_argument('--limit-rooms', type=int, default=0, help='for trying the scraper')
    args = parser.parse_args()
    out = args.out or f'course-data/terms/{args.term}.json'

    site = Site(args.term)
    periods = {}
    seen = {}
    rooms_done = 0
    for building, building_name in options(site.html, 'Q_CLSSRM_BUILD'):
        panel = site.post('Q_CLSSRM_BUILD', {'Q_CLSSRM_BUILD': building})
        for room, _ in options(panel, 'Q_CLSSRM_ID'):
            if args.limit_rooms and rooms_done >= args.limit_rooms:
                break
            rooms_done += 1
            panel = site.post('QUERY_BTN4', {
                'Q_CLSSRM_BUILD': building, 'Q_CLSSRM_ID': room,
                'QUERY_BTN4': '查詢教室課表', '__EVENTTARGET': '',
            })
            for period, clock, cells in week(panel):
                periods[period] = clock
                for day, cell in enumerate(cells, start=1):
                    for e in entries(cell):
                        course = seen.setdefault(e['pkno'], {
                            'name': e['name'], 'teacher': e['teacher'],
                            'classes': set(), 'slots': set(),
                        })
                        if e['class']:
                            course['classes'].add(e['class'])
                        course['slots'].add((day, period, room))
            print(f'{building_name} {room}: {len(seen)} courses so far', file=sys.stderr)

    courses = []
    for n, (pkno, seen_course) in enumerate(sorted(seen.items()), start=1):
        source = site.syllabus(pkno)
        if n % 50 == 0:
            print(f'syllabus {n}/{len(seen)}', file=sys.stderr)
        order = list(PERIODS.values())
        slots = sorted(seen_course['slots'], key=lambda s: (s[0], order.index(s[1]), s[2]))
        courses.append({
            'id': pkno,
            'code': span(source, 'M_COSID'),
            'name': span(source, 'M_CH_LESSON') or seen_course['name'],
            'english': span(source, 'M_ENG_LESSON'),
            'teacher': first(span(source, 'M_LECTR_TCH_CH')) or seen_course['teacher'],
            'coTeachers': span(source, 'TCH_NAME_LIST'),
            'department': first(span(source, 'M_FACULTY_NAME')),
            'classes': sorted(seen_course['classes']),
            'openTo': [c.strip() for c in first(span(source, 'M_OPEN_CLASS_NAME')).split(',') if c.strip()],
            'slots': [[d, p, r] for d, p, r in slots],
            'credits': number(span(source, 'M_CRD')),
            'hours': number(span(source, 'M_LECTR_HOUR')),
            'type': first(span(source, 'M_CHOICE_NAME')),
            'span': first(span(source, 'COSTERM')),
            'limit': number(span(source, 'M_MAX_ST')),
            'minimum': number(span(source, 'M_MIN_ST')),
            'enrolled': number(span(source, 'M_CHOICE_QTY')),
            'englishTaught': span(source, 'M_COS_ENGLISH_FG') == '是',
            'distance': span(source, 'M_IS_LONGDIST_CURRI') == '是',
            'remark': span(source, 'M_RMK'),
            'objective': span(source, 'M_CH_TARGET'),
            'prerequisite': span(source, 'M_CH_PREOBJ'),
        })

    order = list(PERIODS.values())
    labels = {v: k for k, v in PERIODS.items()}
    document = {
        'schemaVersion': 1,
        'term': args.term,
        'generatedAt': datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat(),
        'periods': [
            {'id': p, 'label': labels[p], 'time': periods[p]}
            for p in sorted(periods, key=order.index)
        ],
        'courses': courses,
    }
    with open(out, 'w', encoding='utf-8') as f:
        json.dump(document, f, ensure_ascii=False, separators=(',', ':'))
        f.write('\n')
    print(f'{len(courses)} courses -> {out}', file=sys.stderr)


if __name__ == '__main__':
    main()
