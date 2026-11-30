-- Friends, bills and challenges: who can see and do what.
\o /dev/null
insert into auth.users (id) values
  ('a0000000-0000-4000-8000-00000000000a'),
  ('b0000000-0000-4000-8000-00000000000b'),
  ('c0000000-0000-4000-8000-00000000000c');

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

\set ann 'a0000000-0000-4000-8000-00000000000a'
\set bob 'b0000000-0000-4000-8000-00000000000b'
\set cat 'c0000000-0000-4000-8000-00000000000c'

set role authenticated;

set request.jwt.claim.sub = :'ann';
select handle as ann_code from public.set_profile('Ann') \gset
set request.jwt.claim.sub = :'bob';
select handle as bob_code from public.set_profile('Bob') \gset
set request.jwt.claim.sub = :'cat';
select handle as cat_code from public.set_profile('Cat') \gset
select pg_temp.ok((select count(*) from public.profiles) = 1, 'strangers are hidden');
select pg_temp.ok(:'cat_code' ~ '^[a-z0-9]{8}$', 'code shape');

-- Ann asks Bob; Bob sees the request and accepts.
set request.jwt.claim.sub = :'ann';
select pg_temp.ok(public.add_friend(:'bob_code') = 'pending', 'request sent');
select pg_temp.fails(format('select public.add_friend(%L)', :'ann_code'), 'adding yourself');
select pg_temp.fails('select public.add_friend(''zzzzzzzz'')', 'unknown code');
set request.jwt.claim.sub = :'bob';
select pg_temp.ok((select count(*) from public.profiles) = 2, 'a request shows the name');
select public.respond_friend(:'ann'::uuid, true);
select pg_temp.ok(
  (select status from public.friendships) = 'accepted', 'friends now');

-- Ann and Cat become friends by adding each other.
set request.jwt.claim.sub = :'ann';
select public.add_friend(:'cat_code');
set request.jwt.claim.sub = :'cat';
select pg_temp.ok(public.add_friend(:'ann_code') = 'accepted', 'mutual add accepts');

-- Bob and Cat are not friends: Bob cannot bill Cat.
set request.jwt.claim.sub = :'bob';
select pg_temp.fails(
  format('select public.create_split(''Pizza'', 3000, ''GBP'', now(), ''equal'', array[%L, %L]::uuid[])', :'ann', :'cat'),
  'billing a stranger');

-- Ann splits £10.00 three ways: shares 334, 333, 333.
set request.jwt.claim.sub = :'ann';
select public.create_split('Lunch', 1000, 'GBP', now(), 'equal',
  array[:'bob', :'cat']::uuid[]) as lunch \gset
select pg_temp.ok(
  (select sum(share_minor) from public.split_members where split_id = :'lunch') = 1000,
  'shares add up');
select pg_temp.ok(
  (select max(share_minor) - min(share_minor) from public.split_members where split_id = :'lunch') <= 1,
  'shares even to the cent');
select pg_temp.fails('insert into public.splits (created_by, title, total_minor, currency, occurred_at, mode) values (auth.uid(), ''x'', 1, ''GBP'', now(), ''equal'')', 'direct writes');

-- Bob says yes, Cat says not me: shares spread over Ann and Bob.
set request.jwt.claim.sub = :'bob';
select public.respond_split(:'lunch', true);
select pg_temp.ok((select count(*) from public.profiles) = 3, 'a shared bill shows names');
set request.jwt.claim.sub = :'cat';
select public.respond_split(:'lunch', false);
select pg_temp.fails(format('select public.respond_split(%L, true)', :'lunch'), 'answering twice');
select pg_temp.ok(
  (select status from public.splits where id = :'lunch') = 'settled', 'equal bill settles');
set request.jwt.claim.sub = :'bob';
select pg_temp.ok(
  (select share_minor from public.split_members where split_id = :'lunch' and user_id = :'bob') = 500,
  'two left, half each');

-- The wheel: Ann asks Bob and Cat; nobody can spin until all answered.
set request.jwt.claim.sub = :'ann';
select public.create_split('Dinner', 6000, 'GBP', now(), 'wheel',
  array[:'bob', :'cat']::uuid[]) as dinner \gset
select pg_temp.fails(format('select public.spin_wheel(%L)', :'dinner'), 'spin before answers');
set request.jwt.claim.sub = :'bob';
select public.respond_split(:'dinner', true);
select pg_temp.fails(format('select public.spin_wheel(%L)', :'dinner'), 'only the creator spins');
set request.jwt.claim.sub = :'cat';
select public.respond_split(:'dinner', true);
set request.jwt.claim.sub = :'ann';
select public.spin_wheel(:'dinner') as payer \gset
select pg_temp.ok(:'payer' in (:'ann', :'bob', :'cat'), 'payer is one of them');
select pg_temp.ok((select status from public.splits where id = :'dinner') = 'spun', 'spun');
-- Only the chosen person answers; "not this time" reopens the wheel.
set request.jwt.claim.sub = :'payer';
select public.respond_payer(:'dinner', false);
set request.jwt.claim.sub = :'ann';
select pg_temp.ok((select status from public.splits where id = :'dinner') = 'open', 'spin again');
select public.spin_wheel(:'dinner') as payer2 \gset
set request.jwt.claim.sub = :'payer2';
select public.respond_payer(:'dinner', true);
select pg_temp.ok((select status from public.splits where id = :'dinner') = 'settled', 'paid happily');

