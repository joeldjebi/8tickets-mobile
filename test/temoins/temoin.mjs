// node test/temoins/temoin.mjs test/temoins/salles.json : à relancer si le moteur du site change.
// Témoin : ce que le moteur du site calcule, pour comparer avec celui de l'app.
import fs from 'fs';
const R='/Users/macbookpro/Documents/BG/8TICKETS/apps/';
const {Hall}=await import(R+'web/src/site/hall.js');
const lire=f=>JSON.parse(fs.readFileSync(R+'api/seed/'+f+'.json')).plan;
const noms=['anoumabo','parc-expositions','palais-des-sports','palais-des-sports-concert','palais-des-congres'];
const plans={maquette:Hall.STANDARD};
for(const n of noms){plans[n]=lire(n);plans[n+' posé à la main']=Hall.figer(plans[n]);}
const s=structuredClone(plans.anoumabo);s.rings[1].blocks[2].sans=['2-3','2-4'];s.span=100;plans['anoumabo ouvert, sièges retirés']=s;
plans.debout={rings:[{blocks:[{id:'Fosse',capacity:400},{id:'Or',capacity:90}]},{blocks:[{id:'A',rows:[20,30]}]}]};
plans['debout, rangs droits']={rangs:'droits',scene:'halle',rings:plans.debout.rings};
const r=n=>Math.round(n*1000)/1000;
const cam=c=>[...c.e,...c.t,c.f].map(r);
const out={};
for(const [n,plan] of Object.entries(plans)){
  const zones=Object.fromEntries(plan.rings.flatMap((g,k)=>g.blocks.map((b,i)=>[b.id,(b.rows??[0]).map((_,j)=>(i+j)%7===6?-1:(k+j)%3)])));
  const h=Hall.make(3,{plan,zones});
  const P=Hall.projector(Hall.cams.vue(358,352,.4,1.2,h.u,h.arene,h.mx),179,190);
  const som=f=>r(h.S.reduce((a,s,i)=>a+f(s)*(i%97+1),0));
  out[n]={plan,zones,u:r(h.u),mx:r(h.mx),portes:h.portes.map(p=>[p.x,r(p.y),p.z,r(p.o)]),nombre:h.S.length,pris:h.S.filter(s=>s.sold).length,
    sommes:[som(s=>s.x),som(s=>s.y),som(s=>s.z),som(s=>s.o),som(s=>s.ph),som(s=>s.cat)],
    places:h.S.filter((_,i)=>i%113===0).map(s=>[s.id,s.row,s.num,r(s.x),r(s.y),r(s.z),r(s.o),s.cat,s.sold,P(s.x,s.y,s.z).map(r)]),
    blocs:h.B.map(b=>[b.id,...b.c.map(r),r(b.prof),b.free,cam(Hall.cams.bloc(b,358,352)),cam(Hall.cams.siege(b.seats[0],358,352))]),
    arene:h.arene&&{toit:r(h.arene.toit),y:r(h.arene.y),arcs:h.arene.arcs.map(a=>[a.centre,a.span,a.r0,a.r1,a.y,a.base].map(r).concat(!!a.vide))}};
}
fs.writeFileSync(process.argv[2],JSON.stringify(out));
