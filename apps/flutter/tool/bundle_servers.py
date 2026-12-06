#!/usr/bin/env python3
"""CI: put the current community server list into assets/servers.json (built into the app).
Static catalog first, the directory worker second; on failure the committed copy stays."""
import json
import pathlib
import urllib.request

out = pathlib.Path(__file__).resolve().parents[1] / 'assets/servers.json'


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'janala-ci'}), timeout=20) as r:
        return json.loads(r.read().decode('utf-8'))


rows = []
for url, key in (('https://janala-catalog.janala-bd.workers.dev/v1/servers.json', 'rows'), ('https://janala-directory.janala-bd.workers.dev/v1/servers', 'servers')):
    try:
        rows = [{k: r.get(k) for k in ('id', 'url', 'kind', 'name', 'roots')} for r in get(url).get(key) or []]
        if rows:
            break
    except Exception as e:  # noqa: BLE001 - any failure: try the next source
        print('could not read', url, e)
if rows:
    out.write_text(json.dumps({'rows': rows}, ensure_ascii=False))
    print(f'bundled {len(rows)} servers')
else:
    print('kept the committed list:', len(json.loads(out.read_text()).get('rows', [])), 'servers')
