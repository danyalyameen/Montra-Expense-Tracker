-- Who sees your last-online time and profile picture: everyone (all your
-- friends), selected friends, or nobody. It works both ways: you only see
-- theirs if you would show them yours. Enforced here, not in the app.

alter table public.profiles
  add column privacy text not null default 'everyone'
    check (privacy in ('everyone', 'selected', 'nobody')),
  add column has_avatar boolean not null default false,
  add column avatar_version integer not null default 0;

create table public.privacy_allow (
  owner uuid not null references auth.users (id) on delete cascade,
  viewer uuid not null references auth.users (id) on delete cascade,
  primary key (owner, viewer)
);
alter table public.privacy_allow enable row level security;
revoke all on public.privacy_allow from anon, authenticated;

-- The private columns are read only through friend_list() below.
revoke select on public.profiles from authenticated;
grant select (id, display_name, handle, created_at) on public.profiles to authenticated;

-- Would [owner] show their details to [viewer]? (One direction.)
create or replace function public.shows_to(owner uuid, viewer uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case (select privacy from profiles where id = owner)
    when 'everyone' then true
    when 'selected' then exists (
      select 1 from privacy_allow where privacy_allow.owner = shows_to.owner
        and privacy_allow.viewer = shows_to.viewer)
    else false
  end;
$$;

-- Both ways, between friends, or yourself. Answers only for the caller,
-- so it cannot be used to probe who is friends with whom.
create or replace function public.can_see(owner uuid, viewer uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select viewer = auth.uid() and (owner = viewer or (
    public.are_friends(owner, viewer)
    and public.shows_to(owner, viewer)
    and public.shows_to(viewer, owner)
  ));
$$;

-- Your friends (and pending requests) with last online and picture only
-- where the privacy rules allow.
create or replace function public.friend_list()
returns table (
  id uuid, display_name text, handle text, status text, requested_by uuid,
  last_seen_at timestamptz, has_avatar boolean, avatar_version integer
) language sql stable security definer set search_path = public as $$
  select p.id, p.display_name, p.handle, f.status, f.requested_by,
    case when public.can_see(p.id, auth.uid()) then p.last_seen_at end,
    public.can_see(p.id, auth.uid()) and p.has_avatar,
    case when public.can_see(p.id, auth.uid()) then p.avatar_version else 0 end
  from friendships f
  join profiles p on p.id = case when f.user_a = auth.uid() then f.user_b else f.user_a end
  where auth.uid() in (f.user_a, f.user_b);
$$;

-- Your own privacy settings and picture state.
create or replace function public.my_settings()
returns table (privacy text, viewers uuid[], has_avatar boolean, avatar_version integer)
language sql stable security definer set search_path = public as $$
  select p.privacy,
    coalesce((select array_agg(viewer) from privacy_allow where owner = p.id), '{}'),
    p.has_avatar, p.avatar_version
  from profiles p where p.id = auth.uid();
$$;

create or replace function public.set_privacy(p_mode text, p_viewers uuid[])
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'sign in first' using errcode = '28000'; end if;
  update profiles set privacy = p_mode where id = me;
  delete from privacy_allow where owner = me;
  if p_mode = 'selected' then
    insert into privacy_allow (owner, viewer)
    select me, v from unnest(coalesce(p_viewers, '{}')) as v
    where public.are_friends(me, v)
    on conflict do nothing;
  end if;
end;
$$;

-- Called after uploading or removing your picture.
create or replace function public.set_avatar(p_has boolean)
returns integer language sql security definer set search_path = public as $$
  update profiles set has_avatar = p_has, avatar_version = avatar_version + 1
  where id = auth.uid()
  returning avatar_version;
$$;

revoke all on function public.shows_to(uuid, uuid), public.can_see(uuid, uuid),
  public.friend_list(), public.my_settings(), public.set_privacy(text, uuid[]),
  public.set_avatar(boolean)
  from public, anon, authenticated;
grant execute on function public.friend_list(), public.my_settings(),
  public.set_privacy(text, uuid[]), public.set_avatar(boolean) to authenticated;
-- Storage policies call this one as the signed-in user.
grant execute on function public.can_see(uuid, uuid) to authenticated;
