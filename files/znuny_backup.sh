#!/bin/bash
#Backup script. It will make a full backup on a temp directory and then
#move it to the container's mounted backup directory.
#

. /functions.sh

# Znuny's backup.pl does not pass the database port to mysqldump / pg_dump,
# both clients read it from the environment instead.
export MYSQL_TCP_PORT="${ZNUNY_DB_PORT}"
export PGPORT="${ZNUNY_DB_PORT}"

ZNUNY_BACKUP_DIR="/var/znuny/backups"
BACKUP_COMPRESSION_METHOD="${ZNUNY_BACKUP_COMPRESSION:-gzip}"
BACKUP_ROTATION_DAYS="${ZNUNY_BACKUP_ROTATION:-30}"
BACKUP_TYPE="${ZNUNY_BACKUP_TYPE:-fullbackup}"
BACKUP_STOP_SERVICES="${ZNUNY_BACKUP_STOP_SERVICES:-yes}"

TEMP_BACKUP_DIR=""
SERVICES_STOPPED="no"

function get_current_date(){
   date "+%Y-%m-%d_%H-%M"
}

# Runs on every exit (success, error, signal): restart the services if this
# script stopped them, so a failed backup never leaves Znuny offline.
function cleanup () {
  local rc=$?
  if [ "${SERVICES_STOPPED}" == "yes" ]; then
    start_all_services
    SERVICES_STOPPED="no"
  fi
  [ -n "${TEMP_BACKUP_DIR}" ] && rm -rf "${TEMP_BACKUP_DIR}"
  exit "${rc}"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

DATE=$(get_current_date)
BACKUP_FILE_NAME="znuny-${DATE}-${BACKUP_TYPE}.tar.gz"

echo -e "[${DATE}] Starting ZNUNY backup for host ${ZNUNY_HOSTNAME}..."

# Check the target before stopping anything.
if ! mkdir -p "${ZNUNY_BACKUP_DIR}" 2>/dev/null || [ ! -w "${ZNUNY_BACKUP_DIR}" ]; then
  print_error "Backup directory ${ZNUNY_BACKUP_DIR} does not exist or is not writable by $(id -un) (UID $(id -u)). Mount a volume there that is writable by UID 999."
  exit 1
fi

TEMP_BACKUP_DIR=$(mktemp -d) || { print_error "Could not create a temporary directory."; exit 1; }

if [ "${BACKUP_STOP_SERVICES}" == "yes" ]; then
  SERVICES_STOPPED="yes"
  stop_all_services
fi

if ! /opt/znuny/scripts/backup.pl -d "${TEMP_BACKUP_DIR}" -t "${BACKUP_TYPE}" -r "${BACKUP_ROTATION_DAYS}" -c "${BACKUP_COMPRESSION_METHOD}"; then
  echo -e "ERROR: Backup process failed."
  exit 1
fi

# The data is collected: bring Znuny back before compressing the result.
if [ "${SERVICES_STOPPED}" == "yes" ]; then
  start_all_services
  SERVICES_STOPPED="no"
fi

# As the znuny backup command throws three separate backups in a directory, we
# compress those files into a single one
cd "${TEMP_BACKUP_DIR}" || { echo -e "ERROR: Could not change to ${TEMP_BACKUP_DIR}."; exit 1; }
if ! tar zcvf "${ZNUNY_BACKUP_DIR}/${BACKUP_FILE_NAME}" -- *; then
  echo -e "ERROR: Could not compress final backup tarball."
  rm -f "${ZNUNY_BACKUP_DIR}/${BACKUP_FILE_NAME}"
  exit 1
fi
cd / || exit 1
chmod 644 "${ZNUNY_BACKUP_DIR}/${BACKUP_FILE_NAME}" 2>/dev/null || true
echo -e "${DATE} Backup successful."

echo -e "Deleting older backups than ${BACKUP_ROTATION_DAYS} days."
find "${ZNUNY_BACKUP_DIR}" -maxdepth 1 -type f -name 'znuny-*.tar.gz' -mtime "+${BACKUP_ROTATION_DAYS}" -ls -delete
echo -e "Done."
