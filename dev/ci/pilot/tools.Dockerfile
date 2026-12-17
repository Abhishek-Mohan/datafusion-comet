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

FROM eclipse-temurin:17-jdk-jammy@sha256:8fa8154a51eb54bcc7d2579576ed1003beeb81e1efd6b9b2e2bee92d3e42ece3 AS java17
FROM eclipse-temurin:21-jdk-jammy@sha256:d8f38a1b0dd10ea48bfdd161614157d29ef6154ca86371446dcd54cadcda8faf AS java21
FROM amd64/rust@sha256:52b1275efbe95e0d9566d3a061add33707dbb31e4c3c12ff45671a2958c1fc3b AS rust
FROM rust AS generators
RUN apt-get -o Acquire::Retries=3 update && apt-get install -y yacc bison flex gcc-12 g++-12 && \
    update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-12 120 --slave /usr/bin/g++ g++ /usr/bin/g++-12
RUN git clone https://github.com/databricks/tpcds-kit.git /tpcds && cd /tpcds/tools && \
    git checkout 1b7fb7529edae091684201fab142d956d6afd881 && make OS=LINUX
RUN git clone https://github.com/databricks/tpch-dbgen.git /tpch && cd /tpch && \
    git checkout 6985da461c641fd0d255b214f2d693f1bf08bc33 && \
    git checkout 0469309147b42abac8857fa61b4cf69a6d3128a8 -- bm_utils.c && make

FROM rust
COPY --from=generators /tpch/dbgen /tpch/dists.dss /opt/tpch/
COPY --from=generators /tpcds/tools/dsdgen /tpcds/tools/tpcds.idx /opt/tpcds/
COPY --from=java17 /opt/java/openjdk /opt/jdk17
COPY --from=java21 /opt/java/openjdk /opt/jdk21
ENV JAVA_HOME=/opt/jdk17 PATH=/opt/jdk17/bin:$PATH MAVEN_USER_HOME=/root/.m2
RUN apt-get -o Acquire::Retries=3 update && \
    apt-get -o Acquire::Retries=3 install -y --no-install-recommends clang protobuf-compiler python3-dev python3-venv && \
    rm -rf /var/lib/apt/lists/* && \
    rustup toolchain install stable --profile minimal --component rustfmt,clippy,rust-analyzer && \
    rustup default stable && java -version && protoc --version
COPY tools.sh /tmp/tools.sh
RUN bash /tmp/tools.sh
