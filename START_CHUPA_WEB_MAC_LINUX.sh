#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")"
chmod +x ./gradlew
./gradlew runWeb
