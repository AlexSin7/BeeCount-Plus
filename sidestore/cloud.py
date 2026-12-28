"""Private runner only. Restore the existing feed without copying Mac state."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from release_check import PRIVATE, PUBLIC, api, check_ipa, require, validate_asset

LIMIT = 25 * 1024 * 1024


def version(value):
    require(re.fullmatch(r'(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}', value), '版本格式错误')
    return tuple(map(int, value.split('.')))


def download(url):
    # Keep private paths out of command arguments and diagnostics.
    require(re.fullmatch(r'https://[A-Za-z0-9.-]+/[A-Za-z0-9_-]{43}/[A-Za-z0-9._-]+', url),
            '订阅文件地址格式不符')
    with tempfile.TemporaryFile() as out:
        result = subprocess.run(
            ['curl', '-q', '--silent', '--max-time', '100', '--retry', '2',
             '--max-filesize', str(LIMIT), '--config', '-', '--write-out', '%{stderr}%{http_code}'],
            input=('url = "' + url + '"\n').encode(), stdout=out, stderr=subprocess.PIPE)
        code = result.stderr[-3:]
        if result.returncode or code != b'200':
            status = code.decode() if code.isdigit() else 'unknown'
            kind = '清单' if url.endswith('apps.json') else '历史附件'
            print(f'{kind}读取失败 HTTP {status} curl {result.returncode}')
            raise SystemExit('订阅下载失败')
        out.seek(0)
        data = out.read(LIMIT + 1)
    require(0 < len(data) <= LIMIT, '远端文件大小异常')
    return data


def restore(folder, prefix, bundle, fetch=download, lookup=api):
    folder.mkdir(parents=True, exist_ok=False)
    raw = fetch(prefix + 'apps.json').decode()
    data = json.loads(raw.replace(prefix, 'BASE/'))
    app, = data['apps']
    rows = app['versions']
    require(data['identifier'] == bundle + '.source' and data['sourceURL'] == 'BASE/apps.json'
            and app['bundleIdentifier'] == bundle and app['iconURL'] == 'BASE/icon.png'
            and app['version'] == rows[0]['version'] and app['downloadURL'] == rows[0]['downloadURL']
            and app['size'] == rows[0]['size'], '线上身份或清单不一致')
    previous = None
    for row in rows:
        v = row['version']
        current = version(v)
        require(previous is None or current < previous, '历史版本重复或乱序')
        previous = current
        path = folder / f'LedgerLab-{v}.ipa'
        require(row['downloadURL'] == 'BASE/' + path.name, '历史下载地址异常')
        path.write_bytes(fetch(prefix + path.name))
        require(path.stat().st_size == row['size'], '历史文件长度不符')
        asset, = lookup(PRIVATE + '/releases/tags/v' + v)['assets']
        validate_asset(asset, path)
    (folder / 'icon.png').write_bytes(fetch(prefix + 'icon.png'))
    (folder / 'apps.json').write_text(json.dumps(data, ensure_ascii=False))
    return rows[0]['version']


def decision(old, old_build, new, build, same):
    if old == new:
        require(same and build == old_build, '同版不同包，停止')
        return 'verify'
    require(version(new) > version(old) and build > old_build, '版本和构建号必须同时递增')
    return 'deploy'


def run(v, build, mode):
    version(v)
    require(mode in ('preview', 'publish', 'resume') and build > 0, '参数错误')
    require(os.getenv('GITHUB_REPOSITORY') == PRIVATE and os.getenv('GITHUB_REF') == 'refs/heads/main'
            and os.getenv('GITHUB_EVENT_NAME') == 'workflow_dispatch', '仅限私人主线手动运行')
    cf = {k: os.environ.pop(k, '') for k in ('CLOUDFLARE_API_TOKEN', 'CLOUDFLARE_ACCOUNT_ID')}
    if mode != 'preview':
        require(all(cf.values()) and shutil.which('wrangler'), '缺少部署配置')
    require(api(PRIVATE)['visibility'] == 'private', '必须使用私人仓库')
    state = Path.home() / 'Library/Application Support/LedgerLabFeed'
    key = os.environ.pop('FEED_PATH')
    base = os.environ.pop('FEED_DOMAIN')
    require(re.fullmatch(r'[A-Za-z0-9_-]{43}', key), '订阅路径无效')
    with (state / 'path').open('x') as out:
        out.write(key)
    import feed
    require(re.fullmatch(r'https://' + re.escape(feed.name) + r'\.[a-z0-9-]+\.workers\.dev', base),
            '订阅域名异常')
    prefix = base + '/' + key + '/'
    assets = Path('.run/feed/assets')
    current = restore(assets, prefix, feed.bundle)
    print('历史附件与私有仓库一致')
    feed.verify(base)
    old = assets / f'LedgerLab-{current}.ipa'
    old_build = int(feed.inspect(old)['CFBundleVersion'])
    ipa = Path(f'artifacts/phone-{v}-{build}/LedgerLab-{v}.ipa')
    tag = 'v' + v
    if mode == 'resume':
        ipa.parent.mkdir(parents=True, exist_ok=False)
        subprocess.run(['gh', 'release', 'download', tag, '-R', PRIVATE, '-p', ipa.name,
                        '-D', str(ipa.parent)], check=True)
        shutil.copyfile(assets / 'icon.png', ipa.parent / 'icon.png')
    check_ipa(ipa, v, build)
    feed.inspect(ipa)
    require(ipa.stat().st_size <= LIMIT, '超过单文件上限')
    action = decision(current, old_build, v, build, ipa.read_bytes() == old.read_bytes())
    if mode == 'resume':
        subprocess.run(['python3', 'scripts/release_check.py', v, str(build)], check=True)
    if action == 'verify':
        print('已上线，回读一致')
        return
    notes = os.environ['RELEASE_NOTES'].strip()
    require(0 < len(notes) <= 1500 and 'BASE/' not in notes, '更新说明无效')
    before_stage = json.loads((assets / 'apps.json').read_text().replace('BASE/', prefix))
    feed.stage(ipa, notes)
    if mode == 'preview':
        print('预演完成，未写入远端')
        return
    if mode == 'publish':
        digest = hashlib.sha256(ipa.read_bytes()).hexdigest()
        subprocess.run(['gh', 'release', 'create', tag, str(ipa), '-R', PRIVATE,
                        '--target', os.environ['GITHUB_SHA'], '--title', f'个人测试 {v} ({build})',
                        '--notes', f'https://github.com/{PUBLIC}/tree/{tag} SHA-256 {digest}'], check=True)
        subprocess.run(['python3', 'scripts/release_check.py', v, str(build)], check=True)
    require(json.loads(download(prefix + 'apps.json')) == before_stage, '线上订阅已变化，停止部署')
    result = subprocess.run(['wrangler', 'deploy'], cwd=assets.parent,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                            env=dict(cf, PATH=os.environ['PATH'], HOME=str(Path.home()), CI='true'))
    # A timeout can follow a successful deployment. Never redeploy blindly.
    feed.verify(base)
    if result.returncode:
        print('部署命令返回异常，但远端回读已通过')


if __name__ == '__main__':
    os.umask(0o077)
    try:
        run(sys.argv[1], int(sys.argv[2]), sys.argv[3])
    except (Exception, SystemExit) as exc:
        sys.exit('发布未完成，请先回读，勿重复创建版本。错误类型 ' + type(exc).__name__)
