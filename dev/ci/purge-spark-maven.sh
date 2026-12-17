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
# A POM without its JAR masks the remote module in Coursier's mavenLocal.
# Only run inside the disposable Linux builder, before resolving Spark.
[[ -n ${GITHUB_ACTIONS:-} || ( $PWD == /work && -f /.dockerenv ) ]] || exit 2
for repo in "$HOME/.m2/repository" /root/.m2/repository; do
  [ -d "$repo" ] || continue
  find "$repo" -name '*.pom' | while read -r pom; do
    jar="${pom%.pom}.jar"
    [ -f "$jar" ] && continue
    grep -q '<packaging>jar</packaging>\|<packaging>bundle</packaging>' "$pom" 2>/dev/null || continue
    rm -f "$pom" "${pom}.sha1" "${pom%.pom}.pom.lastUpdated" "$(dirname "$pom")/_remote.repositories"
  done
done
