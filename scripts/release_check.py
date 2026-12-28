"""Read-only checks for the public tag, source archive and private IPA."""
from local_identity import load_identity
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import re
import subprocess
import zipfile

PUBLIC = 'AlexSin7/BeeCount-Plus'
PRIVATE = PUBLIC + '-Private'


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def api(path):
    return json.loads(subprocess.check_output(['gh', 'api', 'repos/' + path]))


def validate_asset(row, path):
    require(row['state'] == 'uploaded' and row['name'] == path.name and
            row['size'] == path.stat().st_size and
            row['digest'] == 'sha256:' + hashlib.sha256(path.read_bytes()).hexdigest(),
            '远端附件名称、大小或 SHA-256 不符')


def check_ipa(path, version, build):
    bundle, _ = load_identity()
    with zipfile.ZipFile(path) as z:
        require(z.testzip() is None, '压缩包损坏')
        for name in z.namelist():
            require(name.startswith('Payload/') and '..' not in Path(name).parts and
                    not re.search(r'\.(db|sqlite3?|p12|pfx|pem|mobileprovision|key|log)$', name, re.I),
                    '包含非分发文件')
        for folder, suffix in [('', ''), ('PlugIns/BeeCountWidgetExtension.appex/', '.BeeCountWidgetExtension')]:
            info = plistlib.loads(z.read('Payload/Runner.app/' + folder + 'Info.plist'))
            require((info['CFBundleIdentifier'], info['CFBundleShortVersionString'], info['CFBundleVersion']) ==
                    (bundle + suffix, version, str(build)), '应用身份或版本不符')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('version')
    parser.add_argument('build', type=int)
    parser.add_argument('--phase', choices=['source', 'binary', 'feed'], default='feed')
    args = parser.parse_args()
    version, build = args.version, args.build
    require(re.fullmatch(r'\d+\.\d+\.\d+', version) and build > 0, '非法版本')
    tag = 'v' + version
    require(api(PUBLIC)['visibility'] == 'public', '源码仓库不可公开访问')
    sha = api(PUBLIC + '/commits/' + tag)['sha']
    tree = subprocess.check_output(['git', 'rev-parse', sha + '^{tree}']).strip()
    require(tree == subprocess.check_output(['git', 'rev-parse', 'HEAD^{tree}']).strip(), '请在对应标签的干净检出中运行')
    require(not subprocess.check_output(['git', 'status', '--porcelain']), '工作区有修改')
    archive = Path('artifacts') / f'source-{sha}.zip'
    require(subprocess.check_output(['git', 'rev-parse', 'HEAD']).decode().strip() == sha, '请检出公开提交')
    subprocess.run(['scripts/verify_public_source.sh', archive], check=True)
    assets = api(PUBLIC + '/releases/tags/' + tag)['assets']
    require(len(assets) == 1, '公开发行仅允许一份源码 ZIP')
    validate_asset(assets[0], archive)
    if args.phase == 'source':
        return
    require(api(PRIVATE)['visibility'] == 'private', '安装包目标必须为私有仓库')
    ipa = Path(f'artifacts/phone-{version}-{build}/LedgerLab-{version}.ipa')
    check_ipa(ipa, version, build)
    if args.phase == 'feed':
        assets = api(PRIVATE + '/releases/tags/' + tag)['assets']
        require(len(assets) == 1, '私有附件缺失或重复')
        validate_asset(assets[0], ipa)
    print('校验通过', tag, build, sha, args.phase)


if __name__ == '__main__':
    main()
