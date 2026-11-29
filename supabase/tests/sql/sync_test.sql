\set a '''aaaaaaaa-0000-4000-8000-0000000000a1'''
\set b '''bbbbbbbb-0000-4000-8000-0000000000b2'''
insert into auth.users (id) values (:a), (:b);
-- A has Pro, B does not.
select public.apply_revenuecat_event('s1', 'INITIAL_PURCHASE', 'x',
  array['aaaaaaaa-0000-4000-8000-0000000000a1'::uuid],
  now(), now() + interval '1 year', 'pro', 'PLAY_STORE', '{}') \g /dev/null

set role authenticated;
set request.jwt.claim.sub = 'aaaaaaaa-0000-4000-8000-0000000000a1';
do $$
declare n int; seq1 bigint; seq2 bigint;
begin
  n := public.push_records('[
    {"kind":"transaction","id":"t1","data":{"note":"Lunch"},"deleted":false,"updated_at":"2026-11-29T10:00:00Z"},
    {"kind":"wallet","id":"cash","data":{"name":"Cash"},"deleted":false,"updated_at":"2026-11-29T10:00:00Z"}
  ]');
  assert n = 2, 'both written';
  select server_seq into seq1 from public.sync_records where id = 't1';

  -- An older edit loses; a newer one wins and moves forward in the pull order.
  n := public.push_records('[{"kind":"transaction","id":"t1","data":{"note":"Old"},"deleted":false,"updated_at":"2026-11-29T09:00:00Z"}]');
  assert n = 0, 'older change ignored';
  assert (select data->>'note' from public.sync_records where id = 't1') = 'Lunch';
  n := public.push_records('[{"kind":"transaction","id":"t1","data":{"note":"Dinner"},"deleted":false,"updated_at":"2026-11-29T11:00:00Z"}]');
  assert n = 1, 'newer change wins';
  select server_seq into seq2 from public.sync_records where id = 't1';
  assert seq2 > seq1, 'updates move forward for pulls';
  assert (select server_updated_at is not null from public.sync_records where id = 't1'),
    'stamped for pulls';

  -- Deletes are tombstones without data.
  n := public.push_records('[{"kind":"transaction","id":"t1","data":{"x":1},"deleted":true,"updated_at":"2026-11-29T12:00:00Z"}]');
  assert (select deleted and data is null from public.sync_records where id = 't1'), 'tombstone';

  -- Unknown kinds and oversized batches are refused.
  begin
    perform public.push_records('[{"kind":"secret","id":"x","data":{},"deleted":false,"updated_at":"2026-11-29T12:00:00Z"}]');
    raise exception 'unknown kind accepted';
  exception when check_violation then null;
  end;
  begin
    perform public.push_records((select jsonb_agg(jsonb_build_object('kind','wallet','id','w'||g,'data','{}'::jsonb,'deleted',false,'updated_at','2026-11-29T12:00:00Z')) from generate_series(1,501) g));
    raise exception 'oversized batch accepted';
  exception when invalid_parameter_value then null;
  end;

  -- Real deletes are not allowed; tombstones are the only way.
  begin
    delete from public.sync_records where id = 'cash';
    raise exception 'delete allowed';
  exception when insufficient_privilege then null;
  end;
end $$;

-- B: no Pro, so nothing can be written; and B never sees A's records.
set request.jwt.claim.sub = 'bbbbbbbb-0000-4000-8000-0000000000b2';
do $$ begin
  assert (select count(*) from public.sync_records) = 0, 'B sees none of A';
  begin
    perform public.push_records('[{"kind":"wallet","id":"w","data":{},"deleted":false,"updated_at":"2026-11-29T12:00:00Z"}]');
    raise exception 'non-Pro write allowed';
  exception when insufficient_privilege then null;
  end;
  -- Writing into someone else's rows directly is refused too.
  begin
    insert into public.sync_records (user_id, kind, id, data, updated_at)
    values ('aaaaaaaa-0000-4000-8000-0000000000a1', 'wallet', 'evil', '{}', now());
    raise exception 'cross-user insert allowed';
  exception when insufficient_privilege then null;
  end;
end $$;

-- A lapsed subscriber still reads their data but cannot write.
reset role;
select public.apply_revenuecat_event('s2', 'EXPIRATION', 'x',
  array['aaaaaaaa-0000-4000-8000-0000000000a1'::uuid],
  now() + interval '1 second', null, 'pro', 'PLAY_STORE', '{}') \g /dev/null
update public.entitlements set pro_until = now() - interval '1 minute';
set role authenticated;
set request.jwt.claim.sub = 'aaaaaaaa-0000-4000-8000-0000000000a1';
do $$ begin
  assert (select count(*) from public.sync_records) = 2, 'still readable';
  begin
    perform public.push_records('[{"kind":"wallet","id":"w2","data":{},"deleted":false,"updated_at":"2026-11-29T13:00:00Z"}]');
    raise exception 'lapsed write allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- Records are capped in size.
do $$
begin
  begin
    insert into public.sync_records (user_id, kind, id, data, updated_at)
    values ('aaaaaaaa-0000-4000-8000-000000000001', 'transaction', 'huge',
            jsonb_build_object('note', repeat('x', 70000)), now());
    raise exception 'a 70 KB record must be refused';
  exception when check_violation then null;
  end;
end $$;
