#!/usr/bin/env python3
"""Destructive synthetic validation. Hard-coded isolated Docker DB; never accepts a remote URL."""
import concurrent.futures, json, pathlib, subprocess, unittest, urllib.request, urllib.error, uuid
ROOT=pathlib.Path(__file__).resolve().parents[2]
DB='ssim_size_synthetic'; CONTAINER='ssim-size-db'
REST='http://127.0.0.1:55433'; AUTH='http://127.0.0.1:55434'
def sql(query, fail=True):
    p=subprocess.run(['docker','exec','-i',CONTAINER,'psql','-X','-U','postgres','-d',DB,'-v','ON_ERROR_STOP=1','-Atq'],input=query,text=True,capture_output=True)
    if fail and p.returncode: raise AssertionError(p.stderr)
    return p.stdout.strip() if fail else p

def file(path,fail=True):
    path=pathlib.Path(path)
    query=path.read_text().replace(r'\ir conservation.sql',(path.parent/'conservation.sql').read_text()) if r'\ir conservation.sql' in path.read_text() else path.read_text()
    return sql(query,fail)
def scalar(q): return json.loads(sql("select coalesce(to_json("+q+"),'null'::json);"))
def u(n): return str(uuid.UUID(int=n))
def lit(v): return "'"+str(v).replace("'","''")+"'"
def call(path,body=None,token=None,method=None,base=REST):
    headers={'Content-Type':'application/json'}
    if token: headers['Authorization']='Bearer '+token
    req=urllib.request.Request(base+path,data=json.dumps(body).encode() if body is not None else None,headers=headers,method=method)
    try:
        with urllib.request.urlopen(req,timeout=30) as r:return r.status,json.loads(r.read() or 'null')
    except urllib.error.HTTPError as e:return e.code,json.loads(e.read() or 'null')
def login(email):
    status,r=call('/token?grant_type=password',{'email':email,'password':'Synthetic-only-123456!'},base=AUTH)
    if status!=200: status,r=call('/signup',{'email':email,'password':'Synthetic-only-123456!'},base=AUTH)
    assert status==200,(status,{k:v for k,v in r.items() if k!='access_token'})
    assert r['user']['role']=='authenticated','Synthetic Auth must issue the actual authenticated role'
    return r['user']['id'],r['access_token']

