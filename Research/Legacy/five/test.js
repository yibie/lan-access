const fs=require('fs'), net=require('net')
let n=0
function tick(){
 const s=fs.readFileSync('/Users/admin/lan005/phase','utf8')
 if(s==='stop'||++n>600)return
 const c=net.connect(41882,'10.77.0.2')
 let done=false
 function end(r){if(done)return;done=true;c.destroy();console.log(s,'node',process.pid,process.ppid,r);setTimeout(tick,1000)}
 c.once('connect',()=>end('ok')).once('error',e=>end(e.code)).setTimeout(2000,()=>end('timeout'))
}
tick()
