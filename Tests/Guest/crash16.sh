set -eu
cd ~/lab
for mode in supervise custodian;do
 for tool in paseo openclaw;do
  id=$(uuidgen)
  mkfifo "$id"
  ./LANAccess.app/Contents/Helpers/ToolHost "$tool" "$id" supervise "$HOME/Runtime" < "$id" > "$id.log" &
  pid=$!
  exec 3>"$id"
  for i in {1..65};do grep -q "$id" "$id.log" && break;sleep 1;done
  grep "$id" "$id.log"
  target=$pid
  if test "$mode" = custodian;then target=$(pgrep -P "$pid" -x ToolHost);fi
  ps -p "$target" -o command=|grep -F "ToolHost $tool $id $mode "
  kill -9 "$target"
  wait "$pid" || :
  exec 3>&-
  sleep 12
  if lsof -nP -iTCP:26799 -iTCP:28789 -sTCP:LISTEN;then exit 1;fi
  if ps -axo comm|grep -E 'Runtime/bin/node|Paseo Daemon|Paseo Supervisor|openclaw|ToolHost';then exit 1;fi
  marker="$HOME/Library/Application Support/LANAccess/Runtime/$tool/uncertain"
  if test "$mode" = custodian;then
    test -e "$marker"
    ./LANAccess.app/Contents/Helpers/ToolHost "$tool" "$id" supervise "$HOME/Runtime" </dev/null && exit 1 || test $? = 75
  else test ! -e "$marker";fi
  echo "$tool $mode clean"
 done
done
