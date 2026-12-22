set -eu
cd /Users/admin/lab
test -f journal && test ! -s journal
ditto -xk "/Volumes/My Shared Files/QA/lab.zip" .
exe=./LANAccessLab.app/Contents/MacOS/LANAccessLab
start(){
  mkfifo "$1"
  "$exe" --guest --supervise < "$1" &
  pid=$!
  exec 3>"$1"
}
untilnote(){
  for i in {1..100};do grep -q "$1" journal && return; sleep 1;done
  cat journal;exit 1
}
start late
untilnote 'health openclaw true'
"$exe" --guest --supervise </dev/null 3>&- || test $? = 75
grep 'duplicate blocked' journal
kill -9 "$pid"
wait "$pid" || :
exec 3>&-
sleep 2
"$exe" --guest --supervise </dev/null
grep 'uncertain ownership blocked' journal
cat journal
lsof -nP -iTCP:26799 -iTCP:28789 -sTCP:LISTEN
