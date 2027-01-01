import {test} from 'node:test';
import assert from 'node:assert/strict';
import {dow,initial,validate,type Data} from '../app/model.ts';
import {apply,check,describe,history,recover,revert,summary} from '../app/planning.ts';
import {reminders} from '../app/reminders.ts';

const today='2027-01-01';
const data:Data={...initial,
 entries:[{id:'real-late',type:'task',date:'2026-12-30',title:'Renew passport'},{id:'real-gym',type:'event',date:'2027-01-04',title:'Gym',start:1080,end:1140,body:'Private note'},{id:'far',type:'task',date:'2027-06-01',title:'Exam'}],
 goals:[{id:'g',title:'Read 12 books',steps:[{title:'January',done:true},{title:'February',done:false}]}],
 habits:[{id:'h',name:'Read',days:[1,2,3,4,5],log:['2026-12-31']}]};
const seen=describe(data,new Date(2027,0,1,9,5),today);
const run=(...c:unknown[])=>check(c,data,seen.refs,today);

// What is left after a visit: everything is kept in the browser as JSON.
const saved=<T,>(x:T):T=>JSON.parse(JSON.stringify(x));

test('the AI sees plans, goals and habits, but no ids or note text',()=>{
 for(const part of ['Friday 2027-01-01 09:05','Read 12 books (whole year, 50%): [x] January; [ ] February','Read (Mon Tue Wed Thu Fri)','Renew passport','event 18:00-19:00 | Gym','Exam'])assert.ok(seen.text.includes(part),part);
 assert.doesNotMatch(seen.text,/real-gym|Private note/);
});
test('a full planner still fits the limit',()=>{
 const entries=Array.from({length:900},(_,i)=>({id:'e'+i,type:'task' as const,date:'2027-01-05',title:'日本語のとても長いタイトル '.repeat(9)}));
 assert.ok(new TextEncoder().encode(describe({...data,entries},new Date(),today).text).length<=6500);
});
test('repeating entries become one per chosen weekday',()=>{
 const [c]=run({kind:'entry',type:'event',title:'Run',date:'2027-01-04',start:'06:30',end:'07:00',remind:10,days:[1,3,5],until:'2027-01-15'});
 assert.ok(c.kind==='entry');
 assert.deepEqual(c.dates,['2027-01-04','2027-01-06','2027-01-08','2027-01-11','2027-01-13','2027-01-15']);
 assert.equal(c.item.start,390);
 assert.match(summary(c,true).detail,/Mon Wed Fri.*6×.*06:30 – 07:00 · reminder/);
});
test('suggestions that make no sense are dropped',()=>{
 assert.deepEqual(run(null,{kind:'entry',title:'Past',date:'2026-12-28'},{kind:'entry',title:'Bad',date:'2027-02-30'},{kind:'entry',title:'',date:today},{kind:'delete',title:'x',date:today},{kind:'move',ref:'e99',date:today},{kind:'done',ref:'e2'},{kind:'habit',title:'read'},{kind:'goal',title:'Read 12 books'},{kind:'entry',title:'gym',date:'2027-01-04',start:'18:00'}),[]);
 const [c]=run({kind:'entry',title:'Odd times',date:today,start:'25:00',end:'09:00',remind:10});
 assert.ok(c.kind==='entry'&&c.item.start===undefined&&c.item.end===undefined&&c.item.remind===undefined);
});
test('adding and undoing leaves the planner valid and as it was',()=>{
 const changes=run({kind:'done',ref:'e1'},{kind:'move',ref:'e2',date:'2027-01-05',start:'17:00'},{kind:'habit',title:'Stretch',days:[]},{kind:'goal',title:'Save',month:3,steps:['Open account']},{kind:'entry',type:'task',title:'Budget',date:'2027-01-02'});
 assert.equal(changes.length,5);
 const result=apply(data,changes);validate(JSON.parse(JSON.stringify(result.data)));
 const gym=result.data.entries.find(e=>e.id==='real-gym')!;
 assert.deepEqual([gym.date,gym.start,gym.end],['2027-01-05',1020,1080]);
 assert.ok(result.data.entries.find(e=>e.id==='real-late')!.done);
 assert.deepEqual(saved(revert(result.data,result.undo).data),saved(data));
});
test('history stays short, starts with the person and says what was accepted',()=>{
 const h=history([...Array.from({length:20},(_,i)=>({role:i%2?'assistant' as const:'user' as const,text:'x'.repeat(900)})),{role:'user',text:'a'},{role:'assistant',text:'b',applied:true,changes:run({kind:'habit',title:'Walk'})},{role:'user',text:'last'}]);
 assert.equal(h[0].role,'user');assert.equal(h.at(-1)!.content,'last');assert.match(h.at(-2)!.content,/Accepted: Walk/);
 assert.ok(h.reduce((n,m)=>n+m.content.length,0)<=4500);
});
test('reminders use local time, in order, without finished tasks',()=>{
 const r=reminders([{id:'b',type:'task',date:'2027-01-04',title:'B',start:600,remind:0},{id:'a',type:'event',date:'2027-01-04',title:'A',start:600,remind:1440},{id:'c',type:'task',date:'2027-01-04',title:'C',start:600,remind:0,done:true},{id:'d',type:'task',date:'2027-01-04',title:'D'}],false);
 assert.deepEqual(r.map(x=>x.id),['a','b']);
 assert.equal(r[1].at,new Date(2027,0,4,10).getTime()/1000);assert.equal(r[0].at,new Date(2027,0,3,10).getTime()/1000);
});

