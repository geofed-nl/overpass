#!/bin/sh
# Rebuild the Overpass database from a fresh OpenStreetMap extract, keeping only the objects
# that link to a website, and swap it in. Overpass keeps answering while the new one is built;
# the swap itself takes a few seconds. Run it from this directory, by hand or weekly (systemd/).
#
#   ./refresh.sh            download (if Geofabrik has a newer extract), filter, build, swap
#   ./refresh.sh --force    also when the extract hasn't changed
set -eu
cd "$(dirname "$0")"
[ -f .env ] && . ./.env

IMAGE=${OVERPASS_IMAGE:-docker.io/wiktorn/overpass-api:v0.7.62.11}
EXTRACT_URL=${EXTRACT_URL:-https://download.geofabrik.de/europe/netherlands-latest.osm.pbf}
# what geofed asks for (geofed/osm.py): objects with one of these tags. Ways and relations
# come with the nodes they are made of, so Overpass can give their centre.
FILTER=${FILTER:-nwr/website nwr/contact:website nwr/url}
DOCKER=${DOCKER:-docker}
FORCE=${1:-}

log() { echo "$(date '+%F %T') $*"; }
mkdir -p data/extract data/db

# 1. the extract, only when Geofabrik has a newer one (-z: If-Modified-Since our copy)
log "extract: $EXTRACT_URL"
rm -f data/extract/download.part
curl -sSfL -R -z data/extract/source.osm.pbf -o data/extract/download.part "$EXTRACT_URL"
if [ -s data/extract/download.part ]; then
    mv data/extract/download.part data/extract/source.osm.pbf
    log "extract: new, $(du -h data/extract/source.osm.pbf | cut -f1)"
elif [ "$FORCE" != "--force" ] && [ -f data/db/init_done ]; then
    rm -f data/extract/download.part
    log "extract: unchanged, nothing to do (--force rebuilds anyway)"
    exit 0
fi
rm -f data/extract/download.part

# 2. only the objects with a website (seconds; tens of MB instead of over a GB)
log "filter: $FILTER"
# shellcheck disable=SC2086
$DOCKER run --rm --entrypoint osmium -v "$PWD/data/extract:/extract" "$IMAGE" \
    tags-filter -O -o /extract/filtered.new.osm.pbf /extract/source.osm.pbf $FILTER
mv data/extract/filtered.new.osm.pbf data/extract/filtered.osm.pbf

# 3. a new database next to the one in use
log "build: data/db.new"
rm -rf data/db.new && mkdir -p data/db.new
$DOCKER run --rm -v "$PWD/data/db.new:/db" -v "$PWD/data/extract:/extract:ro" \
    -e OVERPASS_MODE=init -e OVERPASS_META=no -e OVERPASS_USE_AREAS=false \
    -e OVERPASS_STOP_AFTER_INIT=true -e OVERPASS_PLANET_URL=file:///extract/filtered.osm.pbf \
    -e "OVERPASS_PLANET_PREPROCESS=mv /db/planet.osm.bz2 /db/planet.osm.pbf && osmium cat -o /db/planet.osm.bz2 /db/planet.osm.pbf && rm /db/planet.osm.pbf" \
    "$IMAGE" >data/build.log 2>&1 || { log "build failed, see data/build.log; the old database stays"; exit 1; }
[ -f data/db.new/init_done ] || { log "build incomplete, see data/build.log; the old database stays"; exit 1; }

# 4. swap: stop Overpass, put the new database in place, start it again
log "swap"
running=$($DOCKER compose ps -q overpass 2>/dev/null || true)
[ -n "$running" ] && $DOCKER compose stop overpass
rm -rf data/db.old
mv data/db data/db.old
mv data/db.new data/db
[ -n "$running" ] && $DOCKER compose start overpass
rm -rf data/db.old
log "done: $(du -sh data/db | cut -f1) database from the extract of $(date -r data/extract/source.osm.pbf '+%F %T')"
