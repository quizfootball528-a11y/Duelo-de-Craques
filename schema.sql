-- Duelo de Craques: tabelas, regras e tempo real no Supabase.
-- Cole tudo no "SQL Editor" do Supabase e clique em Run (uma única vez).

create table if not exists public.rooms (
  code text primary key,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.picks (
  id uuid primary key default gen_random_uuid(),
  room text not null,
  data jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists picks_room_idx on public.picks (room);

-- Mescla objetos JSON em profundidade (arrays e valores simples são substituídos).
create or replace function public.jsonb_deep_merge(a jsonb, b jsonb)
returns jsonb language plpgsql immutable as $$
declare k text; result jsonb;
begin
  if jsonb_typeof(a) = 'object' and jsonb_typeof(b) = 'object' then
    result := a;
    for k in select jsonb_object_keys(b) loop
      if result ? k then
        result := jsonb_set(result, array[k], public.jsonb_deep_merge(result -> k, b -> k));
      else
        result := result || jsonb_build_object(k, b -> k);
      end if;
    end loop;
    return result;
  end if;
  return b;
end $$;

-- Atualização atômica de uma sala (vários jogadores podem escrever ao mesmo tempo).
create or replace function public.update_room(p_code text, p_patch jsonb)
returns void language plpgsql as $$
begin
  update public.rooms
     set data = public.jsonb_deep_merge(data, p_patch), updated_at = now()
   where code = p_code;
end $$;

-- Segurança: só quem entrou no jogo (login anônimo) lê e escreve.
alter table public.rooms enable row level security;
alter table public.picks enable row level security;
create policy "rooms_authenticated" on public.rooms
  for all to authenticated using (true) with check (true);
create policy "picks_authenticated" on public.picks
  for all to authenticated using (true) with check (true);

-- Tempo real
alter publication supabase_realtime add table public.rooms, public.picks;
