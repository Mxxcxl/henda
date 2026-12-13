// Minimaler ZIP-Leser für Importe (WHOOP-Export, DNA-Rohdaten) direkt im Browser.
// Nutzt das eingebaute DecompressionStream('deflate-raw') (Safari ab 16.4, Chrome, Node ab 18).
// Unterstützt „stored“ (0) und „deflate“ (8); verschlüsselte oder ZIP64-Archive nicht.

const td = new TextDecoder('utf-8');

async function inflateRaw(bytes) {
  const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate-raw'));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

/** ArrayBuffer einer ZIP-Datei → [{name, size, text: async () => string}]. Ordner werden übersprungen. */
export function listZip(buffer) {
  const u8 = new Uint8Array(buffer);
  const dv = new DataView(buffer);
  let eocd = -1;
  for (let i = u8.length - 22; i >= Math.max(0, u8.length - 65557); i--) {
    if (dv.getUint32(i, true) === 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new Error('Keine gültige ZIP-Datei.');
  const count = dv.getUint16(eocd + 10, true);
  let p = dv.getUint32(eocd + 16, true);
  const out = [];
  for (let n = 0; n < count; n++) {
    if (dv.getUint32(p, true) !== 0x02014b50) throw new Error('ZIP-Verzeichnis beschädigt.');
    const flags = dv.getUint16(p + 8, true);
    const method = dv.getUint16(p + 10, true);
    const csize = dv.getUint32(p + 20, true);
    const size = dv.getUint32(p + 24, true);
    const nlen = dv.getUint16(p + 28, true);
    const elen = dv.getUint16(p + 30, true);
    const clen = dv.getUint16(p + 32, true);
    const local = dv.getUint32(p + 42, true);
    const name = td.decode(u8.subarray(p + 46, p + 46 + nlen));
    p += 46 + nlen + elen + clen;
    if (name.endsWith('/') || name.startsWith('__MACOSX/')) continue;
    const lnlen = dv.getUint16(local + 26, true);
    const lelen = dv.getUint16(local + 28, true);
    const start = local + 30 + lnlen + lelen;
    const data = u8.subarray(start, start + csize);
    out.push({
      name,
      size,
      async text() {
        if (flags & 1) throw new Error(`${name}: verschlüsselt – bitte erst entpacken.`);
        if (method === 0) return td.decode(data);
        if (method === 8) return td.decode(await inflateRaw(data));
        throw new Error(`${name}: Packverfahren ${method} wird nicht unterstützt – bitte erst entpacken.`);
      },
    });
  }
  return out;
}
