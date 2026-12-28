"""Check the added blobs of each unpublished commit without printing contents."""
import re
import subprocess
import sys
from privacy_guard import unsafe


def git(*args):
    return subprocess.check_output(['git', *args])


blocked = re.compile(
    rb'(^|/)(\.env(?:\..*)?|\.run|\.tools|artifacts|key\.properties|local\.properties|'
    rb'identity\.json|wrangler\.json|apps\.json|\.DS_Store)(/|$)|'
    rb'\.(db|sqlite3?|p8|mobileconfig|p12|pfx|pem|key|jks|keystore|mobileprovision|ipa|apk|log)$', re.I)
for sha in git('rev-list', sys.argv[1] + '..HEAD').decode().splitlines():
    if unsafe(git('show', '-s', '--format=%B', sha)):
        raise SystemExit('提交说明含疑似隐私内容 ' + sha)
    changes = git('diff-tree', '--no-renames', '--diff-filter=AMT', '-r', '-z',
                  '--no-commit-id', sha + '^', sha).split(b'\0')
    for meta, path in zip(changes[::2], changes[1::2]):
        mode, oid = meta.split()[1:4:2]
        if mode == b'160000' and path == b'upstream/BeeCount':
            continue
        if blocked.search(path) or mode not in (b'100644', b'100755') or unsafe(git('cat-file', 'blob', oid)):
            raise SystemExit('提交含需复核的文件 ' + sha + ' ' + repr(path))
