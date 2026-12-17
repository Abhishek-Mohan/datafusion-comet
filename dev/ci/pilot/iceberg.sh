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
git config --global --add safe.directory /work/apache-iceberg
./mvnw -o -B clean install -Prelease -DskipTests -Pspark-4.1 -Pscala-2.13
rm -rf /root/.m2/repository/org/apache/parquet
cd apache-iceberg
if [[ ${COMET_ICEBERG_SEED:-} ]]; then
  cp /opt/iceberg-tools/gradle-wrapper.jar gradle/wrapper/
  offline=(--offline)
else
  curl --retry 3 --max-time 30 -fsSL https://raw.githubusercontent.com/gradle/gradle/v8.14.4/gradle/wrapper/gradle-wrapper.jar \
    -o gradle/wrapper/gradle-wrapper.jar
  echo '7d3a4ac4de1c32b59bc6a4eb8ecb8e612ccd0cf1ae1e99f66902da64df296172  gradle/wrapper/gradle-wrapper.jar' | sha256sum -c -
  python3 ../dev/ci/check-iceberg-shards.py --gradle "$PWD/gradlew" --resolve-only
  offline=()
fi
ENABLE_COMET=true ENABLE_COMET_ONHEAP=true COMET_ICEBERG_DATA_FILE_CONCURRENCY_LIMIT=1 \
  ./gradlew "${offline[@]}" --no-daemon --dry-run --init-script ../dev/ci/resolve-iceberg.gradle \
  -DsparkVersions=4.1 -DscalaVersion=2.13 -DflinkVersions= -DkafkaVersions= \
  :iceberg-spark:iceberg-spark-4.1_2.13:test \
  :iceberg-spark:iceberg-spark-extensions-4.1_2.13:test \
  :iceberg-spark:iceberg-spark-runtime-4.1_2.13:integrationTest -Pquick=true -x javadoc
if [[ ${COMET_ICEBERG_SEED:-} ]]; then exit 0; fi

mkdir -p /seed/iceberg
cp gradle/wrapper/gradle-wrapper.jar /seed/iceberg/
cp -a "$GRADLE_USER_HOME"/{wrapper/dists,caches/modules-2} /seed/iceberg/
find /seed/iceberg \( -name '*.lock' -o -name '*.lck' -o -name 'gc.properties' \) -delete
