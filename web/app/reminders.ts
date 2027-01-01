import {useCallback,useEffect,useRef,useState} from 'react';
import {clock,date,pretty,type Data,type Entry} from './model.ts';

export type ReminderStatus='loading'|'unsupported'|'install'|'blocked'|'off'|'page'|'waiting'|'on';
export type Reminder={id:string;at:number;title:string;body:string;date:string};
const offKey='planner-reminders-off',shownKey='planner-reminders-shown',endpoint='/api/planner?action=';

function remindAt(e:Entry){const d=date(e.date);d.setHours(0,e.start!-e.remind!,0,0);return d.getTime()}
/** Open reminders in time order. Times are fixed here because only the device knows its time zone. */
export function reminders(entries:Entry[],h24:boolean):Reminder[]{
 return entries.filter(e=>!e.done&&e.start!=null&&e.remind!=null)
  .map(e=>({id:e.id.slice(0,200),at:Math.floor(remindAt(e)/1000),title:e.title.slice(0,200),body:pretty(e.date,{weekday:'long',day:'numeric',month:'short'})+', '+clock(e.start!,h24),date:e.date}))
  .sort((a,b)=>a.at-b.at);
}
const supported=()=>'Notification'in window&&'serviceWorker'in navigator;
const bytes=(s:string)=>Uint8Array.from(atob(s.replace(/-/g,'+').replace(/_/g,'/')),c=>c.charCodeAt(0));
const same=(a:ArrayBuffer|null|undefined,b:Uint8Array)=>!!a&&a.byteLength===b.length&&new Uint8Array(a).every((v,i)=>v===b[i]);
async function worker(){await navigator.serviceWorker.register('/sw.js');return navigator.serviceWorker.ready}
const post=(action:string,body:unknown,method='POST')=>fetch(endpoint+action,{method,headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});

/** Keeps this browser's reminders on the server, and shows them from the page when the server can't. */
export function useReminders(data:Data,ready:boolean,account:string|null,onDay:(day:string)=>void){
 const [status,setStatus]=useState<ReminderStatus>('loading'),[version,setVersion]=useState(0);
 const openDay=useRef(onDay);openDay.current=onDay;
 const refresh=useCallback(()=>setVersion(v=>v+1),[]);

 useEffect(()=>{
  if(!('serviceWorker'in navigator))return;
  const open=(e:MessageEvent)=>{if(typeof e.data?.day==='string')openDay.current(e.data.day)};
  navigator.serviceWorker.addEventListener('message',open);
  return()=>navigator.serviceWorker.removeEventListener('message',open);
 },[]);

 useEffect(()=>{
  if(!ready)return;
  if(!supported()){
   const apple=/iPhone|iPad/.test(navigator.userAgent)||(navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1);
   setStatus(apple&&!matchMedia('(display-mode: standalone)').matches?'install':'unsupported');return;
  }
  if(Notification.permission==='denied'){setStatus('blocked');return}
  if(Notification.permission!=='granted'||localStorage.getItem(offKey)){setStatus('off');return}
  let stale=false;
  const timer=setTimeout(async()=>{
   try{
    const registration=await worker();
    if(!account||!('pushManager'in registration)){if(!stale)setStatus('page');return}
    const info=await fetch(endpoint+'push',{cache:'no-store'});
    if(!info.ok)throw Error();
    const key=bytes((await info.json()).key);
    let subscription=await registration.pushManager.getSubscription();
    if(subscription&&!same(subscription.options.applicationServerKey,key)){await subscription.unsubscribe();subscription=null}
    subscription??=await registration.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:key});
    const {keys}=subscription.toJSON(),now=Date.now()/1000;
    const saved=await post('push',{endpoint:subscription.endpoint,p256dh:keys?.p256dh,auth:keys?.auth,reminders:reminders(data.entries,data.settings.h24).filter(r=>r.at>now).slice(0,200)},'PUT');
    if(!saved.ok)throw Error();
    const {running}=await saved.json();
    if(!stale)setStatus(running?'on':'waiting');
   }catch{if(!stale)setStatus(account?'waiting':'page')}
  },1200);
  return()=>{stale=true;clearTimeout(timer)};
 },[ready,account,data.entries,data.settings.h24,version]);

 // A page left open should notice when the server starts sending, or comes back online.
 useEffect(()=>{
  if(status!=='waiting')return;
  const timer=setInterval(refresh,120000);window.addEventListener('online',refresh);
  return()=>{clearInterval(timer);window.removeEventListener('online',refresh)};
 },[status,refresh]);

 useEffect(()=>{
  if(status!=='page'&&status!=='waiting')return;
  async function check(){
   const now=Date.now()/1000;let shown:string[]=[];
   try{shown=JSON.parse(localStorage.getItem(shownKey)??'[]')}catch{/* Start again. */}
   // Sleeping tabs wake late, so anything from the last ten minutes still counts.
   const due=reminders(data.entries,data.settings.h24).filter(r=>r.at<=now&&r.at>now-600&&!shown.includes(r.id+'@'+r.at));
   if(!due.length)return;
   localStorage.setItem(shownKey,JSON.stringify([...shown,...due.map(r=>r.id+'@'+r.at)].slice(-100)));
   const registration=await worker();
   for(const r of due)await registration.showNotification(r.title,{body:r.body,tag:r.id,icon:'/icon-192.png',data:{day:r.date}});
  }
  const run=()=>{void check().catch(()=>{})};
  run();const timer=setInterval(run,10000);document.addEventListener('visibilitychange',run);
  return()=>{clearInterval(timer);document.removeEventListener('visibilitychange',run)};
 },[status,data.entries,data.settings.h24]);

 /** Must start from a tap: browsers only ask for permission then. */
 async function enable(){
  if(!supported())return;
  localStorage.removeItem(offKey);
  if(Notification.permission==='default')await Notification.requestPermission();
  refresh();
 }
 async function forget(){
  if(!supported())return;
  const subscription=await(await navigator.serviceWorker.getRegistration())?.pushManager?.getSubscription();
  if(!subscription)return;
  await post('push-remove',{endpoint:subscription.endpoint}).catch(()=>{});
  await subscription.unsubscribe();
 }
 async function disable(){localStorage.setItem(offKey,'1');setStatus('off');await forget()}
 /** Returns what went wrong, or nothing. */
 async function test():Promise<string|undefined>{
  const registration=await worker();
  const subscription=status==='page'?null:await registration.pushManager?.getSubscription();
  if(!subscription){await registration.showNotification('2027 Planner',{body:'Notifications are working.',tag:'test',icon:'/icon-192.png'});return}
  const response=await post('push-test',{endpoint:subscription.endpoint});
  if(!response.ok)return (await response.json().catch(()=>null))?.error??'The test couldn’t be sent.';
 }
 const asked=()=>!supported()||Notification.permission!=='default'||!!localStorage.getItem(offKey);
 return {status,enable,disable,forget,test,asked};
}
export type Reminders=ReturnType<typeof useReminders>;