-- Challenges show percentages only, to members only.
set request.jwt.claim.sub = :'ann';
select public.create_challenge('Save 10%', 10, array[:'bob']::uuid[]) as ch \gset
select public.report_progress(:'ch', 12.34);
set request.jwt.claim.sub = :'bob';
select public.report_progress(:'ch', 50); -- not joined yet: ignored
select public.respond_challenge(:'ch', true);
select public.report_progress(:'ch', 250); -- capped
select pg_temp.ok(
  (select progress_percent from public.challenge_members where challenge_id = :'ch' and user_id = :'bob') = 100,
  'progress capped');
select pg_temp.ok(
  (select progress_percent from public.challenge_members where challenge_id = :'ch' and user_id = :'ann') = 12.3,
  'progress rounded');
set request.jwt.claim.sub = :'cat';
select pg_temp.ok((select count(*) from public.challenges) = 0, 'not a member: hidden');
reset role;

-- The visibility helpers answer only about the caller.
set role authenticated;
set request.jwt.claim.sub = :'cat';
select pg_temp.ok(not public.knows(:'ann'::uuid, :'bob'::uuid), 'cannot probe others');
select pg_temp.ok(not public.in_split(:'lunch'::uuid, :'ann'::uuid), 'cannot probe bills');
reset role;

set role anon;
select pg_temp.fails('select public.set_profile(''x'')', 'anon cannot act');
select pg_temp.fails('select count(*) from public.profiles', 'anon cannot read');
reset role;

-- Last seen: set by the person only, visible to friends.
set role authenticated;
set request.jwt.claim.sub = :'bob';
select public.touch_last_seen();
set request.jwt.claim.sub = :'ann';
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'bob') is not null,
  'friends see last seen');
reset role;

-- Invite links make friends at once; unknown or own links are refused.
insert into auth.users (id) values ('d0000000-0000-4000-8000-00000000000d');
set role authenticated;
set request.jwt.claim.sub = :'bob';
select public.create_invite() as invite \gset
select pg_temp.ok(public.create_invite() = :'invite', 'one active link');
select pg_temp.fails(format('select public.accept_invite(%L)', :'invite'), 'own link');
set request.jwt.claim.sub = 'd0000000-0000-4000-8000-00000000000d';
select pg_temp.fails(format('select public.accept_invite(%L)', :'invite'), 'needs a name first');
select public.set_profile('Dee');
select pg_temp.ok(public.accept_invite(:'invite') = 'Bob', 'returns the inviter');
select pg_temp.fails('select public.accept_invite(''0000000000000000'')', 'unknown link');
reset role;
select pg_temp.ok(
  public.are_friends('d0000000-0000-4000-8000-00000000000d', :'bob'::uuid), 'now friends');

-- Privacy of last online and pictures: both ways, friends only.
set role authenticated;
set request.jwt.claim.sub = :'ann';
select public.touch_last_seen();
set request.jwt.claim.sub = :'bob';
select public.touch_last_seen();
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'ann') is not null,
  'everyone: friends see it');
select pg_temp.fails('select last_seen_at from public.profiles', 'column is private');
-- Ann hides from everyone: Bob cannot see hers, and she cannot see Bob's.
set request.jwt.claim.sub = :'ann';
select public.set_privacy('nobody', null);
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'bob') is null,
  'nobody: sees nobody');
set request.jwt.claim.sub = :'bob';
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'ann') is null,
  'nobody: hidden');
-- Ann shows only Cat: Cat sees Ann (Cat shows everyone), Bob does not.
set request.jwt.claim.sub = :'ann';
select public.set_privacy('selected', array[:'cat']::uuid[]);
set request.jwt.claim.sub = :'cat';
select public.touch_last_seen();
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'ann') is not null,
  'selected: chosen friend sees it');
set request.jwt.claim.sub = :'bob';
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'ann') is null,
  'selected: others do not');
set request.jwt.claim.sub = :'ann';
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'bob') is null,
  'selected: Ann sees only those she chose');
select pg_temp.ok(
  (select last_seen_at from public.friend_list() where id = :'cat') is not null,
  'selected: Ann sees Cat');
select pg_temp.ok((select privacy from public.my_settings()) = 'selected', 'my settings');
set request.jwt.claim.sub = :'bob';
select pg_temp.ok(not public.can_see(:'cat'::uuid, :'ann'::uuid), 'cannot probe privacy');
reset role;
