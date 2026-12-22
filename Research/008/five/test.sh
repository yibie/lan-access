# Foreground watcher holds stdin. A short-lived sample loop exits on watcher loss.
parent=$$
(
 for ((i=0;i<600;i++));do
  kill -0 "$parent" 2>/dev/null || exit 0
  s=$(cat /Users/admin/lan008/phase)
  if nc -G 2 -z 10.77.0.2 41882 2>/dev/null;then r=ok;else r=failed;fi
  echo "$s shell $parent $PPID $r"
  sleep 1
 done
) &
read line || exit 0
