// Drehbare 3D-Körperfigur (WebGL, ohne fremde Bibliotheken). Zeichnet nur, was die App vorgibt:
// Farben der Organe, Werte je Körperzone, Schichten für den Aufbau. Kennt keine Gesundheitsdaten.
// Die iPhone-App lädt dieselbe Datei in eine WKWebView (App/UI/Body/Figure3DView.swift), darum:
// keine Importe, genau ein Export am Zeilenanfang.

const MODES = { befunde: 0, muskeln: 1, fett: 2, aufbau: 3 };
const SEGMENTS = ['kopf', 'rumpf', 'armL', 'armR', 'beinL', 'beinR'];
const hex = (c) => [1, 3, 5].map((i) => parseInt(c.slice(i, i + 2), 16) / 255);
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const mix = (a, b, t) => a + (b - a) * t;

function bytes(b64) {
  const s = atob(b64);
  const out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
  return out.buffer;
}

/** Weiche Normalen aus Dreiecken. */
function normals(p, idx) {
  const n = new Float32Array(p.length);
  for (let i = 0; i < idx.length; i += 3) {
    const [a, b, c] = [idx[i] * 3, idx[i + 1] * 3, idx[i + 2] * 3];
    const ux = p[b] - p[a], uy = p[b + 1] - p[a + 1], uz = p[b + 2] - p[a + 2];
    const vx = p[c] - p[a], vy = p[c + 1] - p[a + 1], vz = p[c + 2] - p[a + 2];
    const x = uy * vz - uz * vy, y = uz * vx - ux * vz, z = ux * vy - uy * vx;
    for (const k of [a, b, c]) { n[k] += x; n[k + 1] += y; n[k + 2] += z; }
  }
  for (let i = 0; i < n.length; i += 3) {
    const l = Math.hypot(n[i], n[i + 1], n[i + 2]) || 1;
    n[i] /= l; n[i + 1] /= l; n[i + 2] /= l;
  }
  return n;
}

/** Wölbung je Punkt: Täler zwischen Muskeln negativ, Muskelbäuche positiv. */
function relief(p, n, idx) {
  const c = n.length / 3, sum = new Float32Array(p.length), cnt = new Uint16Array(c), out = new Float32Array(c);
  const link = (a, b) => { for (let k = 0; k < 3; k++) sum[a * 3 + k] += p[b * 3 + k]; cnt[a]++; };
  for (let i = 0; i < idx.length; i += 3) { const [a, b, d] = [idx[i], idx[i + 1], idx[i + 2]]; link(a, b); link(b, d); link(d, a); }
  for (let i = 0; i < c; i++) {
    let s = 0, l = 0;
    for (let k = 0; k < 3; k++) { const d = p[i * 3 + k] - sum[i * 3 + k] / (cnt[i] || 1); s += d * n[i * 3 + k]; l += d * d; }
    out[i] = clamp(s * 14, -1, 1);
  }
  // Nachbarn mitteln, damit es weich bleibt.
  for (let r = 0; r < 3; r++) {
    const a = new Float32Array(c), w = new Uint16Array(c);
    for (let i = 0; i < idx.length; i += 3) for (let k = 0; k < 3; k++) { const x = idx[i + k], y = idx[i + (k + 1) % 3]; a[x] += out[y]; w[x]++; }
    for (let i = 0; i < c; i++) out[i] = 0.4 * out[i] + 0.6 * a[i] / (w[i] || 1);
  }
  return out;
}

