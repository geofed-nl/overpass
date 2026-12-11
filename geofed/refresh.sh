#!/bin/bash
# Runs next to Overpass (supervisord): every REFRESH_DAYS days a new database from a fresh
# extract, built next to the one in use and swapped in. Overpass keeps answering while the new
# one is built; the swap takes a few seconds. REFRESH_DAYS=0: never.
# `touch /db/rebuild` rebuilds at the next check (within the hour), also from an unchanged extract.
days=${REFRESH_DAYS:-7}
check=${REFRESH_CHECK:-3600}   # seconds between checks
log() { echo "$(date '+%F %T') geofed: $*"; }
if [[ ! "$days" =~ ^[0-9]+$ ]] || [[ "$days" == 0 ]]; then
	log "no refresh (REFRESH_DAYS=$days)"
	exec sleep infinity
fi

later() { # try again in $1 seconds, by moving the time of the last build
	echo $(($(date +%s) - days * 86400 + $1)) >/db/extract/built_at
}

while true; do
	sleep "$check"
	built=$(cat /db/extract/built_at 2>/dev/null || echo 0)
	if [[ -f /db/rebuild ]]; then
		log "rebuild asked for (/db/rebuild)"
		rm -f /db/rebuild
		/geofed/build.sh /db/next
	elif (($(date +%s) - built >= days * 86400)); then
		/geofed/build.sh /db/next --if-new
	else
		continue
	fi
	case $? in
	0) ;;
	3) later 86400; continue ;; # Geofabrik has nothing newer: ask again tomorrow
	*) log "refresh failed, the database in use stays; trying again in 6 hours"; later 21600; continue ;;
	esac

	log "swap"
	supervisorctl stop overpass_dispatch
	rm -rf /db/old
	mv /db/db /db/old
	mv /db/next /db/db
	supervisorctl start overpass_dispatch
	rm -rf /db/old
	date +%s >/db/extract/built_at
	log "refreshed: data of $(cat /db/extract/version)"
done
