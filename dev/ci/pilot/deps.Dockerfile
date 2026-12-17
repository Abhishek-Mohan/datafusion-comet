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

FROM comet-tools AS native
COPY wrapper /root/.m2/wrapper
COPY common /root/.m2/repository
COPY registry /usr/local/cargo/registry
COPY git-db /usr/local/cargo/git/db
ENV COMET_PILOT=1 CARGO_NET_OFFLINE=true PIP_NO_INDEX=1

# Match the Rust builder's Debian ABI. JVM workers need the JDK and the
# native library from this workflow, not a second copy of LLVM and Rust.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS jvm
RUN apt-get -o Acquire::Retries=3 update && \
    apt-get -o Acquire::Retries=3 install -y --no-install-recommends \
      ca-certificates curl git procps python3 unzip zip libstdc++6 libgomp1 libzstd1 \
      libfontconfig1 libfreetype6 fonts-dejavu-core libsnappy1v5 libatomic1 \
      openssl file bzip2 xz-utils patch rsync netbase iproute2 && rm -rf /var/lib/apt/lists/*
COPY --from=comet-tools /opt/jdk17 /opt/jdk17
COPY --from=comet-tools /opt/tpch /opt/tpch
COPY --from=comet-tools /opt/tpcds /opt/tpcds
ENV JAVA_HOME=/opt/jdk17 PATH=/opt/jdk17/bin:$PATH MAVEN_USER_HOME=/root/.m2 LANG=C.UTF-8 \
    COMET_PILOT=1 COURSIER_CACHE=/root/.cache/coursier/v1 GRADLE_USER_HOME=/root/.gradle
COPY wrapper /root/.m2/wrapper
COPY jvm /root/.m2/repository

FROM jvm AS lint-tools
COPY --from=comet-tools /usr/local/bin/node /usr/local/bin/node
COPY --from=comet-tools /opt/prettier /opt/prettier
RUN ln -s /opt/prettier/bin/prettier.cjs /usr/local/bin/prettier && prettier --version

FROM lint-tools AS legacy
COPY legacy /root/.m2/repository

FROM lint-tools AS checks
COPY --from=comet-tools /opt/jdk21 /opt/jdk21
COPY checks /root/.m2/repository
