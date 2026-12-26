// DayRecord aus der iPhone-App, unverändert aufbewahrt und für Web-Ansichten übersetzt.
const obj = v => v && typeof v === 'object' && !Array.isArray(v);
const stamp = v => typeof v === 'string' ? Date.parse(v) : NaN;
const clock = t => { const d = new Date(t); return d.getHours()*60+d.getMinutes(); };
export function cleanDays(input) {
 return (Array.isArray(input) ? input : []).filter(d=>obj(d) && /^\d{4}-\d{2}-\d{2}$/.test(d.date)).map(d=>JSON.parse(JSON.stringify(d)));
}
export function webDays(records) {
 const out = {};
 for (const raw of cleanDays(records)) {
  const d = { ...raw }, aliases={restingHR:'rhr',respiratoryRate:'resp',spo2Avg:'spo2',bodyTemp:'temp'};
  for(const [a,b] of Object.entries(aliases))if(Number.isFinite(raw[a]))d[b]=raw[a];
  if(Number.isFinite(raw.hrvRmssd))d[raw.hrvIsSDNN ? 'hrvSdnn' : 'hrv']=raw.hrvRmssd;
  const sessions=(Array.isArray(raw.sleepSessions)?raw.sleepSessions:[]).filter(s=>obj(s)&&stamp(s.end)>stamp(s.start)&&Number.isFinite(s.minutesAsleep));
  const main=sessions.find(s=>s.isMainSleep)||sessions.slice().sort((a,b)=>b.minutesAsleep-a.minutesAsleep)[0];
  if(main){d.sleepMin=main.minutesAsleep;d.onsetMin=clock(stamp(main.start));d.wakeMin=clock(stamp(main.end));d.inBedMin=(stamp(main.end)-stamp(main.start))/60000;
   d.sleepSegs=(Array.isArray(main.stages)?main.stages:[]).filter(s=>stamp(s.end)>stamp(s.start)).map(s=>[stamp(s.start)/60000,stamp(s.end)/60000,({awake:'w',rem:'r',light:'l',deep:'d',unknown:'u'})[s.stage]||'u']);
   for(const [stage,key]of [['r','remMin'],['d','deepMin'],['l','lightMin'],['w','awakeMin']])d[key]=d.sleepSegs.filter(s=>s[2]===stage).reduce((sum,s)=>sum+s[1]-s[0],0);
  }
  out[raw.date]=d;
 }
 return out;
}
export function heartSamples(records,key) {
 return cleanDays(records).filter(d=>d.date===key).flatMap(d=>Array.isArray(d.hrSamples)?d.hrSamples:[]).filter(s=>Number.isFinite(s.bpm)&&Number.isFinite(stamp(s.t))).map(s=>({t:stamp(s.t),bpm:s.bpm})).sort((a,b)=>a.t-b.t);
}
