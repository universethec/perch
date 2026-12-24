// Run against an isolated mock extension host, with no VS Code or real cache.
const assert=require('node:assert/strict');
const fs=require('node:fs'), os=require('node:os'), path=require('node:path');
const dir=fs.mkdtempSync(path.resolve('build/bridge-test-'));
os.homedir=()=>dir;
const root=path.join(dir,'Library','Caches','com.universethec.perch');
let a,b,start,end,close;
const t1={processId:Promise.resolve(102),show:()=>{a=true}};
const t2={processId:Promise.resolve(103),show:()=>{b=true}};
const mock={window:{state:{focused:true},terminals:[t1,t2],
    onDidOpenTerminal(){},onDidCloseTerminal(f){close=f},
    onDidStartTerminalShellExecution(f){start=f},onDidEndTerminalShellExecution(f){end=f},
    onDidChangeWindowState(){}},workspace:{name:'Example',onDidChangeWorkspaceFolders(){}},env:{}};
const m=require('node:module'),original=m._load;
m._load=(name,...args)=>name==='vscode'?mock:original(name,...args);
require('../../Bridge/foreground').inspect = async entries=>entries.map(()=>({}));
const subs=[];
require('../../Bridge/extension').activate({subscriptions:subs});
m._load=original;
const read=()=>JSON.parse(fs.readFileSync(path.join(root,fs.readdirSync(root).find(f=>f.endsWith('.json')))));
const evt={terminal:t1,execution:{commandLine:'sensitive'}};
start(evt);
start({terminal:t2,execution:{}});
end({...evt,exitCode:1});
assert.deepEqual(read().terminals.map(t=>t.state),['error','running']);
assert(!JSON.stringify(read()).includes('sensitive'));
const {token,terminals}=read();
fs.writeFileSync(path.join(root,token+'.select'),JSON.stringify({id:terminals[1].id,time:Date.now()}));
setTimeout(()=>{
    assert(!a && b);
    close(t2);
    assert.equal(read().terminals.length,1);
    subs.at(-1).dispose();
    console.log("Two terminals, isolated states, exact selection, privacy and close passed");
},180);
