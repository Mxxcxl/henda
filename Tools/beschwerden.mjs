// Erzeugt Core/Nutrition/ComplaintData.swift aus web/js/beschwerden-daten.js, damit Web und App
// dieselben Beschwerden, Auslöser und Warnzeichen verwenden.  Aufruf: node Tools/beschwerden.mjs
import { writeFile } from 'node:fs/promises';
import { DATA } from '../web/js/beschwerden-daten.js';

export function swiftSource() {
  const json = JSON.stringify(DATA, null, 1);
  if (json.includes('"""#')) throw new Error('JSON passt nicht in ein Swift-Literal.');
  return `// AUTOMATISCH ERZEUGT aus web/js/beschwerden-daten.js – nicht von Hand ändern.
// Neu erzeugen: node Tools/beschwerden.mjs

enum ComplaintData {
    static let json = #"""
${json}
"""#
}
`;
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  await writeFile(new URL('../Core/Nutrition/ComplaintData.swift', import.meta.url), swiftSource());
  console.log('Core/Nutrition/ComplaintData.swift geschrieben.');
}
