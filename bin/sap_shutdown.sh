#!/bin/bash

source /shared/sap_patching/master.conf

HOST=$(hostname -f)
MARKER_DIR="${SHARE}/markers"
LOG_DIR="/shared/sap_patching/logs"
#log_file="/shared/sap_patching/logs/$HOST_$(date +%Y%m%d_%H%M%S)_shutdown.log"
mkdir -p "$MARKER_DIR"
mkdir -p "$LOG_DIR"
log_file="/shared/sap_patching/logs/"${HOST}"_shutdown.log"

log() {
    echo "$(date '+%F %T') : $1"| tee -a "$log_file"
}

##################################################
# Identify System and Role
##################################################

for SYS in S01 S02 S03 S04 S05
do
    APP_HOST=$(eval echo \$${SYS}_APP_HOST)
    DB_HOST=$(eval echo \$${SYS}_DB_HOST)

    if [[ "$HOST" == "$APP_HOST" || "$HOST" == "${APP_HOST}.example.com" ]]; then
        SYSTEM="$SYS"
        ROLE="APP"
        break
    fi

    if [[ "$HOST" == "$DB_HOST" || "$HOST" == "${DB_HOST}.example.com" ]]; then
        SYSTEM="$SYS"
        ROLE="DB"
        break
    fi
done

for SYS in S06 S07 S08
do
    STANDALONE_HOST=$(eval echo \$${SYS}_HOST)

    if [[ "$HOST" == "$STANDALONE_HOST" || "$HOST" == "${STANDALONE_HOST}.example.com" ]]; then
        SYSTEM="$SYS"
        ROLE="STANDALONE"
        break
    fi
done

if [ -z "$SYSTEM" ]; then
    log "Unknown host $HOST"
    exit 1
fi

##################################################
# Shutdown Processing
##################################################

case "$ROLE" in

APP)

    APP_USER=$(eval echo \$${SYSTEM}_APP_USER)
    ASCS_INST=$(eval echo \$${SYSTEM}_ASCS_INST)
    APP_INST=$(eval echo \$${SYSTEM}_APP_INST)

    log "Stopping SAP Application ${SYSTEM}"

    logger "SAP shutdown initiated"

    # Application instance first
    su - "$APP_USER" -c "sapcontrol -nr ${APP_INST} -function StopSystem"
    
    sleep 5

    su - "$APP_USER" -c "sapcontrol -nr ${APP_INST} -function StopService"

    sleep 5

    # ASCS
    su - "$APP_USER" -c "sapcontrol -nr ${ASCS_INST} -function StopSystem"

    sleep 5

    su - "$APP_USER" -c "sapcontrol -nr ${ASCS_INST} -function StopService"

    su - "$APP_USER" -c "cleanipc all remove"

    touch "${MARKER_DIR}/${SYSTEM}_APP_DOWN"

    log "Created marker ${SYSTEM}_APP_DOWN"
    log "APP shutdown complete"

    ;;

DB)

    DB_USER=$(eval echo \$${SYSTEM}_DB_USER)

    if [ ! -f "${MARKER_DIR}/${SYSTEM}_APP_DOWN" ]; then
        log "APP shutdown marker missing"
        exit 1
    fi

    log "Stopping Database"

    case "$SYSTEM" in

        S01|S02|S04)
            DB_INST=$(eval echo \$${SYSTEM}_ASCS_INST)
            ;;

        S03)
            DB_INST="00"
            ;;

        S05)
            DB_INST="20"
            ;;

    esac

    su - "$DB_USER" -c "sapcontrol -nr ${DB_INST} -function StopSystem HDB"

    touch "${MARKER_DIR}/${SYSTEM}_DB_DOWN"
    rm -f "${MARKER_DIR}/${SYSTEM}_DB_UP"

    log "Created marker ${SYSTEM}_DB_DOWN"
    log "DB shutdown complete"

    ;;

STANDALONE)

    log "Standalone shutdown"

    case "$SYSTEM" in

        S06)

            su - s06adm -c "stopsap"

            su - oras06 -c "sqlplus / as sysdba @/usr/sap/scripts/dbshutdown.sql"

            su - oras06 -c "lsnrctl stop LISTENER_S06"
            ;;

        S07)

            su - oras07 -c "sqlplus / as sysdba @/usr/sap/scripts/dbshutdown.sql"

            su - oras07 -c "lsnrctl stop LISTENER_S07"

            su - s07adm -c "stopsap"
            ;;

        S08)

            su - s08adm -c "sapcontrol -nr 00 -function Stop"

            sleep 3

            su - s08adm -c "cleanipc all remove"
            ;;
	S09)

	    log "S09 shutdown complete"	
            
	    ;;

    esac

    log "${SYSTEM} shutdown complete"

    ;;

esac

##################################################
# OS Reboot
##################################################

log "Shutdown Completed Successfully"
log "Rebooting host $(hostname -s)"

/sbin/shutdown -r now

exit 0
