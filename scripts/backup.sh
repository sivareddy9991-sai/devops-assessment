#!/usr/bin/env bash
  set -euo pipefail

  TIMESTAMP=$(date +%Y%m%d_%H%M%S)
  BACKUP_DIR="$(dirname "$0")/../backups"
  BACKUP_FILE="${BACKUP_DIR}/hotel_bookings_${TIMESTAMP}.sql"

  mkdir -p "$BACKUP_DIR"

  echo "Creating backup: ${BACKUP_FILE}"

  docker exec hotel-booking-db pg_dump -U app_admin -d hotel_bookings > "$BACKUP_FILE"

  echo "Backup complete: ${BACKUP_FILE}"