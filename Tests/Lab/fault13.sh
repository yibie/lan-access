set -eu
cd /Users/admin/lab
test -f journal && test ! -s journal
ditto -xk "/Volumes/My Shared Files/QA/lab.zip" .
exe=./LANAccessLab.app/Contents/MacOS/LANAccessLab
mkfifo owner
"$exe" --guest --supervise <owner &
sup=$!
exec 3>owner
untilnote(){
 for i in {1..90};do grep -q "$1" journal && return;sleep 1;done
 cat journal;exit 1
}
untilnote 'health openclaw true'
cp uncertain saved
grep -q session saved
"$exe" --guest --supervise </dev/null 3>&- || test $? = 75
grep -q 'duplicate blocked' journal
kill -9 "$sup"
wait "$sup" || :
exec 3>&-
untilnote finished
cat journal
test ! -e uncertain
sleep 2
if lsof -nP -iTCP:26799 -iTCP:28789 -sTCP:LISTEN;then exit 1;fi
if ps -axo comm |grep -Ei 'node|paseo|openclaw|LANAccessLab';then exit 1;fi
echo cleaned
sleep 120 &
other=$!
trap 'kill "$other" || :' EXIT
for mode in stale foreign corrupt;do
 cp saved uncertain
 case "$mode" in
 foreign) sed -E "s/(pid.:[0-9]+)/pid\":$other/g" saved > uncertain; grep -q "$other" uncertain;;
 corrupt) echo bad > uncertain;;
 esac
 cp uncertain before
 : > journal
 "$exe" --guest --supervise </dev/null
 grep -q 'uncertain ownership blocked' journal
 cmp before uncertain
 kill -0 "$other"
 echo "$mode blocked, unrelated process alive"
 mv uncertain "$mode"
done
