#!/bin/bash

# Set the ASUS battery charge limit via asusd (dbus, no root needed).
#   $1 = limit 20-100
# Echoes the new limit (integer) on success.

if [[ $# -ne 1 || ! $1 =~ ^[0-9]+$ ]]; then
  echo "usage: $0 <limit 20-100>" >&2
  exit 1
fi

limit=$1
(( limit < 20 )) && limit=20
(( limit > 100 )) && limit=100

asusctl battery limit "$limit" >/dev/null 2>&1 || exit $?
echo "$limit"
