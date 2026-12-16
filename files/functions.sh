#!/bin/bash
. /util_functions.sh

function random_string() {
  tr -dc 'a-zA-Z0-9' < /dev/urandom | fold -w 8 | head -n 1
}

# Default ZNUNY values
DEFAULT_ZNUNY_ROOT_PASSWORD="changeme"
DEFAULT_ZNUNY_DB_PASSWORD="changeme"
DEFAULT_ZNUNY_DB_NAME="znuny"
DEFAULT_ZNUNY_DB_USER="app_znuny"
DEFAULT_ZNUNY_DB_TYPE="mysql"
DEFAULT_ZNUNY_DB_HOST="localhost"
DEFAULT_ZNUNY_DB_USER_HOST="%"
DEFAULT_ZNUNY_BACKUP_ENABLED="yes"
DEFAULT_ZNUNY_BACKUP_TIME="0 4 * * *"
DEFAULT_BACKUP_SCRIPT="/znuny_backup.sh"
DEFAULT_ZNUNY_CRON_BACKUP_SCRIPT="/etc/cron.d/znuny_backup"
ZNUNY_ROOT_DIR="/opt/znuny"
ZNUNY_CONFIG_DIR="$ZNUNY_ROOT_DIR/Kernel"
ZNUNY_CONFIG_FILE="$ZNUNY_CONFIG_DIR/Config.pm"
ZNUNY_ASCII_COLOR_BLUE="38;5;31"
ZNUNY_ASCII_COLOR_RED="31"
ZNUNY_BACKUP_SCRIPT="${ZNUNY_BACKUP_SCRIPT:-/znuny_backup.sh}"
ZNUNY_CRON_BACKUP_SCRIPT="${ZNUNY_CRON_BACKUP_SCRIPT:-/etc/cron.d/znuny_backup}"
WAIT_TIMEOUT=2
ZNUNY_ADDONS_PATH="${ZNUNY_ROOT}/addons/"
INSTALLED_ADDONS_DIR="${ZNUNY_ADDONS_PATH}/installed"

[ -z "${ZNUNY_INSTALL}" ] && ZNUNY_INSTALL="no"

# Database type. This image supports MySQL (>= 8.0), MariaDB (>= 10.3) and
# PostgreSQL (>= 12). Oracle is intentionally NOT supported.
[ -z "${ZNUNY_DB_TYPE}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_TYPE\e[0m not set, setting value to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_DB_TYPE}\e[0m" && ZNUNY_DB_TYPE=${DEFAULT_ZNUNY_DB_TYPE}
ZNUNY_DB_TYPE="$(echo "${ZNUNY_DB_TYPE}" | tr '[:upper:]' '[:lower:]')"
case "${ZNUNY_DB_TYPE}" in
  mysql|mariadb)
    ZNUNY_DB_TYPE="mysql"
    DEFAULT_ZNUNY_DB_PORT="3306"
    DEFAULT_ZNUNY_DB_ADMIN_USER="root"
    # Backwards compatibility: MYSQL_ROOT_USER / MYSQL_ROOT_PASSWORD
    [ -z "${ZNUNY_DB_ADMIN_USER}" ] && ZNUNY_DB_ADMIN_USER="${MYSQL_ROOT_USER}"
    [ -z "${ZNUNY_DB_ADMIN_PASSWORD}" ] && ZNUNY_DB_ADMIN_PASSWORD="${MYSQL_ROOT_PASSWORD}"
    ;;
  postgresql|postgres|pgsql|pg)
    ZNUNY_DB_TYPE="postgresql"
    DEFAULT_ZNUNY_DB_PORT="5432"
    DEFAULT_ZNUNY_DB_ADMIN_USER="postgres"
    ;;
  oracle)
    print_error "ZNUNY_DB_TYPE 'oracle' is not supported by this container image. Use 'mysql', 'mariadb' or 'postgresql'."
    exit 1
    ;;
  *)
    print_error "Unknown ZNUNY_DB_TYPE '${ZNUNY_DB_TYPE}'. Supported values: mysql, mariadb, postgresql"
    exit 1
    ;;
