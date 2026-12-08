// Local-only anon key; no production credentials or service-role browser client.
const {createHmac}=require('node:crypto');
const {spawn}=require('node:child_process');
const encode=value=>Buffer.from(JSON.stringify(value)).toString('base64url');
const unsigned=encode({alg:'HS256',typ:'JWT'})+'.'+encode({iss:'supabase',role:'anon',exp:Math.floor(Date.now()/1000)+86400});
const key=unsigned+'.'+createHmac('sha256','ssim-synthetic-validation-secret-not-production').update(unsigned).digest('base64url');
const child=spawn(process.execPath,['node_modules/next/dist/bin/next','dev'],{stdio:'inherit',env:{...process.env,NEXT_PUBLIC_SUPABASE_URL:'http://127.0.0.1:55535',NEXT_PUBLIC_SUPABASE_ANON_KEY:key}});
for(const signal of ['SIGINT','SIGTERM'])process.on(signal,()=>child.kill(signal));
child.on('exit',code=>process.exit(code||0));
