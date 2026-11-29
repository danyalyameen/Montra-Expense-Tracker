-- The AI quota: counts per bucket per day, refuses past the limit, and is
-- reachable only by the service role (the Edge Function).
do $$
begin
  assert public.ai_take_quota('ip:a', 2), 'first call';
  assert public.ai_take_quota('ip:a', 2), 'second call';
  assert not public.ai_take_quota('ip:a', 2), 'third call over the limit';
  assert public.ai_take_quota('ip:b', 2), 'buckets are separate';
end $$;

set role anon;
do $$ begin
  begin
    perform public.ai_take_quota('ip:x', 1000);
    raise exception 'anon must not use the quota function';
  exception when insufficient_privilege then null;
  end;
  begin
    perform count(*) from public.ai_usage;
    raise exception 'anon must not read ai_usage';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

set role authenticated;
do $$ begin
  begin
    perform public.ai_take_quota('ip:x', 1000);
    raise exception 'authenticated must not use the quota function';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
