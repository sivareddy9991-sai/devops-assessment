#!/usr/bin/env bash
  set -euo pipefail

  if [ -z "${1:-}" ]; then
    echo "Usage: $0 <backup-file>"
    exit 1
  fi

  BACKUP_FILE="$1"
  RESTORE_DB="hotel_bookings_restore"

  if [ ! -f "$BACKUP_FILE" ]; then
    echo "Error: backup file not found: $BACKUP_FILE"
    exit 1
  fi

  echo "Dropping existing restore-test database (if any): ${RESTORE_DB}"
  docker exec hotel-booking-db psql -U app_admin -d postgres -c "DROP DATABASE IF EXISTS
  ${RESTORE_DB};"

  echo "Creating fresh database: ${RESTORE_DB}"
  docker exec hotel-booking-db psql -U app_admin -d postgres -c "CREATE DATABASE
  ${RESTORE_DB};"

  echo "Restoring backup into ${RESTORE_DB}..."
  docker exec -i hotel-booking-db psql -U app_admin -d "${RESTORE_DB}" < "$BACKUP_FILE"

  echo "Restore complete. Verify with:"
  echo "  docker exec -it hotel-booking-db psql -U app_admin -d ${RESTORE_DB} -c \"SELECT
  COUNT(*) FROM hotel_bookings;\""