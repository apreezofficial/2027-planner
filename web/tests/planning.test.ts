import {test} from 'node:test';
import assert from 'node:assert/strict';
import {initial,validate,type Data} from '../app/model.ts';
import {apply,check,describe,history,revert,summary} from '../app/planning.ts';
import {reminders} from '../app/reminders.ts';

const today='2027-01-01';
const data:Data={...initial,
 entries:[{id:'real-late',type:'task',date:'2026-12-30',title:'Renew passport'},{id:'real-gym',type:'event',date:'2027-01-04',title:'Gym',start:1080,end:1140,body:'Private note'},{id:'far',type:'task',date:'2027-06-01',title:'Exam'}],
 goals:[{id:'g',title:'Read 12 books',steps:[{title:'January',done:true},{title:'February',done:false}]}],
 habits:[{id:'h',name:'Read',days:[1,2,3,4,5],log:['2026-12-31']}]};
const seen=describe(data,new Date(2027,0,1,9,5),today);
const run=(...c:unknown[])=>check(c,data,seen.refs,today);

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
 assert.deepEqual(c.items.map(e=>e.date),['2027-01-04','2027-01-06','2027-01-08','2027-01-11','2027-01-13','2027-01-15']);
 assert.equal(c.items[0].start,390);
 assert.match(summary(c,true).detail,/Mon Wed Fri.*6×.*06:30 – 07:00 · reminder/);
});
test('suggestions that make no sense are dropped',()=>{
 assert.deepEqual(run(null,{kind:'entry',title:'Past',date:'2026-12-28'},{kind:'entry',title:'Bad',date:'2027-02-30'},{kind:'entry',title:'',date:today},{kind:'delete',title:'x',date:today},{kind:'move',ref:'e99',date:today},{kind:'done',ref:'e2'},{kind:'habit',title:'read'},{kind:'goal',title:'Read 12 books'},{kind:'entry',title:'gym',date:'2027-01-04',start:'18:00'}),[]);
 const [c]=run({kind:'entry',title:'Odd times',date:today,start:'25:00',end:'09:00',remind:10});
 assert.ok(c.kind==='entry'&&c.items[0].start===undefined&&c.items[0].end===undefined&&c.items[0].remind===undefined);
});
test('adding and undoing leaves the planner valid and as it was',()=>{
 const changes=run({kind:'done',ref:'e1'},{kind:'move',ref:'e2',date:'2027-01-05',start:'17:00'},{kind:'habit',title:'Stretch',days:[]},{kind:'goal',title:'Save',month:3,steps:['Open account']},{kind:'entry',type:'task',title:'Budget',date:'2027-01-02'});
 assert.equal(changes.length,5);
 const result=apply(data,changes);validate(JSON.parse(JSON.stringify(result.data)));
 const gym=result.data.entries.find(e=>e.id==='real-gym')!;
 assert.deepEqual([gym.date,gym.start,gym.end],['2027-01-05',1020,1080]);
 assert.ok(result.data.entries.find(e=>e.id==='real-late')!.done);
 assert.deepEqual(revert(result.data,result.undo),data);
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
