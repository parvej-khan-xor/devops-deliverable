#!/bin/bash

if [ -f /var/log/syslog ]
then
    LOG_FILE="/var/log/syslog"
elif [ -f /var/log/messages ]
then
    LOG_FILE="/var/log/messages"
else
    echo "Log file not found!"
    exit 1
fi

echo "Using Log File: $LOG_FILE"

echo
echo "Last 20 Log Entries"

tail -20 "$LOG_FILE"

echo
echo "Live Monitoring..."

tail -f "$LOG_FILE"