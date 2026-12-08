// Bundle existing TS service/tool implementations for real local API assertions.
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const {build}=require('esbuild');
const root=path.resolve(__dirname,'../..');
const outfile=path.join(root,'artifacts/customers-account-access/service-checks.mjs');
(async()=>{
 await build({absWorkingDir:root,entryPoints:['scripts/customers/service-checks.mjs'],outfile,bundle:true,format:'esm',platform:'node',packages:'external',plugins:[{name:'normal-user-client',setup(build){
  build.onResolve({filter:/supabase\/browserClient$/},()=>({path:'normal-user-client',namespace:'local-test'}));
  build.onLoad({filter:/.*/,namespace:'local-test'},()=>({contents:'export function getSupabaseBrowserClient(){return globalThis.__customerTestClient}',loader:'js'}));
 }}]});
 await import(pathToFileURL(outfile).href);
})().catch(error=>{console.error(error);process.exit(1)});