const BODY_VS = `
attribute vec3 aP, aM, aN, aNm; attribute vec4 aZ; attribute float aH, aRe;
uniform mat4 uVP; uniform mat3 uR; uniform vec3 uEye; uniform float uMorph, uBreath, uChest, uNeck;
varying vec3 vN, vV, vP; varying vec4 vZ; varying float vH, vRe;
void main() {
  vec3 p = mix(aP, aM, uMorph); vec3 n = normalize(mix(aN, aNm, uMorph));
  float c = (p.y - uChest) / 1.5; p += n * uBreath * exp(-c * c) * clamp(1.0 - aZ.x - aZ.y - aZ.z - aZ.w - aH, 0.0, 1.0);
  vec3 w = uR * p; vP = p; vN = uR * n; vV = uEye - w; vZ = aZ;
  // Grenze am Hals als glatte Ebene (die Punkte des Netzes allein ergeben eine Zackenlinie).
  vH = clamp((aP.y + aP.z * 0.3 - uNeck) * 1.6 + 0.5, 0.0, 1.0) * (1.0 - step(1.6, abs(aP.x))); vRe = aRe * uMorph;
  gl_Position = uVP * vec4(w, 1.0);
}`;
const BODY_FS = `
precision highp float;
varying vec3 vN, vV, vP; varying vec4 vZ; varying float vH, vRe;
uniform vec4 uSeg[6]; uniform float uSolid, uLiquid, uTime, uFade; uniform vec3 uTint; uniform vec4 uLevel; uniform vec3 uLay[4]; uniform vec4 uLayOn;
uniform float uId;
void main() {
  vec3 n = normalize(vN), v = normalize(vV);
  float wave = 0.05 * sin(vP.x * 2.4 + uTime * 1.7) + 0.035 * sin(vP.z * 3.1 - uTime * 2.3 + vP.x);
  float y = vP.y + wave;
  if (uId > 0.5) {
    float id = vH > 0.5 ? 1.0 : vZ.x > 0.5 ? 3.0 : vZ.y > 0.5 ? 4.0 : vZ.z > 0.5 ? 5.0 : vZ.w > 0.5 ? 6.0 : 2.0;
    if (uId > 1.5) id = y < uLevel.x ? 1.0 : y < uLevel.y ? 2.0 : y < uLevel.z ? 3.0 : 4.0;
    gl_FragColor = vec4(id / 255.0, 0.0, 0.0, 1.0); return;
  }
  float ndv = abs(dot(n, v)); float f = pow(1.0 - ndv, 2.4);
  vec3 l1 = normalize(vec3(-0.45, 0.65, 0.75)), l2 = normalize(vec3(0.8, 0.1, 0.35));
  float d = max(dot(n, l1), 0.0) * 0.85 + max(dot(n, l2), 0.0) * 0.28;
  float s = pow(max(dot(n, normalize(l1 + v)), 0.0), 42.0);
  float rim = pow(1.0 - ndv, 3.0) * (0.55 + 0.45 * n.y);
  vec3 glass = uTint * (0.30 + 0.85 * f + 0.25 * d) + s * 0.35;
  float ga = 0.05 + 0.80 * f + 0.07 * d + s * 0.25;
  vec4 z = smoothstep(0.485, 0.515, vZ); float h = smoothstep(0.485, 0.515, vH);
  vec3 vC = mix(uSeg[1].rgb, uSeg[2].rgb, z.x); vC = mix(vC, uSeg[3].rgb, z.y); vC = mix(vC, uSeg[4].rgb, z.z); vC = mix(vC, uSeg[5].rgb, z.w); vC = mix(vC, uSeg[0].rgb, h);
  float m = max(max(max(vZ.x, vZ.y), max(vZ.z, vZ.w)), vH), seam = exp(-pow((m - 0.5) * 34.0, 2.0));
  vec3 solid = vC * (0.16 + 0.98 * d) + rim * 0.55 * mix(vec3(1.0), vC, 0.35) + s * 0.22;
  solid *= 1.0 - 0.72 * seam;
  solid *= clamp(1.0 + vRe * (vRe < 0.0 ? 3.4 : 1.3), 0.25, 1.35);
  float e = 1e5; vec3 lay = uLay[3]; float on = uLayOn.w;
  if (y < uLevel.x) { lay = uLay[0]; on = uLayOn.x; } else if (y < uLevel.y) { lay = uLay[1]; on = uLayOn.y; } else if (y < uLevel.z) { lay = uLay[2]; on = uLayOn.z; }
  e = min(abs(y - uLevel.x), min(abs(y - uLevel.y), abs(y - uLevel.z)));
  vec3 liq = lay * (0.24 + 0.80 * d) + rim * 0.6 + s * 0.4 + lay * 0.25 * f;
  liq = mix(liq * 0.35, liq, on);
  liq += exp(-e * e * 900.0) * 0.55;
  vec3 full = mix(solid, liq, uLiquid);
  float fa = mix(1.0, 0.96, uLiquid);
  vec3 col = mix(glass, full, uSolid); float a = clamp(mix(ga, fa, uSolid), 0.0, 1.0) * uFade;
  gl_FragColor = vec4(col * a, a);
}`;
const ORG_VS = `
attribute vec3 aP, aN; attribute float aS;
uniform mat4 uVP; uniform mat3 uR; uniform vec3 uEye, uHeart, uGene; uniform float uBeat, uSpin; uniform vec4 uCol[12];
varying vec3 vN, vV; varying vec4 vC; varying float vS;
void main() {
  vec3 p = aP, n = aN, w; int i = int(aS + 0.5);
  if (i == 3) p = uHeart + (p - uHeart) * (1.0 + 0.055 * uBeat);
  if (i == 11) { float c = cos(uSpin), s = sin(uSpin); mat3 r = mat3(c, 0.0, -s, 0.0, 1.0, 0.0, s, 0.0, c); w = uGene + r * p; vN = r * n; }
  else { w = uR * p; vN = uR * n; }
  vC = uCol[i]; vV = uEye - w; vS = aS; gl_Position = uVP * vec4(w, 1.0);
}`;
const ORG_FS = `
precision highp float;
varying vec3 vN, vV; varying vec4 vC; varying float vS; uniform float uPass, uId;
void main() {
  if (uId > 0.5) { if (vC.a < 0.03) discard; gl_FragColor = vec4((vS + 1.0) / 255.0, 0.0, 0.0, 1.0); return; }
  if (vC.a < 0.02 || (uPass < 0.5 ? vC.a < 0.97 : vC.a >= 0.97)) discard;
  vec3 n = normalize(vN), v = normalize(vV); if (dot(n, v) < 0.0) n = -n;
  float ndv = max(dot(n, v), 0.0), f = pow(1.0 - ndv, 2.2);
  float d = max(dot(n, normalize(vec3(-0.45, 0.65, 0.75))), 0.0) * 0.8 + max(dot(n, normalize(vec3(0.8, 0.0, 0.4))), 0.0) * 0.25;
  float s = pow(max(dot(n, normalize(normalize(vec3(-0.45, 0.65, 0.75)) + v)), 0.0), 30.0);
  vec3 c = vC.rgb * (0.30 + 0.80 * d) + vC.rgb * f * 0.5 + f * 0.12 + s * 0.3;
  gl_FragColor = vec4(c * vC.a, vC.a);
}`;
const SPR_VS = `
attribute vec2 aQ; uniform mat4 uVP; uniform vec3 uC, uRight, uUp; uniform float uSize; varying vec2 vQ;
void main() { vQ = aQ; gl_Position = uVP * vec4(uC + (uRight * aQ.x + uUp * aQ.y) * uSize, 1.0); }`;
const SPR_FS = `
precision highp float; varying vec2 vQ; uniform vec4 uColor; uniform float uKind;
void main() {
  float r = length(vQ); float a;
  if (uKind < 0.5) a = exp(-r * r * 4.5) * smoothstep(1.0, 0.75, r);
  else { float g = exp(-pow((r - 0.86) * 40.0, 2.0)) + 0.5 * exp(-pow((r - 0.62) * 60.0, 2.0)) + 0.28 * exp(-pow((r - 0.38) * 70.0, 2.0)); a = g * 0.6 + 0.35 * exp(-r * r * 6.0); }
  a *= uColor.a; gl_FragColor = vec4(uColor.rgb * a, a * (uKind < 0.5 ? 0.0 : 0.6));
}`;

