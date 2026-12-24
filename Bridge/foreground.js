'use strict';
// Examine only local terminal process groups. No command lines or terminal data.
const {execFile} = require('node:child_process');
const {promisify} = require('node:util');
const exec = promisify(execFile);
async function list(ids,columns) {
    if (!ids.length) return [];
    const {stdout} = await exec('/bin/ps',['-p',ids.join(','),'-o',columns],
        {timeout:1500, maxBuffer:131072});
    return stdout.trim().split('\n').map(l=>l.trim().split(/\s+/));
}
async function inspect(entries) {
    const ids = entries.map(e=>e.pid).filter(pid=>Number.isSafeInteger(pid)&&pid>1);
    const groups = new Map((await list(ids,'pid=,tpgid=')).map(([pid,g])=>[Number(pid),Number(g)]));
    const fg = Array.from(new Set([...groups.values()].filter(g=>Number.isSafeInteger(g)&&g>1)));
    const names = new Map((await list(fg,'pid=,comm=')).map(([pid,...name])=>[Number(pid),name.join(' ').split('/').pop()]));
    return entries.map(e=>{
        const group = groups.get(e.pid);
        const command = names.get(group);
        const agent = command==='codex'?'Codex':command==='claude'?'Claude':undefined;
        if (!command) return {};
        if (agent) return {agent,group};
        if (command==='tmux' || command==='ssh') return {group,remote:true};
        return {group,idle:group===e.pid};
    });
}
module.exports={inspect};
