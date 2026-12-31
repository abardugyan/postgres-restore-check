#!/usr/bin/env bash
# Self-contained restore rehearsal. No access to existing databases is needed.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
export PATH="${PG_BIN:-$(pg_config --bindir)}:$PATH"
unset PGHOSTADDR PGSERVICE PGOPTIONS PGDATABASE
lab=$(mktemp -d /tmp/restore-demo.XXXXXXXX)
export PGHOST="$lab" PGUSER="$(id -un)" PGPORT=55439
cleanup() {
    if [[ -f "$lab/data/postmaster.pid" ]]; then
        pg_ctl -D "$lab/data" -m fast -w stop >/dev/null || return 1
    fi
    rm -rf -- "$lab"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
initdb -D "$lab/data" --locale=C -E UTF8 --auth-local=peer --auth-host=reject >/dev/null
echo "listen_addresses = ''" >> "$lab/data/postgresql.conf"
pg_ctl -D "$lab/data" -o "-k $lab -p $PGPORT" -l "$lab/server.log" -w start >/dev/null
createdb source_db
psql -Xq -v ON_ERROR_STOP=1 -d source_db -f seed.sql
pg_dump -Fc -d source_db -f "$lab/orders.dump"

fingerprint() {
    psql -XAt -v ON_ERROR_STOP=1 -d "$1" -f validate.sql
}
expected=$(fingerprint source_db)
echo "Reference: $expected"
verify() {
    local archive=$1 target=$2 actual
    createdb "$target" || return 1
    pg_restore --exit-on-error --single-transaction -d "$target" "$archive" || return 2
    actual=$(fingerprint "$target") || return 3
    [[ "$actual" == "$expected" ]] || return 4
    echo "$target: rows, totals and content match"
}
verify "$lab/orders.dump" restored
# A valid SQL dump can contain stale or incorrect values.
psql -Xq -v ON_ERROR_STOP=1 -d restored -c "UPDATE orders SET amount = amount + 1 WHERE id = 1"
pg_dump -Fc -d restored -f "$lab/stale.dump"
rc=0
verify "$lab/stale.dump" mismatch || rc=$?
[[ $rc == 4 ]] || { echo "Unexpected comparison status: $rc"; exit 1; }
echo "PASS: changed amount detected"
head -c 16 "$lab/orders.dump" > "$lab/short.dump"
rc=0
verify "$lab/short.dump" damaged 2>"$lab/error.log" || rc=$?
[[ $rc == 2 ]] || { echo "Unexpected restore status: $rc"; exit 1; }
head -n 1 "$lab/error.log"
echo "PASS: truncated archive rejected"
