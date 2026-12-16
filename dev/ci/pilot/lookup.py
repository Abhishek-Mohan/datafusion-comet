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

"""Resolve only the public upstream tag for this dependency graph, once per run."""

import hashlib
import json
import subprocess
import sys
from urllib.request import Request, urlopen

REPO = 'apache/datafusion-comet/ci-deps'


def resolve(tag):
    with urlopen(f'https://ghcr.io/token?service=ghcr.io&scope=repository:{REPO}:pull', timeout=8) as response:
        token = json.load(response)['token']
    request = Request(f'https://ghcr.io/v2/{REPO}/manifests/{tag}', headers={
        'Authorization': f'Bearer {token}',
        'Accept': 'application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, '
                  'application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.docker.distribution.manifest.v2+json',
    })
    with urlopen(request, timeout=8) as response:
        digest = 'sha256:' + hashlib.sha256(response.read()).hexdigest()
        if response.headers.get('Docker-Content-Digest') != digest:
            sys.exit('Dependency image manifest digest mismatch')
    return f'ghcr.io/{REPO}@{digest}'


if __name__ == '__main__':
    key = subprocess.check_output(['bash', 'dev/ci/pilot/key.sh'], text=True).strip()
    try:
        print(resolve(key))
    except (OSError, KeyError, ValueError) as error:
        print(f'No public image for {key} ({error}); using normal dependency resolution.', file=sys.stderr)
