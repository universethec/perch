'use strict';
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {inspect} = require('./foreground');
const {randomUUID} = require('node:crypto');

function activate(context) {
    const {window, workspace, env} = require('vscode');
    if (process.platform !== 'darwin' || env.remoteName) return;
    const root = path.join(os.homedir(), 'Library', 'Caches', 'com.universethec.perch');
    fs.mkdirSync(root, {recursive:true, mode:0o700});
    const info = fs.lstatSync(root);
    if (!info.isDirectory() || info.uid !== process.getuid() || (info.mode & 0o077)) return;
    const token = randomUUID();
    const snapshot = path.join(root, token + '.json');
    const request = path.join(root, token + '.select');
    const states = new Map();
    let closed = false;
    let checking = false;
    const groups = new WeakMap();
    async function refresh() {
        if (closed || checking) return;
        const pairs = [...states].filter(([,e])=>e.pid>1);
        if (!pairs.length) return;
        checking = true;
        try {
            const results = await inspect(pairs.map(([,e])=>e));
            if (closed) return;
            pairs.forEach(([terminal,entry],i)=>{
                const r=results[i];
                if (!r.group || states.get(terminal)!==entry) return;
                const prev=groups.get(terminal);
                groups.set(terminal,r.group);
                if (r.agent) {
                    entry.agent = r.agent;
                    entry.status = 'quiet';
                } else {
                    if (entry.agent && prev!==r.group) clearSignal(terminal);
                    delete entry.agent;
                    delete entry.status;
                    if (r.remote) entry.state='unknown';
                    else if (!r.idle) entry.state='running';
                    else if (entry.state==='running' || entry.state==='unknown') entry.state='quiet';
                }
            });
            write();
        } catch { /* Process groups may exit during discovery. */ }
        finally { checking = false; }
    }
    function write() {
        if (closed) return;
        try {
            const terminals = window.terminals.map(t => states.get(t)).filter(Boolean);
            const data = {token, name:workspace.name || '', updated:Date.now(), terminals};
            const tmp = snapshot+'.tmp';
            fs.writeFileSync(tmp, JSON.stringify(data), {mode:0o600});
            fs.renameSync(tmp, snapshot);
        } catch { /* Perch is optional. Do not disturb the editor. */ }
    }
    function clearSignal(t) {
        const entry = states.get(t);
        if (!entry) return;
        try {fs.unlinkSync(path.join(root,entry.id+'.signal'));} catch {}
    }
    function register(t) {
        if (states.has(t)) return;
        const entry = {id:randomUUID(), pid:0, state:'unknown'};
        states.set(t,entry);
        t.processId.then(pid => {
            if (states.get(t) === entry && Number.isSafeInteger(pid)) {
                entry.pid = pid;
                setTimeout(refresh,100);
                write();
            }
        },()=>{});
        write();
    }
    const executions = new WeakMap();
    function started(e) {
        register(e.terminal);
        executions.set(e.terminal,e.execution);
        clearSignal(e.terminal);
        const meta = states.get(e.terminal);
        delete meta.agent;
        delete meta.status;
        meta.state = 'running';
        setTimeout(refresh,300);
        write();
    }
    function ended(e) {
        if (!states.has(e.terminal) || executions.get(e.terminal) !== e.execution) return;
        executions.delete(e.terminal);
        clearSignal(e.terminal);
        delete states.get(e.terminal).agent;
        delete states.get(e.terminal).status;
        states.get(e.terminal).state = e.exitCode == null ? 'unknown' : e.exitCode === 0 ? 'done' : 'error';
        write();
    }
    const reveal = () => {
        if (closed || !fs.existsSync(request)) return;
        try {
            const message = JSON.parse(fs.readFileSync(request,'utf8'));
            fs.unlinkSync(request);
            if (!window.state.focused || Math.abs(Date.now()-message.time)>2500) return;
            for (const [t,meta] of states) {
                if (meta.id === message.id && window.terminals.includes(t)) {
                    t.show(false);
                    break;
                }
            }
        } catch { /* Ignore incomplete requests. */ }
    };
    window.terminals.forEach(register);
    const watch = fs.watch(root,{persistent:false},(_event,file)=>{
        if (file === path.basename(request)) reveal();
    });
    const beat = setInterval(()=>{write();refresh();},4000);
    context.subscriptions.push(
        window.onDidOpenTerminal(register),
        window.onDidCloseTerminal(t=>{clearSignal(t);states.delete(t);write();}),
        window.onDidStartTerminalShellExecution(started),
        window.onDidEndTerminalShellExecution(ended),
        workspace.onDidChangeWorkspaceFolders(write),
        window.onDidChangeWindowState(()=>{write();refresh();}),
        {dispose(){
            closed = true;
            watch.close();
            states.forEach((_,t)=>clearSignal(t));
            clearInterval(beat);
            for (const f of [snapshot,request]) {
                try {fs.unlinkSync(f);} catch {}
            }
        }}
    );
    write();
}
module.exports = {activate};