/**
 * host: leeres, positioniertes Element mit fester Größe (position nicht static). scroll: senkrechtes Wischen bleibt beim Scrollen der Seite. onPick(id|null) meldet, was angetippt wurde:
 * onZoom(true|false) meldet, ob vergrößert ist (dann gehört das senkrechte Wischen der Figur).
 * In „befunde“ eine Region, in „muskeln“/„fett“ eine Körperzone, in „aufbau“ die Nummer der Schicht (0–3).
 */
export function createFigure(host, BODY, { onPick = () => {}, onTurn = () => {}, onZoom = () => {}, calm = false, scroll = false } = {}) {
  const canvas = document.createElement('canvas');
  canvas.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;display:block;cursor:grab;touch-action:' + (scroll ? 'pan-y' : 'none');
  const over = document.createElement('div');
  over.style.cssText = 'position:absolute;inset:0;pointer-events:none;overflow:hidden';
  host.append(canvas, over);
  const gl = canvas.getContext('webgl', { alpha: true, antialias: true, premultipliedAlpha: true, powerPreference: 'low-power' });
  if (!gl) { canvas.remove(); over.remove(); return null; }

  const program = (vs, fs) => {
    const p = gl.createProgram();
    for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
      const s = gl.createShader(type);
      gl.shaderSource(s, src);
      gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s));
      gl.attachShader(p, s);
    }
    gl.linkProgram(p);
    const u = {}, a = {};
    for (let i = 0; i < (gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS) || 0); i++) { const n = gl.getActiveUniform(p, i).name.replace('[0]', ''); u[n] = gl.getUniformLocation(p, n); }
    for (let i = 0; i < (gl.getProgramParameter(p, gl.ACTIVE_ATTRIBUTES) || 0); i++) { const n = gl.getActiveAttrib(p, i).name; a[n] = gl.getAttribLocation(p, n); }
    return { p, u, a };
  };
  const buffer = (data, target = gl.ARRAY_BUFFER) => { const b = gl.createBuffer(); gl.bindBuffer(target, b); gl.bufferData(target, data, gl.STATIC_DRAW); return b; };
  const floats = (b64) => { const q = new Int16Array(bytes(b64)); const f = new Float32Array(q.length); for (let i = 0; i < q.length; i++) f[i] = q[i] * BODY.scale; return f; };

  let pBody, pOrg, pSpr, bIndex, bZone, bHead, bQuad, nIndex, fbo, fboTex, fboDepth, meshes, index;
  const FBO = 256;
  function init() {
    pBody = program(BODY_VS, BODY_FS); pOrg = program(ORG_VS, ORG_FS); pSpr = program(SPR_VS, SPR_FS);
    index = new Uint16Array(bytes(BODY.index)); nIndex = index.length;
    bIndex = buffer(index, gl.ELEMENT_ARRAY_BUFFER);
    const z = new Uint8Array(bytes(BODY.zone)), n = z.length / 5, za = new Float32Array(n * 4), ha = new Float32Array(n);
    for (let i = 0; i < n; i++) { for (let k = 0; k < 4; k++) za[i * 4 + k] = z[i * 5 + k] / 255; ha[i] = z[i * 5 + 4] / 255; }
    bZone = buffer(za); bHead = buffer(ha);
    bQuad = buffer(new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]));
    meshes = {};
    fbo = gl.createFramebuffer(); fboTex = gl.createTexture(); fboDepth = gl.createRenderbuffer();
    gl.bindTexture(gl.TEXTURE_2D, fboTex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, FBO, FBO, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.bindRenderbuffer(gl.RENDERBUFFER, fboDepth); gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT16, FBO, FBO);
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, fboTex, 0);
    gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, fboDepth);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }
  function mesh(sex) {
    if (meshes[sex]) return meshes[sex];
    const d = BODY.sex[sex], P = floats(d.pos), M = floats(d.muscle), O = floats(d.organPos), oi = new Uint16Array(bytes(d.organIndex));
    const nm = normals(M, index);
    meshes[sex] = {
      d, P: buffer(P), M: buffer(M), N: buffer(normals(P, index)), Nm: buffer(nm), Re: buffer(relief(M, nm, index)),
      oP: buffer(O), oN: buffer(normals(O, oi)), oS: buffer(new Float32Array(new Uint8Array(bytes(d.organId)))), oI: buffer(oi, gl.ELEMENT_ARRAY_BUFFER), on: oi.length,
    };
    return meshes[sex];
  }
  init();

  // ---------- Zustand ----------
  const want = { sex: 'male', mode: 'befunde', organs: {}, selected: null, links: [], segments: {}, layers: [], tags: [], pulse: 62 };
  const now = { solid: 0, liquid: 0, morph: 0, org: BODY.organs.map(() => [0.5, 0.5, 0.55, 0]), seg: SEGMENTS.map(() => [0.5, 0.5, 0.55, 1]), levels: [0, 0, 0], lay: [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], layOn: [1, 1, 1, 1], links: 0, tint: [0.62, 0.72, 0.88] };
  const cam = { yaw: -0.35, pitch: 0.04, zoom: 1, x: 0, y: null, vyaw: 0, tyaw: -0.35, tpitch: 0.04, tzoom: 1, tx: 0, ty: null, auto: !calm };
  let W = 1, H = 1, dpr = 1, raf = 0, last = 0, dead = false, visible = true, touched = false, t0 = null;

  const box = () => mesh(want.sex).d.box;
  const infoOf = (id) => mesh(want.sex).d.info[id];
  const midY = () => { const b = box(); return (b[1] + b[4]) / 2; };
  /** Punkt einer Region im Körper (vor der Drehung). */
  function anchor(id) {
    const m = mesh(want.sex).d.marks, i = infoOf(id);
    if (id === 'muskeln') return [m['l-upper-leg'][0] * 0.55 + m['l-knee'][0] * 0.45, m['l-upper-leg'][1] * 0.55 + m['l-knee'][1] * 0.45, 0.45];
    if (id === 'knochen') return [-m['l-knee'][0], m['l-knee'][1], m['l-knee'][2] + 0.2];
    if (id === 'blut') return [-m['l-elbow'][0], m['l-elbow'][1] + 0.1, m['l-elbow'][2]];
    if (id === 'hormone') return [0, m['l-upper-leg'][1] - 0.1, 0.6];
    if (id === 'nieren') return [i[0] - 0.7, m['l-upper-leg'][1] * 0.63 + m['l-shoulder'][1] * 0.37, i[2] - 0.2];
    if (id === 'magen') return [0.35, i[1] + 0.2, i[2] + 0.3];
    if (id === 'lunge') return [-0.8, i[1] + 0.2, i[2] + 0.4];
    return i.slice(0, 3);
  }
  const SEG_ANCHOR = {
    kopf: (m) => [0, m.head[1] + 0.3, 0.6], rumpf: (m) => [0, m['l-upper-leg'][1] * 0.45 + m['l-shoulder'][1] * 0.55, 0.9],
    armL: (m) => m['l-elbow'], armR: (m) => [-m['l-elbow'][0], m['l-elbow'][1], m['l-elbow'][2]],
    beinL: (m) => [m['l-knee'][0], m['l-knee'][1] + 1.4, 0.3], beinR: (m) => [-m['l-knee'][0], m['l-knee'][1] + 1.4, 0.3],
  };
  // Blickwinkel und Nähe, wenn eine Region gewählt ist.
  const VIEW = { kopf: [-0.7, 1.9], hals: [-0.25, 2.3], lunge: [-0.3, 1.75], herz: [0.3, 2.0], leber: [-0.5, 1.9], magen: [0.05, 1.8], stoffwechsel: [0.1, 2.0], nieren: [Math.PI - 0.25, 1.85], hormone: [-0.2, 1.8], blut: [-0.45, 1.25], knochen: [-0.4, 1.3], muskeln: [0.45, 1.3], gene: [-0.3, 1.7] };

  const genePos = () => { const b = box(); return [-Math.min(3.1, 0.40 * viewHeight() * (W / H)), b[4] - 1.9, 0]; };
  const viewHeight = () => (box()[4] - box()[1]) * 1.12;

  function focus() {
    const sel = want.mode === 'befunde' ? want.selected : null;
    if (sel && VIEW[sel]) {
      const [yaw, zoom] = VIEW[sel];
      turnTo(yaw); cam.tzoom = zoom; cam.tpitch = 0.06;
      const a = sel === 'gene' ? genePos() : rotY(anchor(sel), yaw);
      cam.tx = sel === 'gene' ? a[0] : a[0] * 0.8; cam.ty = a[1];
    } else { cam.tzoom = 1; cam.tx = 0; cam.ty = null; }
  }
  const rotY = (p, a) => [p[0] * Math.cos(a) + p[2] * Math.sin(a), p[1], -p[0] * Math.sin(a) + p[2] * Math.cos(a)];
  function turnTo(yaw) {
    cam.auto = false; cam.vyaw = 0;
    const two = Math.PI * 2;
    cam.tyaw = cam.yaw + ((((yaw - cam.yaw) % two) + two + Math.PI) % two) - Math.PI;
  }

  // ---------- Matrizen ----------
  function matrices() {
    const fov = 0.42, vh = viewHeight() / cam.zoom, dist = vh / 2 / Math.tan(fov / 2);
    const need = box()[3] * 2.3 / (W / H);                       // schmale Fläche: Breite zählt
    const D = Math.max(dist, (cam.zoom <= 1.001 ? need : need / cam.zoom) / 2 / Math.tan(fov / 2));
    const cy = cam.y ?? midY(), tx = cam.x;
    const cp = Math.cos(cam.pitch), sp = Math.sin(cam.pitch);
    const eye = [tx, cy + D * sp, D * cp];
    const f = 1 / Math.tan(fov / 2), n = D * 0.2, F = D * 3;
    // Blick auf (tx, cy, 0), oben = y
    const z = [0, sp, cp], x = [1, 0, 0], y = [0, cp, -sp];
    const dot = (a) => -(a[0] * eye[0] + a[1] * eye[1] + a[2] * eye[2]);
    const V = [x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, dot(x), dot(y), dot(z), 1];
    const P = [f / (W / H), 0, 0, 0, 0, f, 0, 0, 0, 0, (F + n) / (n - F), -1, 0, 0, (2 * F * n) / (n - F), 0];
    const VP = new Float32Array(16);
    for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) { let s = 0; for (let k = 0; k < 4; k++) s += P[k * 4 + r] * V[c * 4 + k]; VP[c * 4 + r] = s; }
    const c = Math.cos(cam.yaw), s = Math.sin(cam.yaw);
    return { VP, R: new Float32Array([c, 0, -s, 0, 1, 0, s, 0, c]), eye, right: x, up: y };
  }
  function toScreen(m, w) {
    const v = m.VP, q = [0, 1, 3].map((r) => v[r] * w[0] + v[4 + r] * w[1] + v[8 + r] * w[2] + v[12 + r]);
    return [(q[0] / q[2] * 0.5 + 0.5) * W, (0.5 - q[1] / q[2] * 0.5) * H];
  }

  // ---------- Zeichnen ----------
  const bind = (loc, buf, size) => { if (loc === undefined || loc < 0) return; gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, size, gl.FLOAT, false, 0, 0); };
  function drawBody(M, m, t, id = 0) {
    const { p, u, a } = pBody; gl.useProgram(p);
    bind(a.aP, m.P, 3); bind(a.aM, m.M, 3); bind(a.aN, m.N, 3); bind(a.aNm, m.Nm, 3); bind(a.aZ, bZone, 4); bind(a.aH, bHead, 1); bind(a.aRe, m.Re, 1);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, bIndex);
    gl.uniformMatrix4fv(u.uVP, false, M.VP); gl.uniformMatrix3fv(u.uR, false, M.R); gl.uniform3fv(u.uEye, M.eye);
    gl.uniform1f(u.uMorph, now.morph); gl.uniform1f(u.uBreath, calm ? 0 : 0.05 * (0.5 + 0.5 * Math.sin(t * 1.5))); gl.uniform1f(u.uChest, m.d.marks['l-shoulder'][1] - 1.1); gl.uniform1f(u.uNeck, m.d.marks.neck[1] + 0.22);
    gl.uniform4fv(u.uSeg, now.seg.flat()); gl.uniform1f(u.uSolid, now.solid); gl.uniform1f(u.uLiquid, now.liquid); gl.uniform1f(u.uTime, calm ? 0 : t); gl.uniform1f(u.uFade, 1);
    gl.uniform3fv(u.uTint, now.tint); gl.uniform4f(u.uLevel, now.levels[0], now.levels[1], now.levels[2], 99); gl.uniform3fv(u.uLay, now.lay.flat()); gl.uniform4fv(u.uLayOn, now.layOn); gl.uniform1f(u.uId, id);
    gl.drawElements(gl.TRIANGLES, nIndex, gl.UNSIGNED_SHORT, 0);
  }
  function drawOrgans(M, m, t, pass, id = 0) {
    const { p, u, a } = pOrg; gl.useProgram(p);
    bind(a.aP, m.oP, 3); bind(a.aN, m.oN, 3); bind(a.aS, m.oS, 1);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, m.oI);
    gl.uniformMatrix4fv(u.uVP, false, M.VP); gl.uniformMatrix3fv(u.uR, false, M.R); gl.uniform3fv(u.uEye, M.eye);
    const ph = (t * want.pulse / 60) % 1, beat = calm ? 0 : Math.exp(-((ph - 0.12) ** 2) / 0.004) + 0.6 * Math.exp(-((ph - 0.36) ** 2) / 0.006);
    gl.uniform3fv(u.uHeart, m.d.info.herz.slice(0, 3)); gl.uniform3fv(u.uGene, genePos()); gl.uniform1f(u.uBeat, beat); gl.uniform1f(u.uSpin, calm ? 0.6 : t * 0.7);
    gl.uniform4fv(u.uCol, now.org.flat()); gl.uniform1f(u.uPass, pass); gl.uniform1f(u.uId, id);
    gl.drawElements(gl.TRIANGLES, m.on, gl.UNSIGNED_SHORT, 0);
  }
  function sprite(M, c, size, color, kind = 0, right = M.right, up = M.up) {
    const { u } = pSpr;
    gl.uniform3fv(u.uC, c); gl.uniform1f(u.uSize, size); gl.uniform4fv(u.uColor, color); gl.uniform1f(u.uKind, kind); gl.uniform3fv(u.uRight, right); gl.uniform3fv(u.uUp, up);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  }
  const worldOf = (id) => (id === 'gene' ? genePos() : rotY(anchor(id), cam.yaw));

  function step(dt) {
    const k = calm ? 1 : 1 - Math.exp(-dt * 6), mode = want.mode, sel = want.selected;
    const go = (o, key, to, kk = k) => { o[key] = mix(o[key], to, kk); };
    go(now, 'solid', mode === 'befunde' ? 0 : 1); go(now, 'liquid', mode === 'aufbau' ? 1 : 0); go(now, 'morph', mode === 'muskeln' ? 1 : 0); go(now, 'links', mode === 'befunde' && sel ? 1 : 0);
    const tint = mode === 'befunde' && sel === 'muskeln' ? hex(want.organs.muskeln?.color || '#9eb8e0').map((x) => x * 1.25) : [0.62, 0.72, 0.88];
    for (let j = 0; j < 3; j++) go(now.tint, j, tint[j]);
    const near = new Set(sel ? [sel, ...want.links] : []);
    BODY.organs.forEach((id, i) => {
      const o = want.organs[id] || {}, c = hex(o.color || '#8a93a6');
      const quiet = id === 'knochen' || id === 'blut';
      let al = mode !== 'befunde' ? 0 : !sel ? (o.on === false ? 0.28 : quiet ? 0.34 : 1) : near.has(id) ? 1 : quiet ? 0.10 : 0.14;
      if (mode === 'befunde' && sel === 'muskeln' && id === 'knochen') al = 0.3;
      if (al === 1 && now.org[i][3] > 0.955) now.org[i][3] = 1;
      for (let j = 0; j < 3; j++) go(now.org[i], j, c[j]);
      go(now.org[i], 3, al);
    });
    SEGMENTS.forEach((id, i) => {
      const s = want.segments[id], c = hex(s?.color || '#3b3d45');
      const f = sel && mode !== 'befunde' && mode !== 'aufbau' ? (sel === id ? 1.18 : 0.42) : 1;
      for (let j = 0; j < 3; j++) go(now.seg[i], j, c[j] * f);
      go(now.seg[i], 3, 1);
    });
    const L = want.layers, table = mesh(want.sex).d.levels;
    let sum = 0;
    for (let i = 0; i < 4; i++) {
      const c = hex(L[i]?.color || '#5b5e68');
      for (let j = 0; j < 3; j++) go(now.lay[i], j, c[j]);
      go(now.layOn, i, mode === 'aufbau' && sel !== null && sel !== undefined && sel !== i ? 0 : 1);
      if (i < 3) {
        sum += L[i]?.share || 0;
        const x = clamp(sum, 0, 1) * (table.length - 1), a = Math.floor(x), y = mix(table[a], table[Math.min(a + 1, table.length - 1)], x - a);
        go(now.levels, i, mode === 'aufbau' ? y : table[0] - 0.3, calm ? 1 : 1 - Math.exp(-dt * 2.6));
      }
    }
    // Kamera
    if (!drag) {
      // Einmal leicht schräg hindrehen und dann ruhig stehen. Dauerndes Pendeln stört beim Scrollen.
      if (cam.auto && !touched) cam.tyaw = -0.2;
      if (Math.abs(cam.vyaw) > 0.02) { cam.tyaw += cam.vyaw * dt; cam.yaw += cam.vyaw * dt; cam.vyaw *= Math.exp(-dt * 3); }
    }
    const kc = calm ? 1 : 1 - Math.exp(-dt * (drag ? 22 : 4.5));
    go(cam, 'yaw', cam.tyaw, kc); go(cam, 'pitch', cam.tpitch, kc); go(cam, 'zoom', cam.tzoom, kc); go(cam, 'x', cam.tx, kc);
    cam.y = mix(cam.y ?? midY(), cam.ty ?? midY(), kc);
  }

  function frame(ts) {
    raf = 0;
    if (dead || !visible || gl.isContextLost()) return;
    t0 ??= ts;
    const dt = Math.min(0.05, last ? (ts - last) / 1000 : 0.016);
    last = ts;
    draw(ts / 1000, dt);
    raf = requestAnimationFrame(frame);
  }
  function draw(t, dt) {
    resize();
    step(dt);
    const M = matrices(), m = mesh(want.sex);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    const sprites = () => { gl.useProgram(pSpr.p); bind(pSpr.a.aQ, bQuad, 2); gl.uniformMatrix4fv(pSpr.u.uVP, false, M.VP); };
    gl.depthMask(false); sprites();
    sprite(M, [0, box()[1] - 0.02, 0.2], 4.2, [0.55, 0.65, 0.85, 0.42], 1, [1, 0, 0], [0, 0, -1]);
    gl.depthMask(true);
    if (now.solid < 0.98) {
      gl.disable(gl.BLEND); drawOrgans(M, m, t, 0);
      gl.enable(gl.BLEND); drawOrgans(M, m, t, 1);
      // Leuchten hinter dringenden Punkten, wandernde Punkte zu verbundenen Regionen
      gl.disable(gl.DEPTH_TEST); gl.depthMask(false); sprites();
      const fade = 1 - now.solid;
      for (const id of [...BODY.organs, 'muskeln']) {
        const o = want.organs[id]; if (!o?.glow) continue;
        const act = !want.selected || want.selected === id, pul = calm ? 0.8 : 0.65 + 0.35 * Math.sin(t * 2.6);
        const c = [...hex(o.color), (act ? 0.55 : 0.10) * pul * fade * o.glow];
        if (id === 'muskeln') { const a = anchor(id); for (const s of [1, -1]) sprite(M, rotY([a[0] * s, a[1], a[2]], cam.yaw), 1.1, [c[0], c[1], c[2], c[3] * 0.7]); } else sprite(M, worldOf(id), id === want.selected ? 1.9 : 1.25, c);
      }
      if (want.selected && want.mode === 'befunde') for (const id of want.links) {
        const a = worldOf(want.selected), b = worldOf(id), n = 16, bulge = 1.2 + 0.15 * Math.hypot(a[0] - b[0], a[1] - b[1]);
        for (let i = 0; i < n; i++) {
          const s = ((i / n) + (calm ? 0 : t * 0.16)) % 1, e = Math.sin(s * Math.PI);
          sprite(M, [mix(a[0], b[0], s) + e * 0.25, mix(a[1], b[1], s), mix(a[2], b[2], s) + e * bulge], 0.12, [1, 1, 1, 0.9 * now.links * Math.min(1, e * 2.2)]);
        }
      }
      gl.enable(gl.DEPTH_TEST); gl.depthMask(true);
      gl.clear(gl.DEPTH_BUFFER_BIT);
    }
    // Körper: erst nur Tiefe, dann vorderste Fläche
    gl.enable(gl.CULL_FACE); gl.cullFace(gl.BACK);
    gl.colorMask(false, false, false, false); drawBody(M, m, t); gl.colorMask(true, true, true, true); drawBody(M, m, t);
    gl.disable(gl.CULL_FACE);
    labels(M, dt);
  }
  function resize() {
    const w = host.clientWidth || 1, h = host.clientHeight || 1, r = Math.min(3, window.devicePixelRatio || 1) >= 2 ? 2 : 1.5;
    if (w === W && h === H && r === dpr && canvas.width === Math.round(w * r)) return;
    W = w; H = h; dpr = r; canvas.width = Math.round(w * r); canvas.height = Math.round(h * r);
  }

  // ---------- Beschriftung ----------
  const tagEls = new Map();
  function labels(M, dt) {
    const m = mesh(want.sex).d.marks, seen = new Set();
    for (const tag of want.tags) {
      seen.add(tag.id);
      let e = tagEls.get(tag.id);
      if (!e) {
        const el = document.createElement('div'), ln = document.createElement('i'), dot = document.createElement('i');
        el.className = 'k3-tag'; ln.className = 'k3-line'; dot.className = 'k3-dot';
        over.append(ln, dot, el);
        tagEls.set(tag.id, e = { el, ln, dot, y: null, x: null });
      }
      if (e.html !== tag.text + tag.sub) { e.html = tag.text + tag.sub; e.el.textContent = ''; const b = document.createElement('b'); b.textContent = tag.text; e.el.append(b); if (tag.sub) { const s = document.createElement('span'); s.textContent = tag.sub; e.el.append(s); } }
      const local = SEG_ANCHOR[tag.id] ? SEG_ANCHOR[tag.id](m) : null;
      const w = local ? rotY(local, cam.yaw) : worldOf(tag.id), [x, y] = toScreen(M, w);
      const right = tag.id === 'rumpf' || tag.id === 'kopf' ? !tag.left : x >= toScreen(M, [0, w[1], 0])[0];
      const lx = right ? W - 12 : 12, ly = clamp(y + (tag.dy ?? (tag.id === 'rumpf' ? -H * 0.15 : 0)), 26, H - 30);
      const k = e.y === null || calm ? 1 : 1 - Math.exp(-dt * 9);
      e.x = mix(e.x ?? lx, lx, k); e.y = mix(e.y ?? ly, ly, k);
      const w2 = e.el.offsetWidth, sx = right ? e.x - w2 : e.x;
      e.el.style.transform = `translate(${sx.toFixed(1)}px,${e.y.toFixed(1)}px) translateY(-50%)`;
      e.el.style.textAlign = right ? 'right' : 'left';
      // Lange Namen (Befunde) brechen um, damit sie nicht über der Figur liegen.
      e.el.style.maxWidth = want.mode === 'befunde' ? `${Math.max(84, W * 0.27).toFixed(0)}px` : ''; e.el.style.whiteSpace = want.mode === 'befunde' ? 'normal' : '';
      e.el.style.setProperty('--c', tag.color || '#fff');
      const ax = right ? sx - 6 : sx + w2 + 6, dx = x - ax, dy = y - e.y;
      e.ln.style.width = `${Math.hypot(dx, dy).toFixed(1)}px`;
      e.ln.style.transform = `translate(${ax.toFixed(1)}px,${e.y.toFixed(1)}px) rotate(${Math.atan2(dy, dx).toFixed(4)}rad)`;
      e.dot.style.transform = `translate(${(x - 3).toFixed(1)}px,${(y - 3).toFixed(1)}px)`;
      const o = want.mode !== 'befunde' && want.selected && want.selected !== tag.id ? 0.35 : 1;
      e.el.style.opacity = o; e.ln.style.opacity = o * 0.7; e.dot.style.opacity = o;
    }
    for (const [id, e] of tagEls) if (!seen.has(id)) { e.el.remove(); e.ln.remove(); e.dot.remove(); tagEls.delete(id); }
  }

  // ---------- Antippen ----------
  function pick(px, py) {
    const M = matrices(), m = mesh(want.sex), t = performance.now() / 1000;
    const read = (fn) => {
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo); gl.viewport(0, 0, FBO, FBO); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      gl.disable(gl.BLEND); gl.enable(gl.DEPTH_TEST); fn();
      const x = Math.round(px / W * FBO), y = Math.round((1 - py / H) * FBO), rx = Math.max(1, Math.round(18 / W * FBO)), ry = Math.max(1, Math.round(18 / H * FBO));
      const x0 = clamp(x - rx, 0, FBO - 1), y0 = clamp(y - ry, 0, FBO - 1), w = Math.min(FBO - x0, rx * 2 + 1), h = Math.min(FBO - y0, ry * 2 + 1);
      const buf = new Uint8Array(w * h * 4); gl.readPixels(x0, y0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, buf);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      const best = new Map();
      for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) { const id = buf[(j * w + i) * 4]; if (id) { const d = Math.hypot((x0 + i - x) * W / FBO, (y0 + j - y) * H / FBO); if (d < (best.get(id) ?? 1e9)) best.set(id, d); } }
      return best;
    };
    const nearest = (best, cost = () => 0) => [...best].map(([id, d]) => [id, d + cost(id)]).sort((a, b) => a[1] - b[1])[0]?.[0];
    if (want.mode === 'befunde') {
      const organs = read(() => drawOrgans(M, m, t, 0, 1));
      const quiet = (id) => (['knochen', 'blut'].includes(BODY.organs[id - 1]) ? 14 : 0);
      const id = nearest(organs, quiet);
      if (id && !(quiet(id) && organs.get(id) > 7)) return BODY.organs[id - 1];
      return read(() => drawBody(M, m, t, 1)).size ? 'muskeln' : null;
    }
    const id = nearest(read(() => drawBody(M, m, t, want.mode === 'aufbau' ? 2 : 1)));
    if (!id) return null;
    return want.mode === 'aufbau' ? id - 1 : SEGMENTS[id - 1];
  }

  let drag = null, wasZoomed = false;
  const pts = new Map();
  const pos = (e) => { const r = canvas.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
  const zoomed = () => cam.tzoom > 1.08;
  /** Weltmaß je Bildpunkt bei einer Vergrößerung. */
  const seen = (z) => Math.max(viewHeight(), box()[3] * 2.3 / (W / H)) / z;
  const perPx = (z) => seen(z) / H;
  const keepIn = (y) => { const b = box(), half = seen(cam.tzoom) / 2, lo = b[1] - 0.3 + half * 0.8, hi = b[4] + 0.3 - half * 0.8; return lo > hi ? midY() : clamp(y, lo, hi); };
  function zoomTo(z, py = H / 2, from = null) {
    const old = from ?? { y: (cam.ty ?? midY()) + (H / 2 - py) * perPx(cam.tzoom) };
    cam.tzoom = clamp(z, 0.9, 3.4);
    cam.ty = zoomed() ? keepIn(old.y - (H / 2 - py) * perPx(cam.tzoom)) : null;
    if (!zoomed()) cam.tx = 0;
    tellZoom();
  }
  function tellZoom() {
    const z = zoomed();
    if (z === wasZoomed) return;
    wasZoomed = z;
    onZoom(z);
  }
  const middle = () => { const l = [...pts.values()]; return [(l[0][0] + l[1][0]) / 2, (l[0][1] + l[1][1]) / 2, Math.max(20, Math.hypot(l[0][0] - l[1][0], l[0][1] - l[1][1]))]; };
  const begin = (p, moved = 0) => { const n = performance.now(); drag = { x: p[0], y: p[1], sx: p[0], sy: p[1], moved, v: 0, lt: n }; };
  const down = (e) => {
    pts.set(e.pointerId, pos(e)); canvas.setPointerCapture?.(e.pointerId); touched = true; cam.auto = false;
    if (pts.size === 1) begin(pos(e));
    else if (pts.size === 2) {
      const [, cy, d] = middle();
      if (!drag) begin(pos(e));
      drag.moved = 99; drag.pinch = d; drag.zoom = cam.tzoom; drag.world = { y: (cam.ty ?? midY()) + (H / 2 - cy) * perPx(cam.tzoom) };
    }
    cam.vyaw = 0; canvas.style.cursor = 'grabbing';
  };
  const move = (e) => {
    if (!pts.has(e.pointerId) || !drag) return;
    pts.set(e.pointerId, pos(e));
    if (pts.size >= 2) { if (drag.pinch) { const [, cy, d] = middle(); zoomTo(drag.zoom * d / drag.pinch, cy, drag.world); } return; }
    const [x, y] = pos(e), dx = x - drag.x, dy = y - drag.y, n = performance.now();
    drag.moved = Math.max(drag.moved, Math.hypot(x - drag.sx, y - drag.sy));
    if (scroll && drag.moved > 10 && drag.page === undefined) drag.page = Math.abs(x - drag.sx) < Math.abs(y - drag.sy) * 1.6;
    // Ein Finger senkrecht gehört immer der Seite, auch wenn die Figur vergrößert ist. Verschieben geht mit zwei Fingern.
    if (drag.page === false && scroll) {
      cam.tyaw += dx * 0.0095;
      drag.v = mix(drag.v, dx * 0.0095 / Math.max(0.008, (n - drag.lt) / 1000), 0.4);
    } else if (drag.moved > 6 && !scroll) {
      cam.tyaw += dx * 0.0095;
      if (zoomed()) cam.ty = keepIn((cam.ty ?? midY()) + dy * perPx(cam.tzoom)); else cam.tpitch = clamp(cam.tpitch + dy * 0.004, -0.35, 0.5);
      drag.v = mix(drag.v, dx * 0.0095 / Math.max(0.008, (n - drag.lt) / 1000), 0.4);
    }
    drag.x = x; drag.y = y; drag.lt = n;
  };
  let lastTap = 0;
  const up = (e) => {
    if (!pts.delete(e.pointerId) || !drag) return;
    canvas.style.cursor = 'grab';
    // Ein Finger bleibt liegen: neu ansetzen, sonst springt die Figur.
    if (pts.size) { begin([...pts.values()][0], 99); return; }
    const d = drag; drag = null;
    if (d.moved <= 6 && e.type === 'pointerup') {
      const n = performance.now();
      if (n - lastTap < 320) { lastTap = 0; onPick(null); zoomTo(zoomed() ? 1 : 2.1, d.sy); onTurn(); return; }
      lastTap = n;
      const id = pick(d.sx, d.sy);
      onPick(id === want.selected ? null : id);
    } else if (!calm && !d.page && e.type === 'pointerup' && performance.now() - d.lt < 90) cam.vyaw = clamp(d.v, -9, 9);
    onTurn();
  };
  // Zwei Finger gehören der Figur: nicht nebenbei die Seite verschieben.
  const twoFingers = (e) => { if (e.touches.length > 1 && e.cancelable) e.preventDefault(); };
  canvas.addEventListener('touchmove', twoFingers, { passive: false });
  const wheel = (e) => { if (!e.ctrlKey) return; e.preventDefault(); zoomTo(cam.tzoom * Math.exp(-e.deltaY * 0.01), pos(e)[1]); };
  canvas.addEventListener('pointerdown', down); canvas.addEventListener('pointermove', move); canvas.addEventListener('pointerup', up); canvas.addEventListener('pointercancel', up); canvas.addEventListener('wheel', wheel, { passive: false });
  canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); cancelAnimationFrame(raf); raf = 0; });
  canvas.addEventListener('webglcontextrestored', () => { init(); start(); });
  const onVis = () => { if (document.hidden) { cancelAnimationFrame(raf); raf = 0; } else start(); };
  document.addEventListener('visibilitychange', onVis);
  function start() { if (!raf && !dead && visible) { last = 0; raf = requestAnimationFrame(frame); } }
  start();

  return {
    /** Neuer Zustand; nur angegebene Felder ändern sich. */
    set(next) {
      const before = [want.selected, want.mode, want.sex].join();
      Object.assign(want, next);
      if (!(want.mode in MODES)) want.mode = 'befunde';
      if (!BODY.sex[want.sex]) want.sex = 'male';
      if ([want.selected, want.mode, want.sex].join() !== before) { focus(); tellZoom(); }
      start();
    },
    turn(yaw) { touched = true; turnTo(yaw); },
    /** Vergrößern um einen Faktor (Knöpfe + und −). */
    zoomBy(f) { touched = true; cam.auto = false; zoomTo(cam.tzoom * f); },
    /** Von vorn nach hinten und zurück. */
    flip() { touched = true; turnTo(Math.cos(cam.tyaw) > 0 ? Math.PI : 0); return Math.cos(cam.tyaw) < 0; },
    reset() { cam.tzoom = 1; cam.tx = 0; cam.ty = null; cam.tpitch = 0.04; turnTo(0); tellZoom(); },
    show(on) { visible = on; if (on) start(); else { cancelAnimationFrame(raf); raf = 0; } },
    /** Nur für Tests: Zeit vorspulen und ein Bild zeichnen. */
    settle(n = 60, t = 1) { for (let i = 0; i < n; i++) step(0.05); draw(t, 0.05); },
    pick, cam,
    destroy() { dead = true; cancelAnimationFrame(raf); document.removeEventListener('visibilitychange', onVis); gl.getExtension('WEBGL_lose_context')?.loseContext(); canvas.remove(); over.remove(); },
  };
}

export const FIGURE_CSS = `
.k3-tag{position:absolute;left:0;top:0;will-change:transform;white-space:nowrap;font:600 12px/1.25 -apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,sans-serif;color:rgba(255,255,255,.62);transition:opacity .25s}
.k3-tag b{display:block;font-size:16px;font-weight:700;color:#fff;font-variant-numeric:tabular-nums}
.k3-tag span{display:block;color:var(--c)}
.k3-line{position:absolute;left:0;top:0;height:1px;transform-origin:0 0;background:rgba(255,255,255,.38);transition:opacity .25s}
.k3-dot{position:absolute;left:0;top:0;width:6px;height:6px;border-radius:50%;background:#fff;box-shadow:0 0 8px rgba(255,255,255,.7);transition:opacity .25s}`;
