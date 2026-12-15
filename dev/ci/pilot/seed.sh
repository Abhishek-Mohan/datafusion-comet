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
git config --global --add safe.directory /work
(
  cd native
  export RUSTFLAGS='-Ctarget-cpu=x86-64-v3 -Clink-arg=-fuse-ld=bfd'
  cargo build --locked --profile ci
  test -s target/ci/libcomet.so
  test -s target/ci/libcomet_test_udfs.so
)
if [[ ${COMET_PILOT:-} == 1 ]]; then
  exit 0
fi

mkdir -p native/target/release
cp native/target/ci/libcomet.so native/target/release/
dev/ci/mvn-retry.sh ./mvnw -B -Prelease install -DskipTests
dev/ci/resolve-test-providers.sh

# Export only third-party Maven releases, not the reactor outputs installed above.
cd /root/.m2
cp -a wrapper /seed/
find repository -type f ! -path '*/org/apache/datafusion/*' ! -path '*SNAPSHOT*' \
  \( -name '*.jar' -o -name '*.pom' -o -name '_remote.repositories' -o -name '*.sha1' \) \
  -exec cp --parents -t /seed/ {} +
cp -a "$CARGO_HOME/registry/cache" /seed/crates
chmod -R a+rX /seed
du -sh /seed/*
