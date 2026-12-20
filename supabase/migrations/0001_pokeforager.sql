
-- PokéForager: perfiles, partidas y protección de PIN.
create extension if not exists pgcrypto;

create table if not exists public.player_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  username_norm text not null unique,
  avatar_pokemon_id integer,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.account_credentials (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username_norm text not null unique,
  pin_hash text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.game_saves (
  user_id uuid primary key references auth.users(id) on delete cascade,
  save_data jsonb not null,
  updated_at timestamptz not null default now()
);

-- Tabla interna: solo la Edge Function con service_role puede acceder.
create table if not exists public.account_login_limits (
  username_norm text primary key,
  window_started_at timestamptz not null default now(),
  attempts integer not null default 0,
  blocked_until timestamptz
);

alter table public.player_profiles enable row level security;
alter table public.game_saves enable row level security;
alter table public.account_credentials enable row level security;
alter table public.account_login_limits enable row level security;

drop policy if exists "profile owner reads own profile" on public.player_profiles;
create policy "profile owner reads own profile" on public.player_profiles
for select to authenticated using (auth.uid() = user_id);
drop policy if exists "profile owner updates own avatar" on public.player_profiles;
create policy "profile owner updates own avatar" on public.player_profiles
for update to authenticated using (auth.uid() = user_id)
with check (auth.uid() = user_id);

drop policy if exists "owner reads own save" on public.game_saves;
create policy "owner reads own save" on public.game_saves
for select to authenticated using (auth.uid() = user_id);
drop policy if exists "owner inserts own save" on public.game_saves;
create policy "owner inserts own save" on public.game_saves
for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "owner updates own save" on public.game_saves;
create policy "owner updates own save" on public.game_saves
for update to authenticated using (auth.uid() = user_id)
with check (auth.uid() = user_id);

revoke all on public.account_login_limits from anon, authenticated;
revoke all on public.account_credentials from anon, authenticated;
revoke all on public.player_profiles from authenticated;
grant select (user_id, username, avatar_pokemon_id) on public.player_profiles to authenticated;
grant update (avatar_pokemon_id) on public.player_profiles to authenticated;
grant select, insert, update on public.game_saves to authenticated;

-- Las credenciales PIN quedan en una tabla privada sin políticas para usuarios normales.
revoke all on public.player_profiles from anon;
