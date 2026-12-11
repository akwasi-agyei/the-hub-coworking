#!/bin/sh
# Initialize a fresh PostgreSQL database from the repository files.
set -eu
cd "$(dirname "$0")"

PGHOST="${PGHOST:-localhost}" \
PGPORT="${PGPORT:-5432}" \
PGUSER="${PGUSER:-hub_owner}" \
PGDATABASE="${PGDATABASE:-the_hub}" \
psql -X -v ON_ERROR_STOP=1 -f schema.sql -f seed.sql -f invoice_review.sql
