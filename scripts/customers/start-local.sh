#!/usr/bin/env bash
# New isolated synthetic stack. Never touches hosted DBs or the recovery rehearsal.
set -euo pipefail
cd "$(dirname "$0")/../.."
export DOCKER_HOST=unix:///var/run/docker.sock
unset DOCKER_CONTEXT DOCKER_TLS DOCKER_TLS_VERIFY DOCKER_CERT_PATH
network=ssim-customers-validation
if ! docker network inspect "$network" >/dev/null 2>&1; then docker network create "$network" >/dev/null; fi
if ! docker inspect ssim-customers-db >/dev/null 2>&1; then
  docker run -d --name ssim-customers-db --label ssim.customers.validation=true --network "$network" \
    -e POSTGRES_PASSWORD=ssim-synthetic-only -e POSTGRES_DB=ssim_customers_synthetic \
    -p 127.0.0.1:55532:5432 postgres:17-alpine >/dev/null
fi
test "$(docker inspect -f '{{.Config.Image}}' ssim-customers-db)" = postgres:17-alpine
test "$(docker inspect -f '{{index .Config.Labels "ssim.customers.validation"}}' ssim-customers-db)" = true
docker start ssim-customers-db >/dev/null
for attempt in {1..60}; do
  if docker exec ssim-customers-db pg_isready -U postgres >/dev/null 2>&1; then break; fi
  sleep .5
done
docker exec -i ssim-customers-db psql -X -U postgres -d ssim_customers_synthetic -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
do $$ begin
 if current_database()<>'ssim_customers_synthetic' then raise exception 'Unexpected target'; end if;
 if not exists(select 1 from pg_roles where rolname='supabase_admin') then create role supabase_admin noinherit; end if;
 if not exists(select 1 from pg_roles where rolname='anon') then create role anon nologin noinherit; end if;
 if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin noinherit; end if;
 if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role nologin noinherit bypassrls; end if;
 if not exists(select 1 from pg_roles where rolname='authenticator') then create role authenticator login noinherit password 'ssim-synthetic-only'; end if;
 if not exists(select 1 from pg_roles where rolname='supabase_auth_admin') then create role supabase_auth_admin login noinherit createrole password 'ssim-synthetic-only'; end if;
end $$;
grant anon,authenticated,service_role to authenticator;
create schema if not exists auth authorization supabase_auth_admin;
grant all on schema auth to supabase_auth_admin;
grant usage on schema auth to anon,authenticated,service_role;
alter role supabase_auth_admin set search_path=auth;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
grant usage on schema public,extensions to anon,authenticated,service_role;
SQL
if ! docker inspect ssim-customers-auth >/dev/null 2>&1; then
  docker run -d --name ssim-customers-auth --label ssim.customers.validation=true --network "$network" \
    -p 127.0.0.1:55534:9999 \
    -e GOTRUE_API_HOST=0.0.0.0 -e GOTRUE_API_PORT=9999 -e API_EXTERNAL_URL=http://127.0.0.1:55534 \
    -e GOTRUE_SITE_URL=http://localhost:3000 -e GOTRUE_DB_DRIVER=postgres \
    -e GOTRUE_DB_DATABASE_URL=postgres://supabase_auth_admin:ssim-synthetic-only@ssim-customers-db:5432/ssim_customers_synthetic \
    -e GOTRUE_JWT_SECRET=ssim-synthetic-validation-secret-not-production -e GOTRUE_JWT_EXP=3600 \
    -e GOTRUE_JWT_AUD=authenticated -e GOTRUE_JWT_DEFAULT_GROUP_NAME=authenticated \
    -e GOTRUE_DISABLE_SIGNUP=false -e GOTRUE_MAILER_AUTOCONFIRM=true \
    public.ecr.aws/supabase/gotrue:v2.187.0 >/dev/null
fi
if ! docker inspect ssim-customers-rest >/dev/null 2>&1; then
  docker run -d --name ssim-customers-rest --label ssim.customers.validation=true --network "$network" \
    -p 127.0.0.1:55533:3000 \
    -e PGRST_DB_URI=postgres://authenticator:ssim-synthetic-only@ssim-customers-db:5432/ssim_customers_synthetic \
    -e PGRST_DB_SCHEMAS=public -e PGRST_DB_ANON_ROLE=anon \
    -e PGRST_JWT_SECRET=ssim-synthetic-validation-secret-not-production postgrest/postgrest:v14.1 >/dev/null
fi
test "$(docker inspect -f '{{.Config.Image}}' ssim-customers-auth)" = public.ecr.aws/supabase/gotrue:v2.187.0
test "$(docker inspect -f '{{index .Config.Labels "ssim.customers.validation"}}' ssim-customers-auth)" = true
test "$(docker inspect -f '{{.Config.Image}}' ssim-customers-rest)" = postgrest/postgrest:v14.1
test "$(docker inspect -f '{{index .Config.Labels "ssim.customers.validation"}}' ssim-customers-rest)" = true
docker start ssim-customers-auth ssim-customers-rest >/dev/null
python3 - <<'PY'
import time,urllib.request
for url in ['http://127.0.0.1:55534/health','http://127.0.0.1:55533/']:
 for _ in range(60):
  try: urllib.request.urlopen(url,timeout=1).close();break
  except Exception: time.sleep(.5)
 else: raise SystemExit('Local customer API did not become ready')
PY
docker exec -i ssim-customers-db psql -X -U postgres -d ssim_customers_synthetic -v ON_ERROR_STOP=1 < supabase/seed-size-removal/auth-functions.sql >/dev/null
printf '%s\n' 'Ready: isolated synthetic customer Auth/PostgREST/Postgres on 55532–55534.'
