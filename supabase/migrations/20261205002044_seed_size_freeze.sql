-- Phase 1: commit an enforced freeze BEFORE the contract migration.
-- Admin must explicitly release only after deploying and validating the v1 app.
begin;
create schema ssim_size_audit;
revoke all on schema ssim_size_audit from public, anon, authenticated, service_role;
create table ssim_size_audit.release_control (singleton boolean primary key default true check(singleton), frozen boolean not null default true);
insert into ssim_size_audit.release_control values(true,true);
alter table ssim_size_audit.release_control enable row level security;
revoke all on all tables in schema ssim_size_audit from public, anon, authenticated, service_role;
-- Narrow privileged trigger: reads only the private freeze flag, never reads/writes business rows.
create function ssim_size_audit.write_gate() returns trigger language plpgsql security definer
set search_path=pg_catalog as $$
begin
  if current_setting('role', true) in ('anon','authenticated','service_role') then
    if (select frozen from ssim_size_audit.release_control where singleton) then
      raise exception 'Maintenance in progress. Refresh after release.' using errcode='55000';
    end if;
    if current_setting('ssim.write_contract', true) is distinct from 'size-free-v1' then
      raise exception 'This session is outdated. Refresh the application before saving.' using errcode='55000';
    end if;
  elsif session_user not in ('postgres','supabase_admin') then
    raise exception 'Administrative migration session required' using errcode='42501';
  end if;
  if TG_OP='DELETE' then return old; end if;
  return new;
end $$;
revoke all on function ssim_size_audit.write_gate() from public, anon, authenticated, service_role;
create trigger ssim_write_gate before insert or update or delete on public.orders for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.order_items for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.deliveries for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.delivery_headers for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.returns for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.replants for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.bayer_shipments for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.bayer_shipment_items for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.bayer_year_end_verifications for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.staged_deliveries for each row execute function ssim_size_audit.write_gate();
create trigger ssim_write_gate before insert or update or delete on public.staged_delivery_items for each row execute function ssim_size_audit.write_gate();
commit;
