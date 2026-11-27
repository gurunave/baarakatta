// Publishes builds of the app to the public "builds" storage bucket.
//
// Only the repository's own GitHub Actions workflow may call this. It proves
// who it is with the short-lived OpenID Connect token GitHub issues to each
// workflow run, so no long-lived secret has to be stored in GitHub. The token
// must come from this repository, from its release branch, and not from a
// pull request.
//
// Actions (POST, JSON body, token in the Authorization header):
//   key         -> the Android signing key, or { missing: true }
//   key-init    -> stores a signing key if there is none yet; returns the stored one
//   upload-url  -> a one-time upload URL for builds/<version>/<file>
//   finish      -> lists <version> in builds.json and removes all but the newest few

import { createClient } from 'npm:@supabase/supabase-js@2';
import { createRemoteJWKSet, jwtVerify } from 'npm:jose@5';

const REPOSITORY = 'gurunave/baarakatta';
const RELEASE_REF = 'refs/heads/claude/baarakatta-7x7-mobile-1idpzo';
const AUDIENCE = 'baarakatta-builds';
const BUCKET = 'builds';
const MANIFEST = 'builds.json';
const KEEP = 4;

// What a build may publish: the manifest key and the file name it is stored under.
const FILES: Record<string, string> = {
  'android': 'baarakatta-android.apk',
  'android-arm32': 'baarakatta-android-arm32.apk',
  'windows': 'baarakatta-windows.zip',
  'linux': 'baarakatta-linux.tar.gz',
};

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
const githubKeys = createRemoteJWKSet(new URL('https://token.actions.githubusercontent.com/.well-known/jwks'));

class Refused extends Error {}

async function authorize(req: Request) {
  const token = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '');
  if (!token) throw new Refused('Missing token');
  let claims;
  try {
    ({ payload: claims } = await jwtVerify(token, githubKeys, {
      issuer: 'https://token.actions.githubusercontent.com',
      audience: AUDIENCE,
    }));
  } catch {
    throw new Refused('Invalid token');
  }
  if (claims.repository !== REPOSITORY) throw new Refused('Wrong repository');
  if (claims.ref !== RELEASE_REF) throw new Refused('Wrong branch');
  if (claims.event_name === 'pull_request' || claims.event_name === 'pull_request_target') {
    throw new Refused('Pull requests cannot publish');
  }
}

function cleanVersion(raw: unknown) {
  const v = String(raw ?? '');
  if (!/^\d+\.\d+\.\d+$/.test(v)) throw new Refused('Bad version');
  return v;
}

function compareVersions(a: string, b: string) {
  const x = a.split('.').map(Number), y = b.split('.').map(Number);
  for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] - y[i];
  return 0;
}

const publicUrl = (path: string) => db.storage.from(BUCKET).getPublicUrl(path).data.publicUrl;

async function readManifest() {
  const { data, error } = await db.storage.from(BUCKET).download(MANIFEST);
  if (error || !data) return { latest: null, builds: [] as any[] };
  try {
    return JSON.parse(await data.text());
  } catch {
    return { latest: null, builds: [] as any[] };
  }
}

const actions: Record<string, (body: any) => Promise<unknown>> = {
  async key() {
    const { data, error } = await db.from('app_signing').select('keystore_b64, password, alias').eq('name', 'android').maybeSingle();
    if (error) throw error;
    return data ?? { missing: true };
  },

  async 'key-init'(body) {
    const row = {
      name: 'android',
      keystore_b64: String(body.keystore_b64 || ''),
      password: String(body.password || ''),
      alias: String(body.alias || ''),
    };
    if (row.keystore_b64.length < 1000 || row.password.length < 12 || !row.alias) throw new Refused('Bad key');
    // Two first builds at once must end up with the same key: the first one in wins.
    await db.from('app_signing').upsert(row, { onConflict: 'name', ignoreDuplicates: true });
    return actions.key(body);
  },

  async 'upload-url'(body) {
    const version = cleanVersion(body.version);
    const name = FILES[String(body.file)];
    if (!name) throw new Refused('Unknown file');
    const path = `${version}/${name}`;
    const { data, error } = await db.storage.from(BUCKET).createSignedUploadUrl(path, { upsert: true });
    if (error) throw error;
    return { url: data.signedUrl, path };
  },

  async finish(body) {
    const version = cleanVersion(body.version);
    const { data: listed, error } = await db.storage.from(BUCKET).list(version);
    if (error) throw error;
    const present = new Set((listed ?? []).map((o) => o.name));
    const files: Record<string, string> = {};
    for (const [key, name] of Object.entries(FILES)) {
      if (present.has(name)) files[key] = publicUrl(`${version}/${name}`);
    }
    if (!files.android) throw new Refused('The Android build was not uploaded');

    const manifest = await readManifest();
    const builds = (manifest.builds as any[]).filter((b) => b.version !== version);
    builds.push({ version, date: new Date().toISOString(), files });
    builds.sort((a, b) => compareVersions(b.version, a.version));
    const kept = builds.slice(0, KEEP);
    const dropped = builds.slice(KEEP);
    const next = { latest: kept[0].version, builds: kept };

    const { error: writeError } = await db.storage.from(BUCKET).upload(
      MANIFEST,
      new Blob([JSON.stringify(next, null, 2)], { type: 'application/json' }),
      { upsert: true, contentType: 'application/json', cacheControl: '60' },
    );
    if (writeError) throw writeError;

    // Only the newest few builds are kept; older files are deleted to save space.
    for (const old of dropped) {
      const { data: oldFiles } = await db.storage.from(BUCKET).list(old.version);
      const paths = (oldFiles ?? []).map((o) => `${old.version}/${o.name}`);
      if (paths.length) await db.storage.from(BUCKET).remove(paths);
    }
    return { ...next, removed: dropped.map((b) => b.version) };
  },
};

Deno.serve(async (req: Request) => {
  const headers = { 'Content-Type': 'application/json' };
  if (req.method !== 'POST') return new Response(JSON.stringify({ error: 'POST only' }), { status: 405, headers });
  try {
    await authorize(req);
    let body: any;
    try { body = await req.json(); } catch { body = {}; }
    const action = actions[String(body.action || '')];
    if (!action) throw new Refused('Unknown action');
    return new Response(JSON.stringify(await action(body)), { headers });
  } catch (err) {
    if (err instanceof Refused) return new Response(JSON.stringify({ error: err.message }), { status: 403, headers });
    console.error(err);
    return new Response(JSON.stringify({ error: 'Something went wrong' }), { status: 500, headers });
  }
});