def fixture(a,b):
    """Synthetic equivalents only. Fixed IDs make archive/link checks reproducible."""
    def insert(t,rows):
        for row in rows:
            cols=','.join(row);vals=','.join('null' if v is None else lit(v) for v in row.values())
            chunks.append(f'insert into public.{t}({cols}) values({vals});')
    chunks=[]
    insert('products',[dict(id=u(i),product_name=f'Synthetic Product {i}',crop='corn' if i in (101,102) else ('packaging' if i==105 else 'soybean'),chu=2500,seed_trait='TEST',seed_size_default=None) for i in range(101,106)])
    insert('treatments',[dict(id=u(i),treatment_name=name) for i,name in [(201,'TREAT1'),(202,'TREAT2'),(203,'NO_TREATMENT')]])
    insert('customers',[dict(id=u(i),user_id=owner,customer_name=f'Synthetic Customer {i}',address='test',city='test',province='ON',postal_code='TEST',phone_number='test') for i,owner in [(301,a),(302,a),(303,b)]])
    insert('bayer_shipments',[dict(id=u(i),user_id=owner,shipment_date='2026-11-01',shipment_number=f'TEST-{i}',season_year=year) for i,owner,year in [(401,a,2027),(402,a,2027),(403,a,2027),(404,a,2027),(405,a,2027),(406,b,2027),(407,a,2026),(408,a,2027)]])
    receipts=[];rid=1000
    groups=[(401,101,201,'bag',[32,70,60],['AF2','AR','AR2'],[True]*3,True),(402,101,201,'bag',[300,120],['AF2','AR2'],[True,False],True),(403,101,201,'bag',[120,-20],['AR','AR2'],[True]*2,False),(404,101,201,'bag',[20,-20],['AR','AR2'],[False]*2,True),(405,101,201,'bag',[-30,-10],['AR','AR2'],[False]*2,True),(401,101,202,'bag',[7],['AR'],[False],True),(401,101,201,'tote',[9],['AR'],[False],True),(406,101,201,'bag',[555],['AR'],[False],True),(407,101,201,'bag',[11],['AR'],[False],True),(408,102,201,'bag',[32,70,60],['AF2','AR','AR2'],[False]*3,True)]
    for shipment,p,t,pkg,quantities,sizes,flags,same in groups:
        for index,(qty,size,verified) in enumerate(zip(quantities,sizes,flags)):
            rid+=1
            receipts.append(dict(id=u(rid),shipment_id=u(shipment),user_id=b if shipment==406 else a,product_id=u(p),treatment_id=u(t),units_received=qty,seed_size=size,package_type=pkg,created_at=f'2026-10-{index+1:02d}T00:00:00Z',is_verified=str(verified).lower(),verified_by=a if verified else None,verified_at=(f'2026-11-{1 if same else index+1:02d}T00:00:00Z') if verified else None))
    insert('bayer_shipment_items',receipts)
    insert('bayer_year_end_verifications',[dict(id=u(1500+i),user_id=a,season_year=2027,product_id=u(101),treatment_id=u(t),seed_size=size,package_type=pkg,is_verified=str(flag).lower(),verified_by=a if flag else None,verified_at='2026-11-01T00:00:00Z' if flag else None) for i,(t,size,pkg,flag) in enumerate([(201,'AR','bag',True),(201,'AF2','bag',True),(202,'AR','bag',True),(202,'AF2','bag',False),(201,'AR','tote',True),(201,'AR2',None,True)])])
    orders=[];items=[]
    for oid,iid,owner,customer,product,units,early,year in [(501,601,a,301,101,30,5,2027),(502,602,a,301,101,60,0,2027),(503,603,a,301,102,100,0,2027),(504,604,a,301,103,21,0,2027),(505,605,b,303,101,500,0,2027),(506,606,a,302,101,200,0,2027),(507,607,a,301,101,300,0,2026),(508,608,a,301,104,50,0,2027)]:
        orders.append(dict(id=u(oid),user_id=owner,customer_id=u(customer),order_date='2026-10-01' if early else '2026-09-01',season_year=year,early_pay_pct=early,total_units=units,total_after_all_discounts=f'{units*101}.23',total_profit=f'{units*5}.17'))
        items.append(dict(id=u(iid),order_id=u(oid),user_id=owner,product_id=u(product),treatment_id=u(201),package_type='bag',seed_size='AR',units=units,retail_price_per_unit='101.23',line_total_after_all_discounts=f'{units*101}.23',total_profit=f'{units*5}.17'))
    insert('orders',orders);insert('order_items',items)
    # Emulate historical blank order size predating the corn validation trigger.
    chunks += ['alter table public.order_items disable trigger trg_order_items_seed_size_corn;',f'update public.order_items set seed_size=null where id={lit(u(603))};','alter table public.order_items enable trigger trg_order_items_seed_size_corn;']
    insert('delivery_headers',[dict(id=u(701),user_id=a,customer_id=u(301),delivery_date='2026-11-01',season_year=2027)])
    insert('deliveries',[dict(id=u(i),user_id=a,customer_id=u(301),delivery_date='2026-11-01',season_year=2027,product_id=u(p),treatment_id=u(201),package_type='bag',seed_size='AF2',units_delivered=qty,order_id=u(oid) if oid else None,order_item_id=u(iid) if iid else None,delivery_header_id=u(701)) for i,p,qty,oid,iid in [(801,102,40,503,603),(802,103,20,504,604),(803,105,4,None,None)]])
    # Preserve an existing package-mismatched link as discovered in the live review.
    insert('deliveries',[dict(id=u(804),user_id=a,customer_id=u(301),delivery_date='2026-11-01',season_year=2027,product_id=u(103),treatment_id=u(201),package_type='tote',seed_size='AR',units_delivered=1,order_id=u(504),order_item_id=u(604),delivery_header_id=u(701))])
    insert('returns',[dict(id=u(901),user_id=a,customer_id=u(301),return_date='2026-11-02',season_year=2027,product_id=u(102),treatment_id=u(201),package_type='bag',seed_size='AF2',units_returned=5,order_id=u(503),order_item_id=u(603))])
    insert('replants',[dict(id=u(902),user_id=a,customer_id=u(301),replant_date='2026-11-03',season_year=2027,product_id=u(102),treatment_id=u(201),package_type='bag',seed_size='AR2',units_replanted=10,order_id=u(503),order_item_id=u(603),original_delivery_id=u(801),original_return_id=u(901))])
    insert('staged_deliveries',[dict(id=u(i),user_id=a,customer_id=u(301),season_year=2027,staged_date='2026-11-05',status=status) for i,status in [(1101,'in_progress'),(1102,'converted'),(1103,'cancelled'),(1104,'in_progress'),(1105,'in_progress')]])
    insert('staged_delivery_items',[dict(id=u(1200+i),user_id=a,staged_delivery_id=u(h),product_id=u(p),treatment_id=u(201),package_type='bag',seed_size='AR',units_staged=q) for i,h,p,q in [(1,1101,102,17),(2,1102,102,60),(3,1103,102,70),(4,1104,103,8),(5,1105,104,3)]])
    insert('pricing',[dict(id=u(1301),product_id=u(101),treatment_id=u(201),pricing_year=2027,season_year=2027,retail_price='123.45')])
    return '\n'.join(chunks)

