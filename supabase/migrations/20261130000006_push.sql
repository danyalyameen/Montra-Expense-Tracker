-- Push notifications for friends: requests, shared bills, the wheel and
-- challenges.
--
-- Triggers on the social tables write who should hear what into
-- push_outbox, in the same transaction as the change, so the text always
-- matches what really happened and an app cannot make up messages. The
-- `push` Edge Function then delivers the rows that the caller's own
-- actions created, through Firebase Cloud Messaging.
--
-- Messages carry names and bill titles, never amounts: they show on the
-- lock screen.

create table public.push_tokens (
  token text primary key check (char_length(token) between 20 and 4096),
  user_id uuid not null references auth.users (id) on delete cascade,
  updated_at timestamptz not null default now()
);
create index push_tokens_user on public.push_tokens (user_id);
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;

create table public.push_outbox (
  id bigint generated always as identity primary key,
  recipient uuid not null references auth.users (id) on delete cascade,
  -- Whose action it was; only they can ask for it to be delivered.
  actor uuid references auth.users (id) on delete cascade,
  title text not null,
  body text not null,
  -- The screen to open when the notification is tapped.
  route text not null,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index push_outbox_pending on public.push_outbox (actor, created_at)
  where sent_at is null;
alter table public.push_outbox enable row level security;
revoke all on public.push_outbox from anon, authenticated;

-- This phone's token for the signed-in person. A token moves to whoever
-- signs in on the phone; a person keeps at most 10 (their phones).
create or replace function public.register_push_token(p_token text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  insert into push_tokens (token, user_id) values (btrim(p_token), me)
  on conflict (token) do update set user_id = me, updated_at = now();
  delete from push_tokens where user_id = me and token not in (
    select token from push_tokens where user_id = me
    order by updated_at desc limit 10
  );
end;
$$;

create or replace function public.unregister_push_token(p_token text)
returns void language sql security definer set search_path = public as $$
  delete from push_tokens where token = btrim(p_token) and user_id = auth.uid();
$$;

-- Internal helpers -------------------------------------------------------------

create or replace function public.push_name(u uuid)
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select display_name from profiles where id = u), 'A friend');
$$;

-- Queues one message, never to the person who caused it.
create or replace function public.push_queue(
  p_recipient uuid, p_title text, p_body text, p_route text
) returns void language sql security definer set search_path = public as $$
  insert into push_outbox (recipient, actor, title, body, route)
  select p_recipient, auth.uid(), left(p_title, 120), left(p_body, 240), p_route
  where p_recipient is distinct from auth.uid();
$$;

-- Friends ----------------------------------------------------------------------

create or replace function public.push_on_friendship()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  other uuid := case when new.user_a = auth.uid() then new.user_b else new.user_a end;
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    perform push_queue(other, 'New friend request',
      push_name(new.requested_by) || ' wants to be friends on Tilly.', '/friends');
  elsif new.status = 'accepted'
      and (tg_op = 'INSERT' or old.status is distinct from 'accepted') then
    perform push_queue(other, 'You have a new friend',
      'You and ' || push_name(auth.uid()) || ' are now friends on Tilly.', '/friends');
  end if;
  return null;
end;
$$;
create trigger push_on_friendship after insert or update of status on public.friendships
  for each row execute function public.push_on_friendship();

-- Bills ------------------------------------------------------------------------

create or replace function public.push_on_split_member()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  s splits;
begin
  select * into s from splits where id = new.split_id;
  if tg_op = 'INSERT' then
    if new.status = 'invited' then
      if s.mode = 'wheel' then
        perform push_queue(new.user_id, push_name(s.created_by) || ' added you to the wheel',
          '“' || s.title || '”: are you in? Whoever the wheel picks treats everyone.',
          '/friends/bill/' || s.id);
      else
        perform push_queue(new.user_id, push_name(s.created_by) || ' split a bill with you',
          '“' || s.title || '”: were you there? Tap to answer.',
          '/friends/bill/' || s.id);
      end if;
    end if;
  elsif old.status = 'invited' and new.status <> 'invited' and s.status = 'open'
      and s.mode = 'wheel'
      and not exists (select 1 from split_members
                      where split_id = s.id and status = 'invited') then
    -- The last answer is in: the creator can spin.
    perform push_queue(s.created_by, 'Everyone has answered',
      '“' || s.title || '” is ready. Spin the wheel!', '/friends/bill/' || s.id);
  end if;
  return null;
