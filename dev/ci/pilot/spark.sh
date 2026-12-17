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
git config --global --add safe.directory /work/apache-spark
./mvnw -o -B clean install -Prelease -DskipTests -Pspark-4.1
bash dev/ci/purge-spark-maven.sh
cd apache-spark
rm -rf /root/.m2/repository/org/apache/parquet
if [[ ${COMET_SPARK_SEED:-} ]]; then
  cp /opt/spark-tools/sbt-launch-*.jar build/
  export COURSIER_MODE=offline
  offline=(-Dsbt.offline=true)
else
  curl --retry 3 --max-time 60 -fsSL "${DEFAULT_ARTIFACT_REPOSITORY}org/scala-sbt/sbt-launch/1.11.7/sbt-launch-1.11.7.jar" \
    -o build/sbt-launch-1.11.7.jar
  echo 'f92a2095ac75008764fe3b2b793ffe624c4fbef5bfd9b0022e4bc2daf668c651  build/sbt-launch-1.11.7.jar' | sha256sum -c -
  offline=()
fi
NOLINT_ON_COMPILE=true ENABLE_COMET=true build/sbt "${offline[@]}" -Dsbt.log.noformat=true -mem 3072 \
  'core/scalaCompilerBridgeBinaryJar' 'core/protocExecutable' \
  'catalyst/Test/update' 'sql/Test/update' 'hive/Test/update'
if [[ ${COMET_SPARK_SEED:-} ]]; then exit 0; fi

mkdir -p /seed/spark /root/.ivy2/cache
cp -a build/sbt-launch-*.jar /seed/spark/
cp -a /root/.sbt/boot /seed/spark/boot
cp -a /root/.ivy2/cache /seed/spark/ivy
cp -a "$COURSIER_CACHE" /seed/spark/coursier
find /seed/spark -name '*.lock' -delete

# sbt-pom-reader uses its own Maven resolver with repository ID "central".
# The base image's "google-maven-central" record alone makes a cached parent
# POM unavailable to that resolver. Keep the records produced by Spark itself.
python3 - <<'PY'
from pathlib import Path
from shutil import copy2

repository = Path('/root/.m2/repository')
destination = Path('/seed/spark/poms')
destination.mkdir()
for marker in repository.rglob('_remote.repositories'):
    relative = marker.parent.relative_to(repository)
    if relative.parts[:3] == ('org', 'apache', 'datafusion') or 'SNAPSHOT' in str(relative):
        continue
    records = marker.read_text().splitlines()
    for pom in marker.parent.glob('*.pom'):
        if f'{pom.name}>central=' in records:
            target = destination / relative
            target.mkdir(parents=True, exist_ok=True)
            copy2(pom, target)
            copy2(marker, target)
            print(f'Preserving sbt-pom-reader input: {relative / pom.name}')
PY
