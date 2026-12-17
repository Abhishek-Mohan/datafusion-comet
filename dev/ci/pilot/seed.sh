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
[[ -d /seed && $PWD == /work && ${MAVEN_USER_HOME:-} == /root/.m2 ]] || exit 2
git config --global --add safe.directory /work
repo=/root/.m2/repository

# Save Maven's repository provenance and plugin metadata alongside each JAR.
# Profile layers add only the files missing from the default JVM image.
snapshot() {
  local dest=/seed/$1
  mkdir -p "$dest"
  (
    cd "$repo"
    find . -type f ! -path './org/apache/datafusion/*' ! -path '*SNAPSHOT*' \
      \( -name '*.jar' -o -name '*.pom' -o -name '_remote.repositories' -o -name '*.sha1' \
         -o -name 'protoc-*-linux-x86_64.exe' -o -name 'maven-metadata-google-maven-central.xml' \) \
      -exec cp --parents -t "$dest" {} +
  )
  if [[ $1 == legacy || $1 == checks ]]; then
    python3 - "$dest" <<'PY'
from pathlib import Path
import filecmp
import sys

layer = Path(sys.argv[1])
for entry in layer.rglob('*'):
    base = Path('/seed/jvm') / entry.relative_to(layer)
    if entry.is_file() and base.is_file() and filecmp.cmp(base, entry, shallow=False):
        entry.unlink()
PY
  fi
  du -sh "$dest"
}

(
  cd native
  export RUSTFLAGS='-Ctarget-cpu=x86-64-v3 -Clink-arg=-fuse-ld=bfd'
  cargo fetch --locked --target x86_64-unknown-linux-gnu
  if [[ ${NATIVE_ONLY:-} == 1 ]]; then exit 0; fi
  cargo build --frozen --profile ci
  test -s target/ci/libcomet.so
  test -s target/ci/libcomet_test_udfs.so
)
mkdir /seed/registry
cp -a "$CARGO_HOME"/registry/{cache,index} /seed/registry/
cp -a "$CARGO_HOME/git/db" /seed/git-db
(cd common && ../dev/ci/mvn-retry.sh ../mvnw -B clean compile -DskipTests)
cp -a /root/.m2/wrapper /seed/
snapshot common
if [[ ${NATIVE_ONLY:-} == 1 ]]; then exit 0; fi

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
(cd spark && ../dev/ci/mvn-retry.sh ../mvnw -B exec:help)
snapshot jvm

warm -Pspark-3.5,delta -Pstrict-warnings test-compile
warm -Pspark-3.5,scala-2.13 -Prelease install
for version in 0.6.0 0.7.0; do
  warm -Pspark-3.5,scala-2.12,celeborn-reflection-compatibility -Dceleborn.version="$version" test-compile
done
warm -Pspark-3.5 -Psemanticdb package scalafix:scalafix -Dscalafix.mode=CHECK
warm -Pspark-3.5 -Prelease install
snapshot legacy

# This repository is disposable and private to the training container. Start
# from the base again so the Spark 4.x layer never inherits Spark 3.5/Hadoop 3.3.
mv "$repo" /tmp/training-legacy
cp -a /seed/jvm "$repo"
for profile in 4.0 4.1 4.2 4.3; do
  warm -Pspark-"$profile" -Psemanticdb package scalafix:scalafix -Dscalafix.mode=CHECK
done
for profile in 4.0 4.2; do
  warm -Pspark-"$profile" -Prelease install
done
snapshot checks
chmod -R a+rX /seed
