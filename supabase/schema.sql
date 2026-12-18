-- Matchday database schema for Supabase.
-- Run this once in your Supabase project: SQL Editor > New query > paste > Run.
-- Safe to run again: it only creates what is missing and replaces policies.

-- ---------- Tables ----------
create table if not exists public.profiles (
  id uuid primary key references auth.users on delete cascade,
  data jsonb not null default '{}',
  updated_at timestamptz not null default now()
);

-- Private sign-in details (mobile number, email). Only the owner can read them.
create table if not exists public.accounts (
  user_id uuid primary key default auth.uid() references auth.users on delete cascade,
  data jsonb not null default '{}'
);

create table if not exists public.clubs (
  id text primary key,
  admins uuid[] not null default '{}',
  members uuid[] not null default '{}',
  data jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create table if not exists public.comps (
  id text primary key,
  organiser_id uuid not null references auth.users on delete cascade,
  data jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create table if not exists public.entries (
  id text primary key,
  comp_id text not null references public.comps on delete cascade,
  captain_id uuid not null references auth.users on delete cascade,
  data jsonb not null default '{}'
);

create table if not exists public.matches (
  id text primary key,
  comp_id text not null references public.comps on delete cascade,
  data jsonb not null default '{}'
);

create table if not exists public.free_agents (
  id text primary key,
  comp_id text not null references public.comps on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  data jsonb not null default '{}'
);

create index if not exists entries_comp_idx on public.entries (comp_id);
create index if not exists matches_comp_idx on public.matches (comp_id);
create index if not exists free_agents_comp_idx on public.free_agents (comp_id);

-- ---------- Helpers ----------
create or replace function public.is_organiser(cid text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.comps where id = cid and organiser_id = auth.uid());
$$;

-- Only the organiser may approve teams or mark fees paid.
create or replace function public.guard_entry()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not public.is_organiser(old.comp_id) and (
       (new.data->>'status') is distinct from (old.data->>'status')
    or (new.data->>'paid')   is distinct from (old.data->>'paid')
    or new.captain_id <> old.captain_id
    or new.comp_id <> old.comp_id) then
    raise exception 'Only the organiser can change approval, payment or ownership of a team';
  end if;
  return new;
end $$;
drop trigger if exists guard_entry on public.entries;
create trigger guard_entry before update on public.entries for each row execute function public.guard_entry();

-- Anyone signed in can join or leave a club without being a club admin.
create or replace function public.club_join(cid text)
returns void language sql security definer set search_path = public as $$
  update public.clubs
     set members = array(select distinct unnest(members || auth.uid()))
   where id = cid and auth.uid() is not null;
$$;
create or replace function public.club_leave(cid text)
returns void language sql security definer set search_path = public as $$
  update public.clubs
     set members = array_remove(members, auth.uid()),
         admins = case when coalesce(array_length(array_remove(admins, auth.uid()), 1), 0) > 0
                       then array_remove(admins, auth.uid()) else admins end
   where id = cid and auth.uid() is not null;
$$;
revoke all on function public.club_join(text), public.club_leave(text) from public, anon;
grant execute on function public.club_join(text), public.club_leave(text) to authenticated;

-- ---------- API access ----------
-- Lets the website reach the tables. What each person may actually do is
-- decided by the row level security rules below.
grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.clubs, public.comps, public.entries, public.matches, public.free_agents to anon;
grant select, insert, update, delete on public.profiles, public.clubs, public.comps, public.entries, public.matches, public.free_agents, public.accounts to authenticated;
revoke all on public.accounts from anon;

-- ---------- Row level security ----------
alter table public.profiles    enable row level security;
alter table public.accounts    enable row level security;
alter table public.clubs       enable row level security;
alter table public.comps       enable row level security;
alter table public.entries     enable row level security;
alter table public.matches     enable row level security;
alter table public.free_agents enable row level security;

do $$ declare t text; begin
  foreach t in array array['profiles','clubs','comps','entries','matches','free_agents'] loop
    execute format('drop policy if exists "public read" on public.%I', t);
    execute format('create policy "public read" on public.%I for select using (true)', t);
  end loop;
end $$;

drop policy if exists "own profile insert" on public.profiles;
drop policy if exists "own profile update" on public.profiles;
create policy "own profile insert" on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "own profile update" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists "own account" on public.accounts;
create policy "own account" on public.accounts for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "club create" on public.clubs;
drop policy if exists "club admin update" on public.clubs;
drop policy if exists "club admin delete" on public.clubs;
create policy "club create" on public.clubs for insert to authenticated with check (auth.uid() = any(admins) and auth.uid() = any(members));
create policy "club admin update" on public.clubs for update to authenticated using (auth.uid() = any(admins)) with check (auth.uid() = any(admins));
create policy "club admin delete" on public.clubs for delete to authenticated using (auth.uid() = any(admins));

drop policy if exists "comp create" on public.comps;
drop policy if exists "comp organiser update" on public.comps;
drop policy if exists "comp organiser delete" on public.comps;
create policy "comp create" on public.comps for insert to authenticated with check (organiser_id = auth.uid());
create policy "comp organiser update" on public.comps for update to authenticated using (organiser_id = auth.uid()) with check (organiser_id = auth.uid());
create policy "comp organiser delete" on public.comps for delete to authenticated using (organiser_id = auth.uid());

drop policy if exists "entry register" on public.entries;
drop policy if exists "entry update" on public.entries;
drop policy if exists "entry delete" on public.entries;
create policy "entry register" on public.entries for insert to authenticated with check (
  captain_id = auth.uid()
  and (coalesce(data->>'status','pending') = 'pending' or public.is_organiser(comp_id))
  and (coalesce(data->>'paid','false') = 'false' or public.is_organiser(comp_id)));
create policy "entry update" on public.entries for update to authenticated
  using (captain_id = auth.uid() or public.is_organiser(comp_id))
  with check (captain_id = auth.uid() or public.is_organiser(comp_id));
create policy "entry delete" on public.entries for delete to authenticated using (captain_id = auth.uid() or public.is_organiser(comp_id));

drop policy if exists "match organiser" on public.matches;
create policy "match organiser" on public.matches for all to authenticated using (public.is_organiser(comp_id)) with check (public.is_organiser(comp_id));

drop policy if exists "free agent join" on public.free_agents;
drop policy if exists "free agent update" on public.free_agents;
drop policy if exists "free agent delete" on public.free_agents;
create policy "free agent join" on public.free_agents for insert to authenticated with check (user_id = auth.uid());
create policy "free agent update" on public.free_agents for update to authenticated using (user_id = auth.uid() or public.is_organiser(comp_id)) with check (user_id = auth.uid() or public.is_organiser(comp_id));
create policy "free agent delete" on public.free_agents for delete to authenticated using (user_id = auth.uid() or public.is_organiser(comp_id));

-- ---------- Live updates ----------
do $$ declare t text; begin
  foreach t in array array['profiles','clubs','comps','entries','matches','free_agents'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ---------- Photo and logo storage ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media', 'media', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "media read" on storage.objects;
drop policy if exists "media upload own folder" on storage.objects;
drop policy if exists "media delete own" on storage.objects;
create policy "media read" on storage.objects for select using (bucket_id = 'media');
create policy "media upload own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "media delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'media' and owner = auth.uid());
