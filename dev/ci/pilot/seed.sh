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
  cargo fetch --locked --target x86_64-unknown-linux-gnu
  cargo build --frozen --profile ci
  test -s target/ci/libcomet.so
  test -s target/ci/libcomet_test_udfs.so
)
mkdir -p native/target/release
cp native/target/ci/libcomet.so native/target/release/

# Maven's dependency:go-offline misses dynamically loaded Scala bridges,
# compiler plugins, test providers and platform-specific protoc executables.
# These training outputs are discarded; the actual jobs use a fresh checkout.
warm() {
  dev/ci/mvn-retry.sh ./mvnw -B -DskipTests clean "$@"
}
warm -Prelease install
dev/ci/resolve-test-providers.sh
warm -Pspark-4.1,scala-2.13 -Prelease install
warm -Pspark-3.5,delta -Pstrict-warnings test-compile
warm -Pspark-3.5,scala-2.13 -Prelease install
for version in 0.6.0 0.7.0; do
  warm -Pspark-3.5,scala-2.12,celeborn-reflection-compatibility -Dceleborn.version="$version" test-compile
done
for profile in 3.5 4.0 4.1 4.2 4.3; do
  warm -Pspark-"$profile" -Psemanticdb package scalafix:scalafix -Dscalafix.mode=CHECK
done
for profile in 3.5 4.0 4.2; do
  warm -Pspark-"$profile" -Prelease install
done
# Resolve the exec:java prefix used by both dataset generators. The built-in
# help goal does not run a generator or require test data.
(cd spark && ../dev/ci/mvn-retry.sh ../mvnw -B exec:help)

# Export only third-party Maven releases, not the reactor outputs installed above.
cd /root/.m2
cp -a wrapper /seed/
find repository -type f ! -path '*/org/apache/datafusion/*' ! -path '*SNAPSHOT*' \
  \( -name '*.jar' -o -name '*.pom' -o -name '_remote.repositories' -o -name '*.sha1' \
     -o -name 'protoc-*-linux-x86_64.exe' -o -name 'maven-metadata-google-maven-central.xml' \) \
  -exec cp --parents -t /seed/ {} +
# --frozen also needs registry indices and pinned Git objects, not just .crate files.
mkdir /seed/registry
cp -a "$CARGO_HOME"/registry/{cache,index} /seed/registry/
cp -a "$CARGO_HOME/git/db" /seed/git-db
chmod -R a+rX /seed
du -sh /seed/*
