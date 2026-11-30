-- Friends, shared bills (equal split or spin the wheel) and savings
-- challenges. Every write goes through a function below that checks who
-- may do it; tables are read-only to signed-in users, and each row is
-- visible only to the people it concerns. Amounts are never shown to
-- anyone outside a bill; challenges compare percentages only.

-- People -------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 40),
  -- The code friends type to add you, e.g. "k7p2xq9m".
  handle text not null unique check (handle ~ '^[a-z0-9]{8}$'),
  created_at timestamptz not null default now()
);

create table public.friendships (
  user_a uuid not null references auth.users (id) on delete cascade,
  user_b uuid not null references auth.users (id) on delete cascade,
  requested_by uuid not null references auth.users (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  primary key (user_a, user_b),
  check (user_a < user_b)
);

-- Bills ----------------------------------------------------------------------

create table public.splits (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references auth.users (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 60),
  total_minor bigint not null check (total_minor > 0 and total_minor < 10000000000000),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  occurred_at timestamptz not null,
  -- equal: shared equally, the creator paid. wheel: the wheel picks who pays.
  mode text not null check (mode in ('equal', 'wheel')),
  payer uuid references auth.users (id) on delete set null,
  -- open: waiting for people; spun: the wheel chose, waiting for the payer;
  -- settled: done; cancelled: the creator called it off.
  status text not null default 'open' check (status in ('open', 'spun', 'settled', 'cancelled')),
  created_at timestamptz not null default now()
);

create table public.split_members (
  split_id uuid not null references public.splits (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  share_minor bigint not null default 0 check (share_minor >= 0),
  status text not null default 'invited' check (status in ('invited', 'accepted', 'declined')),
  responded_at timestamptz,
  primary key (split_id, user_id)
);
create index split_members_user on public.split_members (user_id);

-- Savings challenges -----------------------------------------------------------

create table public.challenges (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  -- Save this share of the month's income, e.g. 10 (%).
  target_percent integer not null check (target_percent between 1 and 90),
  month date not null,
  created_at timestamptz not null default now()
);

create table public.challenge_members (
  challenge_id uuid not null references public.challenges (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  status text not null default 'invited' check (status in ('invited', 'accepted', 'declined')),
  -- Saved so far, as a percent of income; reported by the member's app.
  progress_percent numeric(6, 1) not null default 0 check (progress_percent between -100 and 100),
  updated_at timestamptz not null default now(),
  primary key (challenge_id, user_id)
);
create index challenge_members_user on public.challenge_members (user_id);

-- Who may see whom -------------------------------------------------------------

create or replace function public.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from friendships
    where user_a = least(a, b) and user_b = greatest(a, b) and status = 'accepted'
  );
$$;

-- Any link between two people: a friendship (pending too), a shared bill or
-- a shared challenge. Their names are then visible to each other.
create or replace function public.knows(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  -- Answers only about the caller, so it cannot be used to probe others.
  select a = auth.uid() and (a = b
    or exists (select 1 from friendships where user_a = least(a, b) and user_b = greatest(a, b))
    or exists (
      select 1 from split_members m1 join split_members m2 using (split_id)
      where m1.user_id = a and m2.user_id = b)
    or exists (
      select 1 from challenge_members c1 join challenge_members c2 using (challenge_id)
      where c1.user_id = a and c2.user_id = b));
$$;

create or replace function public.in_split(s uuid, u uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select u = auth.uid()
    and exists (select 1 from split_members where split_id = s and user_id = u);
$$;

create or replace function public.in_challenge(c uuid, u uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select u = auth.uid()
    and exists (select 1 from challenge_members where challenge_id = c and user_id = u);
$$;

alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.splits enable row level security;
alter table public.split_members enable row level security;
alter table public.challenges enable row level security;
alter table public.challenge_members enable row level security;

create policy "profiles: people you know" on public.profiles
  for select to authenticated using (public.knows(auth.uid(), id));
create policy "friendships: your own" on public.friendships
  for select to authenticated using (auth.uid() in (user_a, user_b));
create policy "splits: yours" on public.splits
  for select to authenticated using (public.in_split(id, auth.uid()));
create policy "split members: of your bills" on public.split_members
  for select to authenticated using (public.in_split(split_id, auth.uid()));
create policy "challenges: yours" on public.challenges
  for select to authenticated using (public.in_challenge(id, auth.uid()));
create policy "challenge members: of your challenges" on public.challenge_members
  for select to authenticated using (public.in_challenge(challenge_id, auth.uid()));

revoke all on public.profiles, public.friendships, public.splits,
  public.split_members, public.challenges, public.challenge_members
  from anon, authenticated;
grant select on public.profiles, public.friendships, public.splits,
  public.split_members, public.challenges, public.challenge_members
  to authenticated;

-- Profile and friends ------------------------------------------------------------

create or replace function public.set_profile(p_name text)
returns public.profiles language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  row profiles;
  code text;
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  update profiles set display_name = btrim(p_name) where id = me returning * into row;
  if found then return row; end if;
  loop
    code := substr(replace(gen_random_uuid()::text, '-', ''), 1, 8);
    begin
      insert into profiles (id, display_name, handle) values (me, btrim(p_name), code)
      returning * into row;
      return row;
    exception when unique_violation then
      if exists (select 1 from profiles where id = me) then raise; end if;
    end;
  end loop;
end;
$$;

-- Sends a friend request by code, or accepts theirs if they asked first.
create or replace function public.add_friend(p_handle text)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  other uuid;
  f friendships;
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  if not exists (select 1 from profiles where id = me) then
    raise exception 'set your name first' using errcode = '22023';
  end if;
  select id into other from profiles where handle = lower(btrim(p_handle));
  if other is null then raise exception 'no one has that code' using errcode = 'P0002'; end if;
  if other = me then raise exception 'that is your own code' using errcode = '22023'; end if;
  select * into f from friendships where user_a = least(me, other) and user_b = greatest(me, other);
  if found then
    if f.status = 'pending' and f.requested_by = other then
      update friendships set status = 'accepted' where user_a = f.user_a and user_b = f.user_b;
      return 'accepted';
    end if;
    return f.status;
  end if;
  insert into friendships (user_a, user_b, requested_by)
  values (least(me, other), greatest(me, other), me);
  return 'pending';
end;
$$;

create or replace function public.respond_friend(p_other uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  if p_accept then
    update friendships set status = 'accepted'
    where user_a = least(me, p_other) and user_b = greatest(me, p_other)
      and status = 'pending' and requested_by = p_other;
  else
    delete from friendships
    where user_a = least(me, p_other) and user_b = greatest(me, p_other);
  end if;
end;
$$;

-- Bills ------------------------------------------------------------------------

-- Spreads [total] over [n] people as evenly as cents allow: the first
-- (total mod n) get one more unit.
create or replace function public.split_shares(p_split uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  total bigint;
  n integer;
begin
  select total_minor into total from splits where id = p_split;
  select count(*) into n from split_members where split_id = p_split and status <> 'declined';
  if n = 0 then return; end if;
  update split_members m set share_minor = case when s.rn <= total % n then total / n + 1 else total / n end
  from (
    select user_id, row_number() over (order by user_id) as rn
    from split_members where split_id = p_split and status <> 'declined'
  ) s
  where m.split_id = p_split and m.user_id = s.user_id;
  update split_members set share_minor = 0 where split_id = p_split and status = 'declined';
end;
$$;

create or replace function public.create_split(
  p_title text, p_total bigint, p_currency text, p_occurred_at timestamptz,
  p_mode text, p_members uuid[]
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  sid uuid;
  m uuid;
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  if coalesce(array_length(p_members, 1), 0) not between 1 and 19 then
    raise exception 'add 1 to 19 friends' using errcode = '22023';
  end if;
  foreach m in array p_members loop
    if m = me or not public.are_friends(me, m) then
      raise exception 'only friends can be added' using errcode = '42501';
    end if;
  end loop;
  insert into splits (created_by, title, total_minor, currency, occurred_at, mode, payer)
  values (me, btrim(p_title), p_total, p_currency, p_occurred_at, p_mode,
          case when p_mode = 'equal' then me end)
  returning id into sid;
  insert into split_members (split_id, user_id, status, responded_at)
  values (sid, me, 'accepted', now());
  insert into split_members (split_id, user_id)
  select sid, x from unnest(p_members) as x on conflict do nothing;
  perform public.split_shares(sid);
  return sid;
end;
$$;

-- "Yes, I was there" or "Not me".
create or replace function public.respond_split(p_split uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  update split_members set status = case when p_accept then 'accepted' else 'declined' end,
    responded_at = now()
  where split_id = p_split and user_id = me and status = 'invited'
    and exists (select 1 from splits where id = p_split and status = 'open');
  if not found then raise exception 'nothing to answer' using errcode = 'P0002'; end if;
  perform public.split_shares(p_split);
  -- An equal bill is settled once everyone has answered.
  update splits set status = 'settled'
  where id = p_split and mode = 'equal'
    and not exists (select 1 from split_members where split_id = p_split and status = 'invited');
end;
$$;

-- The creator spins once everyone has answered; the server picks, fairly,
-- one of those who are in. They then agree to pay, or the wheel spins again.
create or replace function public.spin_wheel(p_split uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  chosen uuid;
begin
  if not exists (
    select 1 from splits where id = p_split and created_by = me and mode = 'wheel' and status = 'open'
  ) then
    raise exception 'only the person who made it can spin' using errcode = '42501';
  end if;
  if exists (select 1 from split_members where split_id = p_split and status = 'invited') then
    raise exception 'wait until everyone has answered' using errcode = '22023';
  end if;
  select user_id into chosen from split_members
  where split_id = p_split and status = 'accepted'
  order by random() limit 1;
  if (select count(*) from split_members where split_id = p_split and status = 'accepted') < 2 then
    raise exception 'needs at least two people' using errcode = '22023';
  end if;
  update splits set payer = chosen, status = 'spun' where id = p_split;
  return chosen;
end;
$$;

create or replace function public.respond_payer(p_split uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  update splits set
    status = case when p_accept then 'settled' else 'open' end,
    payer = case when p_accept then me else null end
  where id = p_split and payer = me and status = 'spun';
  if not found then raise exception 'nothing to answer' using errcode = 'P0002'; end if;
end;
$$;

create or replace function public.cancel_split(p_split uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update splits set status = 'cancelled'
  where id = p_split and created_by = auth.uid() and status in ('open', 'spun');
  if not found then raise exception 'nothing to cancel' using errcode = 'P0002'; end if;
end;
$$;

-- Challenges -------------------------------------------------------------------

create or replace function public.create_challenge(p_name text, p_target integer, p_members uuid[])
returns uuid language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  cid uuid;
  m uuid;
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  if coalesce(array_length(p_members, 1), 0) not between 1 and 49 then
    raise exception 'add 1 to 49 friends' using errcode = '22023';
  end if;
  foreach m in array p_members loop
    if m = me or not public.are_friends(me, m) then
      raise exception 'only friends can be added' using errcode = '42501';
    end if;
  end loop;
  insert into challenges (created_by, name, target_percent, month)
  values (me, btrim(p_name), p_target, date_trunc('month', now())::date)
  returning id into cid;
  insert into challenge_members (challenge_id, user_id, status) values (cid, me, 'accepted');
  insert into challenge_members (challenge_id, user_id)
  select cid, x from unnest(p_members) as x on conflict do nothing;
  return cid;
end;
$$;

create or replace function public.respond_challenge(p_challenge uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  update challenge_members set status = case when p_accept then 'accepted' else 'declined' end
  where challenge_id = p_challenge and user_id = auth.uid() and status = 'invited';
  if not found then raise exception 'nothing to answer' using errcode = 'P0002'; end if;
end;
$$;

create or replace function public.report_progress(p_challenge uuid, p_percent numeric)
returns void language plpgsql security definer set search_path = public as $$
begin
  update challenge_members
  set progress_percent = greatest(-100, least(100, round(p_percent, 1))), updated_at = now()
  where challenge_id = p_challenge and user_id = auth.uid() and status = 'accepted';
end;
$$;

-- Only signed-in users call these, and only through their checks.
revoke all on function
  public.are_friends(uuid, uuid), public.knows(uuid, uuid),
  public.in_split(uuid, uuid), public.in_challenge(uuid, uuid),
  public.split_shares(uuid), public.set_profile(text), public.add_friend(text),
  public.respond_friend(uuid, boolean),
  public.create_split(text, bigint, text, timestamptz, text, uuid[]),
  public.respond_split(uuid, boolean), public.spin_wheel(uuid),
  public.respond_payer(uuid, boolean), public.cancel_split(uuid),
  public.create_challenge(text, integer, uuid[]),
  public.respond_challenge(uuid, boolean), public.report_progress(uuid, numeric)
  from public, anon, authenticated;
grant execute on function
  public.set_profile(text), public.add_friend(text),
  public.respond_friend(uuid, boolean),
  public.create_split(text, bigint, text, timestamptz, text, uuid[]),
  public.respond_split(uuid, boolean), public.spin_wheel(uuid),
  public.respond_payer(uuid, boolean), public.cancel_split(uuid),
  public.create_challenge(text, integer, uuid[]),
  public.respond_challenge(uuid, boolean), public.report_progress(uuid, numeric)
  to authenticated;
-- RLS policies call these helpers as the signed-in user.
grant execute on function public.knows(uuid, uuid), public.in_split(uuid, uuid),
  public.in_challenge(uuid, uuid) to authenticated;
