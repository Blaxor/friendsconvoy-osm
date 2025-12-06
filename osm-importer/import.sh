#!/usr/bin/env bash
set -euo pipefail

PGHOST="${POSTGRES_HOST:-osm-database}"
PGUSER="${POSTGRES_USER:-postgres}"
PGPASSWORD="${PGPASSWORD:-example}"
PGDB="${POSTGRES_DB:-gis}"
PBF_PATH="${PBF_PATH:-/data/romania-251205.osm.pbf}"
OSM2PG_OPTS="${OSM2PG_OPTS:---slim --hstore --number-processes 2}"

export PGPASSWORD

echo "Waiting for Postgres on ${PGHOST}..."
until pg_isready -h "${PGHOST}" -U "${PGUSER}" -d "${PGDB}" >/dev/null 2>&1; do
  sleep 2
done

# create DB if missing (usually created by image)
if ! psql -h "${PGHOST}" -U "${PGUSER}" -lqt | cut -d \| -f 1 | grep -qw "${PGDB}"; then
  echo "Creating database ${PGDB}..."
  psql -h "${PGHOST}" -U "${PGUSER}" -c "CREATE DATABASE \"${PGDB}\";"
fi

# ensure PostGIS extension
psql -h "${PGHOST}" -U "${PGUSER}" -d "${PGDB}" -c "CREATE EXTENSION IF NOT EXISTS postgis;" || true

MARKER="/data/.osm_imported"
if [ -f "${MARKER}" ]; then
  echo "Marker found, import already done. Exiting."
  exit 0
fi

if [ ! -f "${PBF_PATH}" ]; then
  echo "PBF not found at ${PBF_PATH}. Exiting."
  exit 1
fi

# check for existing OSM tables
if psql -h "${PGHOST}" -U "${PGUSER}" -d "${PGDB}" -c "\dt" | grep -q "planet_osm"; then
  echo "OSM tables present. Writing marker and exiting."
  touch "${MARKER}"
  exit 0
fi

echo "Running osm2pgsql..."
osm2pgsql --create --database "${PGDB}" --username "${PGUSER}" --host "${PGHOST}" ${OSM2PG_OPTS} "${PBF_PATH}"

touch "${MARKER}"
echo "Import finished."