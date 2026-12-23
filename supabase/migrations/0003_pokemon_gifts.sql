-- Regalos de Pokémon entre cuentas PokéForager.
create table if not exists public.pokemon_gifts (
  id uuid primary key default gen_random_uuid(),
  sender_user_id uuid not null references auth.users(id) on delete cascade,
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  sender_username text not null,
  recipient_username text not null,
  pokemon_data jsonb not null,
  created_at timestamptz not null default now(),
  constraint pokemon_gifts_not_self check (sender_user_id <> recipient_user_id)
);

alter table public.pokemon_gifts enable row level security;
drop policy if exists "recipient reads received pokemon gifts" on public.pokemon_gifts;
create policy "recipient reads received pokemon gifts" on public.pokemon_gifts
for select to authenticated using (auth.uid() = recipient_user_id);
grant select on public.pokemon_gifts to authenticated;
revoke insert, update, delete on public.pokemon_gifts from anon, authenticated;

create or replace function public.transfer_pokemon_gift(p_pokemon_uid text, p_to_username text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender uuid := auth.uid();
  v_recipient uuid;
  v_sender_name text;
  v_recipient_name text;
  v_sender_save jsonb;
  v_recipient_save jsonb;
  v_pokemon jsonb;
  v_sender_team jsonb;
  v_recipient_team jsonb;
  v_sender_revision bigint;
  v_recipient_revision bigint;
begin
  if v_sender is null then raise exception 'Iniciá sesión para regalar Pokémon.'; end if;
  if coalesce(length(trim(p_pokemon_uid)),0)=0 then raise exception 'Pokémon no válido.'; end if;
  select user_id, username into v_recipient, v_recipient_name
    from public.player_profiles
   where username_norm = lower(trim(p_to_username));
  if v_recipient is null then raise exception 'No existe ese usuario.'; end if;
  if v_recipient = v_sender then raise exception 'No podés regalarte un Pokémon a vos mismo.'; end if;

  select username into v_sender_name from public.player_profiles where user_id=v_sender;
  select save_data into v_sender_save from public.game_saves where user_id=v_sender for update;
  if v_sender_save is null then raise exception 'No se encontró tu partida en la nube.'; end if;

  select item into v_pokemon
    from jsonb_array_elements(coalesce(v_sender_save->'team','[]'::jsonb)) as elems(item)
   where item->>'uid'=p_pokemon_uid
   limit 1;
  if v_pokemon is null then raise exception 'Ese Pokémon ya no está en tu equipo. Actualizá la partida.'; end if;

  select save_data into v_recipient_save from public.game_saves where user_id=v_recipient for update;
  if v_recipient_save is null then
    v_recipient_save := jsonb_build_object('team', '[]'::jsonb);
    insert into public.game_saves(user_id,save_data,revision,updated_at)
    values(v_recipient,v_recipient_save,1,now())
    on conflict(user_id) do nothing;
    select save_data into v_recipient_save from public.game_saves where user_id=v_recipient for update;
  end if;

  if exists (
    select 1 from jsonb_array_elements(coalesce(v_recipient_save->'team','[]'::jsonb)) as elems(item)
    where item->>'uid'=p_pokemon_uid
  ) then raise exception 'El destinatario ya tiene este Pokémon.'; end if;

  select coalesce(jsonb_agg(item),'[]'::jsonb) into v_sender_team
    from jsonb_array_elements(coalesce(v_sender_save->'team','[]'::jsonb)) as elems(item)
   where item->>'uid'<>p_pokemon_uid;
  v_recipient_team := coalesce(v_recipient_save->'team','[]'::jsonb) || jsonb_build_array(v_pokemon);

  update public.game_saves
     set save_data=jsonb_set(v_sender_save,'{team}',v_sender_team,true),
         revision=revision+1, updated_at=now()
   where user_id=v_sender returning revision into v_sender_revision;

  update public.game_saves
     set save_data=jsonb_set(v_recipient_save,'{team}',v_recipient_team,true),
         revision=revision+1, updated_at=now()
   where user_id=v_recipient returning revision into v_recipient_revision;

  insert into public.pokemon_gifts(sender_user_id,recipient_user_id,sender_username,recipient_username,pokemon_data)
  values(v_sender,v_recipient,coalesce(v_sender_name,'Entrenador'),coalesce(v_recipient_name,'Entrenador'),v_pokemon);

  return jsonb_build_object('ok',true,'message','Pokémon regalado correctamente.','sender_revision',v_sender_revision,'recipient_revision',v_recipient_revision);
end;
$$;

revoke all on function public.transfer_pokemon_gift(text,text) from public, anon;
grant execute on function public.transfer_pokemon_gift(text,text) to authenticated;
