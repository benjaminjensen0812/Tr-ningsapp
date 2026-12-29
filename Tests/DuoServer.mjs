// Local simulator fixture. No access to hosted Supabase or the device Keychain.
import { PGlite } from '../build/duo-test/node_modules/@electric-sql/pglite/dist/index.js'
import { readFileSync } from 'node:fs'
import { createServer } from 'node:http'
const db = new PGlite()
const a='10000000-0000-4000-8000-000000000001'
const b='20000000-0000-4000-8000-000000000002'
const c='30000000-0000-4000-8000-000000000003'
await db.exec(`create role anon; create role authenticated;
create schema auth;
create function auth.uid() returns uuid language sql as $$select current_setting('request.jwt.claim.sub')::uuid$$;
grant usage on schema auth to authenticated;
create table auth.users(id uuid primary key);
insert into auth.users values ('${a}'),('${b}'),('${c}');
create publication supabase_realtime;`)
await db.exec(readFileSync('supabase/migrations/20261229213413_training_duo.sql','utf8'))
await db.exec('begin;'+readFileSync('Tests/Duo.sql','utf8')+';rollback;')
const rpc = async p=>db.transaction(async tx=>{
  await tx.exec('set local role authenticated')
  await tx.query("select set_config('request.jwt.claim.sub',$1,true)",[p.user])
  return (await tx.query("select public.training_duo_command($1::jsonb) as body",[JSON.stringify(p)])).rows[0].body
})
const owner=await rpc({op:'profile',user:a,name:'Alma'})
await rpc({op:'profile',user:b,name:'Bo'})
await rpc({op:'request',user:b,code:owner.code})
await rpc({op:'accept',user:a,target:b})
let lost=false
createServer(async(req,res)=>{
  try {
    let text=''
    for await(const part of req) text+=part
    const input=JSON.parse(text)
    if(![a,b].includes(input.user.toLowerCase())) throw Error('Test accounts only')
    const data=await rpc(input)
    if(input.op!=='read') console.log(input.op,data.name,data.room?.phase,data.room?.rev,data.room?.partnerVolume)
    if(input.op==='done' && !lost) {lost=true;res.destroy();return}
    res.setHeader('content-type','application/json')
    res.end(JSON.stringify(data))
  } catch(e) {console.error(e.message);res.writeHead(400);res.end()}
}).listen(18742,'127.0.0.1',()=>console.log('Duo SQL tests passed. Ready.'))
