-- Guardado atómico con control de versiones para evitar que dos dispositivos
-- se pisen silenciosamente al guardar la misma cuenta.
alter table public.game_saves
  add column if not exists revision bigint not null default 1;

create or replace function public.save_game_state(p_save_data jsonb, p_expected_revision bigint)
returns table(ok boolean, current_revision bigint, saved_at timestamptz)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_revision bigint;
  v_saved_at timestamptz;
begin
  if v_uid is null then
    raise exception 'Sesión no válida';
  end if;
  if p_save_data is null or pg_column_size(p_save_data) > 5000000 then
    raise exception 'Partida vacía o demasiado grande';
  end if;

  if coalesce(p_expected_revision, 0) = 0 then
    insert into public.game_saves(user_id, save_data, updated_at, revision)
    values (v_uid, p_save_data, now(), 1)
    on conflict (user_id) do nothing
    returning revision, updated_at into v_revision, v_saved_at;
    if found then
      return query select true, v_revision, v_saved_at;
      return;
    end if;
  end if;

  update public.game_saves
     set save_data = p_save_data,
         updated_at = now(),
         revision = public.game_saves.revision + 1
   where user_id = v_uid
     and revision = p_expected_revision
   returning revision, updated_at into v_revision, v_saved_at;

  if found then
    return query select true, v_revision, v_saved_at;
  else
    select revision, updated_at into v_revision, v_saved_at
      from public.game_saves where user_id = v_uid;
    return query select false, coalesce(v_revision, 0), v_saved_at;
  end if;
end;
$$;

revoke all on function public.save_game_state(jsonb, bigint) from public, anon;
grant execute on function public.save_game_state(jsonb, bigint) to authenticated;
