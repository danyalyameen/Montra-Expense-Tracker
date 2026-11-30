-- When each person last opened Tilly, shown to their friends as
-- "Active 3 h ago". Only the person themselves can set it, to now.
alter table public.profiles add column last_seen_at timestamptz;

create or replace function public.touch_last_seen()
returns void language sql security definer set search_path = public as $$
  update profiles set last_seen_at = now() where id = auth.uid();
$$;

revoke all on function public.touch_last_seen() from public, anon, authenticated;
grant execute on function public.touch_last_seen() to authenticated;
