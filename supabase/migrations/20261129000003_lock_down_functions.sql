-- Supabase grants EXECUTE on every new function to anon and authenticated,
-- so "revoke ... from public" in the earlier migrations was not enough:
-- anyone could have called apply_revenuecat_event and granted themselves
-- Pro. Only the webhook (service role) may apply events; is_pro and
-- push_records are for signed-in users only.
revoke execute on function public.apply_revenuecat_event(
  text, text, text, uuid[], timestamptz, timestamptz, text, text, jsonb
) from anon, authenticated;
revoke execute on function public.sync_records_touch() from anon, authenticated, public;
revoke execute on function public.is_pro(uuid) from anon;
revoke execute on function public.push_records(jsonb) from anon;
