import assert from 'node:assert/strict';
import fs from 'node:fs';
import {createClient} from '@supabase/supabase-js';
import {fetchCustomers, insertCustomer, updateCustomer, deleteCustomer} from '../../src/services/customer.service';
import {makeGetCustomerCurrentSeasonOrdersTool} from '../../src/lib/agent/tools/get-customer-current-season-orders';
import {makeGetCustomerOrderFulfillmentStatusTool} from '../../src/lib/agent/tools/get-customer-order-fulfillment-status';

// This entry is bundled and run from the ignored evidence directory.
const dir=new URL('./',import.meta.url);
const clients=[];
for(const account of ['a','b']){
 const client=createClient('http://127.0.0.1:55535','synthetic-local-anon',{auth:{persistSession:false,autoRefreshToken:false}});
 const {data,error}=await client.auth.signInWithPassword({email:account+'@customers.synthetic.test',password:'Synthetic-only-123456!'});
 assert(!error,'Synthetic Auth failed; credentials omitted');
 clients.push({client,user:data.user});
}
const input={customer_name:'SDK Boundary '+Date.now(),phone_number:' 555-0100 ',address:' 1 Synthetic Lane ',city:' Testville ',province:' ON ',postal_code:' K0A 0A0 ',farm_name:' ',tsa_number:''};
const fixtures=JSON.parse(fs.readFileSync(new URL('api-results.json',dir)));
const ids=fixtures.fixture_ids;
let assertions=0;
for(let index=0;index<2;index++){
 const {client,user}=clients[index];
 globalThis.__customerTestClient=client; // Test-only injected normal user client, not an authorization mock.
 const own=index===0?ids.customer_a:ids.customer_b,foreign=index===0?ids.customer_b:ids.customer_a;
 const records=await fetchCustomers();
 assert(records.some(row=>row.id===own));assert(!records.some(row=>row.id===foreign));
 const snapshot=(await clients[1-index].client.from('customers').select('*').eq('id',foreign).single()).data;
 for(const id of [foreign,'00000000-0000-4000-8000-000000999999']){
  await assert.rejects(updateCustomer(id,input),/^Error: Customer not found or unavailable$/);
  await assert.rejects(deleteCustomer(id),/^Error: Customer not found or unavailable$/);
  assertions+=2;
 }
 assert.deepEqual((await clients[1-index].client.from('customers').select('*').eq('id',foreign).single()).data,snapshot);
 const created=await insertCustomer({...input,user_id:clients[1-index].user.id,id:foreign});
 const stored=(await client.from('customers').select('*').eq('id',created.id).single()).data;
 assert.equal(stored.user_id,user.id);assert.equal(stored.phone_number,'555-0100');assert.equal(stored.farm_name,null);
 await updateCustomer(created.id,{...input,city:' Updated Testville ',farm_name:'',tsa_number:''});
 assert.equal((await client.from('customers').select('city').eq('id',created.id).single()).data.city,'Updated Testville');
 await deleteCustomer(created.id);
 await assert.rejects(deleteCustomer(own),/linked business records/);
 assertions+=5;
 const {data:thread,error:threadError}=await client.from('agent_threads').insert({title:'Synthetic customer lookup validation'}).select('id').single();
 assert(!threadError,'Synthetic telemetry thread setup failed');
 for(const makeTool of [makeGetCustomerCurrentSeasonOrdersTool,makeGetCustomerOrderFulfillmentStatusTool]){
  const tool=makeTool(client,client,user.id,thread.id,'Show customer orders in 2027');
  const ownResult=await tool.execute({customerName:index===0?'A Private Farm':'B Private Farm',seasonYear:2027,includePricing:true},{toolCallId:'local-test',messages:[]});
  assert(ownResult.row_count>0);
  const foreignResult=await tool.execute({customerName:index===0?'B Private Farm':'A Private Farm',seasonYear:2027,includePricing:true},{toolCallId:'local-test',messages:[]});
  assert.equal(foreignResult.row_count,0);
  assert(!JSON.stringify(foreignResult).includes(index===0?'B Private Details':'A Private Details'));
  assertions+=2;
 }
}
fs.writeFileSync(new URL('service-results.json',dir),JSON.stringify({passed:true,assertions,normal_user_sessions:true,authorization_mocked:false,production_requests:0,checks:['actual customer service hidden/nonexistent ID parity and zero-row detection','normal user insert trigger, allowlist, trim, update/delete and FK messages','two existing AI tool implementations return own records and no foreign matches; no LLM request']},null,2));
console.log('PASS:',assertions,'real-session SDK/service/AI-tool assertions.');
