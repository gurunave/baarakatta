-- Game rooms. The whole room (players, options, game state) lives in one row so a
-- single Realtime UPDATE carries everything a client needs.
create table public.rooms (
  code text primary key,
  status text not null default 'lobby',
  host_id text,
  options jsonb not null default '{}'::jsonb,
  players jsonb not null default '[]'::jsonb,
  state jsonb,
  version integer not null default 0,
  updated_at timestamptz not null default now()
);

-- Player reconnect tokens. Never readable from the browser.
create table public.players (
  token text primary key,
  code text not null references public.rooms(code) on delete cascade,
  player_id text not null
);
create index players_code_idx on public.players(code);

alter table public.rooms enable row level security;
alter table public.players enable row level security;

-- Rooms are public: anyone with the code can watch the game (needed for Realtime).
create policy "rooms are readable" on public.rooms
  for select to anon, authenticated using (true);

alter publication supabase_realtime add table public.rooms;
