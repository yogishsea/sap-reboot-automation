#!/bin/bash

source /shared/sap_patching/master.conf

HOST=$(hostname -f)
MARKER_DIR="${SHARE}/markers"
LOG_DIR="/shared/sap_patching/logs"
mkdir -p "$MARKER_DIR"
mkdir -p "$LOG_DIR"
log_file="/shared/sap_patching/logs/${HOST}_start.log"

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

    if [[ "$HOST" == "$APP_HOST" || "$HOST" == "$APP_HOST.example.com" ]]; then
        SYSTEM="$SYS"
        ROLE="APP"
        break
    fi

    if [[ "$HOST" == "$DB_HOST" || "$HOST" == "$DB_HOST.example.com" ]]; then
        SYSTEM="$SYS"
        ROLE="DB"
        break
    fi
done

for SYS in S06 S07 S08
do
    STANDALONE_HOST=$(eval echo \$${SYS}_HOST)

    if [[ "$HOST" == "$STANDALONE_HOST" || "$HOST" == "$STANDALONE_HOST.example.com" ]]; then
        SYSTEM="$SYS"
        ROLE="STANDALONE"
        break
    fi
done

if [ -z "$SYSTEM" ]; then
    log "ERROR: Host $HOST not found in master.conf"
    exit 1
fi

log "Detected SYSTEM=$SYSTEM ROLE=$ROLE"

##################################################
# DB STARTUP
##################################################

if [ "$ROLE" = "DB" ]; then

    DB_USER=$(eval echo \$${SYSTEM}_DB_USER)
    DB_INST=$(eval echo \$${SYSTEM}_DB_INST)

    log "Starting HANA Database"
    sleep 180 && log "servcies to start soon"
    su - "$DB_USER" -c "sapcontrol -nr ${DB_INST} -function StartSystem HDB"

    RC=$?

    if [ $RC -ne 0 ]; then
        log "Database startup failed"
        exit 1
    fi

    log "Waiting for database initialization"

    sleep 10

    touch "${MARKER_DIR}/${SYSTEM}_DB_UP"
    rm -f "${MARKER_DIR}/${SYSTEM}_DB_DOWN"

    log "Created marker ${SYSTEM}_DB_UP"

    exit 0
fi

##################################################
# APP STARTUP
##################################################

if [ "$ROLE" = "APP" ]; then

    APP_USER=$(eval echo \$${SYSTEM}_APP_USER)
    ASCS_INST=$(eval echo \$${SYSTEM}_ASCS_INST)
    APP_INST=$(eval echo \$${SYSTEM}_APP_INST)
    PRINCIPAL=$(eval echo \$${SYSTEM}_KINIT_PRINCIPAL)

    if [ ! -f "${MARKER_DIR}/${SYSTEM}_DB_UP" ]; then
        log "ERROR: ${SYSTEM}_DB_UP marker not found. Waiting for DB_UP marker"
        exit 1
    fi
    log "DB_UP marker found Proceeding with SAP Startup"
    logger "SAP startup initiated"

    log "Obtaining kerberos ticket"

    su - "$APP_USER" -c "/usr/bin/kinit -k ${PRINCIPAL}"

    log "Cleaning IPC"

    su - "$APP_USER" -c "cleanipc all remove"

    sleep 5

    ##################################################
    # Start ASCS
    ##################################################

    log "Starting ASCS Service ${ASCS_INST}"

    su - "$APP_USER" -c "sapcontrol -nr ${ASCS_INST} -function StartService ${SYSTEM}"

    sleep 5

    log "Starting ASCS System ${ASCS_INST}"

    su - "$APP_USER" -c "sapcontrol -nr ${ASCS_INST} -function StartSystem"

    sleep 10

    ##################################################
    # Start Application Server
    ##################################################

    log "Starting APP Service ${APP_INST}"

    su - "$APP_USER" -c "sapcontrol -nr ${APP_INST} -function StartService ${SYSTEM}"

    sleep 5

    log "Starting APP System ${APP_INST}"

    su - "$APP_USER" -c "sapcontrol -nr ${APP_INST} -function StartSystem"

    rm -f "${MARKER_DIR}/${SYSTEM}_APP_DOWN"
   # STATUS_ASCS =$(su - "$APP_USER -c "sapcontrol -nr ${APP_USER} -function GetProcessList"" )
    log "${SYSTEM} startup completed"

    exit 0
    

fi

##################################################
# STANDALONE SYSTEMS
##################################################

case "$SYSTEM" in

##################################################
# S06
##################################################

S06)

    log "Starting S06"

    su - oras06 -c "lsnrctl start LISTENER_S06"

    su - oras06 -c "sqlplus / as sysdba @/usr/sap/scripts/dbstart.sql"

    su - s06adm -c "startsap"

    su - d01adm -c "sapcontrol -nr 90 -function StartService D01"

    su - d01adm -c "sapcontrol -nr 90 -function Start"

    ;;

##################################################
# S07
##################################################

S07)

    log "Starting S07"

    su - oras07 -c "lsnrctl start LISTENER_S07"

    su - oras07 -c "sqlplus / as sysdba @/usr/sap/scripts/dbstart.sql"

    su - s07adm -c "/usr/bin/kinit -k svc_s07@EXAMPLE.COM"

    su - s07adm -c "startsap"

    ;;

##################################################
# S08
##################################################

S08)

    log "Setting SELinux Permissive"

    setenforce Permissive

    log "Cleaning IPC"

    su - s08adm -c "cleanipc all remove"

    sleep 3

    log "Starting S08"

    su - s08adm -c "sapcontrol -nr 00 -function Start"

    ;;

esac

log "Startup Completed"
