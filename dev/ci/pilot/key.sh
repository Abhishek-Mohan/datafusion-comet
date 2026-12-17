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
# Only dependency inputs belong in the tag. A source-only push must still
# build this commit but should be able to reuse every dependency layer.
common=(dev/ci/pilot/{tools.Dockerfile,tools.sh,deps.Dockerfile,seed.sh,key.sh}
        .github/actions/maven-central-mirror mvnw .mvn pom.xml common/pom.xml)
maven=(':(glob)**/pom.xml' dev/ci/resolve-test-providers.sh)
tag() {
  local role=$1
  shift
  git ls-files -s -- "${common[@]}" "$@" | sha256sum | awk -v role="$role" '{print role "-linux-x64-" $1}'
}
tag native ':(glob)native/**/Cargo.toml' native/Cargo.lock rust-toolchain.toml
tag jvm "${maven[@]}"
tag legacy "${maven[@]}"
tag checks "${maven[@]}"
tag spark "${maven[@]}" dev/ci/pilot/integration.Dockerfile dev/ci/pilot/spark.sh dev/ci/purge-spark-maven.sh dev/diffs/4.1.3.diff
tag iceberg "${maven[@]}" dev/ci/pilot/integration.Dockerfile dev/ci/pilot/iceberg.sh dev/ci/resolve-iceberg.gradle \
  dev/ci/check-iceberg-shards.py dev/diffs/iceberg/1.11.0.diff
