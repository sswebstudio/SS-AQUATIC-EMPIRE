create table if not exists public.agent_certificates (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  certificate_number text not null unique,
  agent_name text not null,
  file_path text not null,
  issued_at date not null default current_date,
  expires_at date,
  status text not null default 'active' check (status in ('active','revoked')),
  admin_note text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint agent_certificates_user_unique unique (user_id)
);

alter table public.agent_certificates enable row level security;
revoke all on public.agent_certificates from anon;
grant select, insert, update, delete on public.agent_certificates to authenticated;

drop policy if exists agent_certificates_admin_all on public.agent_certificates;
create policy agent_certificates_admin_all on public.agent_certificates
for all to authenticated
using ((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
with check ((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

drop policy if exists agent_certificates_agent_read_own on public.agent_certificates;
create policy agent_certificates_agent_read_own on public.agent_certificates
for select to authenticated
using (user_id = (select auth.uid()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('agent-certificates', 'agent-certificates', false, 10485760,
        array['application/pdf','image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public = false, file_size_limit = 10485760, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists agent_certificates_storage_admin_manage on storage.objects;
create policy agent_certificates_storage_admin_manage on storage.objects
for all to authenticated
using (bucket_id = 'agent-certificates' and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
with check (bucket_id = 'agent-certificates' and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

drop policy if exists agent_certificates_storage_agent_read_own on storage.objects;
create policy agent_certificates_storage_agent_read_own on storage.objects
for select to authenticated
using (bucket_id = 'agent-certificates' and (storage.foldername(name))[1] = (select auth.uid())::text);
