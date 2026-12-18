# SmartBooking — Backup and Disaster Recovery

## 1. Objective

This document describes the backup and disaster recovery strategy implemented to protect SmartBooking reservation data against accidental deletion, container failures and data loss.

The strategy focuses on data persistence, backup consistency, integrity verification and automated recovery.

## 2. Data Persistence Architecture

SmartBooking uses Redis as its primary data store.

The Redis persistence configuration includes:

- Append-Only File (AOF) persistence.
- A dedicated Docker named volume.
- Persistent storage mounted at `/data`.
- Password-based authentication.
- An isolated backend network.

The local Docker volume is named `deployment_redis-data`.

Data remains available after container removal and recreation, provided that the persistent volume is preserved.

## 3. Backup Strategy

SmartBooking implements an offline backup strategy to ensure data consistency.

The backup procedure consists of:

1. Stopping incoming application traffic.
2. Stopping the application containers.
3. Gracefully stopping Redis.
4. Mounting the Redis volume in an isolated temporary container.
5. Creating a compressed archive.
6. Generating a SHA-256 checksum.
7. Verifying backup integrity.
8. Restarting the application.
9. Validating application availability.

The source volume is mounted in read-only mode during the backup operation.

## 4. Backup Automation

The backup procedure is automated using the following Bash script:

`scripts/backup.sh`

### Usage

```bash
bash scripts/backup.sh deployment_redis-data ./backups
```

The script:

- Verifies that the source volume exists.
- Rejects backups of volumes used by running containers.
- Creates timestamped backup archives.
- Uses an isolated Alpine container without network access.
- Generates and verifies SHA-256 checksums.
- Reports the backup location.

Application shutdown and restart are performed separately by the operator.

### Generated Files

```text
backups/
├── deployment_redis-data-20261217-192225.tar.gz
└── deployment_redis-data-20261217-192225.tar.gz.sha256
```

Backup files are excluded from Git version control.

## 5. Restoration Automation

The restoration procedure is automated using:

`scripts/restore.sh`

### Usage

```bash
bash scripts/restore.sh \
  backups/deployment_redis-data-20261217-192225.tar.gz \
  smartbooking-auto-restore
```

The script:

- Verifies that the archive and checksum files exist.
- Validates archive integrity.
- Rejects restoration into an existing volume.
- Creates a dedicated recovery volume.
- Extracts the backup while preserving file permissions.
- Prepares the restored volume for recovery validation.

The original database volume remains unchanged.

## 6. Recovery Validation

An isolated Redis container was created using the restored volume.

The recovery environment was configured without external network access to prevent interference with the running application.

The following commands were used to validate the recovered database:

```bash
docker exec smartbooking-auto-test redis-cli ping

docker exec smartbooking-auto-test redis-cli DBSIZE

docker exec smartbooking-auto-test redis-cli --scan --pattern "booking:*"
```

### Recovery Results

| Validation | Expected | Actual | Status |
|---|---|---|---|
| Redis connectivity | PONG | PONG | Passed |
| Redis key count | 17 | 17 | Passed |
| Reservation records | 5 | 5 | Passed |
| Backup checksum | Valid | Valid | Passed |
| Existing volume protection | Restoration rejected | Restoration rejected | Passed |
| Active volume protection | Backup rejected | Backup rejected | Passed |
| Original application health | Healthy | Healthy | Passed |

The restored database contained five reservation records and twelve reservation slot keys.

All five expected reservation references were recovered.

## 7. Disaster Recovery Scenarios

| Scenario | Recovery Strategy |
|---|---|
| Application container failure | Recreate the application container |
| Redis container failure | Recreate Redis using the existing persistent volume |
| Accidental volume deletion | Restore from a verified backup |
| Backup corruption | Reject the invalid archive and select another verified backup |
| Host failure | Recover using a backup stored on an independent host |
| Unauthorized data modification | Investigate the incident and restore a trusted recovery point |

Host-level recovery requires off-site backup storage, which has not yet been implemented.

## 8. Recovery Objectives

### Recovery Point Objective (RPO)

RPO defines the maximum acceptable amount of data loss measured in time.

The current manual backup strategy provides a recovery point corresponding to the most recent successful backup.

### Recovery Time Objective (RTO)

RTO defines the maximum acceptable duration of service interruption following an incident.

Recovery time depends on infrastructure availability, backup size, restoration duration and application validation.

Formal RPO and RTO targets have not yet been established or measured.

## 9. Security Considerations

The backup and recovery process implements:

- Read-only access to the source volume.
- Network isolation during backup and restoration.
- SHA-256 integrity verification.
- Protection against accidental volume overwriting.
- Separation between production and recovery volumes.
- Exclusion of backup files from version control.

SHA-256 verification provides integrity checking but does not encrypt backup data or independently authenticate its origin.

## 10. Known Limitations

The current backup implementation has the following limitations:

- Backups are stored locally.
- Backup archives are not encrypted.
- Backup scheduling is manual.
- No automated retention policy is implemented.
- Offline backups require temporary application downtime.
- Redis remains a single point of failure.
- The automation scripts have been tested locally on Windows using Git Bash but require additional Linux validation.
- Recovery testing verified key counts and reservation references rather than every stored value.

## 11. Future Improvements

- Automated backup scheduling.
- Encrypted backup archives.
- Azure Blob Storage integration.
- Off-site backup replication.
- Automated backup retention.
- Periodic disaster recovery exercises.
- Recovery time monitoring.
- Backup failure notifications.
- Redis high availability.

## 12. Conclusion

SmartBooking successfully implements and validates persistent storage, automated offline backups, archive integrity verification and isolated data recovery.

The implemented procedures provide a foundation for a more comprehensive disaster recovery strategy in future distributed and cloud environments.
