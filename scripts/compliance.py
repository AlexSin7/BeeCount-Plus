"""Local, read-only checks against the pinned Git trees. No publication."""
from privacy_guard import unsafe
import hashlib
import io
import json
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UP = ROOT / 'upstream/BeeCount'
LICENSES = ROOT / 'licenses'
COPIES = {'LICENSE': ['LICENSE', 'licenses/LICENSE', 'licenses/BeeCount-LICENSE.txt'],
          'LICENSE_EN': ['LICENSE_EN', 'licenses/LICENSE_EN', 'licenses/BeeCount-LICENSE_EN.txt'],
          'THIRD-PARTY-NOTICES.md': ['THIRD-PARTY-NOTICES.md', 'licenses/THIRD-PARTY-NOTICES.md'],
          'COMMERCIAL_LICENSE.md': ['COMMERCIAL_LICENSE.md', 'licenses/COMMERCIAL_LICENSE.md']}
# Reviewed upstream PEM parser literals and synthetic test fixture only.
REVIEWED_LITERALS = {
    'upstream/BeeCount/tool/release/ios_beta_release.py': '263e796535248bbc810e29ed8d703d67fa6448f970163d97373de33ec31570ac',
    'upstream/BeeCount/tool/release/test_ios_beta_release.py': '4ea871d98a2f85461dbfea8cd7f7d5f7a18b21c663c1a7f41fa3eb3605133a53',
}
POLICIES = ['LICENSE_COMPLIANCE', 'LICENSE_HISTORY', 'TRADEMARK_POLICY',
            'SOURCE_CODE_POLICY', 'DISTRIBUTION_POLICY']


def git(*args, repo=ROOT):
    return subprocess.check_output(['git', '-C', str(repo), *args])


