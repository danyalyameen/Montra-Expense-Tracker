-- is_pro(uid) let any signed-in user ask whether another account has Pro.
-- The policies only ever need the caller's own status, so they now use
-- caller_is_pro(), and is_pro(uid) is no longer callable from the API.
create function public.caller_is_pro()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.entitlements e
    where e.user_id = (select auth.uid()) and e.pro_until > now()
  );
$$;

revoke all on function public.caller_is_pro() from public, anon;
grant execute on function public.caller_is_pro() to authenticated;

alter policy "Pro users write their own records" on public.sync_records
  with check ((select auth.uid()) = user_id and public.caller_is_pro());

alter policy "Pro users update their own records" on public.sync_records
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id and public.caller_is_pro());

revoke execute on function public.is_pro(uuid) from authenticated;
