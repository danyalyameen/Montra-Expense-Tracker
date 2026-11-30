-- Invite links: tilly://… or https://devnestlab.com/tilly/invite/<token>.
-- Whoever opens one (after signing up) becomes the inviter's friend at
-- once: sharing the link is the inviter's consent, opening it the
-- invitee's. Tokens last 30 days; each person has one active token.
create table public.invites (
  token text primary key check (token ~ '^[a-z0-9]{16}$'),
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 days'
);
create index invites_creator on public.invites (created_by);
alter table public.invites enable row level security;
revoke all on public.invites from anon, authenticated;

create or replace function public.create_invite()
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  t text;
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  if not exists (select 1 from profiles where id = me) then
    raise exception 'set your name first' using errcode = '22023';
  end if;
  select token into t from invites
  where created_by = me and expires_at > now() + interval '7 days'
  order by created_at desc limit 1;
  if t is not null then return t; end if;
  t := substr(replace(gen_random_uuid()::text, '-', ''), 1, 16);
  insert into invites (token, created_by) values (t, me);
  return t;
end;
$$;

-- Returns the inviter's name, or raises if the link is unknown or old.
create or replace function public.accept_invite(p_token text)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  inviter uuid;
  name text;
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  if not exists (select 1 from profiles where id = me) then
    raise exception 'set your name first' using errcode = '22023';
  end if;
  select created_by into inviter from invites
  where token = lower(btrim(p_token)) and expires_at > now();
  if inviter is null then
    raise exception 'this invite link has expired' using errcode = 'P0002';
  end if;
  if inviter = me then
    raise exception 'that is your own invite' using errcode = '22023';
  end if;
  insert into friendships (user_a, user_b, requested_by, status)
  values (least(me, inviter), greatest(me, inviter), inviter, 'accepted')
  on conflict (user_a, user_b) do update set status = 'accepted';
  select display_name into name from profiles where id = inviter;
  return name;
end;
$$;

revoke all on function public.create_invite(), public.accept_invite(text)
  from public, anon, authenticated;
grant execute on function public.create_invite(), public.accept_invite(text)
  to authenticated;
