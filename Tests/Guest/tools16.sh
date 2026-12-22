set -eu
cd ~/lab
for tool in paseo openclaw;do
 id=$(uuidgen)
 (for i in {1..65};do if grep -q "$id" "$id.log";then echo "$tool ready" >&2; sleep 2;exit;fi;sleep 1;done) | ./LANAccess.app/Contents/Helpers/ToolHost "$tool" "$id" supervise "$HOME/Runtime" >"$id.log"
 grep "$id" "$id.log"
 if lsof -nP -iTCP:26799 -iTCP:28789 -sTCP:LISTEN;then exit 1;fi
 echo "$tool stopped"
done
