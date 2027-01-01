import {add,clock,date,days,dow,first,id,last,months,pretty,progress,streak,type Data,type Entry,type Goal,type Habit} from './model.ts';

/** A suggestion that has been checked and can be applied as it is. */
export type Change={kind:'entry';item:Omit<Entry,'id'|'date'>;dates:string[]}|{kind:'habit';item:Habit}|{kind:'goal';item:Goal}|{kind:'move';id:string;title:string;date:string;start?:number;end?:number}|{kind:'done';id:string;title:string}|{kind:'retime';ids:string[];title:string;start:number;end?:number}|{kind:'remove';ids:string[];title:string};
export type Undo={added:string[];before:Entry[]};
export type Message={role:'user'|'assistant';text:string;changes?:Change[];skipped?:number[];undo?:Undo;applied?:boolean};

const short=(s:string,n=80)=>{const t=s.replace(/\s+/g,' ').trim();return t.length>n?t.slice(0,n-1)+'…':t};
const time=(n:number)=>clock(n,true);
const size=(s:string)=>new TextEncoder().encode(s).length;
const weekdays=(d:number[])=>d.length===7?'every day':d.map(n=>days[n-1]).join(' ');

/** Upcoming entries that repeat, so a year of the same thing takes one line instead of hundreds. */
function routines(entries:Entry[],today:string){
 const groups=new Map<string,Entry[]>();
 for(const e of entries)if(e.date>=today&&!e.done){const k=[e.type,e.title.toLowerCase(),e.start,e.end].join('|');const g=groups.get(k);if(g)g.push(e);else groups.set(k,[e])}
 return [...groups.values()].filter(g=>g.length>3);
}
/** What the AI gets to see: a short text version of the planner. Refs stand in for real ids. */
export function describe(data:Data,now:Date,today:string,limit=6500){
 const refs=new Map<string,string[]>();
 const kind=(e:Entry)=>e.type+(e.start!=null?' '+time(e.start)+(e.end!=null?'-'+time(e.end):''):'');
 const line=(e:Entry)=>{const ref='e'+(refs.size+1);refs.set(ref,[e.id]);return [ref,e.date+' '+pretty(e.date,{weekday:'short'}),kind(e),short(e.title)+(e.done?' (done)':'')].join(' | ')};
 const every=[...data.entries].sort((a,b)=>a.date.localeCompare(b.date)||(a.start??-1)-(b.start??-1));
 const repeats=routines(every,today),inRoutine=new Set(repeats.flat().map(e=>e.id)),sorted=every.filter(e=>!inRoutine.has(e.id));
 const routine=(g:Entry[])=>{const ref='r'+(refs.size+1);refs.set(ref,g.map(e=>e.id));return [ref,kind(g[0]),short(g[0].title),weekdays([...new Set(g.map(e=>dow(e.date)))].sort()),g[0].date+' to '+g[g.length-1].date].join(' | ')};
 const soon=add(today,14);
 const section=(title:string,lines:string[])=>lines.length?[title,...lines]:[title,'none'];
 const lines=[
  'Now: '+pretty(today,{weekday:'long'})+' '+today+' '+time(now.getHours()*60+now.getMinutes()),
  ...section('GOALS',data.goals.slice(0,25).map(g=>'- '+short(g.title)+' ('+(g.month?months[g.month-1]:'whole year')+', '+Math.round(progress(g)*100)+'%)'+(g.steps?.length?': '+g.steps.slice(0,8).map(s=>(s.done?'[x] ':'[ ] ')+short(s.title,50)).join('; '):''))),
  ...section('HABITS',data.habits.slice(0,25).map(h=>{
   const past=Array.from({length:14},(_,i)=>add(today,-i)).filter(d=>h.days.includes(dow(d)));
   return '- '+short(h.name)+' ('+weekdays(h.days)+'): '+past.filter(d=>h.log.includes(d)).length+' of last '+past.length+', streak '+streak(h,today);
  })),
  ...section('ROUTINES',repeats.sort((a,b)=>(a[0].start??-1)-(b[0].start??-1)).slice(0,40).map(routine)),
  ...section('LATE TASKS',sorted.filter(e=>e.type==='task'&&!e.done&&e.date<today).slice(-15).map(line)),
  ...section('NEXT 14 DAYS',sorted.filter(e=>e.date>=today&&e.date<=soon).slice(0,70).map(line)),
  ...section('LATER',sorted.filter(e=>e.date>soon).slice(0,20).map(line)),
 ];
 let text='';
 for(const l of lines){if(size(text+l)+1>limit)break;text+=l+'\n'}
 return {text,refs};
}

