#!/usr/bin/env python3
"""Push announcements to the app's FCM topic.

  send_push.py --before <commit>   new announcements marked "push": true
                                   since that commit (the workflow's mode)
  send_push.py --title T --body B [--link niulife://calendar]

Needs FCM_SERVICE_ACCOUNT (the service account JSON, a GitHub secret; the
project comes from it) and google-auth. --dry-run only prints.
"""

import argparse
import datetime
import json
import os
import subprocess
import sys
import urllib.request

TOPIC = 'announcements'
PATH = 'app-content/announcements.json'
DEFAULT_LINK = 'niulife://announcements'


def announcements(commit):
    try:
        text = subprocess.run(['git', 'show', f'{commit}:{PATH}'], check=True,
                              capture_output=True, text=True).stdout
    except subprocess.CalledProcessError:
        return []
    return json.loads(text).get('announcements', [])


def showing_today(item):
    today = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=8)).date().isoformat()
    return item.get('start', today) <= today <= item.get('end', today)


def pending(before):
    with open(PATH, encoding='utf-8') as f:
        current = json.load(f).get('announcements', [])
    pushed = {a['id'] for a in announcements(before) if a.get('push')}
    return [a for a in current if a.get('push') and a['id'] not in pushed and showing_today(a)]


def summary(body, limit=180):
    first = body.strip().split('\n\n')[0].replace('\n', ' ')
    return first if len(first) <= limit else first[:limit - 1] + '…'


def message(title, body, link):
    return {'message': {
        'topic': TOPIC,
        'notification': {'title': title, 'body': summary(body)},
        'data': {'link': link},
        'android': {'notification': {'channel_id': 'announcements_v1'}},
        'apns': {'payload': {'aps': {'sound': 'default'}}},
    }}


def send(payload):
    from google.oauth2 import service_account
    from google.auth.transport.requests import Request
    info = json.loads(os.environ['FCM_SERVICE_ACCOUNT'])
    credentials = service_account.Credentials.from_service_account_info(
        info, scopes=['https://www.googleapis.com/auth/firebase.messaging'])
    credentials.refresh(Request())
    request = urllib.request.Request(
        f"https://fcm.googleapis.com/v1/projects/{info['project_id']}/messages:send",
        json.dumps(payload).encode(),
        headers={'Authorization': f'Bearer {credentials.token}',
                 'Content-Type': 'application/json; charset=utf-8'},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response).get('name', '')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--before')
    parser.add_argument('--title')
    parser.add_argument('--body', default='')
    parser.add_argument('--link', default=DEFAULT_LINK)
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()

    if args.title:
        payloads = [message(args.title, args.body, args.link or DEFAULT_LINK)]
    elif args.before:
        payloads = [message(a['title'], a.get('body', ''), a.get('pushLink', DEFAULT_LINK))
                    for a in pending(args.before)]
    else:
        parser.error('--before or --title')
    if not payloads:
        print('nothing to push')
    for payload in payloads:
        note = payload['message']['notification']['title']
        if args.dry_run:
            print('would push:', json.dumps(payload, ensure_ascii=False))
        else:
            print('pushed', note, send(payload))


if __name__ == '__main__':
    sys.exit(main())