end;
$$;
create trigger push_on_split_member after insert or update of status on public.split_members
  for each row execute function public.push_on_split_member();

create or replace function public.push_on_split()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  route text := '/friends/bill/' || new.id;
  m record;
begin
  if new.status = old.status then return null; end if;
  if new.status = 'spun' then
    perform push_queue(new.payer, 'The wheel chose you!',
      'You are today’s hero for “' || new.title || '”. Tap to answer.', route);
    for m in select user_id from split_members
             where split_id = new.id and status = 'accepted' and user_id <> new.payer loop
      perform push_queue(m.user_id, 'The wheel has spoken',
        push_name(new.payer) || ' was chosen for “' || new.title || '”.', route);
    end loop;
  elsif new.status = 'settled' and new.mode = 'wheel' then
    for m in select user_id from split_members
             where split_id = new.id and status = 'accepted' loop
      perform push_queue(m.user_id, push_name(new.payer) || ' is treating everyone',
        '“' || new.title || '” is settled. Say thanks!', route);
    end loop;
  elsif new.status = 'open' and old.status = 'spun' then
    perform push_queue(new.created_by, push_name(old.payer) || ' passed this time',
      'Spin the wheel again for “' || new.title || '”.', route);
  elsif new.status = 'cancelled' then
    for m in select user_id from split_members
             where split_id = new.id and status <> 'declined' loop
      perform push_queue(m.user_id, 'Bill cancelled',
        push_name(new.created_by) || ' cancelled “' || new.title || '”.', '/friends');
    end loop;
  end if;
  return null;
end;
$$;
create trigger push_on_split after update of status on public.splits
  for each row execute function public.push_on_split();

-- Challenges -------------------------------------------------------------------

create or replace function public.push_on_challenge_member()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  c challenges;
begin
  if new.status <> 'invited' then return null; end if;
  select * into c from challenges where id = new.challenge_id;
  perform push_queue(new.user_id, push_name(c.created_by) || ' challenged you',
    '“' || c.name || '”: save ' || c.target_percent || '% of your income this month.',
    '/friends');
  return null;
end;
$$;
create trigger push_on_challenge_member after insert on public.challenge_members
  for each row execute function public.push_on_challenge_member();

-- Delivery (the push Edge Function, as service_role) --------------------------

-- Takes the actor's undelivered messages from the last day, once: two
-- calls at the same time never send the same message twice. Old rows are
-- cleared on the way.
create or replace function public.claim_push(p_actor uuid, p_limit integer)
returns setof public.push_outbox language plpgsql security definer set search_path = public as $$
begin
  delete from push_outbox where created_at < now() - interval '30 days';
  return query
  update push_outbox set sent_at = now()
  where id in (
    select id from push_outbox
    where actor = p_actor and sent_at is null
      and created_at > now() - interval '1 day'
    order by id limit least(greatest(p_limit, 1), 100)
    for update skip locked
  )
  returning *;
end;
$$;

-- Access -----------------------------------------------------------------------

revoke all on function
  public.register_push_token(text), public.unregister_push_token(text),
  public.push_name(uuid), public.push_queue(uuid, text, text, text),
  public.push_on_friendship(), public.push_on_split_member(),
  public.push_on_split(), public.push_on_challenge_member(),
  public.claim_push(uuid, integer)
  from public, anon, authenticated;
grant execute on function public.claim_push(uuid, integer) to service_role;
grant execute on function public.register_push_token(text),
  public.unregister_push_token(text) to authenticated;
