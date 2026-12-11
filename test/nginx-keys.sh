#!/bin/bash
# Run inside the image: the gate's configuration with keys as long as real ones (48 and 128
# characters) must pass `nginx -t`. The keys part of start.sh is run as it is.
set -eo pipefail
OVERPASS_KEYS="vught=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n') boxtel=$(printf 'a%.0s' $(seq 128))"
export OVERPASS_KEYS
# as the base image's entrypoint sets them
export OVERPASS_MAX_TIMEOUT=${OVERPASS_MAX_TIMEOUT:-1000s} OVERPASS_MAX_SIZE=${OVERPASS_MAX_SIZE:-1M}
log() { echo "$*"; }
# shellcheck source=/dev/null
source <(sed -n '/^# 1. the keys/,/^echo "limit_req_zone/p' /geofed/start.sh)
# shellcheck disable=SC2016  # envsubst gets the names, not their values
envsubst '${OVERPASS_MAX_TIMEOUT} ${OVERPASS_MAX_SIZE}' </etc/nginx/nginx.conf.template >/etc/nginx/nginx.conf
nginx -t
