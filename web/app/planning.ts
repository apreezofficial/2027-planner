import {add,clock,date,days,dow,first,id,last,months,pretty,progress,streak,type Data,type Entry,type Goal,type Habit} from './model.ts';

/** A suggestion that has been checked and can be applied as it is. */
export type Change={kind:'entry';items:Entry[]}|{kind:'habit';item:Habit}|{kind:'goal';item:Goal}|{kind:'move';id:string;title:string;date:string;start?:number;end?:number}|{kind:'done';id:string;title:string};
export type Undo={added:string[];before:Entry[]};
export type Message={role:'user'|'assistant';text:string;changes?:Change[];skipped?:number[];undo?:Undo;applied?:boolean};

const short=(s:string,n=80)=>{const t=s.replace(/\s+/g,' ').trim();return t.length>n?t.slice(0,n-1)+'…':t};
const time=(n:number)=>clock(n,true);
const size=(s:string)=>new TextEncoder().encode(s).length;
const weekdays=(d:number[])=>d.length===7?'every day':d.map(n=>days[n-1]).join(' ');

/** What the AI gets to see: a short text version of the planner. Refs stand in for real ids. */
export function describe(data:Data,now:Date,today:string,limit=6500){
 const refs=new Map<string,string>();
 const line=(e:Entry)=>{const ref='e'+(refs.size+1);refs.set(ref,e.id);return [ref,e.date+' '+pretty(e.date,{weekday:'short'}),e.type+(e.start!=null?' '+time(e.start)+(e.end!=null?'-'+time(e.end):''):''),short(e.title)+(e.done?' (done)':'')].join(' | ')};
 const sorted=[...data.entries].sort((a,b)=>a.date.localeCompare(b.date)||(a.start??-1)-(b.start??-1));
 const soon=add(today,14);
 const section=(title:string,lines:string[])=>lines.length?[title,...lines]:[title,'none'];
 const lines=[
  'Now: '+pretty(today,{weekday:'long'})+' '+today+' '+time(now.getHours()*60+now.getMinutes()),
  ...section('GOALS',data.goals.slice(0,25).map(g=>'- '+short(g.title)+' ('+(g.month?months[g.month-1]:'whole year')+', '+Math.round(progress(g)*100)+'%)'+(g.steps?.length?': '+g.steps.slice(0,8).map(s=>(s.done?'[x] ':'[ ] ')+short(s.title,50)).join('; '):''))),
  ...section('HABITS',data.habits.slice(0,25).map(h=>{
   const past=Array.from({length:14},(_,i)=>add(today,-i)).filter(d=>h.days.includes(dow(d)));
   return '- '+short(h.name)+' ('+weekdays(h.days)+'): '+past.filter(d=>h.log.includes(d)).length+' of last '+past.length+', streak '+streak(h,today);
  })),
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
export function check(raw:unknown[],data:Data,refs:Map<string,string>,today:string):Change[]{
 const from=today>first?today:first;
 return raw.flatMap((value):Change[]=>{
  if(!value||typeof value!=='object')return [];
  const c=value as Record<string,unknown>,title=text(c.title),weekly=dayList(c.days);
  const existing=typeof c.ref==='string'?data.entries.find(e=>e.id===refs.get(c.ref as string)):undefined;
  if(c.kind==='done')return existing?.type==='task'&&!existing.done?[{kind:'done',id:existing.id,title:existing.title}]:[];
  let start=minutes(c.start),end=minutes(c.end);
  if(start===1440)start=undefined;
  if(start==null||(end!=null&&end<=start))end=undefined;
  if(c.kind==='move'){
   const to=day(c.date,from);
   if(!existing||!to)return [];
   if(start==null){start=existing.start;end=existing.end}
   else if(end==null&&existing.start!=null&&existing.end!=null){const e=start+existing.end-existing.start;end=e<=1440?e:undefined}
   return to===existing.date&&start===existing.start&&end===existing.end?[]:[{kind:'move',id:existing.id,title:existing.title,date:to,start,end}];
  }
  if(!title)return [];
  if(c.kind==='habit')return data.habits.some(h=>h.name.toLowerCase()===title.toLowerCase())?[]:[{kind:'habit',item:{id:id(),name:title,color:0,days:weekly.length?weekly:[1,2,3,4,5,6,7],log:[]}}];
  if(c.kind==='goal'){
   const month=Number.isInteger(c.month)&&Number(c.month)>=1&&Number(c.month)<=12?Number(c.month):undefined;
   const steps=(Array.isArray(c.steps)?c.steps:[]).map(s=>text(s)).filter(Boolean).slice(0,20).map(s=>({title:s,done:false}));
   return data.goals.some(g=>g.title.toLowerCase()===title.toLowerCase())?[]:[{kind:'goal',item:{id:id(),title,month,steps}}];
  }
  const begins=day(c.date,from);
  if(c.kind!=='entry'||!begins)return [];
  const type=c.type==='event'||c.type==='note'?c.type:'task',until=day(c.until,begins);
  const dates:string[]=[];
  if(weekly.length&&until){for(let d=begins;d<=until;d=add(d,1))if(weekly.includes(dow(d)))dates.push(d)}else dates.push(begins);
  const remind=start!=null&&Number.isInteger(c.remind)&&Number(c.remind)>=0&&Number(c.remind)<=10080?Number(c.remind):undefined;
  const items=dates.filter(d=>!data.entries.some(e=>e.date===d&&e.start===start&&e.title.toLowerCase()===title.toLowerCase()))
   .map((d):Entry=>({id:id(),type,date:d,title,body:text(c.body,2000)||undefined,start,end,remind,color:0}));
  return items.length?[{kind:'entry',items}]:[];
 });
}

export function apply(data:Data,changes:Change[]):{data:Data;undo:Undo}{
 const undo:Undo={added:[],before:[]};
 const next={...data,entries:[...data.entries],goals:[...data.goals],habits:[...data.habits]};
 for(const c of changes){
  if(c.kind==='entry'){next.entries.push(...c.items);undo.added.push(...c.items.map(e=>e.id))}
  else if(c.kind==='habit'){next.habits.push(c.item);undo.added.push(c.item.id)}
  else if(c.kind==='goal'){next.goals.push(c.item);undo.added.push(c.item.id)}
  else{
   const i=next.entries.findIndex(e=>e.id===c.id);if(i<0)continue;
   if(!undo.before.some(e=>e.id===c.id))undo.before.push(next.entries[i]);
   next.entries[i]=c.kind==='done'?{...next.entries[i],done:true}:{...next.entries[i],date:c.date,start:c.start,end:c.end,remind:c.start==null?undefined:next.entries[i].remind};
  }
 }
 return {data:next,undo};
}
export function revert(data:Data,undo:Undo):Data{
 const keep=(x:{id:string})=>!undo.added.includes(x.id);
 return {...data,entries:data.entries.filter(keep).map(e=>undo.before.find(b=>b.id===e.id)??e),goals:data.goals.filter(keep),habits:data.habits.filter(keep)};
}

export function summary(c:Change,h24:boolean):{title:string;detail:string}{
 const on=(d:string)=>pretty(d,{weekday:'short',day:'numeric',month:'short'});
 const plain=(d:string)=>pretty(d,{day:'numeric',month:'short'});
 const at=(s?:number,e?:number)=>s==null?'':', '+clock(s,h24)+(e!=null?' – '+clock(e,h24):'');
 if(c.kind==='habit')return {title:c.item.name,detail:'Habit · '+weekdays(c.item.days)};
 if(c.kind==='goal')return {title:c.item.title,detail:'Goal · '+(c.item.month?months[c.item.month-1]:'Whole year')+(c.item.steps?.length?' · '+c.item.steps.map(s=>s.title).join(', '):'')};
 if(c.kind==='done')return {title:c.title,detail:'Mark done'};
 if(c.kind==='move')return {title:c.title,detail:'Move to '+on(c.date)+at(c.start,c.end)};
 const [a]=c.items,z=c.items[c.items.length-1],type=a.type[0].toUpperCase()+a.type.slice(1);
 const when=c.items.length===1?on(a.date):weekdays([...new Set(c.items.map(e=>dow(e.date)))].sort())+' · '+plain(a.date)+' – '+plain(z.date)+' ('+c.items.length+'×)';
 return {title:a.title,detail:type+' · '+when+at(a.start,a.end)+(a.remind!=null?' · reminder':'')};
}

/** The recent conversation, kept short enough for Groq's per-minute limit. */
export function history(messages:Message[],limit=4500){
 const out:{role:'user'|'assistant';content:string}[]=[];let used=0;
 for(const m of messages.slice(-10).reverse()){
  let content=m.text;
  if(m.changes?.length)content+='\n['+(m.applied?'Accepted':'Suggested, not accepted')+': '+m.changes.map(c=>{const s=summary(c,true);return s.title+' ('+s.detail+')'}).join('; ')+']';
  content=content.slice(0,2000);
  if(out.length&&used+content.length>limit)break;
  used+=content.length;out.unshift({role:m.role,content});
 }
 while(out.length>1&&out[0].role==='assistant')out.shift();
 return out;
}
