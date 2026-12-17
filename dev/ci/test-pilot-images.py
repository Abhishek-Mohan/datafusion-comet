#!/usr/bin/env python3
# Licensed to the Apache Software Foundation (ASF) under one
# or more contributor license agreements.  See the NOTICE file
# distributed with this work for additional information
# regarding copyright ownership.  The ASF licenses this file
# to you under the Apache License, Version 2.0 (the
# "License"); you may not use this file except in compliance
# with the License.  You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing,
# software distributed under the License is distributed on an
# "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
# KIND, either express or implied.  See the License for the
# specific language governing permissions and limitations
# under the License.

import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import MagicMock, patch

from pilot import lookup
from pilot.check_store import check_store


class DependencyImages(unittest.TestCase):
    def test_release_and_snapshot_jars(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            release = root / 'dists/gradle-8.14.4/lib/gradle-snapshots-8.14.4.jar'
            release.parent.mkdir(parents=True)
            release.touch()
            check_store(root)
            for path in ['comet-spark-1.3.0.jar', 'lib-1.0-SNAPSHOT.jar',
                         'lib-1.0-snapshot-tests.jar', '1.0-SNAPSHOT/hash/lib-1.0-20261217.080000-1.jar']:
                with self.subTest(path=path):
                    jar = root / path
                    jar.parent.mkdir(parents=True, exist_ok=True)
                    jar.touch()
                    with self.assertRaises(SystemExit) as error:
                        check_store(root)
                    self.assertIn(path, str(error.exception))
                    jar.unlink()

    def test_key_scope(self):
        script = Path(__file__).resolve().parent / 'pilot/key.sh'
        with tempfile.TemporaryDirectory() as folder:
            def run(*args):
                return subprocess.check_output(args, cwd=folder, text=True)

            def tags():
                values = run('bash', str(script)).splitlines()
                return {value.split('-')[0]: value for value in values}

            run('git', 'init', '-q')
            previous = tags()
            self.assertEqual(set(previous), {'native', 'jvm', 'legacy', 'checks', 'spark', 'iceberg'})
            for path, affected in [
                ('native/core/src/lib.rs', set()),
                ('spark/src/main/scala/Example.scala', set()),
                ('native/Cargo.lock', {'native'}),
                ('native/core/Cargo.toml', {'native'}),
                ('dev/diffs/iceberg/1.11.0.diff', {'iceberg'}),
                ('dev/ci/resolve-iceberg.gradle', {'iceberg'}),
                ('dev/diffs/4.1.3.diff', {'spark'}),
                ('spark/pom.xml', set(previous) - {'native'}),
                ('pom.xml', set(previous)),
            ]:
                file = Path(folder) / path
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_text('input')
                run('git', 'add', '-f', '--', path)
                current = tags()
                self.assertEqual({k for k in current if current[k] != previous[k]}, affected, path)
                previous = current

    @patch.object(lookup, 'urlopen')
    def test_pin_or_miss(self, urlopen):
        body = b'{"schemaVersion": 2}'
        digest = 'sha256:' + hashlib.sha256(body).hexdigest()
        response = MagicMock()
        response.read.return_value = body
        response.headers = {'Docker-Content-Digest': digest}
        urlopen.return_value.__enter__.return_value = response
        self.assertEqual(lookup.resolve('jvm-linux-x64-test', 'test'), f'ghcr.io/{lookup.REPO}@{digest}')
        response.read.return_value = b'other manifest'
        with self.assertRaisesRegex(SystemExit, 'digest mismatch'):
            lookup.resolve('jvm-linux-x64-test', 'test')
        urlopen.side_effect = TimeoutError('registry unavailable')
        self.assertEqual(lookup.resolve('jvm-linux-x64-test', 'test'), '')


if __name__ == '__main__':
    unittest.main()
