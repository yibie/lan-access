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
cust=$(awk '/^host /{print $2;exit}' journal)
test "$(ps -p "$cust" -o ppid=|tr -d " ")" = "$sup"
ps -p "$cust" -o command=|grep -- '--custodian$'
kill -9 "$cust"
wait "$sup" || :
exec 3>&-
sleep 16
cat journal
cat eof
test -e uncertain
"$exe" --guest --supervise </dev/null
grep 'uncertain ownership blocked' journal
if lsof -nP -iTCP:26799 -iTCP:28789 -sTCP:LISTEN;then exit 1;fi
if ps -axo comm|grep -Ei 'node|paseo|openclaw|LANAccessLab';then exit 1;fi
echo clean
