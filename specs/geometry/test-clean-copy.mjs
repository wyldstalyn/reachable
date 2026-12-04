import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const bundle=path.dirname(fileURLToPath(import.meta.url));
const threeRoot=process.env.REACHABLE_THREE_ROOT || path.dirname(path.dirname(fileURLToPath(import.meta.resolve('three'))));
const temporary=await fs.mkdtemp(path.join(os.tmpdir(),'reachable-geometry-clean-copy-'));
const copied=path.join(temporary,'geometry');
const hash=b=>crypto.createHash('sha256').update(b).digest('hex');
const artifacts=['ReachableReachyMini','ReachableAutonomousLamp','ReachableTargetMarker']
  .flatMap(name=>[`${name}.glb`,`${name}.lens-cm.json`]);
const evidence={status:'pending',scope:'Offline clean-copy export; no Lens import, render or input verification',dependency:{package:'three',version:JSON.parse(await fs.readFile(path.join(threeRoot,'package.json'),'utf8')).version,source:'explicit existing local package; not copied or installed'},copyLocation:'OS temporary directory outside source workspace',checks:[],artifactHashes:{}};
try {
  await fs.cp(bundle,copied,{recursive:true,filter:p=>!['node_modules','.git','clean-copy-evidence.json'].includes(path.basename(p))});
  // Remove outputs to prove this clean copy actually generates them from fixtures.
  for(const file of [...artifacts,'geometry-validation.json']) await fs.rm(path.join(copied,file),{force:true});
  const result=spawnSync(process.execPath,['export-geometry.mjs'],{cwd:copied,env:{...process.env,REACHABLE_THREE_ROOT:threeRoot,REACHABLE_LAMP_KINEMATICS:''},encoding:'utf8',timeout:60000});
  assert.equal(result.status,0,result.stderr||result.error?.message);
  const report=JSON.parse(await fs.readFile(path.join(copied,'geometry-validation.json'),'utf8'));
  assert.equal(report.artifacts.length,3); assert(report.checks.length>=6);
  for(const file of artifacts) {
    const source=await fs.readFile(path.join(bundle,file)),generated=await fs.readFile(path.join(copied,file));
    assert.equal(hash(generated),hash(source),`${file} clean-copy output differs`);
    evidence.artifactHashes[file]=hash(generated);
  }
  evidence.checks.push('Copied bundle outside workspace, removed six generated asset files and validation report, then regenerated using only bundled fixtures and explicit existing Three');
  evidence.checks.push('All six clean-copy asset outputs match distributed asset SHA-256 exactly');
  evidence.checks.push(...report.checks);
  async function inspect(directory) {
    for(const e of await fs.readdir(directory,{withFileTypes:true})) {
      const p=path.join(directory,e.name);
      if(e.isDirectory()){assert.notEqual(e.name,'node_modules');await inspect(p);}
      else if(/\.(mjs|json|md)$/.test(e.name)) {
        const contents=await fs.readFile(p,'utf8');
        const machinePrefix=String.fromCharCode(47)+'Users'+String.fromCharCode(47);
        const linuxPrefix=String.fromCharCode(47)+'home'+String.fromCharCode(47);
        assert(!contents.includes(machinePrefix)&&!contents.includes(linuxPrefix),`Machine-specific path leaked in ${e.name}`);
      }
    }
  }
  await inspect(copied);
  evidence.checks.push('Distributable source, JSON and Markdown contain no machine-specific user-home paths');
  evidence.status='passed';
} finally {
  await fs.rm(temporary,{recursive:true,force:true});
}
evidence.temporaryCopyRemoved=true;
await fs.writeFile(path.join(bundle,'clean-copy-evidence.json'),JSON.stringify(evidence,null,2)+'\n');
console.log(JSON.stringify(evidence,null,2));
