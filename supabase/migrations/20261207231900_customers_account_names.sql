-- Owner isolation stays in the existing forced RLS policies and insert trigger.
-- No rows, owners, IDs, foreign keys, or case-sensitive name semantics change.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

do $$
begin
  if not exists (
    select 1 from pg_index i
    where i.indexrelid = to_regclass('public.customers_customer_name_uq')
      and i.indrelid = 'public.customers'::regclass
      and i.indisunique and i.indisvalid and i.indnkeyatts = 1
      and i.indexprs is null and i.indpred is null
      and pg_get_indexdef(i.indexrelid, 1, true) = 'customer_name'
  ) or exists (
    select 1 from pg_constraint
    where conindid = to_regclass('public.customers_customer_name_uq')
  ) then
    raise exception 'Expected standalone global customer-name unique index; inspect schema drift before rollout';
  end if;
end $$;

-- Establish the replacement before removing the global restriction, atomically.
create unique index customers_user_id_customer_name_uq
  on public.customers (user_id, customer_name);
drop index public.customers_customer_name_uq;

notify pgrst, 'reload schema';
commit;
