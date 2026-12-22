#!/bin/bash
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
ifconfig en0 | grep -q 'inet 10.77.0.1 '
test -f "/Volumes/My Shared Files/Probe/probe.zip"
nc -vz -G 3 10.77.0.2 41882
dir=$(mktemp -d)
ditto -x -k "/Volumes/My Shared Files/Probe/probe.zip" "$dir"
cd "$dir"
for mode in normal --exit; do
  id=$(uuidgen)
  echo "$mode $id"
  open -n LANProbe.app --args "$id" --vm "$mode"
  sleep 14
  cat "$(getconf DARWIN_USER_TEMP_DIR)"lan-"$id"-*.log | sort -n
done
