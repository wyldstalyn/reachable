// Copies only the distributable bundle into an unrelated temporary repo layout.
// No original-workspace imports, package installation, camera, or Lens access.
import assert from 'node:assert/strict';
import {cpSync, mkdtempSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {tmpdir} from 'node:os';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';

const dir=dirname(fileURLToPath(import.meta.url));
const temporary=mkdtempSync(join(tmpdir(),'reachable-portable-'));
const copiedCore=join(temporary,'specs/core');
mkdirSync(copiedCore,{recursive:true});
const files=['ReachableIntentCore.ts','ReachableHandSession.ts','test-differential.mjs','test-portability.mjs','package.json','fixtures','README.md','.gitignore'];
for(const file of files)cpSync(join(dir,file),join(copiedCore,file),{recursive:true});
mkdirSync(join(temporary,'src'));
cpSync(join(dir,'fixtures/canonical/intent.js'),join(temporary,'src/intent.js'));
writeFileSync(join(temporary,'package.json'),'{"private":true,"type":"module"}\n');
const results=[];
function run(name,extraEnv={}){
  // Explicit empty PATH proves the default run has no compiler/npm dependency.
  const child=spawnSync(process.execPath,['test-differential.mjs'],{
    cwd:copiedCore,env:{PATH:'',...extraEnv},encoding:'utf8'
  });
  assert.equal(child.status,0,`${name} failed:\n${child.stdout}\n${child.stderr}`);
  const evidence=JSON.parse(readFileSync(join(copiedCore,'port-evidence.json'),'utf8'));
  assert.equal(evidence.status,'PASS');assert.equal(evidence.comparisons,55971);
  assert.equal(evidence.sources[0].path,'../../src/intent.js');
  assert(!JSON.stringify(evidence).includes(temporary),'report must not encode machine-specific temp paths');
  const result={name,exitCode:child.status,node:evidence.node,runtimeLoader:evidence.runtimeLoader,
    comparisons:evidence.comparisons,counts:evidence.counts,typecheck:evidence.typecheck,typescript:evidence.typescript,
    compilerSource:evidence.compilerSource,canonicalSource:evidence.sources[0],stderr:child.stderr.trim().replace(/\(node:\d+\)/g,'(node)')};
  results.push(result);return evidence;
}
const nodeOnly=run('clean copy; Node only; default relative canonical path');
assert.match(nodeOnly.typecheck,/SKIPPED/);
assert.match(nodeOnly.runtimeLoader,/stripTypeScriptTypes/);
if(process.env.REACHABLE_TSC){
  const strict=run('clean copy; explicitly supplied existing TypeScript compiler',{REACHABLE_TSC:resolve(process.env.REACHABLE_TSC)});
  assert.match(strict.typecheck,/^PASS/);
}
const digest=path=>createHash('sha256').update(readFileSync(path)).digest('hex');
const evidence={generatedAt:new Date().toISOString(),status:'PASS',
  command:'node test-portability.mjs (optional REACHABLE_TSC for strict second run)',
  layout:'temporary external directory containing src/intent.js and specs/core; no original-workspace dependency',
  explicitDependencies:['Node with built-in stripTypeScriptTypes','vendored canonical fixture copied to src/intent.js',
    ...(process.env.REACHABLE_TSC?['caller supplied existing TypeScript compiler for strict second run']:[])],
  networkAccess:'none requested',installedPackages:0,results,
  cleanCopyInputs:files,
  distributedFiles:[...files,'port-evidence.json','synthetic-command-trace.json','portability-evidence.json','evidence'],
  canonicalSHA256:digest(join(temporary,'src/intent.js')),
  limitations:['Offline portability and control behavior only; no Lens compilation or Preview verification',
    'Node stripping is not a typecheck; strict results are reported separately'],
  temporaryCopyRetained:true};
writeFileSync(join(dir,'portability-evidence.json'),JSON.stringify(evidence,null,2)+'\n');
console.log(JSON.stringify({status:'PASS',runs:results.map(r=>({name:r.name,comparisons:r.comparisons,typecheck:r.typecheck})),temporaryCopyRetained:true},null,2));
