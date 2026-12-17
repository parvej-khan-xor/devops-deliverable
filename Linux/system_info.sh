#!/bin/bash

echo " OS INFORMATION "

cat /etc/os-release | grep -E '^(NAME|VERSION)='

echo ""
echo " MEMORY INFORMATION "

free -h

TOTAL_RAM=$(free -m | awk '/^Mem:/ {print $2}')
USED_RAM=$(free -m | awk '/^Mem:/ {print $3}')
AVAILABLE_RAM=$(free -m | awk '/^Mem:/ {print $7}')

echo "Total RAM: ${TOTAL_RAM} MB"
echo "Used RAM: ${USED_RAM} MB"
echo "Available RAM: ${AVAILABLE_RAM} MB"


echo ""
echo " DISK INFORMATION "
df -h -x tmpfs -x devtmpfs
echo 

echo "Mounted Filesystems"
mount | column -t
echo