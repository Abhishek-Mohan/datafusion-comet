#!/usr/bin/env bash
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

set -euo pipefail
cd /tmp
fetch() {
  curl -fsSL --retry 3 --connect-timeout 15 --max-time 180 "$1" -o tool.tar
  echo "$2  tool.tar" | sha256sum -c -
  shift 2
  tar -xf tool.tar -C /usr/local/bin "$@"
  rm tool.tar
}

fetch https://github.com/nextest-rs/nextest/releases/download/cargo-nextest-0.9.154/cargo-nextest-0.9.154-x86_64-unknown-linux-gnu.tar.gz \
  4168dffaa1d41dd9490c7027e4f59fe654d0a139cebcc96bf418d42c7c4b0e31 cargo-nextest
fetch https://github.com/bnjbvr/cargo-machete/releases/download/v0.7.0/cargo-machete-v0.7.0-x86_64-unknown-linux-musl.tar.gz \
  473f663c7b47166fc4eb87f82716ba709b22cc62a52763585c529974b5aeb6e5 \
  --strip-components=1 cargo-machete-v0.7.0-x86_64-unknown-linux-musl/cargo-machete
fetch https://nodejs.org/dist/v24.24.0/node-v24.24.0-linux-x64.tar.xz \
  e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17 \
  --strip-components=2 node-v24.24.0-linux-x64/bin/node
curl -fsSL --retry 3 https://registry.npmjs.org/prettier/-/prettier-3.10.3.tgz -o prettier.tgz
test "$(openssl dgst -sha512 -binary prettier.tgz | openssl base64 -A)" = 'BTnIlluKDaNehpeqxmLdnGWzqQymkp9A7bk0oPcKBeXaTGreVa0Kc/Wmu/T1baKNCbxvDPBVCaRP4ZGCfL16QA=='
mkdir /opt/prettier
tar -xzf prettier.tgz -C /opt/prettier --strip-components=1
rm prettier.tgz
chmod +x /opt/prettier/bin/prettier.cjs
ln -s /opt/prettier/bin/prettier.cjs /usr/local/bin/prettier
prettier --version

python3 -m venv /opt/comet-python
/opt/comet-python/bin/pip install --no-cache-dir --only-binary=:all: pyarrow==26.0.1 cloudpickle==3.1.3
