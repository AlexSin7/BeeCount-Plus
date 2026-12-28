"""Check the added blobs of each unpublished commit without printing contents."""
import re
import subprocess
import sys


def git(*args):
    return subprocess.check_output(['git', *args])


blocked = re.compile(
    rb'(^|/)(\.env(?:\..*)?|\.run|\.tools|artifacts|key\.properties|local\.properties|'
    rb'wrangler\.json|apps\.json|\.DS_Store)(/|$)|'
    rb'\.(db|sqlite3?|p12|pfx|pem|key|jks|keystore|mobileprovision|ipa|apk|log)$', re.I)
secret = re.compile(rb'gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|'
                    rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|'
                    rb'https://[^\s/]+\.workers\.dev/[A-Za-z0-9_-]{43}|/(?:Users|home)/[^/\s]+/')
for sha in git('rev-list', sys.argv[1] + '..HEAD').decode().splitlines():
    if secret.search(git('show', '-s', '--format=%B', sha)):
        raise SystemExit('提交说明含疑似隐私内容 ' + sha)
    changes = git('diff-tree', '--no-renames', '--diff-filter=AMT', '-r', '-z',
                  '--no-commit-id', sha + '^', sha).split(b'\0')
    for meta, path in zip(changes[::2], changes[1::2]):
        mode, oid = meta.split()[1:4:2]
        if mode == b'160000' and path == b'upstream/BeeCount':
            continue
        if blocked.search(path) or mode not in (b'100644', b'100755') or secret.search(git('cat-file', 'blob', oid)):
            raise SystemExit('提交含需复核的文件 ' + sha + ' ' + repr(path))
