set -eu
sudo /sbin/ifconfig en0 inet 10.77.0.1 netmask 255.255.255.0
mkdir -p ~/lab ~/Runtime/{paseo,openclaw,patch}
cd ~/Runtime
d="/Volumes/My Shared Files/QA"
cp "$d/probe.cjs" ~/lab/
tar xf "$d/patch.tgz" -C patch --strip-components 1
mv patch/bin .
mv bin/node bin/node-real
cat >bin/node <<'SH'
#!/bin/sh
export NODE_OPTIONS="--require=/Users/admin/lab/probe.cjs $NODE_OPTIONS"
exec /Users/admin/Runtime/bin/node-real "$@"
SH
chmod +x bin/node
tar xf "$d/clean-paseo.tar.gz" -C paseo
tar xf "$d/clean-claw.tar.gz" -C openclaw
