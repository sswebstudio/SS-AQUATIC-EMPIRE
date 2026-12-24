create table if not exists public.homepage_stats_overrides (
  id boolean primary key default true check (id = true),
  fish_sold bigint check (fish_sold is null or fish_sold >= 0),
  happy_customers bigint check (happy_customers is null or happy_customers >= 0),
  available_varieties bigint check (available_varieties is null or available_varieties >= 0),
  approved_agents bigint check (approved_agents is null or approved_agents >= 0),
  updated_at timestamptz not null default now()
);

insert into public.homepage_stats_overrides (id)
values (true)
on conflict (id) do nothing;

alter table public.homepage_stats_overrides enable row level security;
revoke all on public.homepage_stats_overrides from anon;
grant select, insert, update on public.homepage_stats_overrides to authenticated;

drop policy if exists homepage_stats_admin_select on public.homepage_stats_overrides;
create policy homepage_stats_admin_select
on public.homepage_stats_overrides for select to authenticated
using ((select auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

drop policy if exists homepage_stats_admin_insert on public.homepage_stats_overrides;
create policy homepage_stats_admin_insert
on public.homepage_stats_overrides for insert to authenticated
with check ((select auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

drop policy if exists homepage_stats_admin_update on public.homepage_stats_overrides;
create policy homepage_stats_admin_update
on public.homepage_stats_overrides for update to authenticated
using ((select auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
with check ((select auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

create or replace function public.get_public_store_stats()
returns table(
  fish_sold bigint,
  happy_customers bigint,
  registered_customers bigint,
  purchasing_customers bigint,
  available_varieties bigint,
  approved_agents bigint
)
language sql
stable
security definer
set search_path = public, auth
as $function$
  with registered as (
    select u.id, lower(nullif(trim(u.email),'')) as email,
      regexp_replace(coalesce(u.phone,u.raw_user_meta_data->>'phone',u.raw_user_meta_data->>'whatsapp',''),'\\D','','g') as phone
    from auth.users u
    where coalesce(u.raw_app_meta_data->>'role','') not in ('admin','agent')
      and not exists(select 1 from public.agent_profiles ap where ap.user_id=u.id)
      and u.deleted_at is null and coalesce(u.is_anonymous,false)=false
  ),
  buyer_rows as (
    select lower(nullif(trim(o.email),'')) as email,
      regexp_replace(coalesce(o.whatsapp,''),'\\D','','g') as phone
    from public.orders o
    where o.payment_status='paid' and o.order_status='accepted' and o.agent_user_id is null
      and (nullif(trim(o.email),'') is not null or nullif(regexp_replace(coalesce(o.whatsapp,''),'\\D','','g'),'') is not null)
  ),
  buyers as (
    select distinct coalesce(nullif(phone,''),'email:'||email) as buyer_key,email,phone from buyer_rows
  ),
  customer_counts as (
    select
      (select count(*) from registered) as registered_count,
      (select count(*) from buyers) as buyer_count,
      (select count(*) from buyers b where exists(
        select 1 from registered r
        where (b.email is not null and b.email=r.email)
           or (b.phone<>'' and r.phone<>'' and b.phone=r.phone)
      )) as matched_count
  ),
  calculated as (
    select
      coalesce((select sum(oi.quantity)::bigint from public.order_items oi
        join public.orders o on o.id=oi.order_id
        left join public.products p on p.id=oi.product_id
        where o.payment_status='paid' and o.order_status='accepted' and o.agent_user_id is null
          and (coalesce(p.category,'') ilike '%fish%' or coalesce(p.category,'') ilike '%arowana%')),0)::bigint as fish_sold,
      (cc.registered_count+cc.buyer_count-cc.matched_count)::bigint as happy_customers,
      cc.registered_count::bigint as registered_customers,
      cc.buyer_count::bigint as purchasing_customers,
      (select count(distinct p.id)::bigint from public.products p where p.is_active=true and p.stock>0
        and (coalesce(p.category,'') ilike '%fish%' or coalesce(p.category,'') ilike '%arowana%')
        and p.category not ilike '%coming soon%') as available_varieties,
      (select count(*)::bigint from public.agent_profiles ap where ap.status='approved') as approved_agents
    from customer_counts cc
  ),
  overrides as (
    select * from public.homepage_stats_overrides where id=true
  )
  select
    coalesce(overrides.fish_sold, calculated.fish_sold),
    coalesce(overrides.happy_customers, calculated.happy_customers),
    calculated.registered_customers,
    calculated.purchasing_customers,
    coalesce(overrides.available_varieties, calculated.available_varieties),
    coalesce(overrides.approved_agents, calculated.approved_agents)
  from calculated
  left join overrides on true;
$function$;
