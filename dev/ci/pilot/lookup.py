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

"""Resolve public, dependency-specific Apache tags to immutable references."""

from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import subprocess
import sys
from urllib.request import Request, urlopen

REPO = 'apache/datafusion-comet/ci-deps'


def resolve(tag, token):
    request = Request(f'https://ghcr.io/v2/{REPO}/manifests/{tag}', headers={
        'Authorization': f'Bearer {token}',
        'Accept': 'application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, '
                  'application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.docker.distribution.manifest.v2+json',
    })
    try:
        with urlopen(request, timeout=8) as response:
            digest = 'sha256:' + hashlib.sha256(response.read()).hexdigest()
            if response.headers.get('Docker-Content-Digest') != digest:
                sys.exit('Dependency image manifest digest mismatch')
        return f'ghcr.io/{REPO}@{digest}'
    except OSError as error:
        print(f'No public image for {tag} ({error}); using regular setup.', file=sys.stderr)
        return ''


def images():
    tags = subprocess.check_output(['bash', 'dev/ci/pilot/key.sh'], text=True).splitlines()
    try:
        with urlopen(f'https://ghcr.io/token?service=ghcr.io&scope=repository:{REPO}:pull', timeout=8) as response:
            token = json.load(response)['token']
    except (OSError, KeyError, ValueError) as error:
        print(f'Public images unavailable ({error}); using regular setup.', file=sys.stderr)
        return {}
    with ThreadPoolExecutor(max_workers=6) as pool:
        refs = pool.map(lambda tag: resolve(tag, token), tags)
        return {tag.split('-')[0]: ref for tag, ref in zip(tags, refs) if ref}


if __name__ == '__main__':
    print(json.dumps(images(), separators=(',', ':')))