/** What a full daily schedule for the year looks like once the AI has read it. */
const year=[['Devotion','05:30','06:00'],['Gym','06:00','07:00',[1,3,5]],['Breakfast','07:00','07:30'],['Deep work','08:00','12:00',[1,2,3,4,5]],['Lunch','12:00','13:00'],['Client work','13:00','16:00',[1,2,3,4,5]],['Calls','16:00','17:00',[2,4]],['Learn','17:00','18:30'],['Dinner','19:00','20:00'],['Side project','20:00','21:30'],['Plan tomorrow','21:30','22:00'],['Church','09:00','12:00',[7]],['Laundry','13:00','15:00',[6]],['Family time','16:00','18:00',[7]]]
 .map(([title,start,end,days])=>({kind:'entry',type:'event',title,start,end,days:days??[1,2,3,4,5,6,7],date:'2026-01-01',until:null,remind:null}));
test('a daily schedule given mid-year fills every remaining day',()=>{
 const empty={...initial},now='2027-01-05',changes=check(year.map(c=>({...c,date:'2027-01-01'})),empty,new Map(),now);
 assert.equal(changes.length,14);
 const {data:full,undo}=apply(empty,changes);validate(JSON.parse(JSON.stringify(full)));
 const gym=full.entries.filter(e=>e.title==='Gym'),food=full.entries.filter(e=>e.title==='Lunch');
 assert.equal(food.length,361);assert.equal(food[0].date,now);assert.equal(food.at(-1)!.date,'2027-12-31');
 assert.ok(gym.length>150&&gym.every(e=>[1,3,5].includes(dow(e.date))));
 assert.ok(JSON.stringify(full).length<2097152,'fits the cloud backup');
 assert.ok(JSON.stringify(changes).length<80000,'the saved chat stays small');

 // The next message still sees everything, one line per routine.
 const next=describe(full,new Date(),now);
 for(const c of year)assert.ok(next.text.includes(c.title as string),c.title as string);
 assert.ok(next.text.length<2500);
 const ref=next.text.split('\n').find(l=>l.includes('| Gym |'))!.split(' ')[0];
 const [later]=check([{kind:'move',ref,start:'06:30'}],full,next.refs,now),[gone]=check([{kind:'remove',ref}],full,next.refs,now);
 const moved=apply(full,[later]);
 assert.ok(moved.data.entries.filter(e=>e.title==='Gym').every(e=>e.start===390&&e.end===450));
 assert.deepEqual(saved(revert(moved.data,moved.undo).data),saved(full));
 const removed=apply(full,[gone]);
 assert.equal(removed.data.entries.length,full.entries.length-gym.length);
 assert.equal(revert(removed.data,removed.undo).data.entries.length,full.entries.length);
 assert.equal(revert(full,undo).data.entries.length,0);
});
test('a long schedule reaches the AI whole',()=>{
 const text='6am gym\n'.repeat(700);
 assert.equal(history([{role:'user',text:'hi'},{role:'assistant',text:'hello'},{role:'user',text}]).at(-1)!.content,text);
});

