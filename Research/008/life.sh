set -eu
export PATH=/bin:/usr/bin:/sbin:/usr/sbin
cd ~/lan008
test -f "/Volumes/My Shared Files/Probe/probe.zip"
pid(){ tail -1 "$1"|cut -d" " -f3; }
snapshot(){
 for f in host.log worker.log leaf.log node.out python.out shell.out detach.out agent.log;do test -f "$f" || continue;tail -1 "$f";done
 ps -axo pid,ppid,command |grep -E "^ *[0-9]+ +[0-9]+ +(/Applications/LANProbe.app/|/Users/admin/lan008/|/bin/bash /Users/admin/lan008/|.*[P]ython.* /Users/admin/lan008/)" || :
}
crash(){
 p=$(pid "$1")
 test "$(ps -p "$p" -o comm=)" = "$2"
 echo "guest crash $1 $p"
 kill -KILL "$p"
}
archive(){
 printf end >phase
 sleep 3
 mkdir "$1"
 for f in *.out *.log *.done duplicate timeout;do if test -f "$f";then mv "$f" "$1/";fi;done
}
start(){
 printf start >phase
 open /Applications/LANProbe.app --args --guest
 sleep 4
 snapshot
}
case "$1" in
worker)
 open -n /Applications/LANProbe.app --args --guest
 sleep 2
 cat duplicate;echo
 snapshot
 crash worker.log "$PWD/Helper"
 sleep 4
 snapshot
 ;;
host)
 launchctl bootout gui/$(id -u)/org.lan008.control || :
 archive before-host
 cp "/Volumes/My Shared Files/Probe/test.sh" .
 start
 crash host.log /Applications/LANProbe.app/Contents/MacOS/LANProbe
 sleep 4
 snapshot
 ls *.done
 ;;
slow|normal)
 archive "clean-$1"
 if test "$1" = slow;then touch slow;fi
 start
 printf stop >phase
 sleep 6
 if test "$1" = slow;then cat timeout;echo;snapshot;sleep 6;fi
 snapshot
 ls *.done
 printf end >phase
 ;;
esac
