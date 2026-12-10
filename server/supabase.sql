-- GT RACING MOTORSPORT · classifiche online (già applicato al progetto Supabase "stiledigitale_games")
-- Tabelle chiuse (RLS senza policy): il gioco usa solo le funzioni gtr_new_player, gtr_set_name, gtr_submit_time, gtr_leaderboard.
-- Il multiplayer usa i canali Realtime "gtr_<CODICE>" (presenza + broadcast): non servono tabelle.

create table if not exists public.gtr_players(
  id bigint generated always as identity primary key,
  token text not null unique,
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now());
create table if not exists public.gtr_times(
  id bigint generated always as identity primary key,
  player_id bigint not null references public.gtr_players(id) on delete cascade,
  track text not null,
  kind text not null check (kind in ('lap','stage')),
  mode text not null default 'solo' check (mode in ('solo','online')),
  car text not null default '',
  time_ms integer not null,
  created_at timestamptz not null default now());
create index if not exists gtr_times_track_idx on public.gtr_times(track, kind, time_ms);
create index if not exists gtr_times_player_idx on public.gtr_times(player_id, created_at);
alter table public.gtr_players enable row level security;
alter table public.gtr_times enable row level security;
revoke all on public.gtr_players, public.gtr_times from anon, authenticated;

create or replace function public.gtr_clean_name(p text) returns text language sql immutable set search_path = '' as $$
  select left(btrim(regexp_replace(regexp_replace(coalesce(p, ''), '[^[:alnum:] ._''-]', '', 'g'), '\s+', ' ', 'g')), 14)
$$;
create or replace function public.gtr_player(p_id text) returns public.gtr_players language plpgsql stable security definer set search_path = '' as $$
declare r public.gtr_players;
begin
  select * into r from public.gtr_players where token = p_id;
  if r.id is null then raise exception 'giocatore sconosciuto' using errcode = '22023'; end if;
  return r;
end $$;
create or replace function public.gtr_new_player(p_name text default '') returns jsonb language plpgsql security definer set search_path = '' as $$
declare tok text := encode(extensions.gen_random_bytes(32), 'hex'); n text := public.gtr_clean_name(p_name);
begin
  if char_length(n) < 2 then n := 'Pilota'; end if;
  insert into public.gtr_players(token, name) values (tok, n);
  return jsonb_build_object('id', tok, 'name', n);
end $$;
create or replace function public.gtr_set_name(p_id text, p_name text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.gtr_players := public.gtr_player(p_id); n text := public.gtr_clean_name(p_name);
begin
  if char_length(n) < 2 then raise exception 'nome troppo corto' using errcode = '22023'; end if;
  update public.gtr_players set name = n, updated_at = now() where id = p.id;
  return jsonb_build_object('ok', true, 'name', n);
end $$;
-- controlli: nomi semplici, tempo compatibile con la lunghezza (media massima 330 km/h), un invio ogni 3 secondi
create or replace function public.gtr_submit_time(p_id text, p_track text, p_kind text, p_car text, p_time_ms integer, p_len_m integer, p_mode text default 'solo') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p public.gtr_players := public.gtr_player(p_id); tr text := lower(coalesce(p_track,'')); kd text := coalesce(p_kind,'lap'); md text := coalesce(p_mode,'solo');
  cr text := left(regexp_replace(coalesce(p_car,''), '[^A-Za-z0-9_]', '', 'g'), 24); rk int; best int;
begin
  if tr !~ '^[a-z0-9_]{1,24}$' then raise exception 'pista non valida' using errcode = '22023'; end if;
  if kd not in ('lap','stage') then raise exception 'tipo non valido' using errcode = '22023'; end if;
  if md not in ('solo','online') then md := 'solo'; end if;
  if p_len_m is null or p_len_m < 300 or p_len_m > 30000 then raise exception 'lunghezza non valida' using errcode = '22023'; end if;
  if p_time_ms is null or p_time_ms < (p_len_m * 1000 / 92) or p_time_ms > 1800000 then raise exception 'tempo non valido' using errcode = '22023'; end if;
  if exists (select 1 from public.gtr_times where player_id = p.id and created_at > now() - interval '3 seconds') then
    raise exception 'troppo veloce, riprova' using errcode = '22023'; end if;
  insert into public.gtr_times(player_id, track, kind, mode, car, time_ms) values (p.id, tr, kd, md, cr, p_time_ms);
  update public.gtr_players set updated_at = now() where id = p.id;
  select min(time_ms) into best from public.gtr_times where player_id = p.id and track = tr and kind = kd;
  select count(*) + 1 into rk from (select player_id, min(time_ms) t from public.gtr_times where track = tr and kind = kd and player_id <> p.id group by player_id) b where b.t < best;
  return jsonb_build_object('ok', true, 'rank', rk, 'best', best);
end $$;
create or replace function public.gtr_leaderboard(p_track text, p_kind text default 'lap', p_period text default 'all', p_limit integer default 20, p_id text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare tr text := lower(coalesce(p_track,'')); kd text := coalesce(p_kind,'lap'); since timestamptz; lim int := least(greatest(coalesce(p_limit,20),1),100);
  me bigint; rows jsonb; mine jsonb;
begin
  since := case p_period when 'day' then date_trunc('day', now() at time zone 'Europe/Rome') at time zone 'Europe/Rome'
                         when 'week' then now() - interval '7 days' else '-infinity'::timestamptz end;
  if p_id is not null then select id into me from public.gtr_players where token = p_id; end if;
  with best as (
    select distinct on (t.player_id) t.player_id, t.time_ms, t.car, t.created_at from public.gtr_times t
    where t.track = tr and t.kind = kd and t.created_at >= since order by t.player_id, t.time_ms, t.created_at),
  ranked as (select b.*, rank() over (order by b.time_ms, b.created_at) r from best b)
  select coalesce(jsonb_agg(jsonb_build_object('pos', r.r, 'name', pl.name, 'time_ms', r.time_ms, 'car', r.car, 'me', r.player_id = me) order by r.r), '[]'::jsonb),
         (select jsonb_build_object('pos', r2.r, 'time_ms', r2.time_ms) from ranked r2 where r2.player_id = me)
    into rows, mine
  from (select * from ranked order by r limit lim) r join public.gtr_players pl on pl.id = r.player_id;
  return jsonb_build_object('rows', rows, 'me', mine);
end $$;
revoke all on function public.gtr_player(text) from public, anon, authenticated;
grant execute on function public.gtr_new_player(text), public.gtr_set_name(text,text), public.gtr_submit_time(text,text,text,text,integer,integer,text), public.gtr_leaderboard(text,text,text,integer,text) to anon, authenticated;
