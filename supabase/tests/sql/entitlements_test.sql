\set a '''aaaaaaaa-0000-4000-8000-000000000001'''
\set b '''bbbbbbbb-0000-4000-8000-000000000002'''
insert into auth.users (id) values (:a), (:b);

-- First purchase, then a retry of the same event.
do $$ begin
  assert public.apply_revenuecat_event('e1', 'INITIAL_PURCHASE', 'x',
    array['aaaaaaaa-0000-4000-8000-000000000001'::uuid],
    '2026-11-01', '2099-01-01', 'pro_yearly', 'PLAY_STORE', '{}'),
    'first event applies';
  assert not public.apply_revenuecat_event('e1', 'INITIAL_PURCHASE', 'x',
    array['aaaaaaaa-0000-4000-8000-000000000001'::uuid],
    '2026-11-01', '2099-01-01', 'pro_yearly', 'PLAY_STORE', '{}'),
    'a retried event is a no-op';
  assert public.is_pro('aaaaaaaa-0000-4000-8000-000000000001'), 'A is Pro';
  assert not public.is_pro('bbbbbbbb-0000-4000-8000-000000000002'), 'B is not';
end $$;

-- An older event arriving late changes nothing; a newer expiry ends Pro.
do $$ begin
  perform public.apply_revenuecat_event('e0', 'EXPIRATION', 'x',
    array['aaaaaaaa-0000-4000-8000-000000000001'::uuid],
    '2026-10-01', null, 'pro_yearly', 'PLAY_STORE', '{}');
  assert public.is_pro('aaaaaaaa-0000-4000-8000-000000000001'),
    'stale events are ignored';
  perform public.apply_revenuecat_event('e2', 'EXPIRATION', 'x',
    array['aaaaaaaa-0000-4000-8000-000000000001'::uuid],
    '2026-11-20', null, 'pro_yearly', 'PLAY_STORE', '{}');
  assert not public.is_pro('aaaaaaaa-0000-4000-8000-000000000001'),
    'expiry ends Pro';
  -- Unknown (anonymous) ids are skipped, not inserted.
  perform public.apply_revenuecat_event('e3', 'RENEWAL', 'x',
    array['cccccccc-0000-4000-8000-000000000003'::uuid],
    '2026-11-21', '2099-01-01', 'pro_yearly', 'PLAY_STORE', '{}');
  assert (select count(*) from public.entitlements) = 1, 'no stray rows';
end $$;

-- Row level security: users see only their own row and write nothing.
set role authenticated;
set request.jwt.claim.sub = 'bbbbbbbb-0000-4000-8000-000000000002';
do $$ begin
  assert (select count(*) from public.entitlements) = 0, 'B sees nothing';
end $$;
set request.jwt.claim.sub = 'aaaaaaaa-0000-4000-8000-000000000001';
do $$ begin
  assert (select count(*) from public.entitlements) = 1, 'A sees their row';
  begin
    update public.entitlements set pro_until = '2100-01-01';
    assert (select pro_until from public.entitlements) < '2100-01-01',
      'users cannot grant themselves Pro';
  end;
  begin
    perform public.apply_revenuecat_event('e9', 'RENEWAL', 'x',
      array['aaaaaaaa-0000-4000-8000-000000000001'::uuid],
      '2026-12-01', '2100-01-01', 'p', 's', '{}');
    raise exception 'users must not apply events';
  exception when insufficient_privilege then null;
  end;
  begin
    perform count(*) from public.revenuecat_events;
    assert (select count(*) from public.revenuecat_events) = 0,
      'event log is hidden';
  end;
end $$;
reset role;

-- Signed-out callers can call none of the functions.
set role anon;
do $$
begin
  begin
    perform public.is_pro('aaaaaaaa-0000-4000-8000-000000000001');
    raise exception 'anon must not call is_pro';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.push_records('[]'::jsonb);
    raise exception 'anon must not push';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- Signed-in users cannot look up another account's Pro status.
set role authenticated;
set request.jwt.claim.sub = 'bbbbbbbb-0000-4000-8000-000000000002';
do $$
begin
  begin
    perform public.is_pro('aaaaaaaa-0000-4000-8000-000000000001');
    raise exception 'users must not query other accounts';
  exception when insufficient_privilege then null;
  end;
  assert not public.caller_is_pro(), 'B asks only about B';
end $$;
reset role;
