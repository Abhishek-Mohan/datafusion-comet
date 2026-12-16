#!/bin/bash
#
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
#

set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 <source-tarball>" >&2
  exit 1
fi

source_tarball=$1
if [ ! -f "${source_tarball}" ]; then
  echo "Source tarball does not exist: ${source_tarball}" >&2
  exit 1
fi

RAT_VERSION=0.16.1
RAT_SHA256=7021c0da25bf92539428427eefbfa1194673b7e4eea7688a17813cb075731431
RELEASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")"; pwd)
work_dir=$(mktemp -d "${TMPDIR:-/tmp}/comet-rat.XXXXXX")
trap 'rm -rf "${work_dir}"' EXIT

rat_jar=${RAT_CACHE_DIR:-${work_dir}}/apache-rat-${RAT_VERSION}.jar
rat_report=${work_dir}/rat.xml
filtered_report=${work_dir}/filtered-rat.txt

if [ ! -f "${rat_jar}" ]; then
  mkdir -p "$(dirname "${rat_jar}")"
  artifact="org/apache/rat/apache-rat/${RAT_VERSION}/apache-rat-${RAT_VERSION}.jar"
  for repo in https://maven-central.storage-download.googleapis.com/maven2 https://repo.maven.apache.org/maven2; do
    if curl --fail --location --connect-timeout 10 --max-time 45 --silent --show-error \
        --output "${work_dir}/download.jar" "${repo}/${artifact}"; then
      mv "${work_dir}/download.jar" "${rat_jar}"
      break
    fi
  done
fi

# A cache hit must verify the same release as a fresh download, including on macOS.
python3 - "${rat_jar}" "${RAT_SHA256}" <<'PY'
import hashlib
from pathlib import Path
import sys

jar = Path(sys.argv[1])
if not jar.is_file():
    sys.exit(f"Could not download {jar.name} from the mirror or Maven Central")
if hashlib.sha256(jar.read_bytes()).hexdigest() != sys.argv[2]:
    sys.exit(f"SHA-256 mismatch for {jar.name}")
PY

java -jar "${rat_jar}" -x "${source_tarball}" > "${rat_report}"

if python3 "${RELEASE_DIR}/check-rat-report.py" \
  "${RELEASE_DIR}/rat_exclude_files.txt" "${rat_report}" > "${filtered_report}"; then
  echo "No unapproved licenses"
else
  cat "${filtered_report}"
  echo "Apache RAT found unapproved licenses" >&2
  exit 1
fi
