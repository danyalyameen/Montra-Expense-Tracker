-- Cloud sync for Pro: every wallet, category, transaction, budget,
-- recurring payment, goal (and contribution), debt (and payment) as one
-- JSON record per row. The server does not need to read inside them.
--
-- updated_at is the client's change time (last write wins).
-- server_updated_at is when the server stored it: devices pull everything
-- stored since their last sync (with a few minutes' overlap, so a write
-- committed late is never missed); server_seq pages through a pull.

create sequence public.sync_seq;

create table public.sync_records (
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in (
    'wallet', 'category', 'transaction', 'budget', 'recurring', 'goal',
    'goal_contribution', 'debt', 'debt_payment'
  )),
  id text not null check (length(id) between 1 and 200),
  data jsonb,
  deleted boolean not null default false,
  updated_at timestamptz not null,
  server_seq bigint not null,
  server_updated_at timestamptz not null,
  primary key (user_id, kind, id),
  -- A tombstone carries no data; a live record must.
  check (deleted or data is not null)
);

create index sync_records_pull
  on public.sync_records (user_id, server_updated_at, server_seq);

alter table public.sync_records enable row level security;

-- Reading your own records always works, so a lapsed subscriber can still
-- download what they synced. Writing needs Pro.
create policy "Users read their own records"
  on public.sync_records for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "Pro users write their own records"
  on public.sync_records for insert
  to authenticated
  with check ((select auth.uid()) = user_id and public.is_pro((select auth.uid())));

create policy "Pro users update their own records"
  on public.sync_records for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id and public.is_pro((select auth.uid())));

-- Deleting rows is done with tombstones (deleted = true), so other devices
-- learn about deletes; real deletes only happen with the account.
revoke delete on public.sync_records from anon, authenticated;
revoke all on public.sync_records from anon;
revoke all on sequence public.sync_seq from anon, authenticated;

-- Stamps server_seq on every write so pulls see updates, not just inserts.
-- Security definer: users cannot touch the sequence themselves.
create function public.sync_records_touch()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.server_seq := nextval('public.sync_seq');
  new.server_updated_at := now();
  return new;
end;
$$;

create trigger sync_records_touch
  before insert or update on public.sync_records
  for each row execute function public.sync_records_touch();

-- Pushes a batch: each record is written unless the server already has a
-- newer version of it (last write wins by the client's change time).
-- Runs as the caller, so row level security applies (own rows, Pro).
-- Returns how many records were written.
create function public.push_records(records jsonb)
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare
  written integer;
begin
  if jsonb_typeof(records) <> 'array' or jsonb_array_length(records) > 500 then
    raise exception 'push 1 to 500 records at a time'
      using errcode = '22023';
  end if;

  insert into public.sync_records as s (user_id, kind, id, data, deleted, updated_at)
  select (select auth.uid()), r.kind, r.id,
         case when r.deleted then null else r.data end,
         r.deleted, r.updated_at
  from jsonb_to_recordset(records)
    as r(kind text, id text, data jsonb, deleted boolean, updated_at timestamptz)
  on conflict (user_id, kind, id) do update
    set data = excluded.data,
        deleted = excluded.deleted,
        updated_at = excluded.updated_at
    where s.updated_at < excluded.updated_at;

  get diagnostics written = row_count;
  return written;
end;
$$;

revoke all on function public.push_records(jsonb) from public;
grant execute on function public.push_records(jsonb) to authenticated;