def require(ok, message):
    if not ok:
        raise SystemExit('检查未通过：' + message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


PIN = git('rev-parse', 'HEAD:upstream/BeeCount').decode().strip()


def original(path):
    return git('show', f'{PIN}:{path}', repo=UP)


def upstream(candidate=None):
    require(git('rev-parse', 'HEAD', repo=UP).decode().strip() == PIN, '子模块与父仓库锁定值不一致')
    require(not git('status', '--porcelain', repo=UP), '上游工作区有变更')
    history = (ROOT / 'docs/LICENSE_HISTORY.md').read_text()
    require(PIN in history, '请先审核新版本并记录 SHA')
    for name in [*COPIES, 'CONTRIBUTING.md', 'README.md']:
        require(digest(original(name)) in history, '许可历史不匹配 ' + name)
    if candidate:
        require(re.fullmatch(r'[a-f0-9]{40}|v?\d+\.\d+\.\d+', candidate), '只接受本地正式标签或 SHA')
        target = git('rev-parse', '--verify', candidate + '^{commit}', repo=UP).decode().strip()
        changed = git('diff', '--name-only', PIN, target, '--', *COPIES, 'CONTRIBUTING.md',
                      'README.md', 'pubspec.yaml', 'pubspec.lock', 'ios/Podfile.lock',
                      'android/app/build.gradle', 'android/settings.gradle', repo=UP)
        require(not changed, '候选版文件变化，先人工审核\n' + changed.decode())
    print('许可基线通过', PIN)


def notices(write=False):
    for name, paths in COPIES.items():
        data = original(name)
        for dest in paths:
            file = ROOT / dest
            if write and not file.exists():
                file.parent.mkdir(exist_ok=True)
                with file.open('xb') as out:
                    out.write(data)
            require(file.read_bytes() == data, '原文副本不一致，拒绝覆盖 ' + dest)


def inventory():
    components = set()
    inputs = {'upstream/BeeCount/pubspec.lock': original('pubspec.lock')}
    for file in sorted(ROOT.glob('packages/*/pubspec.lock')):
        inputs[file.relative_to(ROOT).as_posix()] = file.read_bytes()
    require(set(inputs) == {'upstream/BeeCount/pubspec.lock', *('packages/' + name + '/pubspec.lock' for name in ('plugin_core','plugin_multi_currency','plugin_adaptive_layout','plugin_shared_credit','beecount_adapter'))}, '缺少包锁文件或新增包未审核')
    for source, data in inputs.items():
        rows = re.findall(r'^  ([\w-]+):\n(.*?)(?=^  [\w-]+:|^sdks:|\Z)', data.decode(), re.M | re.S)
        require(rows, '无法读取 ' + source)
        for name, block in rows:
            version = re.search(r'^    version: "([^"]+)"', block, re.M)
            kind = re.search(r'^    source: (\w+)', block, re.M)
            require(version and kind, '无法解析 ' + name)
            components.add(('pub', name, version[1], kind[1]))
    pods = original('ios/Podfile.lock').decode().split('DEPENDENCIES:')[0]
    for name, version in re.findall(r'^  - ([^ (]+) \(([^)]+)\)', pods, re.M):
        components.add(('cocoapods', name, version, 'lock'))
    android = original('android/app/build.gradle').decode()
    for name, version in re.findall(r"implementation\s+['\"]([^'\"]+:[^:'\"]+):([^'\"]+)['\"]", android):
        components.add(('maven', name, version, 'declared'))
    for name, version in re.findall(r'\bid "([^"]+)" version "([^"]+)"', original('android/settings.gradle').decode()):
        components.add(('gradle', name, version, 'plugin'))
    require({c[0] for c in components} == {'pub', 'cocoapods', 'maven', 'gradle'}, '依赖输入覆盖不完整')
    return {'format': 'BeeCount Plus source inventory v1', 'upstream': PIN,
            'scope': 'Pub locks and CocoaPods lock, Android direct declarations only. Licenses not independently verified.',
            'components': [dict(zip(('ecosystem', 'name', 'version', 'source'), c)) for c in sorted(components)]}


def sbom(write=False):
    data = inventory()
    file = LICENSES / 'sbom.json'
    if write:
        file.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')
    require(json.loads(file.read_text()) == data, '依赖清单已过期')
    print('依赖记录', len(data['components']))


def check():
    upstream()
    notices()
    sbom()
    for path in [f'docs/{name}.md' for name in POLICIES] + [
            'NOTICE.md', 'ATTRIBUTION.md', 'DISCLAIMER.md', 'CONTRIBUTING.md', 'SECURITY.md', 'PRIVACY.md']:
        require((ROOT / path).read_text().strip(), path)
    readme = (ROOT / 'README.md').read_text()
    for item in ['sunxiao', 'TNT-Likely', '非官方', '方案 A', PIN, '商业授权', 'LICENSE']:
        require(item in readme, 'README 缺少 ' + item)
    print('原文、声明和清单检查通过，仍需人工审核授权及分发条件')


def snapshot():
    check()
    require(not git('status', '--porcelain'), '请先审查并提交修改，快照只取 HEAD')
    rev = git('rev-parse', 'HEAD').decode().strip()
    files = {}
    for repo, commit, prefix in [(ROOT, rev, ''), (UP, PIN, 'upstream/BeeCount/')]:
        raw = git('archive', '--format=zip', commit, repo=repo)
        with zipfile.ZipFile(io.BytesIO(raw)) as src:
            for item in src.infolist():
                if item.is_dir():
                    continue
                path = prefix + item.filename
                require(not re.search(r'(^|/)(\.env(?:\..*)?|\.run|\.tools|artifacts|key\.properties|local\.properties|\.git)(/|$)|\.(db|sqlite3?|p8|mobileconfig|p12|pfx|pem|key|jks|keystore|mobileprovision|ipa|apk|log)$', path, re.I), '不应打包 ' + path)
                content = src.read(item)
                require(REVIEWED_LITERALS.get(path) == digest(content) or not re.search(rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----', content), '发现私钥标头 ' + path)
                if not prefix:
                    require(not unsafe(content), '疑似个人信息或敏感内容 ' + path)
                    require(not re.search(rb'gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|https://[^\s/]+\.workers\.dev/[A-Za-z0-9_-]{43}', content), '疑似发布凭证 ' + path)
                    require(not re.search(r'(^|/)(\.DS_Store|identity\.json|wrangler\.json|apps\.json|订阅地址\..*|扫码添加\.png)$', path), '发现私有部署文件 ' + path)
                    require(not re.search(rb'/(?:Users|home)/[^/\s]+/', content), '发现本机路径 ' + path)
                files[path] = (content, item.external_attr or (0o100644 << 16))
    files['SOURCE_REVISION.txt'] = (f'Plus {rev}\nBeeCount {PIN}\n'.encode(), 0o100644 << 16)
    return files


def verify(file, files):
    with zipfile.ZipFile(file) as z:
        require(len(z.namelist()) == len(files) and set(z.namelist()) == set(files), '文件列表不符')
        for name, (data, mode) in files.items():
            require(z.getinfo(name).external_attr == mode and z.read(name) == data, '快照内容不符 ' + name)
    with tempfile.TemporaryDirectory() as folder:
        for name, (data, _) in files.items():
            if name.startswith('upstream/BeeCount/') and (name.endswith('.dart') or name.endswith('pubspec.yaml')):
                dest = Path(folder) / name
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(data)
        tree = Path(folder) / 'upstream/BeeCount'
        git('init', '-q', repo=tree)
        for args in [['--check'], [], ['--reverse', '--check']]:
            subprocess.run(['git', 'apply', *args, '-'], cwd=tree,
                           input=files['patches/bridge.patch'][0], check=True)
        require('beecount_adapter' in (tree / 'pubspec.yaml').read_text() and
                'plus.initializePlus' in (tree / 'lib/main.dart').read_text(), '未实际接入插件')
    print('源码快照和补丁检查通过', len(files), file, digest(file.read_bytes()))


if __name__ == '__main__':
    cmd, *args = sys.argv[1:]
    if cmd == 'check_licenses':
        check()
    elif cmd == 'check_upstream_license':
        upstream(*args)
    elif cmd == 'generate_notices':
        upstream()
        notices(True)
    elif cmd == 'generate_sbom':
        sbom(True)
    elif cmd == 'prepare_public_source':
        files = snapshot()
        dest = ROOT / 'artifacts' / ('source-' + git('rev-parse', 'HEAD').decode().strip() + '.zip')
        dest.parent.mkdir(exist_ok=True)
        if not dest.exists():
            with zipfile.ZipFile(dest, 'x') as archive:
                for name, (data, mode) in files.items():
                    info = zipfile.ZipInfo(name)
                    info.external_attr = mode
                    archive.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED)
        verify(dest, files)
    elif cmd == 'verify_public_source':
        require(len(args) == 1, '需要指定源码 ZIP')
        verify(Path(args[0]), snapshot())
    else:
        raise SystemExit('未知命令')
