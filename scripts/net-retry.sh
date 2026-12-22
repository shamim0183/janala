#!/usr/bin/env bash
# Run a build command; try again (3 more times: after 30 s, 90 s, 180 s) only when a download failed: Maven Central and
# the Gradle portal sometimes answer 429 / 5xx or drop the connection. A real code or test failure stops at once.
#   usage: net-retry.sh ./gradlew assembleRelease --no-daemon
set -uo pipefail
log=$(mktemp)
net='status code (429|5[0-9][0-9])|Too Many Requests|Could not (GET|HEAD) |Connection (reset|refused|timed out)|(Read|connect) timed out|SocketTimeoutException|UnknownHostException|SSLHandshakeException|Remote host terminated the handshake|Premature end of Content-Length|while downloading artifacts from the network'
for wait in ${NET_RETRY_WAITS:-30 90 180} end; do
  "$@" 2>&1 | tee "$log"
  code=${PIPESTATUS[0]}
  [ "$code" -eq 0 ] && exit 0
  if [ "$wait" = end ] || ! grep -Eq "$net" "$log"; then exit "$code"; fi
  echo "::warning::a download failed (network), trying again in ${wait}s"
  sleep "$wait"
done
