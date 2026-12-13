// Live-Puls über die kostenlose App „Pulsoid“ (App Store) als Brücke.
// Safari auf dem iPhone kann kein Web Bluetooth. Pulsoid verbindet sich per
// Bluetooth mit dem Fitbit Air (Standard-Herzfrequenzdienst) und reicht den
// Puls über Pulsoids Server weiter; diese Seite liest ihn per WebSocket.
// Schnittstelle: https://docs.pulsoid.net (Scope data:heart_rate:read).
// Ehrlich: Der Puls läuft dabei über Pulsoids Server, braucht Internet und
// enthält keine RR-Abstände (also keine HRV aus dem Live-Signal).

const API = 'https://dev.pulsoid.net/api/v1';
const WS = 'wss://dev.pulsoid.net/api/v1/data/real_time';

// Henda ist bei Pulsoid als App eingetragen (öffentliche Client-ID, kein Geheimnis).
// Anmeldung per OAuth „Implicit Grant“: Pulsoid schickt den Token im
// URL-Fragment (#access_token=…) an die eingetragene Weiterleitungsadresse zurück.
// Ein Client-Secret wird dafür nicht gebraucht und steht nirgends im Code.
export const PULSOID_CLIENT_ID = '4bf9ae53-4fc5-411e-97a9-9fafc4c4e5bc';
export const PULSOID_AUTHORIZE = 'https://pulsoid.net/oauth2/authorize';
export const PULSOID_SCOPE = 'data:heart_rate:read';

/** Adresse zur Pulsoid-Anmeldung. redirectUri muss exakt bei Pulsoid eingetragen sein. */
export function authorizeUrl({ redirectUri, state, clientId = PULSOID_CLIENT_ID }) {
  const q = new URLSearchParams({ response_type: 'token', client_id: clientId, redirect_uri: redirectUri, scope: PULSOID_SCOPE, state });
  return `${PULSOID_AUTHORIZE}?${q}`;
}

/** Weiterleitungsadresse der Web-App: Ursprung + Pfad, ohne Fragment und Suche. */
export const redirectFor = (loc) => `${loc.origin}${loc.pathname}`;

/**
 * Antwort von Pulsoid aus Fragment oder Suche lesen.
 * → null (keine Pulsoid-Antwort) | {token, state, expiresIn, scope} | {error, state}
 */