A=TOKEN_A=B=TOKEN_B=None
class Validation(unittest.TestCase):
    def rpc(self,op,payload,token=None,key=None,ok=True):
        status,data=call('/rpc/ssim_write_v1',{'p_operation':op,'p_payload':payload,'p_request_id':key or str(uuid.uuid4())},token or TOKEN_A)
        if ok:self.assertEqual(status,200,data)
        else:self.assertGreaterEqual(status,400,data)
        return data
    def hdr(self,kind='deliveries',customer=301,year=2027):
        return dict(customer_id=u(customer),season_year=year,**{{'deliveries':'delivery_date','returns':'return_date','replants':'replant_date'}[kind]:'2026-12-01'},notes=None)
    def movement(self,kind='deliveries',product=101,units=1,**kw):
        qty={'deliveries':'units_delivered','returns':'units_returned','replants':'units_replanted'}[kind]
        return {'kind':kind,'header':self.hdr(kind),'lines':[dict(product_id=u(product),treatment_id=u(201),package_type='bag',**{qty:units},**kw)]}
    def test_01_consolidation_and_conservation(self):
        for shipment,expected in [(401,162),(402,420),(403,100),(404,0),(405,-40)]:
            got=scalar(f"(select units_received from bayer_shipment_items where shipment_id='{u(shipment)}' and product_id='{u(101)}' and treatment_id='{u(201)}' and package_type='bag')")
            self.assertEqual(got,expected)
        self.assertEqual(scalar('(select count(*) from bayer_shipment_items)'),10)
        self.assertTrue(scalar("(select controls_before=controls_after from ssim_size_audit.runs)"))
        self.assertEqual(scalar("(select count(*) from information_schema.columns where table_schema='public' and column_name in ('seed_size','seed_size_default'))"),0)
        self.assertEqual(scalar("(select count(*) from ssim_size_audit.facts where source_table='bayer_shipment_items' and survivor_id is not null)"),18)
        self.assertEqual(scalar(f"(select order_item_id::text from deliveries where id='{u(801)}')"),u(603))
        self.assertIsNone(scalar(f"(select order_item_id::text from deliveries where id='{u(803)}')"))
    def test_02_verification(self):
        self.assertTrue(scalar(f"(select is_verified from bayer_shipment_items where id='{u(1001)}')"))
        for i in (1004,1006):self.assertFalse(scalar(f"(select is_verified from bayer_shipment_items where id='{u(i)}')"))
        self.assertEqual(scalar('(select count(*) from bayer_year_end_verifications)'),3)
        self.assertFalse(scalar(f"(select is_verified from bayer_year_end_verifications where treatment_id='{u(202)}')"))
    def test_03_inventory_actual_authenticated_api(self):
        status,rows=call('/v_on_hand_inventory?product_id=eq.'+u(102),token=TOKEN_A)
        self.assertEqual(status,200,rows);self.assertEqual(len(rows),1)
        r=rows[0];self.assertEqual([r[k] for k in ('units_received','units_delivered','units_replanted','units_returned','units_on_hand','units_staged','available_units')],[162,40,10,5,117,17,100])
        status,rows=call('/v_on_hand_inventory?product_id=eq.'+u(103)+'&package_type=eq.bag',token=TOKEN_A)
        self.assertEqual(rows[0]['available_units'],-28) # delivered-only plus staging; no receipts
        self.assertEqual(rows[0]['units_received'],0)
        status,rows=call('/v_on_hand_inventory?product_id=eq.'+u(101),token=TOKEN_B)
        self.assertEqual(len(rows),1);self.assertEqual(rows[0]['units_received'],555)
        status,rows=call('/v_on_hand_inventory?product_id=eq.'+u(104),token=TOKEN_A)
        self.assertEqual([rows[0]['units_on_hand'],rows[0]['available_units']],[0,-3])
        # Refresh cannot regress to MAX physical. Check detail/wide sums under real JWT claims.
        sql('select public.refresh_on_hand_inventory_wide_view();')
        detail=call('/v_on_hand_inventory',token=TOKEN_A)[1];wide=call('/v_on_hand_inventory_wide',token=TOKEN_A)[1]
        for w in wide:
            for t,name in [(201,'TREAT1'),(202,'TREAT2')]:self.assertEqual(w.get(name,0),sum(r['available_units'] for r in detail if r['product_id']==w['product_id'] and r['treatment_id']==u(t)))
    def test_04_allocation_priority_split_and_request_balance(self):
        r=self.rpc('movement',self.movement(units=70));self.assertEqual(len(r['ids']),2)
        rows=call('/deliveries?delivery_header_id=eq.'+r['header_id']+'&order=units_delivered',token=TOKEN_A)[1]
        self.assertEqual([(x['order_item_id'],x['units_delivered']) for x in rows],[(u(601),30),(u(602),40)])
        payload=self.movement(units=15);payload['lines']*=2;r=self.rpc('movement',payload)
        rows=call('/deliveries?delivery_header_id=eq.'+r['header_id'],token=TOKEN_A)[1]
        self.assertEqual(sum(x['units_delivered'] for x in rows if x['order_item_id']),20)
        self.assertEqual(sum(x['units_delivered'] for x in rows if not x['order_item_id']),10)
    def test_05_concurrency_and_idempotency(self):
        payload=self.movement(product=104,units=40)
        with concurrent.futures.ThreadPoolExecutor(2) as pool:results=list(pool.map(lambda _:self.rpc('movement',payload),range(2)))
        self.assertEqual(scalar(f"(select sum(units_delivered) from deliveries where order_item_id='{u(608)}')"),50)
        key=str(uuid.uuid4());payload=self.movement(product=104,units=2)
        first=self.rpc('movement',payload,key=key);self.assertEqual(first,self.rpc('movement',payload,key=key))
        self.rpc('movement',self.movement(product=104,units=3),key=key,ok=False)
    def test_06_return_fully_delivered_and_source_isolation(self):
        payload=self.movement('returns',103,5,source_delivery_id=u(802))
        r=self.rpc('movement',payload);self.assertEqual(len(r['ids']),1)
        self.assertEqual(scalar(f"(select order_item_id::text from returns where id='{r['ids'][0]}')"),u(604))
        self.assertEqual(call('/v_delivery_customer_order_status?order_item_id=eq.'+u(604),token=TOKEN_A)[1][0]['net_units'],5)
        self.rpc('movement',self.movement('returns',101,1,source_delivery_id=u(802)),ok=False)
        r=self.rpc('movement',self.movement('returns',105,2,source_delivery_id=u(803)))
        self.assertIsNone(scalar(f"(select order_item_id::text from returns where id='{r['ids'][0]}')"))
    def test_07_staging_conversion_atomic_retry_and_cancel(self):
        with concurrent.futures.ThreadPoolExecutor(2) as pool:results=list(pool.map(lambda _:self.rpc('convert',{'id':u(1101)}),range(2)))
        self.assertEqual(results[0]['ids'],results[1]['ids'])
        self.assertEqual(scalar(f"(select status from staged_deliveries where id='{u(1101)}')"),'converted')
        before=scalar('(select count(*) from deliveries)');self.rpc('cancel',{'id':u(1104)})
        self.assertEqual(before,scalar('(select count(*) from deliveries)'))
        self.assertEqual(scalar(f"(select status from staged_deliveries where id='{u(1104)}')"),'cancelled')
    def test_08_atomic_failure(self):
        before=scalar('(select count(*) from delivery_headers)')
        payload=self.movement(units=1);payload['lines'].append(dict(product_id=u(99999),treatment_id=u(201),package_type='bag',units_delivered=1))
        self.rpc('movement',payload,ok=False)
        self.assertEqual(before,scalar('(select count(*) from delivery_headers)'))
        before=scalar('(select count(*) from staged_deliveries)')
        self.rpc('stage',{'header':dict(customer_id=u(301),season_year=2027,staged_date='2026-12-01'),'items':[dict(product_id=u(101),treatment_id=u(201),package_type='bag',units_staged=0)]},ok=False)
        self.assertEqual(before,scalar('(select count(*) from staged_deliveries)'))
    def test_09_security_and_legacy_write_gate(self):
        for table in ('deliveries','orders','bayer_shipment_items','staged_deliveries'):
            status,rows=call('/'+table+'?user_id=eq.'+B,token=TOKEN_A);self.assertEqual(status,200);self.assertEqual(rows,[])
        self.rpc('movement',dict(kind='deliveries',header=self.hdr(customer=303),lines=self.movement()['lines']),ok=False)
        self.rpc('convert',{'id':u(1102)},token=TOKEN_B,ok=False)
        status,r=call('/rpc/ssim_write_v1',{'p_operation':'movement','p_payload':self.movement(),'p_request_id':str(uuid.uuid4())});self.assertGreaterEqual(status,400)
        status,r=call('/deliveries',dict(customer_id=u(301),delivery_date='2026-12-01',season_year=2027,product_id=u(101),treatment_id=u(201),package_type='bag',units_delivered=1),TOKEN_A);self.assertGreaterEqual(status,400)
        self.assertFalse(scalar("has_schema_privilege('authenticated','ssim_size_audit','usage')"))
        self.assertFalse(scalar("has_table_privilege('anon','ssim_size_audit.facts','select')"))
        self.assertFalse(scalar("has_table_privilege('authenticated','ssim_size_audit.facts','select')"))
        self.assertEqual(call('/ssim_size_audit.facts',token=TOKEN_A)[0],404)
    def test_10_order_edit_keeps_ids_and_rejects_unsafe_changes(self):
        header=call('/orders?id=eq.'+u(503),token=TOKEN_A)[1][0];item=call('/order_items?id=eq.'+u(603),token=TOKEN_A)[1][0]
        for x in (header,item):
            for key in ('user_id','created_at','updated_at'):x.pop(key,None)
        header.pop('id');item.pop('order_id');item['units']=110
        r=self.rpc('save_order',{'id':u(503),'header':header,'items':[item]});self.assertEqual(r['ids'],[u(603)])
        self.assertEqual(scalar(f"(select order_item_id::text from deliveries where id='{u(801)}')"),u(603))
        original=scalar(f"(select to_jsonb(i) from order_items i where id='{u(603)}')")
        bad=dict(item,product_id=u(101));self.rpc('save_order',{'id':u(503),'header':header,'items':[bad]},ok=False)
        bad=dict(item,units=1);self.rpc('save_order',{'id':u(503),'header':header,'items':[bad]},ok=False)
        bad=dict(item);bad.pop('id');self.rpc('save_order',{'id':u(503),'header':header,'items':[bad]},ok=False)
        self.assertEqual(original,scalar(f"(select to_jsonb(i) from order_items i where id='{u(603)}')"))
    def test_11_receipt_edit_id_and_verification(self):
        header=call('/bayer_shipments?id=eq.'+u(401),token=TOKEN_A)[1][0];items=call('/bayer_shipment_items?shipment_id=eq.'+u(401),token=TOKEN_A)[1]
        for x in [header]+items:
            for key in ('user_id','created_at','updated_at'):x.pop(key,None)
        header.pop('id')
        for x in items:
            for key in ('shipment_id','is_verified','verified_at','verified_by'):x.pop(key,None)
        payload={'id':u(401),'header':header,'items':items}
        self.rpc('verify_yearend',dict(season_year=2027,product_id=u(101),treatment_id=u(201),package_type='bag',verified=True))
        self.rpc('save_shipment',payload)
        self.assertTrue(scalar(f"(select is_verified from bayer_shipment_items where id='{u(1001)}')"))
        changed=next(x for x in items if x['id']==u(1001))
        changed['units_received']+=1;self.rpc('save_shipment',payload)
        self.assertFalse(scalar(f"(select is_verified from bayer_shipment_items where id='{changed['id']}')"))
        self.assertFalse(scalar(f"(select is_verified from bayer_year_end_verifications where product_id='{u(101)}' and treatment_id='{u(201)}' and package_type='bag')"))
        duplicate=dict(items[0],id=u(9998),new_item=True);self.rpc('save_shipment',dict(payload,items=items+[duplicate]),ok=False)
    def test_12_replant_source_and_signs(self):
        r=self.rpc('movement',self.movement('replants',102,2,original_delivery_id=u(801),original_return_id=u(901)))
        row=call('/replants?id=eq.'+r['ids'][0],token=TOKEN_A)[1][0]
        self.assertEqual(row['original_delivery_id'],u(801));self.assertEqual(row['original_return_id'],u(901));self.assertEqual(row['order_item_id'],u(603))
        self.rpc('movement',self.movement('replants',101,2,original_delivery_id=u(801)),ok=False)

    def test_13_allocation_dimensions_and_foreign_ids(self):
        # Same product in another customer/season remains scoped to its own real item.
        payload=self.movement(units=7);payload['header']=self.hdr(customer=302)
        r=self.rpc('movement',payload)
        self.assertEqual(scalar(f"(select order_item_id::text from deliveries where id='{r['ids'][0]}')"),u(606))
        payload=self.movement(units=7);payload['header']=self.hdr(year=2026)
        r=self.rpc('movement',payload)
        self.assertEqual(scalar(f"(select order_item_id::text from deliveries where id='{r['ids'][0]}')"),u(607))
        for patch in [dict(package_type='tote'),dict(treatment_id=u(202))]:
            payload=self.movement(product=102,units=1);payload['lines'][0].update(patch)
            r=self.rpc('movement',payload)
            self.assertIsNone(scalar(f"(select order_item_id::text from deliveries where id='{r['ids'][0]}')"))
        self.rpc('movement',self.movement(units=1,order_item_id=u(605)),ok=False)
        self.rpc('movement',self.movement(units=1,order_id=u(505)),ok=False)
        self.rpc('verify_receipt',dict(id=u(1001),verified=True),token=TOKEN_B,ok=False)
        self.rpc('movement',dict(self.movement(),user_id=B),ok=False)

    def test_14_group_edit_rollback_and_all_allocation_ids(self):
        r=self.rpc('movement',self.movement(product=104,units=3))
        ids=r['ids'];header=self.hdr()
        before=scalar(f"(select to_jsonb(d) from deliveries d where id='{ids[0]}')")
        data={k:before[k] for k in ['delivery_date','customer_id','product_id','treatment_id','units_delivered','package_type','notes']}
        self.rpc('edit_movements',dict(kind='deliveries',header_id=r['header_id'],header=header,updates=[dict(id=ids[0],data=dict(data,units_delivered=5)),dict(id=u(99999),data=data)]),ok=False)
        self.assertEqual(before,scalar(f"(select to_jsonb(d) from deliveries d where id='{ids[0]}')"))
        self.rpc('edit_movements',dict(kind='deliveries',header_id=r['header_id'],header=header,deletes=ids))
        self.assertEqual(scalar(f"(select count(*) from deliveries where delivery_header_id='{r['header_id']}')"),0)

    def test_15_staged_conversion_failure_rolls_back_every_step(self):
        # Exact synthetic-only failure injection after delivery rows and before status update.
        sql("create function public.synthetic_fail_conversion() returns trigger language plpgsql as $$ begin if new.status='converted' then raise exception 'Injected conversion failure'; end if; return new; end $$; create trigger synthetic_fail_conversion before update on staged_deliveries for each row execute function public.synthetic_fail_conversion();")
        before=scalar('(select count(*) from deliveries)');headers=scalar('(select count(*) from delivery_headers)')
        self.rpc('convert',{'id':u(1105)},ok=False)
        self.assertEqual(before,scalar('(select count(*) from deliveries)'));self.assertEqual(headers,scalar('(select count(*) from delivery_headers)'))
        self.assertEqual(scalar(f"(select status from staged_deliveries where id='{u(1105)}')"),'in_progress')
        sql('drop trigger synthetic_fail_conversion on staged_deliveries; drop function public.synthetic_fail_conversion();')
        first=self.rpc('convert',{'id':u(1105)});second=self.rpc('convert',{'id':u(1105)})
        self.assertEqual(first['ids'],second['ids'])

    def test_16_return_allocation_spans_real_items(self):
        # Existing 30+60 delivered units across two orders, not current open demand.
        r=self.rpc('movement',self.movement('returns',101,70))
        rows=call('/returns?id=in.('+','.join(r['ids'])+')',token=TOKEN_A)[1]
        self.assertEqual(sorted((x['order_item_id'],x['units_returned']) for x in rows),[(u(601),30),(u(602),40)])

    def test_17_security_catalog_and_archive_recovery_guards(self):
        self.assertEqual(scalar("(select count(*) from pg_proc where proname='ssim_write_v1' and prosecdef)"),0)
        self.assertEqual(scalar("(select count(*) from pg_class where relnamespace='ssim_size_audit'::regnamespace and relkind='r' and not relrowsecurity)"),0)
        status,_=call('/rpc/execute_agent_readonly_query',{'p_sql':"select set_config('ssim.write_contract','size-free-v1',true) from v_agent_inventory limit 1"},TOKEN_A)
        self.assertGreaterEqual(status,400)
        self.assertFalse(scalar("has_function_privilege('anon','public.ssim_write_v1(text,jsonb,uuid)','execute')"))
        sql('update ssim_size_audit.release_control set frozen=true;')
        self.rpc('movement',self.movement(),ok=False)
        failed=file(ROOT/'supabase/seed-size-removal/restore-historical-splits.sql',False)
        self.assertNotEqual(failed.returncode,0);self.assertIn('changed after cutover',failed.stderr)
        sql('update ssim_size_audit.release_control set frozen=false;')

    def test_18_historical_package_link_is_preserved_but_not_new_returnable_stock(self):
        self.assertEqual(scalar(f"(select order_item_id::text from deliveries where id='{u(804)}')"),u(604))
        self.assertEqual(scalar(f"(select package_type from deliveries where id='{u(804)}')"),'tote')
        # Five bag units already returned in test 6. Only 15 bag units remain,
        # even though saved order-item fulfillment also includes a legacy tote.
        r=self.rpc('movement',self.movement('returns',103,16,order_item_id=u(604)))
        rows=call('/returns?id=in.('+','.join(r['ids'])+')',token=TOKEN_A)[1]
        self.assertEqual(sum(x['units_returned'] for x in rows if x['order_item_id']),15)
        self.assertEqual(sum(x['units_returned'] for x in rows if not x['order_item_id']),1)

