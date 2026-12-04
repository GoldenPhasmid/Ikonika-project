"""Pack a trainer database backup for the store screenshot job, or unpack it there.

The screenshots run on a real learning history, which must not sit in the public repository in the
clear. pack strips what no screenshot shows: search history, cloud and favourite books, book cards,
erasures, deleted cards and the reminder text. It keeps the sync journal, which the Account recall
rate reads. It compresses the rest and encrypts it with AES-256 under the passphrase in
SCREENSHOT_DB_KEY. unpack reverses that in CI, where the
passphrase comes from the repository secret of the same name. seed-screenshot-stats.py then turns
the unpacked backup into the screenshot database on the day of the capture.

Usage:
    SCREENSHOT_DB_KEY=... python scripts/tools/pack-screenshot-backup.py pack BACKUP.db OUTPUT.enc
    SCREENSHOT_DB_KEY=... python scripts/tools/pack-screenshot-backup.py unpack INPUT.enc BACKUP.db
"""

import argparse
import lzma
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

KeyVariable = "SCREENSHOT_DB_KEY"
ClearedTables = ["SearchHistory", "Erasures", "CloudBooks", "FavoriteBooks", "BookCollections",
                 "BookCollectionMembers", "BookCards"]
ClearedSettings = ["reminder/message"]
OpenSslCandidates = ["/usr/local/opt/openssl@3/bin/openssl", "/opt/homebrew/opt/openssl@3/bin/openssl", "openssl"]
Cipher = ["-aes-256-cbc", "-pbkdf2", "-iter", "600000", "-md", "sha256", "-pass", f"env:{KeyVariable}"]


def FindOpenSsl():
    for Candidate in OpenSslCandidates:
        Found = shutil.which(Candidate)
        if Found:
            return Found
    sys.exit("No openssl found")


def RunOpenSsl(Arguments):
    if not os.environ.get(KeyVariable):
        sys.exit(f"{KeyVariable} is not set")
    Result = subprocess.run([FindOpenSsl(), "enc", *Arguments], capture_output=True, text=True)
    if Result.returncode != 0:
        sys.exit(f"openssl failed: {Result.stderr.strip()}")


def Pack(Input, Output, Directory):
    Stripped = Directory / "stripped.db"
    shutil.copyfile(Input, Stripped)

    Connection = sqlite3.connect(Stripped)
    Tables = {Row[0] for Row in Connection.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
    with Connection:
        for Table in ClearedTables:
            if Table in Tables:
                Connection.execute(f"DELETE FROM {Table}")
        Connection.execute("DELETE FROM Cards WHERE Deleted = 1")
        Connection.executemany("DELETE FROM SyncedSettings WHERE Key = ?", [(Key,) for Key in ClearedSettings])
    Connection.execute("VACUUM")
    Connection.close()

    Compressed = Directory / "stripped.db.xz"
    Compressed.write_bytes(lzma.compress(Stripped.read_bytes(), preset=9 | lzma.PRESET_EXTREME))
    RunOpenSsl(["-e", *Cipher, "-salt", "-in", str(Compressed), "-out", str(Output)])
    print(f"{Output}: {Output.stat().st_size} bytes from {Stripped.stat().st_size} stripped")


def Unpack(Input, Output, Directory):
    Compressed = Directory / "backup.db.xz"
    RunOpenSsl(["-d", *Cipher, "-in", str(Input), "-out", str(Compressed)])
    Output.write_bytes(lzma.decompress(Compressed.read_bytes()))
    print(f"{Output}: {Output.stat().st_size} bytes")


def Main():
    Parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    Parser.add_argument("command", choices=["pack", "unpack"])
    Parser.add_argument("input", type=Path)
    Parser.add_argument("output", type=Path)
    Arguments = Parser.parse_args()

    with tempfile.TemporaryDirectory() as Directory:
        if Arguments.command == "pack":
            Pack(Arguments.input, Arguments.output, Path(Directory))
        else:
            Unpack(Arguments.input, Arguments.output, Path(Directory))


if __name__ == "__main__":
    Main()
