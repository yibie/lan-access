// Guest-only instrumentation. No reads of app data, no hooks into application methods.
const fs=require('node:fs'), net=require('node:net');
const base='/Users/admin/lab/';
if(require('node:worker_threads').isMainThread){
 const pid=process.pid;
 fs.appendFileSync(base+'loaded',pid+'\n');
 let last='';
 setInterval(()=>{
  let phase;
  try {phase=fs.readFileSync(base+'sample.'+pid,'utf8').trim()}catch{return}
  if(phase===last || !/^[a-z]+[0-9]+$/.test(phase))return;
  last=phase;
  const id=phase+' '+pid;
  const c=net.createConnection({host:'10.77.0.2',port:41882});
  let complete=false;
  function end(result){if(!complete){complete=true;fs.appendFileSync(base+'samples',id+' '+result+'\n');c.destroy()}}
  c.once('connect',()=>c.write(id+'\n')).once('data',d=>end(d.toString()==='ack'?'ack':'unknown'))
   .once('error',e=>end(e.code)).setTimeout(2500,()=>end('timeout'));
 },200).unref()
}