def main():
    global A,TOKEN_A,B,TOKEN_B
    assert sql('select current_database();')==DB
    A,TOKEN_A=login('a@synthetic.example');B,TOKEN_B=login('b@synthetic.example')
    # Only the fixed local Docker database is reset; Auth users/sessions are retained.
    sql('drop schema if exists ssim_internal cascade; drop schema if exists ssim_size_audit cascade; drop schema public cascade; create schema public; grant usage on schema public to anon,authenticated,service_role;')
    file(ROOT/'supabase/seed-size-removal/bootstrap.sql');file(ROOT/'supabase/seed-size-removal/auth-functions.sql')
    sql(fixture(A,B))
    file(ROOT/'supabase/seed-size-removal/preflight.sql')
    migrations=[next((ROOT/'supabase/migrations').glob('*_'+suffix+'.sql')) for suffix in ('seed_size_freeze','seed_size_contract','size_free_transactions')]
    file(migrations[0])
    # Inject drift to prove all archive/consolidation work rolls back; then restore it.
    sql("comment on table public.products is 'synthetic validation';")
    definition=sql("select pg_get_viewdef('v_bayer_shipments'::regclass,true);")
    sql('create or replace view public.v_bayer_shipments as '+definition.replace('p.product_name,',"p.product_name || '' as product_name,"))
    failed=file(migrations[1],False);assert failed.returncode and 'View drift' in failed.stderr
    assert scalar('(select count(*) from bayer_shipment_items)')==18
    assert sql("select to_regclass('ssim_size_audit.facts');")==''
    sql('create or replace view public.v_bayer_shipments as '+definition)
    # A late failure occurs AFTER actual consolidation/DDL and must restore every fact.
    injected=migrations[1].read_text().replace("notify pgrst,'reload schema';", "do $$ begin raise exception 'Injected after consolidation'; end $$; notify pgrst,'reload schema';")
    failed=sql(injected,False);assert failed.returncode and 'Injected after consolidation' in failed.stderr
    assert scalar('(select count(*) from bayer_shipment_items)')==18
    assert sql("select to_regclass('ssim_size_audit.facts');")==''
    # Signed overflow fails atomically instead of wrapping or clipping.
    sql(f"insert into bayer_shipment_items(id,shipment_id,product_id,treatment_id,units_received,user_id,seed_size,package_type) values ('{u(9901)}','{u(401)}','{u(104)}','{u(201)}',2147483647,'{A}','AR','bag'),('{u(9902)}','{u(401)}','{u(104)}','{u(201)}',1,'{A}','AF2','bag');")
    failed=file(migrations[1],False);assert failed.returncode and 'out of range' in failed.stderr
    assert scalar('(select count(*) from bayer_shipment_items)')==20
    sql(f"delete from bayer_shipment_items where id in ('{u(9901)}','{u(9902)}');")
    file(migrations[1]);file(migrations[2])
    # Prove archive restoration in a rollback-only recovery rehearsal, then leave final schema intact.
    recovery=(ROOT/'supabase/seed-size-removal/restore-historical-splits.sql').read_text()
    sql(recovery.rsplit('commit;',1)[0]+'rollback;')
    assert scalar("(select count(*) from information_schema.columns where table_schema='public' and column_name='seed_size')")==0

    failed=file(migrations[1],False);assert failed.returncode
    assert scalar('(select count(*) from bayer_shipment_items)')==10
    # Separate release action in the synthetic environment only.
    sql("update ssim_size_audit.release_control set frozen=false; notify pgrst,'reload schema';")
    # Retry schema-cache visibility without waiting on a fixed delay.
    for _ in range(30):
        status,_=call('/rpc/ssim_write_v1',{},TOKEN_A)
        if status!=404:break
    file(ROOT/'supabase/seed-size-removal/postflight.sql')
    result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Validation))
    raise SystemExit(not result.wasSuccessful())
if __name__=='__main__':main()
