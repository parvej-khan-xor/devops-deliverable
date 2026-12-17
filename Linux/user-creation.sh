#!/bin/bash

if [ "$EUID" -ne 0 ]
then
    echo "Run as root"
    exit 1
fi

read -p "Enter username: " username

if id "$username" &>/dev/null
then
    echo "User already exists"
    exit 1
fi

useradd -m "$username"
passwd "$username"

echo "User created successfully"