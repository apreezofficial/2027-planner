'use client';
import {useEffect,useId,useRef,useState,type CSSProperties,type KeyboardEvent,type PointerEvent,type ReactNode} from 'react';
import {CalendarDays,ChevronDown,ChevronLeft,ChevronRight,Check,Clock,Minus,Plus,SlidersHorizontal} from 'lucide-react';
import {add,clock,date,days,first,key,last,months,pretty,today,week} from './model';

export function calendarDays(year:number,month:number,sunday:boolean){
 const start=week(key(new Date(year,month,1)),sunday);
 const result:string[]=[];
 const end=key(new Date(year,month+1,0));
 for(let d=start;;d=add(d,1)){result.push(d);if(d>=end&&result.length%7===0)break}
 return result;
}

function useDismiss(open:boolean,close:()=>void,root:React.RefObject<HTMLDivElement|null>){
 useEffect(()=>{
  if(!open)return;
  function outside(e:globalThis.PointerEvent){if(root.current&&!root.current.contains(e.target as Node))close()}
  document.addEventListener('pointerdown',outside);
  return()=>document.removeEventListener('pointerdown',outside)
 },[open,close,root]);
}

export function DatePicker({value,onChange,sunday=false,compact=false,children,label='Date'}:{value:string;onChange:(value:string)=>void;sunday?:boolean;compact?:boolean;children?:ReactNode;label?:string}){
 const root=useRef<HTMLDivElement>(null), trigger=useRef<HTMLButtonElement>(null);
 const [open,setOpen]=useState(false),[page,setPage]=useState(value.slice(0,7)),[focused,setFocused]=useState(value),[monthMode,setMonthMode]=useState(false);
 const [year,month]=page.split('-').map(Number);
 const popupId=useId();
 const close=()=>setOpen(false);
 useDismiss(open,close,root);
 function show(){setPage(value.slice(0,7));setFocused(value);setMonthMode(false);setOpen(!open)}
 function changeMonth(offset:number){const next=key(new Date(year,month-1+offset,1)).slice(0,7);if(next<first.slice(0,7)||next>last.slice(0,7))return;setPage(next);setFocused(next===first.slice(0,7)?first:next+'-01');setMonthMode(false)}
 function pick(day:string){if(day<first||day>last)return;onChange(day);setOpen(false);trigger.current?.focus()}
 function keyboard(e:KeyboardEvent<HTMLDivElement>){
  const offsets:Record<string,number>={ArrowLeft:-1,ArrowRight:1,ArrowUp:-7,ArrowDown:7};
  if(e.key==='Escape'&&open){e.stopPropagation();close();trigger.current?.focus();return}
  if(!open||!(e.key in offsets)||!(e.target as HTMLElement).classList.contains('picker-day'))return;
  e.preventDefault();e.stopPropagation();const next=add(focused,offsets[e.key]);if(next<first||next>last)return;
  setFocused(next);setPage(next.slice(0,7));requestAnimationFrame(()=>root.current?.querySelector<HTMLElement>('[data-date="'+next+'"]')?.focus());
 }
 return <div ref={root} className={'date-control '+(compact?'compact-picker':'')} onKeyDown={keyboard}>
  {!compact&&<span className="field-label">{label}</span>}
  <button ref={trigger} className="picker-trigger" type="button" onClick={show} aria-expanded={open} aria-controls={open?popupId:undefined} aria-label={compact?'Choose date':label+': '+pretty(value,{dateStyle:'long'})}>
   {!compact&&<CalendarDays size={18}/>}<span>{children??pretty(value,{weekday:'short',month:'short',day:'numeric',year:'numeric'})}</span><ChevronDown size={15} className={open?'turned':''}/>
  </button>
  {open&&<div className="picker-popover date-popover" id={popupId} role="group" aria-label="Choose a date">
    <div className="picker-heading"><button type="button" className="picker-icon" onClick={()=>changeMonth(-1)} disabled={page===first.slice(0,7)} aria-label="Previous month"><ChevronLeft size={19}/></button><button className="month-chooser" type="button" aria-label="Choose month" aria-expanded={monthMode} onClick={()=>setMonthMode(!monthMode)}><strong>{pretty(page+'-01',{month:'long',year:'numeric'})}</strong><ChevronDown size={13}/></button><button type="button" className="picker-icon" onClick={()=>changeMonth(1)} disabled={page===last.slice(0,7)} aria-label="Next month"><ChevronRight size={19}/></button></div>
    {monthMode?<div className="picker-months">{months.map((m,i)=>{const p='2027-'+String(i+1).padStart(2,'0');return <button type="button" key={m} className={page===p?'chosen':''} onClick={()=>{setPage(p);setFocused(p+'-01');setMonthMode(false)}}>{m.slice(0,3)}</button>})}</div>:<div className="picker-grid">{(sunday?['Sun',...days.slice(0,6)]:days).map(d=><span className="picker-weekday" key={d}>{d.slice(0,2)}</span>)}{calendarDays(year,month-1,sunday).map(d=><button type="button" className={'picker-day '+(d===value?'chosen ':'')+(d===today()?'now ':'')+(!d.startsWith(page)?'muted-day':'')} key={d} data-date={d} disabled={d<first||d>last} aria-label={pretty(d,{dateStyle:'full'})} aria-pressed={d===value} onFocus={()=>setFocused(d)} onClick={()=>pick(d)}>{date(d).getDate()}</button>)}</div>}
    <div className="picker-footer"><button type="button" className="quiet-button" onClick={()=>pick(today())}>Today</button><button type="button" className="quiet-button" onClick={()=>{setPage('2027-01');setFocused('2027-01-01');setMonthMode(false)}}>Jan 2027</button></div>
  </div>}
 </div>
}

