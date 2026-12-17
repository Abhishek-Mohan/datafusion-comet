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
cd "${GITHUB_WORKSPACE:?}"
seed=$(mktemp -d "${RUNNER_TEMP:?}/dependencies.XXXXXX")
recipe=dev/ci/pilot
declare -A tags=() refs=()
bash "$recipe/key.sh" > "$seed/tags"
digest() {
  docker buildx imagetools inspect "$1" | awk '$1 == "Digest:" {print $2}'
}
while read -r tag; do
  role=${tag%%-*}
  tags[$role]="$REPOSITORY:$tag"
  if sha=$(digest "${tags[$role]}" 2>"$seed/lookup.log"); then
    [[ $sha =~ ^sha256:[0-9a-f]{64}$ ]]
    refs[$role]="$REPOSITORY@$sha"
    echo "Reusing $role: ${refs[$role]}"
  elif ! grep -Eqi 'not found|manifest unknown|404' "$seed/lookup.log"; then
    # Authentication and transport failures must not trigger a full rebuild.
    cat "$seed/lookup.log" >&2
    exit 1
  fi
done < "$seed/tags"

publish() {
  local role=$1 sha
  if [[ -n ${refs[$role]:-} ]]; then return; fi
  docker tag "comet-$role" "${tags[$role]}"
  docker push "${tags[$role]}"
  sha=$(digest "${tags[$role]}")
  [[ $sha =~ ^sha256:[0-9a-f]{64}$ ]]
  refs[$role]="$REPOSITORY@$sha"
  docker image inspect "comet-$role" --format "$role: {{.Size}} uncompressed bytes" >> "$GITHUB_STEP_SUMMARY"
}

clone() {
  git clone --quiet --no-local "$PWD" "$1"
  git -C "$1" checkout --detach "$GITHUB_SHA"
}

run=(docker run --rm -w /work -v "$RUNNER_TEMP/maven-central-mirror-settings.xml:/mirror.xml:ro"
     -e MVNW_REPOURL -e DEFAULT_ARTIFACT_REPOSITORY -e MAVEN_ARGS='-gs /mirror.xml')
work="$RUNNER_TEMP/verify"
if (( ${#refs[@]} != ${#tags[@]} )); then
  clone "$work"
  if [[ -z ${refs[native]:-} || -z ${refs[jvm]:-} || -z ${refs[legacy]:-} || -z ${refs[checks]:-} ]]; then
    docker build -t comet-tools -f "$recipe/tools.Dockerfile" "$recipe"
    clone "$RUNNER_TEMP/training"
    native_only=0
    if [[ -n ${refs[jvm]:-} && -n ${refs[checks]:-} && -n ${refs[legacy]:-} ]]; then native_only=1; fi
    "${run[@]}" -v "$RUNNER_TEMP/training:/work" -v "$seed:/seed" -e NATIVE_ONLY="$native_only" \
      comet-tools bash "$recipe/seed.sh"
    for role in native jvm legacy checks; do
      if [[ -z ${refs[$role]:-} ]]; then
        docker build -t "comet-$role" --target "$role" -f "$recipe/deps.Dockerfile" "$seed"
      fi
    done
  fi

  # The native build is also the input to training the integration tools.
  # On a partial miss reuse existing immutable base images, not the last tag.
  for role in native jvm; do
    if [[ -n ${refs[$role]:-} ]]; then
      docker pull "${refs[$role]}"
      docker tag "${refs[$role]}" "comet-$role"
    fi
    "${run[@]}" --network=none -v "$work:/work" "comet-$role" bash "$recipe/verify.sh" "$role"
    publish "$role"
    if [[ ${native_only:-0} == 1 && -n ${refs[spark]:-} && -n ${refs[iceberg]:-} ]]; then break; fi
  done
  for role in legacy checks; do
    if [[ -z ${refs[$role]:-} ]]; then
      "${run[@]}" --network=none -v "$work:/work" "comet-$role" bash "$recipe/verify.sh" "$role"
      publish "$role"
    fi
  done

  for role in spark iceberg; do
    if [[ -n ${refs[$role]:-} ]]; then continue; fi
    case $role in
      spark) rev=77bbf77e86ad48f58b5dfbc6ac882b3e70cf1989; patch=4.1.3.diff ;;
      iceberg) rev=6976e020b894f6a6777704df2b8c4458cb291ae9; patch=iceberg/1.11.0.diff ;;
    esac
    checkout="$RUNNER_TEMP/apache-$role"
    git init -q "$checkout"
    git -C "$checkout" fetch --depth=1 "https://github.com/apache/$role.git" "$rev"
    git -C "$checkout" checkout -b prepared "$rev"
    git -C "$checkout" apply "$PWD/dev/diffs/$patch"
    mounts=(-v "$work:/work"
            -v "$HOME/.sbt/repositories:/root/.sbt/repositories:ro"
            -v "$HOME/.gradle/init.d/maven-central-mirror.gradle:/root/.gradle/init.d/maven-central-mirror.gradle:ro")
    "${run[@]}" "${mounts[@]}" -v "$checkout:/work/apache-$role" -v "$seed:/seed" comet-jvm bash "$recipe/$role.sh"
    if find "$seed/$role" -type f \( -iname '*SNAPSHOT*.jar' -o -name 'comet-*.jar' \) -print -quit | grep -q .; then
      echo "::error::Unexpected project output in the $role dependency store"
      exit 1
    fi
    docker build -t "comet-$role" --target "$role" -f "$recipe/integration.Dockerfile" "$seed"
    # Verify with a fresh external checkout; no sbt analysis or Gradle task outputs.
    git clone --quiet --no-local "$checkout" "$checkout-verify"
    test "$(git -C "$checkout-verify" rev-parse HEAD)" = "$rev"
    git -C "$checkout-verify" apply "$PWD/dev/diffs/$patch"
    "${run[@]}" --network=none "${mounts[@]}" -v "$checkout-verify:/work/apache-$role" "comet-$role" bash "$recipe/$role.sh"
    publish "$role"
  done
fi

for role in native jvm legacy checks spark iceberg; do
  echo "$role ${refs[$role]}"
done > "$seed/refs"
python3 - "$seed/refs" <<'PY' >> "$GITHUB_OUTPUT"
import json, sys
with open(sys.argv[1]) as f:
    print('image=' + json.dumps(dict(line.split() for line in f), separators=(',', ':')))
PY
