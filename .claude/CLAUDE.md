# CLAUDE.md – znuny-container

Unofficial container image for [Znuny](https://www.znuny.org) (open-source ticket system, OTRS fork),
maintained by IT4smart GmbH. Docs: https://doc.znuny.org/

Only the current non-LTS Znuny release line is supported. The version is pinned in the
`Dockerfile` (`ENV ZNUNY_VERSION`) and bumped by `.github/workflows/weekly-znuny-release-check.yml`.

## Repository layout

| Path | Purpose |
|---|---|
| `Dockerfile` | Debian bookworm-slim image: Apache + mod_perl, Znuny tarball, DB clients, Net::SAML2, mod_auth_mellon, supercronic (pinned version + SHA256) |
| `files/run.sh` | Container `CMD`: waits for the DB, first-time setup, config, permissions, addons, starts services |
| `files/functions.sh` | Env defaults, all database logic, `Config.pm` handling, addons, backup cron |
| `files/util_functions.sh` | `print_info` / `print_warning` / `print_error` helpers |
| `files/znuny_backup.sh` | Backup wrapper around Znuny's `scripts/backup.pl` (run via cron or manually) |
| `files/entrypoint.sh` | Alternative entrypoint (self-signed cert + supervisord) |
| `files/supervisord*.conf`, `files/*.conf` | supervisord and Apache configuration |
| `docker-compose.yml` | Local stack with MariaDB (also used by CI) |
| `docker-compose.postgresql.yml` | Local stack with PostgreSQL |
| `mariadb/znuny.cnf` | MariaDB/MySQL server settings required by Znuny (`max_allowed_packet`, `innodb_log_file_size`) |
| `.github/workflows/` | Lint (hadolint, shellcheck) + image build/publish, runtime smoke test, weekly Znuny release check |
| `.github/settings.yml` | Repo settings, labels and `main` branch protection, applied by the GitHub "Settings" app on push to `main` |
| `.github/copilot-instructions.md` | PR/review policy (also applies to Claude, see below) |

## Database support policy (binding)

| Database | Minimum version | `ZNUNY_DB_TYPE` |
|---|---|---|
| MySQL | **8.0** (8.4 LTS is used in production) | `mysql` |
| MariaDB | 10.3 | `mariadb` (alias of `mysql`) |
| PostgreSQL | **12** | `postgresql` (aliases `postgres`, `pgsql`, `pg`) |

- **Oracle must not be supported.** Do not add Oracle clients, `DBD::Oracle`, Oracle schema
  loading or an `oracle` code path. `ZNUNY_DB_TYPE=oracle` must keep failing with an error.
- **MySQL < 8.0 (e.g. 5.7) is not supported.** `check_db_version` in `files/functions.sh`
  (called from `run.sh` right after `wait_for_db`) aborts the start for unsupported versions.
  Keep it in sync when the policy changes.
- MSSQL is only an external backend in Znuny and is out of scope.

### Rules for SQL in `files/functions.sh`

- Every statement must work on **all** supported versions: MySQL 8.0 through 8.4, MariaDB ≥ 10.3, PostgreSQL ≥ 12.
- MySQL/MariaDB user handling: `CREATE USER IF NOT EXISTS` + `ALTER USER ... IDENTIFIED BY` +
  `GRANT ALL PRIVILEGES ON db.* TO ...`. Never use `GRANT ... IDENTIFIED BY` (removed in MySQL 8.0),
  `PASSWORD()` or `mysql_native_password`-specific syntax (disabled by default in 8.4).
- MySQL databases are created with `utf8mb4` / `utf8mb4_unicode_ci`.
- PostgreSQL: the role is created/updated in a `DO` block; `CREATE DATABASE ... OWNER <app user>
  ENCODING 'UTF8' TEMPLATE template0` runs separately (not allowed in a transaction). Schema files
  are loaded as the **application user** (`pg_app`) so it owns all objects.
- Always escape values with `sql_escape_literal` and identifiers with `sql_quote_identifier`;
  never interpolate raw env values into SQL.
- Pass passwords via `MYSQL_PWD` / `PGPASSWORD`, never as command-line arguments.
- `sql_require_primary_key` (MySQL ≥ 8.0.13, ON on DigitalOcean managed MySQL, where `doadmin` lacks
  `SESSION_VARIABLES_ADMIN`): Znuny's schema has a table without a primary key (`pm_process_preferences`).
  `prepare_mysql_schema_session` (runs before `create_db`) sets `MYSQL_PK_MODE`: `session` disables the variable for
  the import, `invisible_pk` lets `mysql_schema_filter` add `my_row_id ... AUTO_INCREMENT INVISIBLE PRIMARY KEY`
  to such tables at load time (MySQL ≥ 8.0.23); otherwise it aborts. The schema files on disk stay unchanged.
  The filter relies on Znuny's `CREATE TABLE name (` … `);` layout; check it on Znuny version bumps.
- Schema files come from Znuny: `scripts/database/{schema,initial_insert,schema-post}.<ZNUNY_DB_TYPE>.sql`,
  so `ZNUNY_DB_TYPE` is normalised to `mysql` or `postgresql`.
- `DatabaseDSN` is written to `Config.pm` by `db_dsn` and must include the port.
- Znuny's `backup.pl` ignores the port; `znuny_backup.sh` exports `MYSQL_TCP_PORT` / `PGPORT` for that.
- Znuny's `backup.pl` wraps the MySQL password in single quotes for the shell, so MySQL/MariaDB
  backups fail if `ZNUNY_DB_PASSWORD` contains `'` (upstream limitation, not fixable here).
- `add_config_value` writes values into `Config.pm` via `sed`; values must be escaped for Perl
  **and** sed (backslashes doubled twice). Always pass values quoted (`"${VAR}"`).
- In `run.sh`, `setup_znuny_config` must run before any `znuny.Console.pl` call that needs the
  database (e.g. `Admin::User::SetPassword`), otherwise `Config.pm` still holds the defaults.

## Environment variables

Database: `ZNUNY_DB_TYPE`, `ZNUNY_DB_HOST`, `ZNUNY_DB_PORT` (default 3306 / 5432), `ZNUNY_DB_NAME`,
`ZNUNY_DB_USER`, `ZNUNY_DB_PASSWORD`, `ZNUNY_DB_USER_HOST` (MySQL account host, default `%`),
`ZNUNY_DB_ADMIN_USER` / `ZNUNY_DB_ADMIN_PASSWORD` (admin account for first-time DB creation).
`MYSQL_ROOT_USER` / `MYSQL_ROOT_PASSWORD` are kept as fallbacks for MySQL/MariaDB – do not remove them
(backwards compatibility).

Other: `ZNUNY_ROOT_PASSWORD`, `ZNUNY_FQDN`, `ZNUNY_HOSTNAME`, `ZNUNY_LANGUAGE`, `ZNUNY_TIMEZONE`,
`ZNUNY_SMTP_*`, `ZNUNY_SENDMAIL_MODULE`, `ZNUNY_SAML2_USERIDATTRIBUTE`, `ZNUNY_BACKUP_*`,
`ZNUNY_SET_PERMISSIONS`, `ZNUNY_TICKET_COUNTER`, `ZNUNY_NUMBER_GENERATOR`, `ZNUNY_ALLOW_NOT_VERIFIED_PACKAGES`.
New variables must be documented in `README.md`.

Backup schedule: `ZNUNY_BACKUP_ENABLED` (yes/no, default yes) switches it on/off; `ZNUNY_BACKUP_TIME=disable`
is deprecated (logs a warning) but must keep disabling it until it is removed in a later release. `setup_backup_cron` writes the crontab
(`/etc/cron.d/znuny_backup`, owned by `znuny`), which **supercronic** (supervisord program) runs as `znuny`.
Debian `cron` cannot run without root (`seteuid: Operation not permitted`) – do not switch back; the `cron`
package stays installed only because Znuny's `bin/Cron.sh` calls `crontab`. The backup job inherits
supercronic's environment (from `run.sh` via supervisord). `stop_all_services` must only stop `apache2`,
never `all` (that would stop supercronic, the parent of the backup job); the `apache2` program needs
`stopasgroup`/`killasgroup` because `apache2ctl` does not `exec` apache.
`znuny_backup.sh` checks that `/var/znuny/backups` is writable **before** stopping services and restarts them
from an `EXIT` trap, so a failed backup never leaves Znuny offline – keep both when changing the script.
The image creates `/var/znuny/backups` owned by `znuny`; bind mounts must be writable by UID 999.

## Non-root requirement (key feature)

The container must run entirely as user `znuny`: Apache, cron, supervisord and the Znuny daemon
must not run as root. The `Dockerfile` ends with `USER 999` (= `znuny`); do not add `USER root` without switching
back, and do not introduce steps in `run.sh` that need root at runtime. Apache listens on 8080/8443
(mapped to 80/443 in compose).

## Build and test

```bash
docker compose up --build -d                                   # MariaDB stack
docker compose -f docker-compose.postgresql.yml up --build -d  # PostgreSQL stack
curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/znuny/index.pl   # expect 200
docker compose exec znuny whoami                               # expect znuny
docker compose exec znuny /znuny_backup.sh                     # backup lands in ./znuny_backups
docker compose exec znuny /opt/znuny/bin/znuny.Console.pl Maint::Database::Check
```

- The image build takes > 10 minutes (CPAN build of Net::SAML2); run it in the background.
- The big `RUN` step is one `&&` chain: wrap any `|| true` in `{ …; }` (as for `otrs.CheckModules.pl`), otherwise it
  hides every earlier failure and the build fails later with a misleading error. `cpanm Net::SAML2` is retried
  once (downloads come from backpan.perl.org and can fail temporarily) and prints its build log on failure.
- DB changes must be tested against MySQL 8.0, MySQL 8.4, MariaDB and PostgreSQL 12+
  (CI only covers MariaDB via `container-image-test.yml`).
- Test images and volumes fill the disk quickly – clean up containers you started.
- Linting runs in CI in `.github/workflows/container-image.yml` (jobs `lint` = hadolint via `hadolint/hadolint-action`, `shellcheck`); both must pass before the image build. Run it locally before pushing:
  ```bash
  docker run --rm -i -v "$PWD/.hadolint.yaml:/.config/hadolint.yaml:ro" ghcr.io/hadolint/hadolint:v2.15.0-debian \
    hadolint --config /.config/hadolint.yaml --failure-threshold info - < Dockerfile
  docker run --rm -v "$PWD:/mnt:ro" -w /mnt koalaman/shellcheck:v0.10.0 \
    --shell=bash --severity=warning $(git ls-files '*.sh')
  ```
- Use the same hadolint version as `hadolint/hadolint-action` (currently v2.15.0, threshold `info`); Dependabot
  bumps the action, so new rules can appear without changes to the Dockerfile.
- `.hadolint.yaml` ignores DL3008 (unpinned apt packages); do not add further ignores without a reason.
- The `znuny` user has the fixed UID/GID **999** and the Dockerfile uses `USER 999` (DL3066; no explicit group, otherwise the supplementary group `www-data` is dropped). Never change
  the UID/GID: existing volumes (config, backups, articles) are owned by 999.
- shellcheck fails on severity `warning` and above (info/style hints such as SC2086 are tolerated).
  Fix warnings instead of disabling them; use a targeted `# shellcheck disable=SCxxxx` with a comment only if unavoidable.

## Workflow conventions

- Every change goes through an issue **and** a pull request that references it; descriptive branch
  names; never commit directly to `main`.
- `container-image-test` must pass before review. Only humans approve and merge PRs.
- Update `README.md` (and this file) when changing the Dockerfile, scripts, workflows or compose setup.
- Keep backward compatibility for existing deployments unless a breaking change is explicitly requested.