export function TimePicker({label,value,onChange,h24=false,allowEnd=false}:{label:string;value?:number;onChange:(n?:number)=>void;h24?:boolean;allowEnd?:boolean}){
 const root=useRef<HTMLDivElement>(null),trigger=useRef<HTMLButtonElement>(null);
 const [open,setOpen]=useState(false),[draft,setDraft]=useState(value??540);
 const [hourText,setHourText]=useState(''),[minuteText,setMinuteText]=useState('');
 const popupId=useId();
 useDismiss(open,()=>setOpen(false),root);
 const hour=Math.floor(draft/60),minute=draft%60;
 function update(n:number){const next=Math.min(allowEnd?1440:1439,Math.max(0,n));setDraft(next);const h=Math.floor(next/60);setHourText(String(h24?h:(h%12||12)).padStart(2,'0'));setMinuteText(String(next%60).padStart(2,'0'))}
 function fromFields(h:string,m:string,pm=hour>=12&&hour<24){if(h.trim()===''||m.trim()==='')return null;const hh=Number(h),mm=Number(m);if(!Number.isInteger(hh)||!Number.isInteger(mm)||mm<0||mm>59||hh<(h24?0:1)||hh>(h24?(allowEnd?24:23):12)||(hh===24&&mm!==0))return null;return (h24?hh:hh%12+(pm?12:0))*60+mm}
 function apply(n?:number){onChange(n);setOpen(false);trigger.current?.focus()}
 const parsed=fromFields(hourText,minuteText);
 const display=(n:number)=>n===1440?(h24?'24:00':'12:00 AM (+1)'):clock(n,h24);
 return <div className="time-control" ref={root} onKeyDown={e=>{if(e.key==='Escape'&&open){e.stopPropagation();setOpen(false);trigger.current?.focus()}if(e.key==='Enter'&&open&&(e.target as HTMLElement).tagName==='INPUT'){e.preventDefault();e.stopPropagation();if(parsed!=null)apply(draft===1440?1440:parsed)}}}><span className="field-label">{label}</span><button ref={trigger} type="button" className="picker-trigger" aria-expanded={open} aria-controls={open?popupId:undefined} aria-label={label+': '+(value==null?'Not set':display(value))} onClick={()=>{update(value??540);setOpen(!open)}}><Clock size={17}/><span>{value==null?'Not set':display(value)}</span><ChevronDown size={15}/></button>
 {open&&<div className="picker-popover time-popover" id={popupId} role="group" aria-label={'Set '+label.toLowerCase()}><div className="time-fields"><div><button type="button" className="picker-icon" aria-label="Increase hour" onClick={()=>update(draft+60)}><Plus size={16}/></button><input aria-label={label+' hour'} inputMode="numeric" maxLength={2} value={hourText} onChange={e=>{const v=e.target.value.replace(/\D/g,'');setHourText(v);const n=fromFields(v,minuteText);if(n!=null)setDraft(n)}}/><button type="button" className="picker-icon" aria-label="Decrease hour" onClick={()=>update(draft-60)}><Minus size={16}/></button></div><span>:</span><div><button type="button" className="picker-icon" aria-label="Increase minute" onClick={()=>update(draft+5)}><Plus size={16}/></button><input aria-label={label+' minute'} inputMode="numeric" maxLength={2} value={minuteText} onChange={e=>{const v=e.target.value.replace(/\D/g,'');setMinuteText(v);const n=fromFields(hourText,v);if(n!=null)setDraft(n)}}/><button type="button" className="picker-icon" aria-label="Decrease minute" onClick={()=>update(draft-5)}><Minus size={16}/></button></div>{!h24&&<div className="meridiem">{[false,true].map(pm=><button type="button" key={String(pm)} className={(hour>=12&&hour<24)===pm?'active':''} onClick={()=>{const n=fromFields(hourText,minuteText,pm);if(n!=null)update(n)}}>{pm?'PM':'AM'}</button>)}</div>}</div>
 <div className="time-presets">{[480,540,720,1020,...(allowEnd?[1440]:[])].map(n=><button type="button" key={n} className={n===draft?'active':''} onClick={()=>update(n)}>{display(n)}</button>)}</div><div className="picker-footer"><button type="button" className="quiet-button" onClick={()=>apply(undefined)}>Clear</button><button type="button" className="primary" disabled={parsed==null&&draft!==1440} onClick={()=>apply(draft===1440?1440:parsed??draft)}>Set time</button></div></div>}
 </div>
}

