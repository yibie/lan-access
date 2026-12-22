set -eu
case "$1" in deny|allow|revoke|again) ;; *) exit 1;; esac
tart exec lan003a /bin/bash -c '
set -eu
nc -vz -G 3 10.77.0.2 41882
for mode in normal --exit; do
id=$(uuidgen)
echo "$mode $id"
open -n /Applications/LANProbe.app --args "$id" --vm "$mode"
sleep 9
cat "$(getconf DARWIN_USER_TEMP_DIR)"lan-"$id"-*.log |sort -n
done' > "poc003-$1.log" 2>&1
grep -E "connected|Denied" "poc003-$1.log"|cut -d" " -f2,5|sort|uniq -c
