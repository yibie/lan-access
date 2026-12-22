#!/bin/bash
set -euo pipefail
for t in "$@"; do
case "$t" in host|child|leaf) flags="--only=$t";; orphan) flags="--only=leaf --exit --late";; *) exit 2;; esac
tart exec lan004a /bin/bash -c "set -e
cd /Applications
codesign --verify --deep --strict LANProbe.app
nc -vz -G 2 10.77.0.2 41882
id=\$(uuidgen)
echo $t \$id
open -n LANProbe.app --args \$id --vm $flags
sleep 5
cat \"\$(getconf DARWIN_USER_TEMP_DIR)\"lan-\$id-*.log |sort -n" 2>&1 |tee -a poc004.log
done
