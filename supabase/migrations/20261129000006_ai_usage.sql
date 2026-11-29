-- Daily call counts for the categorize function, so one device (or the
-- whole app) cannot run up the Gemini bill. Buckets are hashed IPs or
-- 'global'; no personal data is kept, and rows older than two days go.
create table public.ai_usage (
  bucket text not null,
  day date not null default current_date,
  calls integer not null default 0,
  primary key (bucket, day)
);

alter table public.ai_usage enable row level security;
revoke all on table public.ai_usage from anon, authenticated;

create or replace function public.ai_take_quota(p_bucket text, p_limit integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  delete from ai_usage where day < current_date - 2;
  insert into ai_usage (bucket, day, calls)
  values (p_bucket, current_date, 1)
  on conflict (bucket, day) do update set calls = ai_usage.calls + 1
  returning calls into n;
  return n <= p_limit;
end;
$$;

revoke all on function public.ai_take_quota(text, integer)
  from public, anon, authenticated;
grant execute on function public.ai_take_quota(text, integer) to service_role;
