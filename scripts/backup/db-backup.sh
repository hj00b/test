#!/bin/bash

##############################################################################
# Database Backup Script
# Usage: ./db-backup.sh
##############################################################################

set -e

# Configuration
BACKUP_DIR="/opt/app/backups/postgres"
DB_CONTAINER="prod-postgres"
DB_NAME="${DB_NAME:-appdb}"
DB_USER="${DB_USER:-postgres}"
RETENTION_DAYS=7
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="$BACKUP_DIR/${DB_NAME}_${TIMESTAMP}.sql.gz"

# Create backup directory
mkdir -p "$BACKUP_DIR"

# Perform backup
echo "Starting database backup..."
docker exec "$DB_CONTAINER" pg_dump -U "$DB_USER" "$DB_NAME" | gzip > "$BACKUP_FILE"

if [ $? -eq 0 ]; then
    echo "Backup completed successfully: $BACKUP_FILE"

    # Get file size
    SIZE=$(du -h "$BACKUP_FILE" | cut -f1)
    echo "Backup size: $SIZE"

    # Delete old backups
    echo "Cleaning up backups older than $RETENTION_DAYS days..."
    find "$BACKUP_DIR" -name "${DB_NAME}_*.sql.gz" -mtime +$RETENTION_DAYS -delete

    # Optional: Upload to S3
    # aws s3 cp "$BACKUP_FILE" "s3://your-backup-bucket/postgres/"

    echo "Backup process completed!"
else
    echo "Backup failed!"
    exit 1
fi