export function parseRedirect(hash = '', search = '') {
  for (const raw of [hash, search]) {
    const text = String(raw || '').replace(/^[#?]/, '');
    if (!/(^|&)(access_token|error)=/.test(text)) continue;
    const q = new URLSearchParams(text);
    const state = q.get('state') || '';
    if (q.get('error')) return { error: q.get('error_description') || q.get('error'), state };
    const token = cleanToken(q.get('access_token') || '');
    if (!token) continue;
    const exp = Number(q.get('expires_in'));
    return { token, state, expiresIn: Number.isFinite(exp) && exp > 0 ? exp : null, scope: q.get('scope') || '' };
  }
  return null;
}

/** Zufälliger Prüfwert gegen untergeschobene Antworten. */
export function newState() {
  const a = new Uint8Array(16);
  crypto.getRandomValues(a);
  return [...a].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Nachricht {measured_at, data:{heart_rate}} → {bpm, t} oder null. */
export function parsePulsoidMessage(raw) {
  try {
    const m = typeof raw === 'string' ? JSON.parse(raw) : raw;
    const bpm = m?.data?.heart_rate;
    const t = m?.measured_at;
    if (typeof bpm !== 'number' || !Number.isFinite(bpm) || bpm < 25 || bpm > 250) return null;
    return { bpm, t: typeof t === 'number' && Number.isFinite(t) ? t : Date.now() };
  } catch {
    return null;
  }
}

/** Token aus eingefügtem Text holen (auch aus einer kopierten URL mit access_token=…). */
export function cleanToken(input) {
  const s = String(input ?? '').trim();
  const fromUrl = s.match(/access_token=([A-Za-z0-9._-]+)/);
  if (fromUrl) return fromUrl[1];
  return s.replace(/^Bearer\s+/i, '').replace(/\s+/g, '');
}

/** true nur, wenn Pulsoid ausdrücklich Berechtigungen nennt und die Puls-Berechtigung fehlt. */
export function lacksHeartRateScope(body) {
  const scopes = body?.scopes;
  if (!Array.isArray(scopes) || scopes.length === 0) return false;
  return !scopes.includes('data:heart_rate:read');
}

export class PulsoidLink extends EventTarget {
  constructor() {
    super();
    this.ws = null;
    this.token = '';
    this.state = 'idle'; // idle | connecting | connected | reconnecting | error
    this.error = '';
    this.wantConnected = false;
    this.retries = 0;
    this.timer = null;
  }

  get name() {
    return 'Pulsoid-Brücke';
  }

  setState(state, error = '') {
    this.state = state;
    this.error = error;
    this.dispatchEvent(new CustomEvent('state', { detail: { state, error } }));
  }

  async connect(token) {
    this.disconnect(true);
    this.token = cleanToken(token);
    if (!this.token) {
      this.setState('error', 'Bitte zuerst den Pulsoid-Token einfügen.');
      return;
    }
    this.wantConnected = true;
    this.retries = 0;
    this.setState('connecting');
    try {
      const res = await fetch(`${API}/token/validate`, { headers: { Authorization: `Bearer ${this.token}` } });
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        this.wantConnected = false;
        this.setState('error', res.status === 401 || res.status === 403
          ? 'Pulsoid lehnt den Token ab. Neuen Token erstellen und einfügen.'
          : `Pulsoid-Fehler ${res.status}${body.error_message ? `: ${body.error_message}` : ''}`);
        return;
      }
      if (lacksHeartRateScope(body)) {
        this.wantConnected = false;
        this.setState('error', 'Dem Token fehlt die Berechtigung „data:heart_rate:read“. Beim Erstellen diesen Haken setzen.');
        return;
      }
    } catch {
      // Prüfung nicht erreichbar (Netz): trotzdem den WebSocket versuchen.
    }
    if (this.wantConnected) this.open();
  }

  open() {
    let ws;
    try {
      ws = new WebSocket(`${WS}?access_token=${encodeURIComponent(this.token)}`);
    } catch (e) {
      this.scheduleRetry(String(e?.message || e));
      return;
    }
    this.ws = ws;
    ws.onopen = () => {
      this.retries = 0;
      this.setState('connected');
    };
    ws.onmessage = (ev) => {
      const m = parsePulsoidMessage(ev.data);
      // Zeit der Ankunft verwenden: die Uhr des Telefons und die von Pulsoid
      // können abweichen; die Latenz liegt typischerweise unter 2 Sekunden.
      if (m) this.dispatchEvent(new CustomEvent('measurement', { detail: { bpm: m.bpm, t: Date.now(), rrMs: [], sensorContact: null, measuredAt: m.t } }));
    };
    ws.onclose = (ev) => {
      if (this.ws !== ws) return;
      this.ws = null;
      if (ev.code === 1008 || ev.code === 4001 || ev.code === 4003) {
        this.wantConnected = false;
        this.setState('error', 'Pulsoid hat die Verbindung abgelehnt (Token ungültig?).');
        return;
      }
      this.scheduleRetry('Verbindung zu Pulsoid unterbrochen');
    };
    ws.onerror = () => {
      // onclose folgt und plant den neuen Versuch.
    };
  }

  scheduleRetry(message) {
    if (!this.wantConnected) {
      this.setState('idle');
      return;
    }
    this.retries += 1;
    this.setState('reconnecting', message);
    // Ohne Obergrenze weiter versuchen (Training, Funkloch), höchstens alle 30 s.
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.wantConnected && this.open(), Math.min(30000, 1000 * 2 ** Math.min(this.retries - 1, 5)));
  }

  disconnect(silent = false) {
    this.wantConnected = false;
    clearTimeout(this.timer);
    const ws = this.ws;
    this.ws = null;
    try {
      ws?.close();
    } catch {
      // egal
    }
    if (!silent) this.setState('idle');
  }
}
