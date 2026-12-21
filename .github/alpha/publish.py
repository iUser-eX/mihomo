"""Promote a verified set of assets on the existing Prerelease-Alpha release."""

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess


REPO = os.environ['GITHUB_REPOSITORY']
CHANNEL = os.environ['CHANNEL']
API = f'repos/{REPO}/releases'
BUILD = os.environ['BUILD_ID']
VERSION = os.environ['VERSION']
ARCHIVE = re.compile(r'mihomo-(?:windows-amd64-v3|linux-amd64-v3|linux-arm64|android-arm64-v8)-alpha-[a-f0-9]{7,40}\.(?:zip|gz)')
TEMP = re.compile(r'(pending|previous)-([0-9]+\.[0-9]+)-(.+)')


def gh(*args):
    return subprocess.check_output(['gh', *args], text=True)


def release():
    return json.loads(gh('api', f'{API}/tags/{CHANNEL}'))


def rename(asset, name):
    gh('api', '--method', 'PATCH', f"{API}/assets/{asset['id']}", '-f', f'name={name}')


def remove(asset):
    gh('api', '--method', 'DELETE', f"{API}/assets/{asset['id']}")


def published(info, build):
    run, attempt = build.split('.')
    return f'/actions/runs/{run}/attempts/{attempt})' in info['body']


def recover(info):
    # The release body is the commit point. Asset names journal interrupted swaps.
    live = {a['name']: a for a in info['assets']}
    for name, asset in live.items():
        match = TEMP.fullmatch(name)
        if not match:
            continue
        kind, build, original = match.groups()
        if original not in ('SHA256SUMS', 'version.txt') and not ARCHIVE.fullmatch(original):
            continue
        if kind == 'pending' or published(info, build):
            remove(asset)
        else:
            if original in live:
                remove(live[original])
            rename(asset, original)
    # New Alpha versions use distinct filenames and need no rename to roll back.
    if re.fullmatch(r'alpha-[a-f0-9]{7,40}', info['name']):
        for name, asset in live.items():
            if ARCHIVE.fullmatch(name) and not name.endswith(('-' + info['name'] + '.zip', '-' + info['name'] + '.gz')):
                remove(asset)


def verify(info, expected, prefix=''):
    assets = {a['name']: a for a in info['assets']}
    for name, digest in expected.items():
        item = assets.get(prefix + name)
        if not item or item['state'] != 'uploaded' or item.get('digest') != digest:
            raise ValueError(f'Missing or mismatched asset: {prefix}{name}')
    return assets


def move_mirror(old, alpha):
    subprocess.run([
        'git', 'push', '--atomic', f'--force-with-lease=refs/heads/Alpha:{old}',
        f'--force-with-lease=refs/tags/{CHANNEL}:{old}', 'origin',
        f'{alpha}:refs/heads/Alpha', f'{alpha}:refs/tags/{CHANNEL}',
    ], check=True)


def publish(notes):
    info = release()
    recover(info)
    if published(info, BUILD):
        return
    last = re.search(r'/actions/runs/(\d+)(?:/attempts/(\d+))?\)', info['body'])
    if last and tuple(map(int, BUILD.split('.'))) <= (int(last[1]), int(last[2] or 1)):
        raise ValueError('A newer workflow already published this channel')

    packages = sorted(p.name for p in Path.cwd().iterdir() if ARCHIVE.fullmatch(p.name))
    if len(packages) != 4 or not all(f'-{VERSION}.' in name for name in packages):
        raise ValueError('Expected all four packages for the resolved Alpha version')
    names = [*packages, 'SHA256SUMS', 'version.txt']
    expected = {name: 'sha256:' + hashlib.sha256(Path(name).read_bytes()).hexdigest() for name in names}
    prefix = f'pending-{BUILD}-'
    for name in names:
        os.link(name, prefix + name)

    alpha = os.environ['ALPHA']
    old = os.environ['OLD_ALPHA']
    moved = False
    try:
        gh('release', 'upload', CHANNEL, *(prefix + name for name in names))
        staged = release()
        assets = verify(staged, expected, prefix)
        if staged['body'] != info['body'] or staged['id'] != info['id']:
            raise ValueError('The rolling release changed during upload')
        for name in names:
            if name in assets:
                if assets[name].get('digest') == expected[name]:
                    continue
                rename(assets[name], f'previous-{BUILD}-{name}')
            rename(assets[prefix + name], name)
        verify(release(), expected)
        move_mirror(old, alpha)
        moved = old and old != alpha
        gh('release', 'edit', CHANNEL, '--prerelease', '--title', VERSION, '--notes', notes)
    finally:
        # Also handles a lost HTTP response after a successful metadata update.
        state = release()
        recover(state)
        if moved and not published(state, BUILD):
            move_mirror(alpha, old)
    verify(release(), expected)


if __name__ == '__main__':
    publish(os.environ['NOTES'])
