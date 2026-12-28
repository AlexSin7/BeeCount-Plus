import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import sys
import types

import cloud


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.prefix = 'https://test.invalid/source/'
        self.rows = [dict(version=v, size=3, downloadURL=self.prefix + 'LedgerLab-' + v + '.ipa')
                     for v in ('0.1.9', '0.1.8')]
        self.data = dict(identifier='test.invalid.app.source', sourceURL=self.prefix + 'apps.json',
                         apps=[dict(self.rows[0], bundleIdentifier='test.invalid.app',
                                    iconURL=self.prefix + 'icon.png', versions=self.rows)])
        self.package = b'ipa'

    def fetch(self, url):
        self.assertTrue(url.startswith(self.prefix))
        if url.endswith('apps.json'):
            return json.dumps(self.data).encode()
        return self.package

    def lookup(self, path):
        if path == cloud.PRIVATE:
            return dict(visibility='private')
        return dict(assets=[dict(state='uploaded', size=3, name='LedgerLab-' + path.split('/v')[-1] + '.ipa',
                                 digest='sha256:' + hashlib.sha256(b'ipa').hexdigest())])

    def restore(self):
        return cloud.restore(self.root / 'assets', self.prefix, 'test.invalid.app', self.fetch, self.lookup)

    def test_download(self):
        url = self.prefix.replace('source', 'a'*43) + 'apps.json'
        def curl(args, **kw):
            self.assertNotIn(url, args)
            self.assertNotIn('--location', args)
            self.assertIn(url.encode(), kw['input'])
            kw['stdout'].write(b'payload')
            return types.SimpleNamespace(returncode=0, stderr=status)
        with patch.object(cloud.subprocess, 'run', curl):
            status = b'200'
            self.assertEqual(cloud.download(url), b'payload')
            for status in (b'302', b'403', b'404'):
                with self.assertRaises(SystemExit):
                    cloud.download(url)
            with self.assertRaises(SystemExit):
                cloud.download(url + chr(10))

    def test_history(self):
        self.assertEqual(self.restore(), '0.1.9')
        self.assertEqual(len(list((self.root / 'assets').glob('*.ipa'))), 2)
        self.assertNotIn(self.prefix, (self.root / 'assets/apps.json').read_text())

    def test_tampering(self):
        self.package = b'bad'
        with self.assertRaises(SystemExit):
            self.restore()

    def test_redirect(self):
        self.rows[1]['downloadURL'] = 'https://other.invalid/file'
        with self.assertRaises(SystemExit):
            self.restore()

    def test_duplicate(self):
        self.rows.append(self.rows[-1])
        with self.assertRaises(SystemExit):
            self.restore()

    def test_version(self):
        self.assertEqual(cloud.decision('0.1.9', 10, '0.1.10', 11, False), 'deploy')
        self.assertEqual(cloud.decision('0.1.9', 10, '0.1.9', 10, True), 'verify')
        for v, b in [('0.1.9', 10), ('0.1.8', 11), ('0.1.10', 10), ('../x', 11)]:
            with self.assertRaises(SystemExit):
                cloud.decision('0.1.9', 10, v, b, False)

    def simulate(self, mode, changed=False):
        original = Path.cwd()
        self.addCleanup(os.chdir, original)
        os.chdir(self.root)
        (self.root / 'Library/Application Support/LedgerLabFeed').mkdir(parents=True)
        ipa = Path('artifacts/phone-0.1.10-11/LedgerLab-0.1.10.ipa')
        if mode != 'resume':
            ipa.parent.mkdir(parents=True)
            ipa.write_bytes(b'new')
        domain = 'https://example.sample.' + 'workers.dev'
        env = dict(HOME=str(self.root), FEED_PATH='x'*43, FEED_DOMAIN=domain, RELEASE_NOTES='test',
                   GITHUB_REPOSITORY=cloud.PRIVATE, GITHUB_REF='refs/heads/main', GITHUB_SHA='a'*40,
                   GITHUB_EVENT_NAME='workflow_dispatch', CLOUDFLARE_API_TOKEN='test', CLOUDFLARE_ACCOUNT_ID='test')
        self.commands = []
        self.reads = []

        def command(args, **kw):
            self.commands.append(args[0:3])
            if 'download' in args:
                ipa.write_bytes(b'new')
            return types.SimpleNamespace(returncode=1 if args[0] == 'wrangler' else 0)

        def restore(folder, *args):
            folder.mkdir(parents=True)
            (folder/'apps.json').write_text('{}')
            (folder/'LedgerLab-0.1.9.ipa').write_bytes(b'old')
            (folder/'icon.png').write_bytes(b'icon')
            return '0.1.9'

        feed = types.SimpleNamespace(name='example', bundle='test.invalid.app', verify=self.reads.append,
                                     stage=lambda *args: None, inspect=lambda p: dict(CFBundleVersion='10'))
        with patch.dict(os.environ, env), patch.dict(sys.modules, feed=feed), \
                patch.object(cloud, 'restore', restore), patch.object(cloud, 'api', self.lookup), \
                patch.object(cloud, 'check_ipa'), patch.object(cloud.shutil, 'which', return_value='ok'), \
                patch.object(cloud, 'download', return_value=b'{"changed":1}' if changed else b'{}'), \
                patch.object(cloud.subprocess, 'run', command):
            cloud.run('0.1.10', 11, mode)

    def test_preview(self):
        self.simulate('preview')
        self.assertEqual(self.commands, [])

    def test_timeout_readback(self):
        self.simulate('publish')
        self.assertEqual(self.commands[0], ['gh', 'release', 'create'])
        self.assertEqual(self.commands[-1], ['wrangler', 'deploy'])
        self.assertEqual(len(self.reads), 2)

    def test_resume(self):
        self.simulate('resume')
        self.assertEqual(self.commands[0], ['gh', 'release', 'download'])
        self.assertNotIn(['gh', 'release', 'create'], self.commands)

    def test_race(self):
        with self.assertRaisesRegex(SystemExit, "线上订阅已变化"):
            self.simulate('publish', changed=True)
        self.assertNotIn(['wrangler', 'deploy'], self.commands)


if __name__ == '__main__':
    unittest.main()
