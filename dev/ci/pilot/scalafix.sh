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
bundle=$2
# The app alias asks repo1 for Scala versions even with a mirror (coursier#4103).
coordinate=ch.epfl.scala:scalafix-cli_3.8.2:0.14.6
if [[ $1 == fetch ]]; then
  mkdir -p "$bundle"
  for attempt in 1 2 3; do
    if cp_list=$(timeout -k 10s 120s cs fetch --classpath "$coordinate"); then
      break
    else
      status=$?
    fi
    echo "::warning::Scalafix fetch $attempt failed (exit $status; 124 indicates timeout)"
    if (( attempt == 3 )); then exit "$status"; fi
    sleep $((attempt * 15))
  done
  IFS=: read -r -a jars <<< "$cp_list"
  names=()
  for jar in "${jars[@]}"; do
    name="${#names[@]}-${jar##*/}"
    cp "$jar" "$bundle/$name"
    names+=("$name")
  done
  (cd "$bundle" && sha256sum "${names[@]}" > SHA256SUMS)
fi

(cd "$bundle" && sha256sum --quiet -c SHA256SUMS)
classpath=$(awk -v dir="$bundle" '{printf "%s%s/%s", (NR == 1 ? "" : ":"), dir, $2}' "$bundle/SHA256SUMS")
cli=("${JAVA_HOME_21_X64:-$JAVA_HOME}/bin/java" -cp "$classpath" scalafix.cli.Cli)
case $1 in
  fetch) "${cli[@]}" --version | grep -Fx '0.14.6' ;;
  check) "${cli[@]}" --check --syntactic --config .scalafix-syntactic.conf --exclude '**/target/**' "${3:-spark}" ;;
  *) exit 2 ;;
esac
