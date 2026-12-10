// Salvataggio online di GT Racing Motorsport (Cloudflare Pages Function → /api/salva)
// Riceve dal gioco {pw, pack} e scrive il pacchetto nel repository GitHub in gioco/content/salvataggio.json.
// Il commit fa ripubblicare il sito da Cloudflare (~1 minuto): da quel momento ogni PC che apre il gioco trova tutto.
//
// Variabili da impostare in Cloudflare (progetto Pages gt-racing → Settings → Variables and Secrets, tipo "Secret"):
//   GITHUB_TOKEN    token GitHub "fine-grained" con permesso Contents: Read and write solo sul repository gt-racing
//   SALVA_PASSWORD  la password che scrivi nel gioco per poter salvare online
// Facoltative: GITHUB_REPO (predefinito stiledigitale/gt-racing), GITHUB_BRANCH (predefinito main)

const FILE = 'gioco/content/salvataggio.json';
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type',
};
const out = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { 'content-type': 'application/json', ...CORS } });

export const onRequestOptions = () => new Response(null, { status: 204, headers: CORS });

// GET /api/salva: dice se il salvataggio online è configurato (senza rivelare nulla)
export const onRequestGet = ({ env }) =>
  out({ ok: true, configurato: !!(env.GITHUB_TOKEN && env.SALVA_PASSWORD) });

// confronto a tempo costante della password
async function samePw(a, b) {
  const enc = new TextEncoder();
  const [x, y] = await Promise.all([
    crypto.subtle.digest('SHA-256', enc.encode(String(a))),
    crypto.subtle.digest('SHA-256', enc.encode(String(b))),
  ]);
  const u = new Uint8Array(x), v = new Uint8Array(y);
  let d = 0;
  for (let i = 0; i < u.length; i++) d |= u[i] ^ v[i];
  return d === 0;
}

export async function onRequestPost({ request, env }) {
  if (!env.GITHUB_TOKEN || !env.SALVA_PASSWORD)
    return out({ ok: false, error: 'Salvataggio online non configurato su Cloudflare (mancano GITHUB_TOKEN o SALVA_PASSWORD)' }, 500);

  let body;
  try { body = await request.json(); } catch (e) { return out({ ok: false, error: 'Richiesta non valida' }, 400); }
  if (!body || !(await samePw(body.pw || '', env.SALVA_PASSWORD)))
    return out({ ok: false, error: 'Password sbagliata' }, 401);

  const pk = body.pack;
  if (!pk || pk.format !== 'gt-racing-pack' || typeof pk !== 'object')
    return out({ ok: false, error: 'Pacchetto non valido' }, 400);

  const rev = Date.now();
  pk.rev = rev;
  pk.saved = new Date(rev).toISOString();
  const text = JSON.stringify(pk);
  if (text.length > 90 * 1024 * 1024) return out({ ok: false, error: 'Contenuti troppo grandi (oltre 90 MB)' }, 413);

  const repo = env.GITHUB_REPO || 'stiledigitale/gt-racing';
  const branch = env.GITHUB_BRANCH || 'main';
  const api = (path, method = 'GET', data) =>
    fetch('https://api.github.com/repos/' + repo + path, {
      method,
      headers: {
        Authorization: 'Bearer ' + env.GITHUB_TOKEN,
        Accept: 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'gt-racing-salva',
        ...(data ? { 'content-type': 'application/json' } : {}),
      },
      body: data ? JSON.stringify(data) : undefined,
    }).then(async (r) => {
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error('GitHub ' + r.status + ' ' + (j.message || ''));
      return j;
    });

  try {
    // commit con le API "git data": regge anche file grandi (modelli 3D)
    for (let tent = 0; tent < 3; tent++) {
      const ref = await api('/git/ref/heads/' + branch);
      const head = ref.object.sha;
      const cm = await api('/git/commits/' + head);
      const blob = await api('/git/blobs', 'POST', { content: text, encoding: 'utf-8' });
      const tree = await api('/git/trees', 'POST', {
        base_tree: cm.tree.sha,
        tree: [{ path: FILE, mode: '100644', type: 'blob', sha: blob.sha }],
      });
      const nc = await api('/git/commits', 'POST', {
        message: 'Salvataggio online dal gioco: auto, piste e modelli 3D',
        tree: tree.sha,
        parents: [head],
      });
      try {
        await api('/git/refs/heads/' + branch, 'PATCH', { sha: nc.sha, force: false });
        return out({ ok: true, rev, commit: nc.sha.slice(0, 7), size: text.length });
      } catch (e) {
        // qualcun altro ha scritto nel frattempo: riprovo sull'ultima versione
        if (!/GitHub 422/.test(e.message)) throw e;
      }
    }
    return out({ ok: false, error: 'Il repository è cambiato durante il salvataggio, riprova' }, 409);
  } catch (e) {
    const m = String(e.message || e);
    const hint = /GitHub 401/.test(m) ? ' (token GitHub non valido o scaduto)'
      : /GitHub 403|GitHub 404/.test(m) ? ' (il token non ha il permesso di scrivere sul repository gt-racing)' : '';
    return out({ ok: false, error: 'Scrittura nel repository non riuscita: ' + m + hint }, 502);
  }
}
