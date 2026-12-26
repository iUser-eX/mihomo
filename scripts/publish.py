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
RUN = os.environ['GITHUB_RUN_ID']
VERSION = os.environ['VERSION']
ARCHIVE = re.compile(r'mihomo-(?:windows-amd64-v3|linux-amd64-v3|linux-arm64|android-arm64-v8)-alpha-[a-f0-9]{7,40}\.(?:zip|gz)')
TEMP = re.compile(r'(?:pending|previous-([0-9]+))-(.+)')


def gh(*args):
    return subprocess.check_output(['gh', *args], text=True)


def release():
    return json.loads(gh('api', f'{API}/tags/{CHANNEL}'))


def rename(asset, name):
    gh('api', '--method', 'PATCH', f"{API}/assets/{asset['id']}", '-f', f'name={name}')


def remove(asset):
    gh('api', '--method', 'DELETE', f"{API}/assets/{asset['id']}")


def published(info, run):
    return f'/actions/runs/{run})' in info['body']


def recover(info):
    # The release body is the commit point. Asset names journal interrupted swaps.
    live = {a['name']: a for a in info['assets']}
    for name, asset in live.items():
        match = TEMP.fullmatch(name)
        if not match:
            continue
        run, original = match.groups()
        if original not in ('SHA256SUMS', 'version.txt') and not ARCHIVE.fullmatch(original):
            continue
        if run is None or published(info, run):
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


def check_alpha_revision(body, alpha):
    # The rolling tag stays fixed. The release notes identify the published source.
    revisions = re.findall(r'\(https://github\.com/MetaCubeX/mihomo/commit/([0-9a-f]{40})\)', body or '')
    if len(revisions) != 1:
        raise ValueError('Expected one upstream Alpha commit link in the current release')
    previous = revisions[0]
    if previous == alpha:
        return

    # After a force-push the previous commit may be outside the fetched history.
    if subprocess.run(['git', 'cat-file', '-e', previous]).returncode:
        subprocess.run(['git', 'fetch', '--no-tags', 'https://github.com/MetaCubeX/mihomo.git', previous], check=True)
    base = subprocess.check_output(['git', 'merge-base', previous, alpha], text=True).strip()
    if base == alpha:
        raise ValueError('Refusing to roll Alpha back to an earlier ancestor')


def publish(notes):
    info = release()
    recover(info)
    if published(info, RUN):
        return
    check_alpha_revision(info['body'], os.environ['ALPHA'])

    packages = sorted(p.name for p in Path.cwd().iterdir() if ARCHIVE.fullmatch(p.name))
    if len(packages) != 4 or not all(f'-{VERSION}.' in name for name in packages):
        raise ValueError('Expected all four packages for the resolved Alpha version')
    names = [*packages, 'SHA256SUMS', 'version.txt']
    expected = {name: 'sha256:' + hashlib.sha256(Path(name).read_bytes()).hexdigest() for name in names}
    prefix = 'pending-'
    for name in names:
        os.link(name, prefix + name)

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
                rename(assets[name], f'previous-{RUN}-{name}')
            rename(assets[prefix + name], name)
        verify(release(), expected)
        gh('release', 'edit', CHANNEL, '--prerelease', '--title', VERSION, '--notes', notes)
    finally:
        # Also handles a lost HTTP response after a successful metadata update.
        state = release()
        recover(state)
    verify(release(), expected)


if __name__ == '__main__':
    publish(os.environ['NOTES'])
