parent=$PPID
for ((i=0;i<600;i++));do
 [[ $(ps -p $$ -o ppid= | tr -d " ") == "$parent" ]] || exit 0
 s=$(cat /Users/admin/lan008/phase)
 if nc -G 2 -z 10.77.0.2 41882 2>/dev/null;then r=ok;else r=failed;fi
 echo "$s shell $$ $PPID $r"
 sleep 1
done
