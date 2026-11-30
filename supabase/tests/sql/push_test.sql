-- Push notifications: what is queued for whom, and who can touch it.
\o /dev/null
insert into auth.users (id) values
  ('a1000000-0000-4000-8000-00000000000a'),
  ('b1000000-0000-4000-8000-00000000000b'),
  ('c1000000-0000-4000-8000-00000000000c');

create function pg_temp.ok(cond boolean, msg text) returns void
language plpgsql as $$ begin
  if cond is distinct from true then raise exception 'FAILED: %', msg; end if;
end $$;
create function pg_temp.fails(stmt text, msg text) returns void
language plpgsql as $$ begin
  begin execute stmt; exception when others then return; end;
  raise exception 'FAILED (should have been refused): %', msg;
end $$;
grant execute on function pg_temp.ok(boolean, text), pg_temp.fails(text, text) to authenticated;

\set ann 'a1000000-0000-4000-8000-00000000000a'
\set bob 'b1000000-0000-4000-8000-00000000000b'
\set cat 'c1000000-0000-4000-8000-00000000000c'

-- Messages for a person, newest first, read as the database owner.
create function pg_temp.inbox(u uuid) returns setof public.push_outbox
language sql as $$
  select * from public.push_outbox where recipient = u order by id desc
$$;

set role authenticated;
set request.jwt.claim.sub = :'ann';
select handle as ann_code from public.set_profile('Ann') \gset
set request.jwt.claim.sub = :'bob';
select handle as bob_code from public.set_profile('Bob') \gset
set request.jwt.claim.sub = :'cat';
select public.set_profile('Cat');

-- Tokens: your own only, and nobody reads them back.
set request.jwt.claim.sub = :'ann';
select public.register_push_token('ann-phone-token-0123456789');
select pg_temp.fails('select * from public.push_tokens', 'tokens are private');
select pg_temp.fails('select * from public.push_outbox', 'outbox is private');
select pg_temp.fails('select public.push_queue(null, ''x'', ''y'', ''/'')',
  'cannot queue messages directly');
reset role;
select pg_temp.ok(
  (select user_id from public.push_tokens where token = 'ann-phone-token-0123456789') = :'ann',
  'token saved');

-- Ann asks Bob: Bob hears about it, Ann does not.
set role authenticated;
set request.jwt.claim.sub = :'ann';
select public.add_friend(:'bob_code');
reset role;
select pg_temp.ok(
  (select title from pg_temp.inbox(:'bob') limit 1) = 'New friend request', 'request queued');
select pg_temp.ok(
  (select body from pg_temp.inbox(:'bob') limit 1) like 'Ann wants to be friends%', 'says who');
select pg_temp.ok(
  (select actor from pg_temp.inbox(:'bob') limit 1) = :'ann', 'actor is Ann');
select pg_temp.ok(not exists (select 1 from pg_temp.inbox(:'ann')), 'not to yourself');

-- Bob accepts: Ann hears it.
set role authenticated;
set request.jwt.claim.sub = :'bob';
select public.respond_friend(:'ann'::uuid, true);
reset role;
select pg_temp.ok(
  (select body from pg_temp.inbox(:'ann') limit 1) = 'You and Bob are now friends on Tilly.',
  'accepted queued');

-- Ann and Cat become friends too.
set role authenticated;
set request.jwt.claim.sub = :'cat';
select public.add_friend(:'ann_code');
set request.jwt.claim.sub = :'ann';
select public.respond_friend(:'cat'::uuid, true);

-- A wheel bill: Bob and Cat are asked, without the amount.
select public.create_split('Dinner', 6000, 'GBP', now(), 'wheel',
  array[:'bob', :'cat']::uuid[]) as dinner \gset
reset role;
select pg_temp.ok(
  (select title from pg_temp.inbox(:'bob') limit 1) = 'Ann added you to the wheel', 'wheel invite');
select pg_temp.ok(
  (select route from pg_temp.inbox(:'bob') limit 1) = '/friends/bill/' || :'dinner', 'opens the bill');
select pg_temp.ok(
  not exists (select 1 from public.push_outbox where body ~ '60|6000'), 'no amounts');

-- The last answer tells Ann she can spin.
set role authenticated;
set request.jwt.claim.sub = :'bob';
select public.respond_split(:'dinner', true);
reset role;
select pg_temp.ok(
  (select count(*) from pg_temp.inbox(:'ann') where title = 'Everyone has answered') = 0,
  'not before everyone');
set role authenticated;
set request.jwt.claim.sub = :'cat';
select public.respond_split(:'dinner', true);
reset role;
select pg_temp.ok(
  (select count(*) from pg_temp.inbox(:'ann') where title = 'Everyone has answered') = 1,
  'ready to spin');

-- The spin: the chosen one is the hero, the others hear who it was.
set role authenticated;
set request.jwt.claim.sub = :'ann';
select public.spin_wheel(:'dinner') as payer \gset
reset role;
select pg_temp.ok(
  :'payer' = :'ann' or
  (select title from pg_temp.inbox(:'payer') limit 1) = 'The wheel chose you!',
  'the chosen one hears it');
select pg_temp.ok(
  (select count(*) from public.push_outbox
   where title = 'The wheel has spoken' and recipient = :'ann') = 0,
  'the spinner is not told what they saw');

-- A challenge invite.
set role authenticated;
set request.jwt.claim.sub = :'ann';
select public.create_challenge('Save more', 10, array[:'bob']::uuid[]);
reset role;
select pg_temp.ok(
  (select body from pg_temp.inbox(:'bob') limit 1) like '“Save more”: save 10%', 'challenge invite');

-- A token moves to whoever signs in on that phone.
set role authenticated;
set request.jwt.claim.sub = :'bob';
select public.register_push_token('ann-phone-token-0123456789');
select public.unregister_push_token('ann-phone-token-0123456789');
reset role;
select pg_temp.ok(
  not exists (select 1 from public.push_tokens where token = 'ann-phone-token-0123456789'),
  'moved, then removed by its new owner');

-- Delivery: only the service role claims, each message once.
set role authenticated;
set request.jwt.claim.sub = :'ann';
select pg_temp.fails(format('select public.claim_push(%L, 50)', :'ann'), 'apps cannot claim');
reset role;
set role service_role;
select count(*) as first from public.claim_push(:'ann', 50) \gset
select count(*) as again from public.claim_push(:'ann', 50) \gset
reset role;
select pg_temp.ok(:first > 0 and :again = 0, 'claimed once');
