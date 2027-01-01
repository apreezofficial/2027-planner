'use client';
import {useEffect,useMemo,useRef,useState,type Dispatch,type FormEvent,type ReactNode,type SetStateAction} from 'react';
import {ArrowUp,Check,History,RotateCcw,Undo2} from 'lucide-react';
import {today,type Data} from './model.ts';
import {apply,chatStart,check,describe,history,recover,revert,summary,type Message,type Undo} from './planning.ts';

const chatKey='planner-2027-chat-v2';
const starters=['Plan my week','Build me a routine','Break down a goal','What am I falling behind on?'];

/** Deletes the chats saved in this browser. */
export const forgetChats=()=>{for(const k of Object.keys(localStorage))if(k.startsWith('planner-2027-chat'))localStorage.removeItem(k)};

export function Plan({data,setData,account,signIn,onExpired,onAdded}:{data:Data;setData:Dispatch<SetStateAction<Data>>;account:string|null;signIn:ReactNode;onExpired:()=>void;onAdded:(changed:Data)=>void}){
 const [messages,setMessages]=useState<Message[]>([]),[draft,setDraft]=useState(''),[busy,setBusy]=useState(false),[error,setError]=useState(''),[earlier,setEarlier]=useState(false);
 const loaded=useRef(''),end=useRef<HTMLDivElement>(null),thread=useRef<HTMLDivElement>(null);
 // Kept per account, so one person's chat never shows for the next on a shared browser.
 const key=account?chatKey+':'+account:'';
 useEffect(()=>{let saved:Message[]=[];if(key)try{saved=JSON.parse(localStorage.getItem(key)??'[]')}catch{/* Start fresh. */}loaded.current='';setMessages(Array.isArray(saved)?saved:[]);setError('')},[key]);
 useEffect(()=>{if(!key)return;if(loaded.current!==key){loaded.current=key;return}for(const keep of [150,40,10])try{localStorage.setItem(key,JSON.stringify(messages.slice(-keep)));return}catch{/* Full: keep fewer. The chat still works unsaved. */}},[key,messages]);
 useEffect(()=>{const last=thread.current?.querySelector('.plan-message:nth-last-child(1 of .plan-message)');
  // Start a long answer at its first line, not at the end of its list.
  if(!busy&&last?.classList.contains('assistant'))last.scrollIntoView({block:'start'});else end.current?.scrollIntoView({block:'end'})},[messages.length,busy]);

 async function send(text:string){
  text=text.trim().slice(0,6000);if(!text||busy)return;
  const next:Message[]=[...messages,{role:'user',text}];
  setMessages(next);setDraft('');setError('');setBusy(true);
  try{
   const now=today(),{text:context,refs}=describe(data,new Date(),now,Math.max(2500,6500-text.length));
   const response=await fetch('/api/planner?action=plan',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({context,messages:history(next)})});
   const body=await response.json().catch(()=>null);
   if(response.status===401){onExpired();throw Error('Your session ended. Sign in again.')}
   if(!response.ok||typeof body?.reply!=='string')throw Error(body?.error??'The AI couldn’t be reached. Try again.');
   setMessages([...next,{role:'assistant',text:body.reply,changes:check(body.changes??[],data,refs,now)}]);
  }catch(e){
   setMessages(messages);setDraft(text);
   setError(!navigator.onLine?'You’re offline.':e instanceof Error?e.message:'The AI couldn’t be reached. Try again.');
  }finally{setBusy(false)}
 }
 const start=chatStart(messages);
 const undos=useMemo(()=>messages.map(m=>m.applied?m.undo??recover(m,data):null),[messages,data]);
 const edit=(i:number,patch:Partial<Message>)=>setMessages(all=>all.map((m,j)=>j===i?{...m,...patch}:m));
 function accept(i:number){
  const m=messages[i],chosen=(m.changes??[]).filter((_,j)=>!m.skipped?.includes(j));
  const result=apply(data,chosen,Math.max(Date.now(),...messages.map(x=>(x.undo?.at??0)+1)));setData(result.data);edit(i,{applied:true,undo:result.undo});onAdded(result.data);
 }
 function undo(i:number){
  const u=undos[i];if(!u)return;
  const result=revert(data,u,messages.flatMap((m,j)=>m.undo&&j!==i?[m.undo]:[])),left=new Map<number,Undo>(result.others.map(x=>[x.at,x]));
  setData(result.data);
  setMessages(all=>all.map((m,j)=>j===i?{...m,applied:false,undo:undefined}:m.undo?{...m,undo:left.get(m.undo.at)}:m));
 }
 const submit=(e:FormEvent)=>{e.preventDefault();void send(draft)};

 if(!account)return <section className="surface plan-gate"><h2>Plan with AI</h2>{signIn}</section>;
 return <div className="plan">
  <div ref={thread} className="plan-thread" role="log" aria-live="polite">
   {start>0&&!earlier&&<button className="quiet-button plan-earlier" onClick={()=>setEarlier(true)}><History size={13}/> Earlier chats</button>}
   {messages.length===start&&<div className="plan-start"><h2>What are we planning?</h2><div>{starters.map(s=><button key={s} className="secondary" onClick={()=>send(s)}>{s}</button>)}</div></div>}
   {messages.map((m,i)=>i<start&&!earlier?null:m.role==='new'?<hr key={i}/>:<div key={i} className={'plan-message '+m.role}>
    <p>{m.text}</p>
    {!!m.changes?.length&&<div className="plan-changes">
     {m.changes.map((c,j)=>{const s=summary(c,data.settings.h24),on=!m.skipped?.includes(j);return <button key={j} type="button" role="checkbox" aria-checked={on} disabled={m.applied} onClick={()=>edit(i,{skipped:on?[...(m.skipped??[]),j]:m.skipped?.filter(n=>n!==j)})}>
      <span className={'check '+(on?'checked':'')}>{on&&<Check size={13}/>}</span><span><strong>{s.title}</strong><small>{s.detail}</small></span>
     </button>})}
     <div className="plan-actions">{m.applied?<><span><Check size={15}/> Added</span>{undos[i]&&<button className="quiet-button" onClick={()=>undo(i)}><Undo2 size={14}/> Revert</button>}</>:<button className="primary" disabled={m.skipped?.length===m.changes.length} onClick={()=>accept(i)}>Add to planner</button>}</div>
    </div>}
   </div>)}
   {busy&&<div className="plan-message assistant thinking" aria-label="Thinking"><i/><i/><i/></div>}
   {error&&<p className="sign-in-error" role="alert">{error}</p>}
   <div ref={end}/>
  </div>
  <form className="plan-composer" onSubmit={submit}>
   <textarea rows={1} value={draft} maxLength={6000} placeholder="Talk through your plans…" aria-label="Message" onChange={e=>setDraft(e.target.value)} onKeyDown={e=>{if(e.key==='Enter'&&!e.shiftKey&&!e.nativeEvent.isComposing){e.preventDefault();void send(draft)}}}/>
   <button className="primary" aria-label="Send" disabled={busy||!draft.trim()}><ArrowUp size={19}/></button>
  </form>
  <div className="plan-note"><span>Your message and a summary of your planner go to Groq.</span>{messages.length>start&&<button className="quiet-button" disabled={busy} onClick={()=>{setMessages([...messages,{role:'new',text:''}]);setEarlier(false);setError('')}}><RotateCcw size={12}/> New chat</button>}</div>
 </div>;
}
