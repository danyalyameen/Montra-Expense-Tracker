-- Pro entitlements, written only by the RevenueCat webhook (service role).
-- The app reads its own row; RevenueCat on the phone stays the source of
-- truth for the paywall, this table is what the server trusts for sync.

create table public.entitlements (
  user_id uuid primary key references auth.users (id) on delete cascade,
  pro_until timestamptz,
  product_id text,
  store text,
  -- Events can arrive out of order; only newer ones change the row.
  last_event_at timestamptz not null,
  updated_at timestamptz not null default now()
);

alter table public.entitlements enable row level security;

create policy "Users read their own entitlement"
  on public.entitlements for select
  to authenticated
  using ((select auth.uid()) = user_id);

-- Every webhook event once, for idempotency and audit. Service role only.
create table public.revenuecat_events (
  id text primary key,
  type text not null,
  app_user_id text not null,
  event_at timestamptz not null,
  received_at timestamptz not null default now(),
  payload jsonb not null
);

alter table public.revenuecat_events enable row level security;

-- Whether a user has Pro now. Used by the sync tables' policies.
create function public.is_pro(uid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.entitlements e
    where e.user_id = uid and e.pro_until > now()
  );
$$;

revoke all on function public.is_pro(uuid) from public;
grant execute on function public.is_pro(uuid) to authenticated;

-- Applies one RevenueCat event, newest wins. Returns false for an event
-- already seen (a retry), so the webhook can answer 200 without redoing it.
create function public.apply_revenuecat_event(
  p_event_id text,
  p_type text,
  p_app_user_id text,
  p_user_ids uuid[],
  p_event_at timestamptz,
  p_expires_at timestamptz,
  p_product_id text,
  p_store text,
  p_payload jsonb
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  inserted int;
  uid uuid;
  until timestamptz;
begin
  insert into public.revenuecat_events (id, type, app_user_id, event_at, payload)
  values (p_event_id, p_type, p_app_user_id, p_event_at, p_payload)
  on conflict (id) do nothing;
  get diagnostics inserted = row_count;
  if inserted = 0 then
    return false;
  end if;

  -- Expiry ends Pro at the event time; everything else follows the store's
  -- expiration date (a cancellation keeps Pro until then).
  until := case when p_type = 'EXPIRATION' then p_event_at else p_expires_at end;

  foreach uid in array coalesce(p_user_ids, '{}') loop
    -- Only accounts that exist (anonymous store ids are not accounts).
    if exists (select 1 from auth.users u where u.id = uid) then
      insert into public.entitlements as e
        (user_id, pro_until, product_id, store, last_event_at)
      values (uid, until, p_product_id, p_store, p_event_at)
      on conflict (user_id) do update
        set pro_until = excluded.pro_until,
            product_id = excluded.product_id,
            store = excluded.store,
            last_event_at = excluded.last_event_at,
            updated_at = now()
        where e.last_event_at <= excluded.last_event_at;
    end if;
  end loop;
  return true;
end;
$$;

revoke all on function public.apply_revenuecat_event(
  text, text, text, uuid[], timestamptz, timestamptz, text, text, jsonb
) from public;