const minutes=(v:unknown)=>{const m=typeof v==='string'?/^(\d{1,2}):(\d{2})$/.exec(v):null;if(!m)return;const n=Number(m[1])*60+Number(m[2]);return Number(m[2])<60&&n<=1440?n:undefined};
const text=(v:unknown,n=200)=>typeof v==='string'?v.trim().slice(0,n):'';
const day=(v:unknown,from:string)=>typeof v==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!isNaN(date(v).getTime())&&add(v,0)===v&&v>=from&&v<=last?v:undefined;
const dayList=(v:unknown)=>Array.isArray(v)?[...new Set(v.filter(n=>Number.isInteger(n)&&n>=1&&n<=7) as number[])].sort():[];

/** Turns the AI's suggestions into planner items, dropping anything that doesn't make sense. */
export function check(raw:unknown[],data:Data,refs:Map<string,string[]>,today:string):Change[]{
 const from=today>first?today:first;
 return raw.flatMap((value,index):Change[]=>{
  const color=index%6; // Different colours keep a full day readable.
  if(!value||typeof value!=='object')return [];
  const c=value as Record<string,unknown>,title=text(c.title),weekly=dayList(c.days);
  const ids=(typeof c.ref==='string'&&refs.get(c.ref))||[],found=data.entries.filter(e=>ids.includes(e.id)),existing=found[0];
  if(c.kind==='remove')return existing?[{kind:'remove',ids:found.map(e=>e.id),title:existing.title}]:[];
  if(c.kind==='done')return found.length===1&&existing?.type==='task'&&!existing.done?[{kind:'done',id:existing.id,title:existing.title}]:[];
  let start=minutes(c.start),end=minutes(c.end);
  if(start===1440)start=undefined;
  if(start==null||(end!=null&&end<=start))end=undefined;
  if(c.kind==='move'&&found.length>1){
   if(start==null)return [];
   if(end==null&&existing.end!=null){const e=start+existing.end-existing.start!;end=e<=1440?e:undefined}
   return start===existing.start&&end===existing.end?[]:[{kind:'retime',ids:found.map(e=>e.id),title:existing.title,start,end}];
  }
  if(c.kind==='move'){
   const to=day(c.date,from);
   if(!existing||!to)return [];
   if(start==null){start=existing.start;end=existing.end}
   else if(end==null&&existing.start!=null&&existing.end!=null){const e=start+existing.end-existing.start;end=e<=1440?e:undefined}
   return to===existing.date&&start===existing.start&&end===existing.end?[]:[{kind:'move',id:existing.id,title:existing.title,date:to,start,end}];
  }
  if(!title)return [];
  if(c.kind==='habit')return data.habits.some(h=>h.name.toLowerCase()===title.toLowerCase())?[]:[{kind:'habit',item:{id:id(),name:title,color,days:weekly.length?weekly:[1,2,3,4,5,6,7],log:[]}}];
  if(c.kind==='goal'){
   const month=Number.isInteger(c.month)&&Number(c.month)>=1&&Number(c.month)<=12?Number(c.month):undefined;
   const steps=(Array.isArray(c.steps)?c.steps:[]).map(s=>text(s)).filter(Boolean).slice(0,20).map(s=>({title:s,done:false}));
   return data.goals.some(g=>g.title.toLowerCase()===title.toLowerCase())?[]:[{kind:'goal',item:{id:id(),title,month,steps}}];
  }
  // A repeat that began earlier still counts from today; with no end it runs to the end of the year.
  const repeats=weekly.length>0||c.until!=null;
  const begins=repeats&&day(c.date,first)&&(c.date as string)<from?from:day(c.date,from);
  if(c.kind!=='entry'||!begins)return [];
  const type=c.type==='event'||c.type==='note'?c.type:'task',until=day(c.until,begins)??(weekly.length?begins>'2027-12-31'?last:'2027-12-31':undefined);
  const dates:string[]=[];
  if(repeats&&until){for(let d=begins;d<=until;d=add(d,1))if(!weekly.length||weekly.includes(dow(d)))dates.push(d)}else dates.push(begins);
  const remind=start!=null&&Number.isInteger(c.remind)&&Number(c.remind)>=0&&Number(c.remind)<=10080?Number(c.remind):undefined;
  const taken=new Set(data.entries.filter(e=>e.start===start&&e.title.toLowerCase()===title.toLowerCase()).map(e=>e.date));
  const free=dates.filter(d=>!taken.has(d));
  return free.length?[{kind:'entry',item:{type,title,body:text(c.body,2000)||undefined,start,end,remind,color},dates:free}]:[];
 });
}

