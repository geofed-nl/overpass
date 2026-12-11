#!/bin/bash
# Runs at every start, before Overpass (the image's /docker-entrypoint-initdb.d): the keys for
# the gate, and on the first start the database.
set -eo pipefail
log() { echo "$(date '+%F %T') geofed: $*"; }

# 1. the keys: OVERPASS_KEYS (or the file OVERPASS_KEYS_FILE, e.g. a Docker secret) holds
#    name=key pairs, separated by spaces, commas or new lines: "vught=3f9c… boxtel=81ab…"
keys=${OVERPASS_KEYS:-}
if [[ -n "${OVERPASS_KEYS_FILE:-}" ]]; then
	keys="$keys $(cat "$OVERPASS_KEYS_FILE")"
fi
: >/etc/nginx/keys.map
n=0
for pair in ${keys//,/ }; do
	name=${pair%%=*} key=${pair#*=}
	# only plain names and keys: they go into nginx's configuration
	if [[ "$pair" != *=* || ! "$name" =~ ^[A-Za-z0-9_.-]{1,64}$ || ! "$key" =~ ^[A-Za-z0-9_-]{16,128}$ ]]; then
		log "OVERPASS_KEYS: skipped an entry: use name=key, a key of at least 16 letters, digits, - or _"
		continue
	fi
	echo "\"Bearer $key\" $name;" >>/etc/nginx/keys.map
	n=$((n + 1))
done
[[ $n -gt 0 ]] || log "no keys (OVERPASS_KEYS): only this container itself can query Overpass"
log "$n keys"

# how much each key may ask: 30 queries a minute by default, bursts of 20
rate=${OVERPASS_KEY_RATE:-30r/m}
[[ "$rate" =~ ^[0-9]+r/[sm]$ ]] || { log "OVERPASS_KEY_RATE must look like 30r/m, not $rate"; exit 1; }
echo "limit_req_zone \$client zone=perclient:1m rate=$rate;" >/etc/nginx/geofed-limits.conf

# 2. the first start: build the database (the image's own init then has nothing to do)
if [[ ! -f /db/init_done ]]; then
	log "no database yet: building it (downloading the extract takes a few minutes)"
	/geofed/build.sh /db/db
	touch /db/init_done
	date +%s >/db/extract/built_at
fi
