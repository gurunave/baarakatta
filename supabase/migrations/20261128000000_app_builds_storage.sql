-- Published builds of the app. The bucket is public to read: the app's update
-- check and the download page fetch builds.json and the files by URL. Only the
-- publish-build Edge Function (service role) writes to it.
insert into storage.buckets (id, name, public)
values ('builds', 'builds', true)
on conflict (id) do nothing;

-- The Android signing key. An update only installs over the app when it is
-- signed with the same key, so the build creates one key once and keeps it
-- here. Row level security is on with no policies: only the service role,
-- used by the publish-build function, can read it.
create table public.app_signing (
  name text primary key,
  keystore_b64 text not null,
  password text not null,
  alias text not null,
  created_at timestamptz not null default now()
);
alter table public.app_signing enable row level security;