export function apply(data:Data,changes:Change[]):{data:Data;undo:Undo}{
 const undo:Undo={added:[],before:[]};
 const next={...data,entries:[...data.entries],goals:[...data.goals],habits:[...data.habits]};
 for(const c of changes){
  if(c.kind==='entry')for(const d of c.dates){const e={...c.item,id:id(),date:d};next.entries.push(e);undo.added.push(e.id)}
  else if(c.kind==='habit'){next.habits.push(c.item);undo.added.push(c.item.id)}
  else if(c.kind==='goal'){next.goals.push(c.item);undo.added.push(c.item.id)}
  else if(c.kind==='remove'||c.kind==='retime'){
   const ids=new Set(c.ids),saved=new Set(undo.before.map(e=>e.id));
   undo.before.push(...next.entries.filter(e=>ids.has(e.id)&&!saved.has(e.id)));
   next.entries=c.kind==='remove'?next.entries.filter(e=>!ids.has(e.id)):next.entries.map(e=>ids.has(e.id)?{...e,start:c.start,end:c.end}:e);
  }else{
   const i=next.entries.findIndex(e=>e.id===c.id);if(i<0)continue;
   if(!undo.before.some(e=>e.id===c.id))undo.before.push(next.entries[i]);
   next.entries[i]=c.kind==='done'?{...next.entries[i],done:true}:{...next.entries[i],date:c.date,start:c.start,end:c.end,remind:c.start==null?undefined:next.entries[i].remind};
  }
 }
 return {data:next,undo};
}
export function revert(data:Data,undo:Undo):Data{
 const added=new Set(undo.added),before=new Map(undo.before.map(e=>[e.id,e])),here=new Set(data.entries.map(e=>e.id));
 const keep=(x:{id:string})=>!added.has(x.id);
 return {...data,entries:[...data.entries.filter(keep).map(e=>before.get(e.id)??e),...undo.before.filter(e=>!here.has(e.id))],goals:data.goals.filter(keep),habits:data.habits.filter(keep)};
}

export function summary(c:Change,h24:boolean):{title:string;detail:string}{
 const on=(d:string)=>pretty(d,{weekday:'short',day:'numeric',month:'short'});
 const plain=(d:string)=>pretty(d,{day:'numeric',month:'short'});
 const at=(s?:number,e?:number)=>s==null?'':', '+clock(s,h24)+(e!=null?' – '+clock(e,h24):'');
 if(c.kind==='habit')return {title:c.item.name,detail:'Habit · '+weekdays(c.item.days)};
 if(c.kind==='goal')return {title:c.item.title,detail:'Goal · '+(c.item.month?months[c.item.month-1]:'Whole year')+(c.item.steps?.length?' · '+c.item.steps.map(s=>s.title).join(', '):'')};
 if(c.kind==='done')return {title:c.title,detail:'Mark done'};
 if(c.kind==='remove')return {title:c.title,detail:'Remove'+(c.ids.length>1?' all '+c.ids.length:'')};
 if(c.kind==='retime')return {title:c.title,detail:'Change all '+c.ids.length+' to '+at(c.start,c.end).slice(2)};
 if(c.kind==='move')return {title:c.title,detail:'Move to '+on(c.date)+at(c.start,c.end)};
 const a=c.item,from=c.dates[0],to=c.dates[c.dates.length-1],type=a.type[0].toUpperCase()+a.type.slice(1);
 const when=c.dates.length===1?on(from):weekdays([...new Set(c.dates.map(dow))].sort())+' · '+plain(from)+' – '+plain(to)+' ('+c.dates.length+'×)';
 return {title:a.title,detail:type+' · '+when+at(a.start,a.end)+(a.remind!=null?' · reminder':'')};
}

/** The recent conversation, kept short enough for Groq's per-minute limit. */
export function history(messages:Message[],limit=3000){
 const out:{role:'user'|'assistant';content:string}[]=[];let used=0;
 for(const m of messages.slice(-10).reverse()){
  let content=m.text;
  if(m.changes?.length)content+='\n['+(m.applied?'Accepted':'Suggested, not accepted')+': '+m.changes.map(c=>{const s=summary(c,true);return s.title+' ('+s.detail+')'}).join('; ')+']';
  // The newest message may be a whole schedule, so it is never cut.
  if(out.length){content=content.slice(0,1500);if(used+content.length>limit)break}
  used+=content.length;out.unshift({role:m.role,content});
 }
 while(out.length>1&&out[0].role==='assistant')out.shift();
 return out;
}
