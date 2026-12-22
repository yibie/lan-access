set -eu
mkdir -p ~/lab/{paseo,claw,patch}
cd ~/lab
touch journal
d="/Volumes/My Shared Files/QA"
cp "$d/probe.cjs" .
tar xf "$d/patch.tgz" -C patch --strip-components 1
for n in paseo claw;do tar xf "$d/clean-$n.tar.gz" -C "$n";done
ditto -xk "$d/lab.zip" .
exe=./LANAccessLab.app/Contents/MacOS/LANAccessLab
{ for i in {1..100};do grep -q 'start openclaw' journal && break;sleep .05;done;echo closing >&2; } | "$exe" --guest --supervise
cat journal
sleep 3
if lsof -nP -iTCP:26799 -iTCP:28789 -sTCP:LISTEN;then exit 1;fi
test ! -e uncertain
echo clean
