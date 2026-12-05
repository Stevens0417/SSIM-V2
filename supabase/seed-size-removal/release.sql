-- ADMINISTRATIVE RELEASE ACTION. Run only after explicit approval of the concrete release.
-- Expected target: StevensSeedsIMV2 / qbjxelxzcamsnghqyxbi.
-- Confirm target externally before connecting; current_database() on Supabase is not a project ID.
begin;
do $$ begin
 if exists(select 1 from information_schema.columns where table_schema='public' and column_name in ('seed_size','seed_size_default')) then raise exception 'Contract cleanup incomplete'; end if;
 if to_regprocedure('public.ssim_write_v1(text,jsonb,uuid)') is null then raise exception 'Application transaction RPC missing'; end if;
 if not exists(select 1 from ssim_size_audit.runs where run_id='seed-size-v1' and controls_before=controls_after) then raise exception 'Validated conservation run required'; end if;
end $$;
update ssim_size_audit.release_control set frozen=false where singleton;
notify pgrst,'reload schema';
commit;
-- Legacy clients remain gated after unfreeze. Only the v1 RPC sets the write contract.
