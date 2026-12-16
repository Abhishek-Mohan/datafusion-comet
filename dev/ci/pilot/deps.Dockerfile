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

FROM comet-tools
COPY wrapper /root/.m2/wrapper
COPY repository /root/.m2/repository
COPY registry /usr/local/cargo/registry
COPY git-db /usr/local/cargo/git/db
ENV COMET_PILOT=1 CARGO_NET_OFFLINE=true PIP_NO_INDEX=1 NPM_CONFIG_OFFLINE=true \
    COURSIER_CACHE=/root/.cache/coursier/v1 GRADLE_USER_HOME=/root/.gradle
