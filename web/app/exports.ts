import {type Data,add,clock,days,months,progress} from './model';

export function download(name:string,content:string,mime:string){
 const url=URL.createObjectURL(new Blob([content],{type:mime}));
 const anchor=document.createElement('a');anchor.href=url;anchor.download=name;
 document.body.appendChild(anchor);anchor.click();anchor.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);
}
const csvCell=(v:unknown)=>{let text=String(v??'');if(/^[\s]*[=+\-@]/.test(text)||/^[\t\r\n]/.test(text))text="'"+text;return '"'+text.replace(/"/g,'""')+'"'};
const csv=(rows:unknown[][])=>'\ufeff'+rows.map(row=>row.map(csvCell).join(',')).join('\r\n')+'\r\n';
const stamp=(d:string,n?:number)=>n==null?d.replaceAll('-',''):(n===1440?add(d,1):d).replaceAll('-','')+'T'+String(Math.floor(n%1440/60)).padStart(2,'0')+String(n%60).padStart(2,'0')+'00';
const escaped=(s:string)=>s.replace(/\\/g,'\\\\').replace(/\r\n|\r|\n/g,'\\n').replace(/;/g,'\\;').replace(/,/g,'\\,');
function fold(line:string){const encoder=new TextEncoder();let str='',len=0;for(const c of line){const bytes=encoder.encode(c).length;if(len+bytes>75){str+='\r\n ';len=1}str+=c;len+=bytes}return str}
export function calendarExport(data:Data){
 const now=new Date().toISOString().replace(/[-:]/g,'').replace(/\.\d{3}/,'');
 const out=['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//2027 Planner//Web//EN','CALSCALE:GREGORIAN','METHOD:PUBLISH'];
 for(const e of data.entries.filter(e=>e.type!=='note')){
  out.push('BEGIN:VEVENT','UID:'+escaped(e.id)+'@planner-2027','DTSTAMP:'+now,'SUMMARY:'+escaped(e.title),'CATEGORIES:'+e.type.toUpperCase());
  if(e.body)out.push('DESCRIPTION:'+escaped(e.body));
  if(e.start==null)out.push('DTSTART;VALUE=DATE:'+stamp(e.date),'DTEND;VALUE=DATE:'+stamp(add(e.date,1)));
  else{out.push('DTSTART:'+stamp(e.date,e.start));if(e.end!=null&&e.end>e.start)out.push('DTEND:'+stamp(e.date,e.end))}
  out.push('END:VEVENT')
 }
 out.push('END:VCALENDAR');return out.map(fold).join('\r\n')+'\r\n';
}
export function exportPlanner(data:Data,format:'json'|'entries'|'goals'|'habits'|'ics'){
 const base='planner-2027';
 switch(format){
  case 'json':download(base+'-backup.json',JSON.stringify(data,null,2),'application/json');break;
  case 'entries':download(base+'-entries.csv',csv([['Date','Type','Title','Notes','Start','End','Completed','Reminder (minutes)'],...data.entries.map(e=>[e.date,e.type,e.title,e.body??'',e.start==null?'':clock(e.start,true),e.end==null?'':e.end===1440?'24:00':clock(e.end,true),e.done?'Yes':'No',e.remind??''])]),'text/csv;charset=utf-8');break;
  case 'goals':download(base+'-goals.csv',csv([['Goal','Target','Progress (%)','Steps'],...data.goals.map(g=>[g.title,g.month?months[g.month-1]:'Whole year',Math.round(progress(g)*100),(g.steps??[]).map(s=>(s.done?'[x] ':'[ ] ')+s.title).join('\n')])]),'text/csv;charset=utf-8');break;
  case 'habits':download(base+'-habits.csv',csv([['Habit','Weekdays','Days completed','Completed dates'],...data.habits.map(h=>[h.name,h.days.map(d=>days[d-1]).join(', '),h.log.length,h.log.join(', ')])]),'text/csv;charset=utf-8');break;
  case 'ics':download(base+'-calendar.ics',calendarExport(data),'text/calendar;charset=utf-8');break;
 }
}