type HSV={h:number;s:number;v:number};
function toHsv(hex:string):HSV{const [r,g,b]=[1,3,5].map(i=>parseInt(hex.slice(i,i+2),16)/255);const max=Math.max(r,g,b),min=Math.min(r,g,b),d=max-min;let h=0;if(d){h=max===r?((g-b)/d)%6:max===g?(b-r)/d+2:(r-g)/d+4;h=(h*60+360)%360}return {h,s:max?d/max:0,v:max}}
function toHex({h,s,v}:HSV){const c=v*s,x=c*(1-Math.abs((h/60)%2-1)),m=v-c;const rgb=h<60?[c,x,0]:h<120?[x,c,0]:h<180?[0,c,x]:h<240?[0,x,c]:h<300?[x,0,c]:[c,0,x];return '#'+rgb.map(n=>Math.round((n+m)*255).toString(16).padStart(2,'0')).join('')}
export function ColorMixer({value,onChange}:{value:string;onChange:(hex:string)=>void}){
 const [hsv,setHsv]=useState(()=>toHsv(value)),[hexText,setHexText]=useState(value.toUpperCase());const emitted=useRef(value.toLowerCase());
 useEffect(()=>{if(value.toLowerCase()!==emitted.current){setHsv(toHsv(value));setHexText(value.toUpperCase());emitted.current=value.toLowerCase()}},[value]);
 function update(next:HSV){setHsv(next);const hex=toHex(next);emitted.current=hex;setHexText(hex.toUpperCase());onChange(hex)}
 function pad(e:PointerEvent<HTMLDivElement>){const rect=e.currentTarget.getBoundingClientRect();update({...hsv,s:Math.max(0,Math.min(1,(e.clientX-rect.left)/rect.width)),v:1-Math.max(0,Math.min(1,(e.clientY-rect.top)/rect.height))})}
 const color=toHex(hsv);
 return <div className="color-mixer"><div className="color-pad" style={{'--hue':'hsl('+hsv.h+' 100% 50%)'} as CSSProperties} role="group" aria-label="Colour saturation and brightness" onPointerDown={e=>{e.currentTarget.setPointerCapture(e.pointerId);pad(e)}} onPointerMove={e=>{if(e.currentTarget.hasPointerCapture(e.pointerId))pad(e)}}><span style={{left:hsv.s*100+'%',top:(1-hsv.v)*100+'%',background:color}}/></div><input type="range" className="hue-slider" aria-label="Hue" min={0} max={359} value={Math.round(hsv.h)} onChange={e=>update({...hsv,h:Number(e.target.value)})}/><div className="color-value"><div className="color-preview" style={{background:color}}/><label>HEX<input aria-label="Hex colour" value={hexText} maxLength={7} onChange={e=>{const raw=e.target.value.toUpperCase();setHexText(raw);const v=raw.startsWith('#')?raw:'#'+raw;if(/^#[0-9A-F]{6}$/.test(v)){const normalized=v.toLowerCase();setHsv(toHsv(normalized));emitted.current=normalized;onChange(normalized)}}} onBlur={()=>setHexText(emitted.current.toUpperCase())}/></label></div><div className="color-range-row"><label>Saturation <input aria-label="Saturation" type="range" min={0} max={100} value={Math.round(hsv.s*100)} onChange={e=>update({...hsv,s:Number(e.target.value)/100})}/></label><label>Brightness <input aria-label="Brightness" type="range" min={0} max={100} value={Math.round(hsv.v*100)} onChange={e=>update({...hsv,v:Number(e.target.value)/100})}/></label></div></div>
}

export function ColourPicker({presets,value,onPreset,onCustom}:{presets:string[];value:string;onPreset:(i:number)=>void;onCustom:(hex:string)=>void}){
 const [expanded,setExpanded]=useState(false);
 const isCustom=!presets.some(c=>c.toLowerCase()===value.toLowerCase());
 return <div className="colour-field"><div className="swatches custom-swatches">{presets.map((c,i)=><button type="button" key={i} style={{background:c}} className={value.toLowerCase()===c.toLowerCase()?'picked':''} aria-label={'Colour '+c} aria-pressed={value.toLowerCase()===c.toLowerCase()} onClick={()=>onPreset(i)}>{value.toLowerCase()===c.toLowerCase()&&<Check size={15}/>}</button>)}<button type="button" className={'mix-button '+(isCustom?'custom-chosen':'')} style={isCustom?{background:value}:undefined} title={isCustom?value.toUpperCase():'Mix a custom colour'} aria-expanded={expanded} aria-label="Custom colour" onClick={()=>setExpanded(!expanded)}><SlidersHorizontal size={17}/></button></div>{expanded&&<ColorMixer value={value} onChange={onCustom}/>}</div>
}
