# PostgreSQL backup and recovery

The local Compose project persists PostgreSQL data in the `postgres-data` volume. The volume is not a backup: it remains vulnerable to disk failure, accidental volume removal, and corrupted data. These scripts create a per-database custom-format `pg_dump` archive and a SHA-256 manifest. They do not upload, rotate, or delete backups.

Backups can contain user and training data. Keep `.local-backups` out of source control, restrict access to its files, and copy backups to a separately protected location before relying on them for disaster recovery.
Only restore archives from trusted sources. The checksum detects accidental corruption; it does not authenticate who created the archive.

## Create a backup

Start the local PostgreSQL service, then locate its container:

```powershell
docker compose ps -q postgres
```

Back up each application database separately. For example:

```powershell
.\backup-postgres.ps1 `
  -PostgresContainer <container-id> `
  -Database training_db `
  -DatabaseUser fitflow
```

Repeat for `nutrition_db`, `notification_db`, `saga_orchestrator`, `trains_db`, and `recommendation_db`. Supply an explicit output directory with `-OutputDirectory` to keep backup artifacts outside the checkout. The command streams the archive directly from the container, writes it atomically, records the source version and database in a manifest, and prints its SHA-256.

## Restore without overwriting existing data

Restore into a **new, isolated PostgreSQL test environment**, never into the Compose application container or a volume containing user data. The script rejects a container with a persistent mount at the PostgreSQL data path, requires a new target name beginning with `fitflow_restore_`, checks the manifest and archive checksum, validates the archive, and refuses to overwrite an existing database.

```powershell
.\restore-postgres.ps1 `
  -PostgresContainer <isolated-test-container-id> `
  -DatabaseUser fitflow `
  -TargetDatabase fitflow_restore_training `
  -BackupFile <path-to-training_db.dump>
```

The restored database is retained if a restore fails so it can be diagnosed; the script does not silently drop it or alter another database. A second attempt must use a different target name. Before cutover, run application-specific row-count and business-integrity checks against the restored database. Only switch the Compose services to it after those checks pass and a separate, reviewed cutover plan is in place.

## Verify recovery regularly

Use an isolated PostgreSQL container with no persistent host or named volumes. Restore one archive into a new database, verify its manifest and checksum, then compare known row counts or business invariants with the source snapshot. Keep the test environment isolated from application traffic. The CI workflow exercises this path with a synthetic fixture; it is not a substitute for scheduled backups or a tested off-machine copy.

`pg_dump` produces a consistent logical snapshot for one database. Separate database archives are not a single cross-database transaction, and these scripts do not back up PostgreSQL roles, cluster-wide settings, or Docker volumes. Recreate local roles and configuration from the checked-in Compose/init scripts before restoring application databases. They provide recoverable logical backups, not an exactly-once or point-in-time recovery guarantee.
