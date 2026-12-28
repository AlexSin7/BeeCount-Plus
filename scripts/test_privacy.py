import unittest
from privacy_guard import unsafe


class PrivacyTest(unittest.TestCase):
    def test_block(self):
        for data in (b'test' + b'@mail.invalid', b'/Us' + b'ers/test/file',
                     b'C:' + b'\\Users\\test\\file', b'138' + b'0' * 8,
                     b'ghp_' + b'a' * 32, b'https://sample.' + b'workers.dev/path'):
            self.assertTrue(unsafe(data))

    def test_public(self):
        for data in (b'1+account@users.noreply.github.com', b'sunxiaoyes@outlook.com',
                     b'git@github.com:org/repo.git', b'test@example.invalid'):
            self.assertFalse(unsafe(data))


if __name__ == '__main__':
    unittest.main()
