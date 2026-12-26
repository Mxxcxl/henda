// Nur bewusst freigegebene, verschlüsselte Apple-Health-Snapshots aus der iPhone-App.
import * as P from './profiles.js';
export const NATIVE_FILE = /^henda-apple-health-[a-zA-Z0-9-]+\.json$/;
export function applyNativeHealth(storage, doc) {
 let seen;try{seen=JSON.parse(storage.getItem('vc.sync.appleImports')||'{}')}catch{seen={}}
 const changed=[];
 for(const [id,rec]of Object.entries(doc.collections?.['apple.health']||{})){
  const at=rec.t?.bundle||0;if(rec.d>=at || at<=(seen[id]||0)||!rec.v?.bundle)continue;
  const bundle=P.parseBundle(rec.v.bundle);if(bundle.profile.id!==id)throw new Error('Apple-Health-Profil und Tagesdaten passen nicht zusammen.');
  let mapping={};try{mapping=JSON.parse(storage.getItem('vc.sync.appleMappings')||'{}')}catch{}
  if(mapping[id]===P.deviceId(storage))bundle.profile.id=mapping[id];
  const result=P.importBundle(storage,bundle);if(rec.v.isDeviceProfile===true){storage.setItem('vc.sync.appleOwner',JSON.stringify(result.id));storage.setItem('vc.sync.appleOwnerSource',JSON.stringify(id));}seen[id]=at;changed.push('profiles','profiledays','labs','bodies','findings');
 }
 storage.setItem('vc.sync.appleImports',JSON.stringify(seen));return [...new Set(changed)];
}

/** Bewusste Zuordnung des iPhone-Geräteprofils zum Geräteprofil dieses Browsers. */
export function associateDevice(storage,sourceID){
 const owner=JSON.parse(storage.getItem('vc.sync.appleOwner')||'null');if(owner!==sourceID)throw new Error('Nur das Geräteprofil der iPhone-Verbindung kann zugeordnet werden.');
 const source=P.profiles(storage).find(p=>p.id===sourceID),target=P.deviceId(storage);if(!source||sourceID===target)return;
 const bundle=P.parseBundle(P.makeBundle({...source,id:target},P.labsOf(storage,sourceID),{days:P.daysOf(storage,sourceID),body:P.bodyOf(storage,sourceID),dna:P.dnaOf(storage,sourceID),herkunft:P.originOf(storage,sourceID),genbericht:P.geneReportOf(storage,sourceID),...P.findingsOf(storage,sourceID)}));
 P.importBundle(storage,bundle);const mapping=JSON.parse(storage.getItem('vc.sync.appleMappings')||'{}');mapping[JSON.parse(storage.getItem('vc.sync.appleOwnerSource')||'null')||sourceID]=target;storage.setItem('vc.sync.appleMappings',JSON.stringify(mapping));P.setActive(storage,target);P.removeProfile(storage,sourceID);
}
