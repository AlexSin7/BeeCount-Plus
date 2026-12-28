"""Privacy checks for versioned Plus files only. Diagnostics never echo matches."""
import re

MAIL = re.compile(rb'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}')
ALLOWED = {b'sunxiaoyes@outlook.com', b'git@github.com'}
PATTERN = re.compile(rb'/(?:Users|home)/[^/\s]+/|[a-z]:[\\/]Users[\\/][^\\/\s]+[\\/]|'
                     rb'https?://[^/\s]+\.workers\.dev/|github_pat_[\w]{25,}|gh[pousr]_[a-z0-9]{25,}|'
                     rb'AKIA[A-Z0-9]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|'
                     rb'(?<!\d)1[3-9]\d{9}(?!\d)', re.I)


def unsafe(data):
    if PATTERN.search(data):
        return True
    return any(x not in ALLOWED and not x.endswith((b'@users.noreply.github.com',
               b'@noreply.github.com', b'@example.invalid')) for x in MAIL.findall(data))
