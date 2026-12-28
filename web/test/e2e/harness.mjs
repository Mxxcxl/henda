// Gemeinsame Hilfen für die Playwright-Prüfungen: statischer Server, gemocktes Google
// (Anmeldung + Drive appDataFolder). Nie gegen echte Google-Konten. Nur synthetische Daten.
import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.webmanifest': 'application/manifest+json', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg' };

export function serve() {
  const server = http.createServer(async (req, res) => {
    const path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname)).replace(/^\/+/, '') || 'index.html';
    try {
      const body = await readFile(join(ROOT, path.endsWith('/') ? `${path}index.html` : path));
      res.writeHead(200, { 'Content-Type': TYPES[extname(path)] || 'application/octet-stream' });
      res.end(body);
    } catch {
      res.writeHead(404);
      res.end('nicht gefunden');
    }
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve({ server, url: `http://127.0.0.1:${server.address().port}/` })));
}

export const GIS_MOCK = `window.google = { accounts: { oauth2: {
  initTokenClient(cfg) { return { requestAccessToken() { setTimeout(() => cfg.callback({ access_token: 'fake-token', expires_in: 3600, scope: cfg.scope }), 30); } }; },
  hasGrantedAllScopes() { return true; }, revoke() {} } } };`;

/** In-Memory-Drive (appDataFolder) für page.route. */
export function fakeDrive() {
  const files = new Map();
  let n = 0;
  const log = [];
  const pub = (f) => ({ id: f.id, name: f.name, modifiedTime: f.modifiedTime, size: String(f.text.length), version: f.version });
  const touch = (f) => {
    f.version = String(Number(f.version || 0) + 1);
    f.modifiedTime = new Date().toISOString();
  };
  async function handle(route) {
    const req = route.request();
    const u = new URL(req.url());
    const method = req.method();
    log.push(`${method} ${u.pathname}`);
    const json = (obj, status = 200) => route.fulfill({ status, contentType: 'application/json', body: typeof obj === 'string' ? obj : JSON.stringify(obj), headers: { 'access-control-allow-origin': '*' } });
    if (method === 'OPTIONS') return route.fulfill({ status: 204, headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': '*' } });
    if (req.headers().authorization !== 'Bearer fake-token') return json({ error: { message: 'Invalid Credentials' } }, 401);
    if (method === 'GET' && u.pathname === '/drive/v3/files') return json({ files: [...files.values()].map(pub) });
    let m = u.pathname.match(/^\/drive\/v3\/files\/([^/]+)$/);
    if (m && method === 'GET') {
      const f = files.get(m[1]);
      if (!f) return json({}, 404);
      return u.searchParams.get('alt') === 'media' ? json(f.text) : json(pub(f));
    }
    if (m && method === 'DELETE') {
      files.delete(m[1]);
      return route.fulfill({ status: 204, body: '', headers: { 'access-control-allow-origin': '*' } });
    }
    if (method === 'POST' && u.pathname === '/upload/drive/v3/files') {
      const body = req.postData();
      const boundary = req.headers()['content-type'].split('boundary=')[1];
      const parts = body.split(`--${boundary}`).slice(1, 3).map((p) => p.split('\r\n\r\n').slice(1).join('\r\n\r\n').replace(/\r\n$/, ''));
      const meta = JSON.parse(parts[0]);
      const f = { id: `f${++n}`, name: meta.name, text: parts[1] };
      touch(f);
      files.set(f.id, f);
      return json(pub(f));
    }
    m = u.pathname.match(/^\/upload\/drive\/v3\/files\/([^/]+)$/);
    if (m && method === 'PATCH') {
      const f = files.get(m[1]);
      f.text = req.postData();
      touch(f);
      return json(pub(f));
    }
    return json({ error: { message: `unerwartet ${method} ${u.pathname}` } }, 400);
  }
  return { files, log, handle };
}

/** Neuer Browser-Kontext mit gemocktem Google; alle anderen fremden Adressen werden blockiert. */
export async function context(browser, drive, opts = {}) {
  const ctx = await browser.newContext({ serviceWorkers: 'block', locale: 'de-DE', timezoneId: 'Europe/Berlin', ...opts });
  // Von der Schutzregel der Seite blockiert? Sichtbar machen, statt still zu scheitern.
  await ctx.addInitScript(() => document.addEventListener('securitypolicyviolation', (e) => console.error(`CSP-Verstoß: ${e.effectiveDirective} ${e.blockedURI}`)));
  ctx.on('console', (m) => { if (m.text().startsWith('CSP-Verstoß')) { console.error(m.text()); process.exitCode = 1; } });
  await ctx.route('https://accounts.google.com/gsi/client', (r) => r.fulfill({ contentType: 'text/javascript', body: GIS_MOCK }));
  await ctx.route('https://www.googleapis.com/**', (r) => drive.handle(r));
  await ctx.route(/^https?:\/\/(?!127\.0\.0\.1)/, (r) => (r.request().url().startsWith('https://www.googleapis.com/') || r.request().url().startsWith('https://accounts.google.com/gsi/client') ? r.fallback() : r.abort()));
  return ctx;
}

export const PHONE = { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true };
export const DESKTOP = { viewport: { width: 1280, height: 900 }, deviceScaleFactor: 1 };