test('any answer can be reverted later, in any order, without touching the rest',()=>{
 const mine={id:'mine',type:'task' as const,date:'2027-03-01',title:'Mine',color:0},start:Data={...initial,entries:[mine]};
 const gym={kind:'entry' as const,item:{type:'event' as const,title:'Gym',start:360,end:420,color:0},dates:['2027-03-01','2027-03-02']};
 const a=apply(start,[gym],1),ids=a.undo.added;
 const b=apply(a.data,[{kind:'retime',ids,title:'Gym',start:390,end:450},{kind:'move',id:'mine',title:'Mine',date:'2027-03-05'}],2);
 const c=apply(b.data,[{kind:'retime',ids,title:'Gym',start:420,end:480},{kind:'done',id:'mine',title:'Mine'}],3);
 const d=apply(c.data,[{kind:'remove',ids,title:'Gym'}],4);
 const [A,B,C,D]=saved([a.undo,b.undo,c.undo,d.undo]),times=(x:typeof start)=>x.entries.filter(e=>e.title==='Gym').map(e=>e.start);

 // Newest first walks straight back.
 let r=revert(d.data,D,[A,B,C]);assert.deepEqual(times(r.data),[420,420]);
 r=revert(r.data,C,[A,B]);assert.deepEqual(times(r.data),[390,390]);assert.ok(!r.data.entries.find(e=>e.id==='mine')!.done);
 // The middle one first: the later time stays, then goes back to the very first time.
 r=revert(c.data,B,[A,C]);assert.deepEqual(times(r.data),[420,420]);assert.equal(r.data.entries[0].date,'2027-03-01');
 r=revert(r.data,r.others.find(u=>u.at===3)!,[A]);assert.deepEqual(times(r.data),[360,360]);
 // Reverting the answer that added the gym means a later revert can't bring it back.
 r=revert(d.data,A,[B,C,D]);r=revert(r.data,r.others.find(u=>u.at===4)!,r.others.filter(u=>u.at!==4));assert.deepEqual(times(r.data),[]);
 // What the person did since then is kept.
 const ticked={...b.data,entries:b.data.entries.map(e=>({...e,done:true,body:'note'}))};
 r=revert(ticked,B,[A]);assert.ok(r.data.entries.every(e=>e.done&&e.body==='note'));assert.deepEqual(times(r.data),[360,360]);

 // Answers accepted before undo was saved.
 const old=recover({role:'assistant',text:'',applied:true,changes:[gym]},a.data)!;
 assert.deepEqual(revert(a.data,old).data.entries,[mine]);
});
test('a new chat does not send the earlier one',()=>{
 assert.deepEqual(history([{role:'user',text:'old'},{role:'assistant',text:'old'},{role:'new',text:''},{role:'user',text:'hi'}]),[{role:'user',content:'hi'}]);
});

test('the whole schedule can be cleared at once, and brought back',()=>{
 const {text,refs}=describe(data,new Date(),'2027-01-01');
 assert.ok(text.includes('\nall | every calendar entry'));
 const changes=check([{kind:'remove',ref:'all'},{kind:'move',ref:'all',start:'06:00'}],data,refs,'2027-01-01');
 assert.equal(changes.length,1);assert.equal(summary(changes[0],true).title,'Whole schedule');
 const cleared=apply(data,changes);
 assert.equal(cleared.data.entries.length,0);assert.deepEqual(cleared.data.goals,data.goals);
 assert.equal(revert(cleared.data,cleared.undo).data.entries.length,data.entries.length);
 assert.ok(!describe(cleared.data,new Date(),'2027-01-01').text.includes('WHOLE SCHEDULE'));
});
