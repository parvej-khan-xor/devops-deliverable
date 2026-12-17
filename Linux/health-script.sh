#!/bin/bash

hostname=$(hostname)
echo "Server_name : $hostname"

kernel_version=$(uname -r)
echo "Kernel_version : $kernel_version"

echo "OS-Information -> "
if [ -f /etc/os-release ]; then
    grep -E '^(PRETTY_NAME|VERSION)=' /etc/os-release
else
    uname -o
fi

echo "CPU-Information -> "
top -bn1 | grep "Cpu(s)"
echo

echo "memory-usage ->"
free -h
echo

echo "Disk Usage -> "
df -h
echo

echo "Top 5 Processes (CPU) ->"
ps aux --sort=-%cpu | head -6
echo

echo "Mounted Filesystems -> "
mount | column -t
echo

echo "IP Address -> "
hostname -I
echo

echo "System Uptime -> "
uptime -p
echo