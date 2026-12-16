# znuny-container
Znuny container image (unofficial)

Many thanks to https://github.com/effizienzwerk/docker-otrs

## Configuration
| Name | Description | Default value |
|----|-----|------|
| ZNUNY_FQDN | FQDN of the znuny application is reachable | |
| ZNUNY_HOSTNAME | Hostname of the znuny application container | |
| ZNUNY_DB_TYPE | Database type: `mysql`, `mariadb` or `postgresql` | mysql |
| ZNUNY_DB_HOST | Database hostname | localhost |
| ZNUNY_DB_PORT | Database port | 3306 (MySQL/MariaDB), 5432 (PostgreSQL) |
| ZNUNY_DB_NAME | Database name | znuny |
| ZNUNY_DB_USER | Database username | app_znuny |
| ZNUNY_DB_PASSWORD | Database password | changeme |
| ZNUNY_DB_USER_HOST | Host part of the MySQL/MariaDB account (`'user'@'host'`) | % |
| ZNUNY_DB_ADMIN_USER | Admin account used to create the database and user on first start (falls back to `MYSQL_ROOT_USER`) | root (MySQL/MariaDB), postgres (PostgreSQL) |
| ZNUNY_DB_ADMIN_PASSWORD | Password of the admin account (falls back to `MYSQL_ROOT_PASSWORD`) | |
| ZNUNY_BACKUP_ENABLED | Enable (`yes`) or disable (`no`) the scheduled backup. Also accepts `true`/`false`, `1`/`0`, `on`/`off` | yes |
| ZNUNY_BACKUP_TIME | Cron expression for the scheduled backup. The value `disable` is **deprecated**: it still disables the backup but logs a warning and will be removed in a future release – use `ZNUNY_BACKUP_ENABLED=no` instead | `0 4 * * *` |
| ZNUNY_BACKUP_TYPE | Backup type passed to Znuny's `backup.pl` (`fullbackup`, `nofullbackup`, `dbonly`) | fullbackup |
| ZNUNY_BACKUP_COMPRESSION | Compression of the database dump (`gzip`, `bzip2`) | gzip |
| ZNUNY_BACKUP_ROTATION | Delete backups older than this number of days | 30 |
| ZNUNY_BACKUP_STOP_SERVICES | Stop Apache and the Znuny daemon while the backup runs (`yes`/`no`) | yes |

### Backups

Backups are written to `/var/znuny/backups` – mount a volume there (see
[docker-compose.yml](docker-compose.yml)). The schedule is run by
[supercronic](https://github.com/aptible/supercronic) as the unprivileged `znuny` user
(regular `cron` cannot run without root). The directory must be writable by UID 999 (`znuny`):
named volumes inherit this from the image, for bind mounts run `chown 999:999` on the host directory.
The backup checks this before stopping Apache and the Znuny daemon, and restarts both even when
the backup fails. Disable the scheduled backup with
`ZNUNY_BACKUP_ENABLED=no`; a manual backup is always possible:

```bash
docker compose exec znuny /znuny_backup.sh
```

### Supported databases

| Database | Versions | Notes |
|----|-----|------|
| MySQL | 8.0 and newer (incl. 8.4 LTS) | Database is created with `utf8mb4` / `utf8mb4_unicode_ci` |
| MariaDB | 10.3 and newer | |
| PostgreSQL | 12 and newer | `pg_dump` client version 18 (build arg `POSTGRESQL_CLIENT_VERSION`) |

The server version is checked on container start; unsupported versions (e.g. MySQL 5.7)
abort the start with an error. Oracle is not supported by this image.

**Managed MySQL (e.g. DigitalOcean):** some providers set `sql_require_primary_key = ON`.
Znuny's schema contains a table without a primary key (`pm_process_preferences`). On first start
the container handles this automatically:

- If `ZNUNY_DB_ADMIN_USER` has the `SESSION_VARIABLES_ADMIN` privilege, the setting is disabled
  for the schema import only.
- Otherwise (e.g. `doadmin` on DigitalOcean), tables without a primary key get an invisible
  auto-increment primary key column `my_row_id` (MySQL 8.0.23 or newer). Znuny doesn't see this column.

Znuny add-on packages and upgrades can also create tables without a primary key later, and those
fail while the setting is on. It is therefore still recommended to disable `sql_require_primary_key`
on the cluster (DigitalOcean: `PATCH /v2/databases/<cluster-id>/config` with
`{"config": {"sql_require_primary_key": false}}`).

See [docker-compose.yml](docker-compose.yml) (MariaDB) and
[docker-compose.postgresql.yml](docker-compose.postgresql.yml) (PostgreSQL) for examples.
