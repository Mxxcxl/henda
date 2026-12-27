// Gemeinsame Gestaltung der Web-Ansichten nach App/UI/Theme.swift und RootView.swift.
export const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
export const fmt = (v, d = 0) => Number.isFinite(v) ? v.toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d }) : '–';
export const COLORS = { blue: '#5AB0FF', green: '#30D27A', purple: '#9D8CFF', red: '#FF6B6B', orange: '#FFB04A' };
const paths = {
 home: '<path d="M3 10.5 12 3l9 7.5V21h-6v-7H9v7H3z"/>',
 moon: '<path d="M21 13A9 9 0 0 1 11 3a9 9 0 1 0 10 10Z"/>',
 food: '<path d="M5 3v6a3 3 0 0 0 6 0V3M8 3v18M18 3c-3 3-3 7 0 9v9M18 3v9"/>',
 body: '<circle cx="12" cy="4" r="2"/><path d="M4 9h16M12 9v6M12 15l-4 7M12 15l4 7"/>',
 more: '<circle cx="4" cy="12" r="1.5"/><circle cx="12" cy="12" r="1.5"/><circle cx="20" cy="12" r="1.5"/>',
 heart: '<path d="M12 21S2 15 2 8a5 5 0 0 1 10-1A5 5 0 0 1 22 8c0 7-10 13-10 13Z"/>',
 chat: '<path d="M3 4h18v13H9l-6 4z"/><path d="M7 9h10M7 12h7"/>',
 chart: '<path d="M3 3v18h18M6 16l5-6 4 3 5-7"/>',
 people: '<circle cx="9" cy="8" r="3"/><path d="M2 21v-3a7 7 0 0 1 14 0v3M17 5a3 3 0 0 1 0 6M18 14a5 5 0 0 1 4 5"/>',
 calendar: '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 2v6M16 2v6"/>',
 camera: '<path d="M3 7h4l2-3h6l2 3h4v14H3z"/><circle cx="12" cy="13" r="4"/>',
 cart: '<path d="M2 3h3l3 13h11l3-10H6M10 21h.01M18 21h.01"/>',
 plus: '<path d="M12 4v16M4 12h16"/>',
 close: '<path d="m6 6 12 12M6 18 18 6"/>',
 back: '<path d="m15 4-8 8 8 8"/>',
 next: '<path d="m9 4 8 8-8 8"/>',
 check: '<path d="m4 12 5 5L20 6"/>',
 expand: '<path d="M9 3H3v6M15 21h6v-6M3 3l6 6M21 21l-6-6"/>',
 settings: '<path d="M4 6h16M4 12h16M4 18h16"/><circle cx="9" cy="6" r="2"/><circle cx="16" cy="12" r="2"/><circle cx="8" cy="18" r="2"/>',
 sync: '<path d="M20 6v5h-5M4 18v-5h5M5 8a8 8 0 0 1 14-3l1 6M4 13l1 6a8 8 0 0 0 14-3"/>',
 leaf: '<path d="M4 20C4 8 13 3 21 3c0 9-5 17-17 17Zm0 0L15 9"/>',
 bolt: '<path d="m13 2-9 12h7l-1 8 10-13h-8z"/>',
 clock: '<circle cx="12" cy="12" r="9"/><path d="M12 6v6l4 2"/>',
 ache: '<circle cx="12" cy="12" r="9"/><path d="M8 16.5c1.5-2.5 6.5-2.5 8 0M7.5 9l2.5 1M16.5 9 14 10"/>',
 drop: '<path d="M12 2S5 10 5 15a7 7 0 0 0 14 0c0-5-7-13-7-13Z"/>',
};
export function icon(name, size = 22) { return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths[name] || paths.more}</svg>`; }
export const TABS = [['heute', 'Heute', icon('home', 26)], ['schlaf', 'Schlaf', icon('moon', 26)], ['ernaehrung', 'Essen', icon('food', 26)], ['koerper', 'Körper', icon('body', 26)], ['mehr', 'Mehr', icon('more', 26)]];
export const goButton = (view, label, name, cls = 'btn') => `<button class="${cls}" data-act="go" data-view="${view}">${name ? icon(name) : ''}${esc(label)}</button>`;
export function header(title, { name = 'Ich', trailing = '', large = false, back = null, backAct = 'go' } = {}) {
 return `<header class="native-header ${large ? 'large-header' : ''}"><div class="native-toolbar">${back ? `<button class="circle-tool" data-act="${esc(backAct)}" data-view="${esc(back)}" aria-label="Zurück">${icon('back')}</button>` : `<button class="profile-avatar" data-act="native-profiles" aria-label="Profile wechseln"><i>${esc(name.trim().slice(0, 1).toUpperCase() || 'I')}</i><span>${esc(name)}</span>${icon('next',12)}</button>`}${large || !title ? '<span></span>' : `<h1 class="native-title">${esc(title)}</h1>`}<div class="native-tools">${trailing}</div></div>${large ? `<h1>${esc(title)}</h1>` : ''}</header>`;
}
export function ring(value, fraction, color, size = 84, width = 9) {
 const r = (size - width) / 2, c = 2 * Math.PI * r, f = Math.max(0, Math.min(1, Number.isFinite(fraction) ? fraction : 0));
 return `<span class="native-ring" style="--ring-size:${size}px"><svg viewBox="0 0 ${size} ${size}" aria-hidden="true"><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${f?`${color}26`:'rgba(255,255,255,.09)'}" stroke-width="${width}"/><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${color}" style="filter:drop-shadow(0 0 5px ${color}55)" stroke-width="${width}" stroke-linecap="round" stroke-dasharray="${c}" stroke-dashoffset="${c * (1 - f)}" transform="rotate(-90 ${size / 2} ${size / 2})"/></svg><b class="num">${value}</b></span>`;
}
