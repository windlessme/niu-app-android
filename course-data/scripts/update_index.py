#!/usr/bin/env python3
"""List the published terms in course-data/index.json."""

import json
import pathlib

root = pathlib.Path(__file__).resolve().parent.parent
terms = []
for path in sorted((root / 'terms').glob('*.json')):
    data = json.loads(path.read_text(encoding='utf-8'))
    terms.append({
        'term': data['term'],
        'path': f'terms/{path.name}',
        'generatedAt': data['generatedAt'],
        'courses': len(data['courses']),
    })
(root / 'index.json').write_text(
    json.dumps({'schemaVersion': 1, 'terms': terms}, ensure_ascii=False, indent=2) + '\n',
    encoding='utf-8',
)
print(f'{len(terms)} terms')
