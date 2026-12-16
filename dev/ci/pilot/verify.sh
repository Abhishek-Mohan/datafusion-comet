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
test ! -e /root/.m2/repository/org/apache/datafusion
for property in maven-surefire-plugin.version maven-failsafe-plugin.version; do
  v=$(sed -n "s:.*<${property}>\(.*\)</${property}>.*:\1:p" pom.xml)
  test -s "/root/.m2/repository/org/apache/maven/surefire/surefire-junit4/$v/surefire-junit4-$v.jar"
done
test ! -d native/target
prettier --version
cargo nextest --version
cargo machete --version
/opt/comet-python/bin/python -c 'import pyarrow, cloudpickle'
(
  cd native
  export RUSTFLAGS='-Ctarget-cpu=x86-64-v3 -Clink-arg=-fuse-ld=bfd'
  cargo build --frozen --profile ci
  mkdir -p target/release
  cp target/ci/libcomet.so target/release/
)
./mvnw -o -B -Prelease install -DskipTests
(cd spark && ../mvnw -o -B exec:help)
