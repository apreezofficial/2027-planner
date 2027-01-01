// Shows reminders sent by the server, even when the planner is closed.
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('push',e=>{
 let m={};try{m=e.data.json()}catch{/* Something must still be shown, or browsers withdraw permission. */}
 e.waitUntil(self.registration.showNotification(m.title||'2027 Planner',{body:m.body||'',tag:m.tag||'planner',icon:'/icon-192.png',data:{day:m.date||null}}));
});
self.addEventListener('notificationclick',e=>{
 e.notification.close();
 const day=e.notification.data?.day;
 e.waitUntil((async()=>{
  const open=(await self.clients.matchAll({type:'window',includeUncontrolled:true}))[0];
  if(open){if(day)open.postMessage({day});return open.focus()}
  return self.clients.openWindow(day?'/?day='+day:'/');
 })());
});