esac
[ -z "${ZNUNY_DB_NAME}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_NAME\e[0m not set, setting value to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_DB_NAME}\e[0m" && ZNUNY_DB_NAME=${DEFAULT_ZNUNY_DB_NAME}
[ -z "${ZNUNY_DB_USER}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_USER\e[0m not set, setting value to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_DB_USER}\e[0m" && ZNUNY_DB_USER=${DEFAULT_ZNUNY_DB_USER}
[ -z "${ZNUNY_DB_HOST}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_HOST\e[0m not set, setting value to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_DB_HOST}\e[0m" && ZNUNY_DB_HOST=${DEFAULT_ZNUNY_DB_HOST}
[ -z "${ZNUNY_DB_PORT}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_PORT\e[0m not set, setting value to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_DB_PORT}\e[0m" && ZNUNY_DB_PORT=${DEFAULT_ZNUNY_DB_PORT}
[ -z "${SHOW_ZNUNY_LOGO}" ] && SHOW_ZNUNY_LOGO="yes"
[ -z "${ZNUNY_HOSTNAME}" ] && ZNUNY_HOSTNAME="znuny-`random_string`" && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_HOSTNAME\e[0m not set, setting hostname to '${ZNUNY_HOSTNAME}'"
[ -z "${ZNUNY_DB_PASSWORD}" ]  && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_PASSWORD\e[0m not set, setting password to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_DB_PASSWORD}\e[0m" && ZNUNY_DB_PASSWORD=${DEFAULT_ZNUNY_DB_PASSWORD}
[ -z "${ZNUNY_ROOT_PASSWORD}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_ROOT_PASSWORD\e[0m not set, setting password to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_ROOT_PASSWORD}\e[0m" && ZNUNY_ROOT_PASSWORD=${DEFAULT_ZNUNY_ROOT_PASSWORD}
[ -z "${ZNUNY_DB_ADMIN_USER}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_ADMIN_USER\e[0m not set, setting user to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_DB_ADMIN_USER}\e[0m" && ZNUNY_DB_ADMIN_USER=${DEFAULT_ZNUNY_DB_ADMIN_USER}
[ -z "${ZNUNY_DB_ADMIN_PASSWORD}" ] && print_warning "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_DB_ADMIN_PASSWORD\e[0m (or MYSQL_ROOT_PASSWORD) not set, using an empty password for the database admin account"
[ -z "${ZNUNY_DB_USER_HOST}" ] && ZNUNY_DB_USER_HOST=${DEFAULT_ZNUNY_DB_USER_HOST}
[ -z "${ZNUNY_BACKUP_TIME}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mZNUNY_BACKUP_TIME\e[0m not set, setting value to \e[${ZNUNY_ASCII_COLOR_RED}m${DEFAULT_ZNUNY_BACKUP_TIME}\e[0m" && ZNUNY_BACKUP_TIME=${DEFAULT_ZNUNY_BACKUP_TIME}
[ ! -z "${ZNUNY_CRON_BACKUP_SCRIPT}" ] && print_info "\e[${ZNUNY_ASCII_COLOR_BLUE}mSetting ZNUNY_CRON_BACKUP_SCRIPT\e[0m to \e[${ZNUNY_ASCII_COLOR_RED}m${ZNUNY_CRON_BACKUP_SCRIPT}\e[0m"


# ---------------------------------------------------------------------------
# Database helper functions
# ---------------------------------------------------------------------------

# Escape a value for use inside a single quoted SQL string literal.
function sql_escape_literal() {
  local value="${1}"
  if [ "${ZNUNY_DB_TYPE}" == "mysql" ]; then
    value="${value//\\/\\\\}"
  fi
  echo -n "${value//\'/\'\'}"
}

# Quote an SQL identifier (database / role name).
function sql_quote_identifier() {
  local value="${1}"
  if [ "${ZNUNY_DB_TYPE}" == "mysql" ]; then
    echo -n "\`${value//\`/\`\`}\`"
  else
    echo -n "\"${value//\"/\"\"}\""
  fi
}

# Run the mysql client with the admin account. The password is passed via
# environment so it is neither visible in the process list nor prompted for
# when it is empty.
function mysql_admin() {
  MYSQL_PWD="${ZNUNY_DB_ADMIN_PASSWORD}" mysql -u "${ZNUNY_DB_ADMIN_USER}" \
    -h "${ZNUNY_DB_HOST}" -P "${ZNUNY_DB_PORT}" "$@"
}

# Run psql with the admin account against the maintenance database.
function pg_admin() {
  PGPASSWORD="${ZNUNY_DB_ADMIN_PASSWORD}" PGOPTIONS="--client-min-messages=warning" \
    psql -X -q -v ON_ERROR_STOP=1 -h "${ZNUNY_DB_HOST}" -p "${ZNUNY_DB_PORT}" \
    -U "${ZNUNY_DB_ADMIN_USER}" -d postgres "$@"
}

# Run psql with the Znuny application account against the Znuny database.
function pg_app() {
  PGPASSWORD="${ZNUNY_DB_PASSWORD}" PGOPTIONS="--client-min-messages=warning" \
    psql -X -q -v ON_ERROR_STOP=1 -h "${ZNUNY_DB_HOST}" -p "${ZNUNY_DB_PORT}" \
    -U "${ZNUNY_DB_USER}" -d "${ZNUNY_DB_NAME}" "$@"
}

function wait_for_db() {
  local ready
  while true; do
    if [ "${ZNUNY_DB_TYPE}" == "postgresql" ]; then
      pg_isready -q -h "${ZNUNY_DB_HOST}" -p "${ZNUNY_DB_PORT}" -U "${ZNUNY_DB_ADMIN_USER}" -t 3
      ready=$?
    else
      MYSQL_PWD="${ZNUNY_DB_ADMIN_PASSWORD}" mysqladmin ping -h "${ZNUNY_DB_HOST}" -P "${ZNUNY_DB_PORT}" \
        -u "${ZNUNY_DB_ADMIN_USER}" --silent --connect_timeout=3 > /dev/null 2>&1
      ready=$?
    fi
    [ ${ready} -eq 0 ] && break
    print_info "Database server is not available. Waiting ${WAIT_TIMEOUT} seconds..."
    sleep ${WAIT_TIMEOUT}
  done
  print_info "Database server is up !"
}

# Verifies that the database server version is supported by this image:
# MySQL >= 8.0, MariaDB >= 10.3, PostgreSQL >= 12. Exits otherwise.
function check_db_version() {
  local version major minor
  if [ "${ZNUNY_DB_TYPE}" == "postgresql" ]; then
    version=$(pg_admin -tA -c "SHOW server_version_num;")
    [ $? -gt 0 ] || [ -z "${version}" ] && print_error "Couldn't determine PostgreSQL server version !!" && exit 1
    major=$(( version / 10000 ))
    if [ ${major} -lt 12 ]; then
      print_error "PostgreSQL ${major} is not supported. PostgreSQL 12 or newer is required."
      exit 1
    fi
    print_info "Database server: PostgreSQL ${major} (server_version_num ${version}), Ok."
  else
    version=$(mysql_admin -N -B -e "SELECT VERSION();")
    [ $? -gt 0 ] || [ -z "${version}" ] && print_error "Couldn't determine MySQL/MariaDB server version !!" && exit 1
    major=$(echo "${version}" | cut -d. -f1)
    minor=$(echo "${version}" | cut -d. -f2)
    if [[ "${version}" == *MariaDB* ]]; then
      if [ ${major} -lt 10 ] || { [ ${major} -eq 10 ] && [ ${minor} -lt 3 ]; }; then
        print_error "MariaDB ${version} is not supported. MariaDB 10.3 or newer is required."
        exit 1
      fi
    elif [ ${major} -lt 8 ]; then
      print_error "MySQL ${version} is not supported. MySQL 8.0 or newer is required."
      exit 1
    fi
    print_info "Database server: ${version}, Ok."
  fi
}

# Returns 0 if the Znuny database exists, 1 if not. Exits on connection errors.
function db_exists() {
  local db_literal result
  db_literal="$(sql_escape_literal "${ZNUNY_DB_NAME}")"
  if [ "${ZNUNY_DB_TYPE}" == "postgresql" ]; then
    result=$(pg_admin -tA -c "SELECT 1 FROM pg_database WHERE datname = '${db_literal}';")
  else
    result=$(mysql_admin -N -B -e "SELECT 1 FROM information_schema.SCHEMATA WHERE SCHEMA_NAME = '${db_literal}';")
  fi
  [ $? -gt 0 ] && print_error "Couldn't query the database server as user '${ZNUNY_DB_ADMIN_USER}' !!" && exit 1
  [ "${result}" == "1" ]
}

# Creates the Znuny database and application user. The statements are
# compatible with MySQL >= 8.0 (incl. 8.4 LTS), MariaDB >= 10.3 and
# PostgreSQL >= 12. "GRANT ... IDENTIFIED BY" must not be used, it was
# removed in MySQL 8.0.
function create_db() {
  local db_ident user_literal user_host_literal pw_literal user_ident
  db_ident="$(sql_quote_identifier "${ZNUNY_DB_NAME}")"
  user_literal="$(sql_escape_literal "${ZNUNY_DB_USER}")"
  user_host_literal="$(sql_escape_literal "${ZNUNY_DB_USER_HOST}")"
  pw_literal="$(sql_escape_literal "${ZNUNY_DB_PASSWORD}")"

  print_info "Creating ZNUNY database (${ZNUNY_DB_TYPE})..."

  if [ "${ZNUNY_DB_TYPE}" == "postgresql" ]; then
    user_ident="$(sql_quote_identifier "${ZNUNY_DB_USER}")"

    pg_admin <<SQL
DO \$znuny\$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '${user_literal}') THEN
    CREATE ROLE ${user_ident} WITH LOGIN PASSWORD '${pw_literal}';
  ELSE
    ALTER ROLE ${user_ident} WITH LOGIN PASSWORD '${pw_literal}';
  END IF;
END
\$znuny\$;
SQL
    [ $? -gt 0 ] && print_error "Couldn't create database user !!" && exit 1

    if ! db_exists; then
      # CREATE DATABASE can't run inside a transaction / DO block
      pg_admin -c "CREATE DATABASE ${db_ident} OWNER ${user_ident} ENCODING 'UTF8' TEMPLATE template0;"
      [ $? -gt 0 ] && print_error "Couldn't create ZNUNY database !!" && exit 1
    fi
    pg_admin -c "GRANT ALL PRIVILEGES ON DATABASE ${db_ident} TO ${user_ident};"
    [ $? -gt 0 ] && print_error "Couldn't grant privileges to database user !!" && exit 1
  else
    mysql_admin -e "CREATE DATABASE IF NOT EXISTS ${db_ident} DEFAULT CHARACTER SET utf8mb4 DEFAULT COLLATE utf8mb4_unicode_ci;"
    [ $? -gt 0 ] && print_error "Couldn't create ZNUNY database !!" && exit 1

    mysql_admin <<SQL
CREATE USER IF NOT EXISTS '${user_literal}'@'${user_host_literal}' IDENTIFIED BY '${pw_literal}';
ALTER USER '${user_literal}'@'${user_host_literal}' IDENTIFIED BY '${pw_literal}';
GRANT ALL PRIVILEGES ON ${db_ident}.* TO '${user_literal}'@'${user_host_literal}';
FLUSH PRIVILEGES;
SQL
    [ $? -gt 0 ] && print_error "Couldn't create database user !!" && exit 1
  fi
}

# How db_load_file has to deal with sql_require_primary_key (MySQL only):
# "" = nothing to do, "session" = disable it for the session,
# "invisible_pk" = add an invisible primary key to tables without one.
MYSQL_PK_MODE=""

# MySQL >= 8.0.13 can enforce primary keys on all tables (sql_require_primary_key).
# Managed services such as DigitalOcean turn it on by default, but Znuny's schema
# contains tables without a primary key (e.g. pm_process_preferences).
# - If the admin account may change the variable for its session
#   (SESSION_VARIABLES_ADMIN), it is disabled for the schema import.
# - Otherwise (e.g. "doadmin" on DigitalOcean) tables without a primary key get an
#   invisible auto-increment column "my_row_id" as primary key (the name MySQL uses
#   for generated invisible primary keys). Invisible columns need MySQL >= 8.0.23;
#   Znuny always names its columns in INSERT/SELECT, so it doesn't see the column.
# MariaDB doesn't know the variable, the query fails there and nothing is changed.
# Must run before create_db, so a failure doesn't leave an empty database behind.
function prepare_mysql_schema_session() {
  local required version major minor patch
  MYSQL_PK_MODE=""
  [ "${ZNUNY_DB_TYPE}" == "postgresql" ] && return 0

  required=$(mysql_admin -N -B -e "SELECT @@SESSION.sql_require_primary_key;" 2>/dev/null)
  [ "${required}" != "1" ] && return 0

  if mysql_admin -N -B -e "SET SESSION sql_require_primary_key = 0;" > /dev/null 2>&1; then
    print_info "sql_require_primary_key is enabled on the database server, disabling it for the schema import."
    MYSQL_PK_MODE="session"
    return 0
  fi

  version=$(mysql_admin -N -B -e "SELECT VERSION();")
  version="${version%%-*}"
  IFS=. read -r major minor patch <<< "${version}"
  if [ "${major:-0}" -gt 8 ] || { [ "${major:-0}" -eq 8 ] && { [ "${minor:-0}" -gt 0 ] || [ "${patch:-0}" -ge 23 ]; }; }; then
    print_warning "sql_require_primary_key is enabled on the database server and user '${ZNUNY_DB_ADMIN_USER}' can't disable it for its session. Tables without a primary key get an invisible primary key column 'my_row_id'."
    MYSQL_PK_MODE="invisible_pk"
    return 0
  fi

  print_error "The database server requires a primary key on every table (sql_require_primary_key = ON), user '${ZNUNY_DB_ADMIN_USER}' is not allowed to disable it for its session (privilege SESSION_VARIABLES_ADMIN missing) and MySQL ${version} doesn't support invisible columns (8.0.23+)."
  print_error "Disable sql_require_primary_key on the server or grant SESSION_VARIABLES_ADMIN to '${ZNUNY_DB_ADMIN_USER}', then restart the container."
  exit 1
}

# Prints an SQL file. In MYSQL_PK_MODE "invisible_pk" every CREATE TABLE block
# without a PRIMARY KEY gets an invisible auto-increment primary key column.
function mysql_schema_filter() {
  local file=${1}
  if [ "${MYSQL_PK_MODE}" != "invisible_pk" ]; then
    cat "${file}"
    return
  fi
  awk '
    /^CREATE TABLE / { header = $0; body = ""; in_table = 1; next }
    in_table {
      body = body $0 "\n"
      if ($0 ~ /^\)/) {
        print header
        if (body !~ /PRIMARY KEY/) {
          print "    my_row_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT INVISIBLE PRIMARY KEY,"
        }
        printf "%s", body
        in_table = 0
      }
      next
    }
    { print }
  ' "${file}"
}

# Loads an SQL file into the Znuny database. On PostgreSQL the application
# user is used so that all objects are owned by it.
function db_load_file() {
  local file=${1}
  if [ "${ZNUNY_DB_TYPE}" == "postgresql" ]; then
    pg_app -f "${file}" > /dev/null
  else
    {
      [ "${MYSQL_PK_MODE}" == "session" ] && echo "SET SESSION sql_require_primary_key = 0;"
      mysql_schema_filter "${file}"
    } | mysql_admin "${ZNUNY_DB_NAME}"
  fi
}

# Returns the DBI DSN used by Znuny for the configured database type.
function db_dsn() {
  if [ "${ZNUNY_DB_TYPE}" == "postgresql" ]; then
    echo -n "DBI:Pg:dbname=${ZNUNY_DB_NAME};host=${ZNUNY_DB_HOST};port=${ZNUNY_DB_PORT};"
  else
    echo -n "DBI:mysql:database=${ZNUNY_DB_NAME};host=${ZNUNY_DB_HOST};port=${ZNUNY_DB_PORT};"
  fi
}

function add_config_value() {
  local key=${1}
  local value=${2}
  local mask=${3:-false}

  local value_perl_escaped="${value//\\/\\\\}"
  value_perl_escaped="${value_perl_escaped//\'/\\\'}"

  # sed processes backslashes in the replacement / appended text, so they
  # have to be doubled (again) before escaping '&' and '/'
  local value_sed_escaped="${value_perl_escaped//\\/\\\\}"
  value_sed_escaped="${value_sed_escaped//&/\\&}"
  value_sed_escaped="${value_sed_escaped//\//\\\/}"

  if [ "${mask}" == true ]; then
    print_value="**********"
  else
    print_value=${value}
  fi

  grep -qE "${key}" ${ZNUNY_CONFIG_FILE}
  if [ $? -eq 0 ]
  then
    print_info "Updating configuration option \e[${ZNUNY_ASCII_COLOR_BLUE}m${key}\e[0m with value: \e[31m${print_value}\e[0m"
    sed  -i -r "s/(\\\$Self->\{['\"]*${key}['\"]*\} *= *).*/\1'${value_sed_escaped}';/" ${ZNUNY_CONFIG_FILE}
  else
    print_info "Adding configuration option \e[${ZNUNY_ASCII_COLOR_BLUE}m${key}\e[0m with value: \e[31m${print_value}\e[0m"
    sed -i "/\\\$Self->{Home} = '\/opt\/znuny';/a \
    \$Self->{${key}} = '${value_sed_escaped}';" ${ZNUNY_CONFIG_FILE}
  fi
}

# Sets default configuration options on $ZNUNY_ROOT/Kernel/Config.pm. Options set
# here can't be modified via sysConfig later.
function setup_znuny_config() {
  #Set database configuration
  add_config_value "DatabaseUser" "${ZNUNY_DB_USER}"
  add_config_value "DatabasePw" "${ZNUNY_DB_PASSWORD}" true
  add_config_value "DatabaseHost" "${ZNUNY_DB_HOST}"
  add_config_value "DatabasePort" "${ZNUNY_DB_PORT}"
  add_config_value "Database" "${ZNUNY_DB_NAME}"
  add_config_value "DatabaseDSN" "$(db_dsn)"
  #Set general configuration values
  [ ! -z "${ZNUNY_LANGUAGE}" ] && add_config_value "DefaultLanguage" ${ZNUNY_LANGUAGE}
  [ ! -z "${ZNUNY_TIMEZONE}" ] && add_config_value "ZNUNYTimeZone" ${ZNUNY_TIMEZONE} && add_config_value "UserDefaultTimeZone" ${ZNUNY_TIMEZONE}
  add_config_value "FQDN" ${ZNUNY_HOSTNAME}
  add_config_value "Separator" "&"
  #Set email SMTP configuration

  [ ! -z "${ZNUNY_SENDMAIL_MODULE}" ] && add_config_value "SendmailModule" "Kernel::System::Email::${ZNUNY_SENDMAIL_MODULE}"
  [ ! -z "${ZNUNY_SMTP_SERVER}" ] && add_config_value "SendmailModule::Host" "${ZNUNY_SMTP_SERVER}"
  [ ! -z "${ZNUNY_SMTP_PORT}" ] && add_config_value "SendmailModule::Port" "${ZNUNY_SMTP_PORT}"
  [ ! -z "${ZNUNY_SMTP_USERNAME}" ] && add_config_value "SendmailModule::AuthUser" "${ZNUNY_SMTP_USERNAME}"
  [ ! -z "${ZNUNY_SMTP_PASSWORD}" ] && add_config_value "SendmailModule::AuthPassword" "${ZNUNY_SMTP_PASSWORD}" true
  [ ! -z "${ZNUNY_SAML2_USERIDATTRIBUTE}" ] && add_config_value "SAML2::UserIDAttribute" "${ZNUNY_SAML2_USERIDATTRIBUTE}"
  add_config_value "SecureMode" "1"
  # Configure automatic backups
  setup_backup_cron
  # Reinstall any existing addons
  reinstall_modules
}

function load_defaults() {
  #Check if a host-mounted volume for configuration storage was added to this
  #container
  check_host_mount_dir
  check_custom_skins_dir

  #Check if database doesn't exists yet (it could if this is a container redeploy)
  if ! db_exists; then
    # check before creating the database, so a failure doesn't leave an empty one behind
    [ "$ZNUNY_INSTALL" == "no" ] && prepare_mysql_schema_session
    create_db

    #Check that a backup isn't being restored
    if [ "$ZNUNY_INSTALL" == "no" ]; then
      local schema_dir="${ZNUNY_ROOT}scripts/database"
      print_info "Loading default db schemas..."
      db_load_file "${schema_dir}/schema.${ZNUNY_DB_TYPE}.sql"
      [ $? -gt 0 ] && print_error "\n\e[1;31mERROR:\e[0m Couldn't load schema.${ZNUNY_DB_TYPE}.sql schema !!\n" && exit 1
      print_info "Loading initial db inserts..."
      db_load_file "${schema_dir}/initial_insert.${ZNUNY_DB_TYPE}.sql"
      [ $? -gt 0 ] && print_error "\n\e[1;31mERROR:\e[0m Couldn't load ZNUNY database initial inserts !!\n" && exit 1
      print_info "Loading initial schema constraints..."
      db_load_file "${schema_dir}/schema-post.${ZNUNY_DB_TYPE}.sql"
      [ $? -gt 0 ] && print_error "\n\e[1;31mERROR:\e[0m Couldn't load schema-post.${ZNUNY_DB_TYPE}.sql schema !!\n" && exit 1
    fi
  else
    print_warning "znuny database already exists, Ok."
  fi
}

function check_host_mount_dir() {
  #Copy the configuration from /Kernel (put there by the Dockerfile) to $ZNUNY_CONFIG_DIR
  #to be able to use host-mounted volumes. copy only if ${ZNUNY_CONFIG_DIR} doesn't exist
  if ([ "$(ls -A ${ZNUNY_CONFIG_MOUNT_DIR})" ] && [ ! "$(ls -A ${ZNUNY_CONFIG_DIR})" ]) || [ "${ZNUNY_UPGRADE}" == "yes" ] || [ ${_MINOR_VERSION_UPGRADE} == true ];
  then
    print_info "Found empty \e[${ZNUNY_ASCII_COLOR_BLUE}m${ZNUNY_CONFIG_DIR}\e[0m, copying default configuration to it..."
    mkdir -p ${ZNUNY_CONFIG_DIR}
    cp -rfp ${ZNUNY_CONFIG_MOUNT_DIR}/* ${ZNUNY_CONFIG_DIR}
    if [ $? -eq 0 ];
      then
        print_info "Done."
      else
        print_error "Can't move ZNUNY configuration directory to ${ZNUNY_CONFIG_DIR}" && exit 1
    fi
  else
    print_info "Found existing configuration directory, Ok."
  fi
}

function install_modules () {
  location=${1}
  mkdir -p ${INSTALLED_ADDONS_DIR}

  print_info "Installing ZNUNY addons..."
  if [ "${location}" != "" ]; then
    packages="$(ls ${location}/*.opm 2> /dev/null)"
    if [ "${packages}" != "" ]; then

      for i in ${packages}; do
        print_info "Installing addon: ${i}"
        $ZNUNY_ROOT/bin/otrs.Console.pl Admin::Package::Install ${i}> /dev/null 2>&1
        if [ $? -gt 0 ]; then
          print_error "Could not install ZNUNY addon: ${i}, try to do it manually with the Package Manager in the admin section of the web interface."
        else
          mv ${i} ${INSTALLED_ADDONS_DIR}
        fi
      done
      print_info "Done."
    else
      print_info "No addons found to install."
    fi
  else
    print_info "No directory with addons to install."
  fi
}

function check_custom_skins_dir() {
  #Copy the default skins from /skins (put there by the Dockerfile) to $SKINS_PATH
  #to be able to use host-mounted volumes.
  print_info "Copying default skins..."
  mkdir -p ${SKINS_PATH}
  cp -rfp ${ZNUNY_SKINS_MOUNT_DIR}/* ${SKINS_PATH}
  if [ $? -eq 0 ];
    then
      print_info "Done."
    else
      print_error "Can't copy default skins to ${SKINS_PATH}" && exit 1
  fi
}

function reinstall_modules () {
  if [ "${ZNUNY_UPGRADE}" != "yes" ]; then
    print_info "Reinstalling ZNUNY addons..."
    $ZNUNY_ROOT/bin/otrs.Console.pl Admin::Package::ReinstallAll > /dev/null 2>&1

    if [ $? -gt 0 ]; then
      print_error "Could not reinstall ZNUNY addons, try to do it manually with the Package Manager in the admin section of the web interface."
    else
      print_info "Done."
    fi
  fi
}

function set_ticket_counter() {
  if [ ! -z "${ZNUNY_TICKET_COUNTER}" ]; then
    print_info "Setting the start of the ticket counter to: \e[${ZNUNY_ASCII_COLOR_BLUE}m'${ZNUNY_TICKET_COUNTER}'\e[0m"
    echo "${ZNUNY_TICKET_COUNTER}" > ${ZNUNY_ROOT}var/log/TicketCounter.log
  fi
  if [ ! -z $ZNUNY_NUMBER_GENERATOR ]; then
    add_config_value "Ticket::NumberGenerator" "Kernel::System::Ticket::Number::${ZNUNY_NUMBER_GENERATOR}"
  fi
}

function not_allowed_pkgs_install() {
  local _allow=0
  print_info "Setting the installation of \e[${ZNUNY_ASCII_COLOR_BLUE}mPackage::AllowNotVerifiedPackages\e[0m to: \e[${ZNUNY_ASCII_COLOR_RED}m${ZNUNY_ALLOW_NOT_VERIFIED_PACKAGES}\e[0m"
  if [ "${ZNUNY_ALLOW_NOT_VERIFIED_PACKAGES}" == "yes" ]; then
    _allow=1
  fi
  ${ZNUNY_ROOT}bin/otrs.Console.pl Admin::Config::Update --setting-name Package::AllowNotVerifiedPackages --value=${_allow}
  if [ $? -gt 0  ]; then
    print_warning "Cannot enable Package::AllowNotVerifiedPackages"
  fi
}

function stop_all_services () {
  print_info "Stopping all OTRS services..."
  # Only stop Apache: stopping "all" would also stop supercronic, which runs
  # the scheduled backup job itself.
  supervisorctl stop apache2
  ${ZNUNY_ROOT}/bin/Cron.sh stop
  ${ZNUNY_ROOT}/bin/otrs.Daemon.pl stop
}

function start_all_services () {
  print_info "Starting all OTRS services..."
  supervisorctl start apache2
  ${ZNUNY_ROOT}/bin/otrs.Daemon.pl start
  ${ZNUNY_ROOT}/bin/Cron.sh start
}

# Normalise a yes/no style value. Prints "yes" or "no", returns 1 for
# anything that is not a recognised boolean.
function normalize_bool() {
  case "$(echo "${1}" | tr '[:upper:]' '[:lower:]')" in
    yes|y|true|1|on|enable|enabled) echo "yes" ;;
    no|n|false|0|off|disable|disabled) echo "no" ;;
    *) return 1 ;;
  esac
}

# Write the crontab read by supercronic (started by supervisord). cron itself
# cannot run as the unprivileged znuny user, supercronic can.
# ZNUNY_BACKUP_ENABLED switches the scheduled backup on or off. For backwards
# compatibility ZNUNY_BACKUP_TIME=disable disables it as well.
function setup_backup_cron() {
  local enabled
  if ! enabled="$(normalize_bool "${ZNUNY_BACKUP_ENABLED:-${DEFAULT_ZNUNY_BACKUP_ENABLED}}")"; then
    print_error "Invalid value '${ZNUNY_BACKUP_ENABLED}' for ZNUNY_BACKUP_ENABLED. Use 'yes' or 'no'."
    exit 1
  fi
  if [ "${ZNUNY_BACKUP_TIME}" == "disable" ]; then
    # Deprecated, kept for backwards compatibility. Remove in a later release.
    print_warning "ZNUNY_BACKUP_TIME=disable is deprecated and will be removed in a future release. Use ZNUNY_BACKUP_ENABLED=no instead."
    enabled="no"
  fi

  if [ ! -f "${ZNUNY_CRON_BACKUP_SCRIPT}" ] || [ ! -w "${ZNUNY_CRON_BACKUP_SCRIPT}" ]; then
    print_warning "Custom cron file: ${ZNUNY_CRON_BACKUP_SCRIPT} does not exist or is not writable, using default one: ${DEFAULT_ZNUNY_CRON_BACKUP_SCRIPT}"
    ZNUNY_CRON_BACKUP_SCRIPT=${DEFAULT_ZNUNY_CRON_BACKUP_SCRIPT}
  fi
  # Read by the supercronic program in supervisord.conf
  export ZNUNY_CRON_BACKUP_SCRIPT

  if [ "${enabled}" == "no" ]; then
    print_warning "Automated backups are disabled (ZNUNY_BACKUP_ENABLED=${ZNUNY_BACKUP_ENABLED:-${DEFAULT_ZNUNY_BACKUP_ENABLED}}, ZNUNY_BACKUP_TIME=${ZNUNY_BACKUP_TIME})"
    echo "# Automated backups disabled (ZNUNY_BACKUP_ENABLED)" > "${ZNUNY_CRON_BACKUP_SCRIPT}"
    return 0
  fi

  if [ ! -f "${ZNUNY_BACKUP_SCRIPT}" ]; then
    print_warning "Custom backup script: ${ZNUNY_BACKUP_SCRIPT} does not exist, using default one: ${DEFAULT_BACKUP_SCRIPT}"
    ZNUNY_BACKUP_SCRIPT=${DEFAULT_BACKUP_SCRIPT}
  fi

  print_info "Automated backups enabled, schedule: ${ZNUNY_BACKUP_TIME}"
  # supercronic passes its own environment (inherited from run.sh via
  # supervisord) to the job, so no separate env file is needed.
  echo "${ZNUNY_BACKUP_TIME} ${ZNUNY_BACKUP_SCRIPT}" > "${ZNUNY_CRON_BACKUP_SCRIPT}"
}
