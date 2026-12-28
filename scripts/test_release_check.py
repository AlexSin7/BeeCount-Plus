import hashlib
from pathlib import Path
import tempfile
import unittest
from release_check import validate_asset


class ReleaseTest(unittest.TestCase):
    def test_digest(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / 'archive.zip'
            path.write_bytes(b'fixture')
            ok = dict(name=path.name, size=7, state='uploaded',
                      digest='sha256:' + hashlib.sha256(path.read_bytes()).hexdigest())
            validate_asset(ok, path)
            for field, value in [('name', 'other'), ('size', 8), ('state', 'starter'), ('digest', None)]:
                with self.assertRaises(SystemExit):
                    validate_asset({**ok, field: value}, path)


if __name__ == '__main__':
    unittest.main()
