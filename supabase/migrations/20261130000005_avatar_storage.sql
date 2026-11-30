-- Profile pictures in a private Storage bucket, one file per person
-- (avatars/<user id>.jpg, up to 1 MB). You write only your own; others read
-- it only when can_see() allows, so the privacy setting applies to pictures.
do $$
begin
  if not exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    return; -- local test database: no Storage
  end if;
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('avatars', 'avatars', false, 1048576, array['image/jpeg'])
  on conflict (id) do update set public = false, file_size_limit = 1048576,
    allowed_mime_types = array['image/jpeg'];

  execute $p$create policy "avatars: read if allowed" on storage.objects
    for select to authenticated
    using (case when bucket_id = 'avatars'
        and name ~ '^[0-9a-f-]{36}\.jpg$'
      then public.can_see((split_part(name, '.', 1))::uuid, auth.uid())
      else false end)$p$;
  execute $p$create policy "avatars: add your own" on storage.objects
    for insert to authenticated
    with check (bucket_id = 'avatars' and name = auth.uid()::text || '.jpg')$p$;
  execute $p$create policy "avatars: replace your own" on storage.objects
    for update to authenticated
    using (bucket_id = 'avatars' and name = auth.uid()::text || '.jpg')
    with check (bucket_id = 'avatars' and name = auth.uid()::text || '.jpg')$p$;
  execute $p$create policy "avatars: remove your own" on storage.objects
    for delete to authenticated
    using (bucket_id = 'avatars' and name = auth.uid()::text || '.jpg')$p$;
end $$;
