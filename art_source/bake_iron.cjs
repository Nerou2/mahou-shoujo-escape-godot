// node art_source/bake_iron.cjs
// Field tiles use IronArt's socket coordinates, with 2.5 pixels per world unit.
// Draw the viewer's right side first, then mirror the detachable limbs at runtime.
const fs = require('node:fs'), path = require('node:path'), z = require('node:zlib');
const N=128, frames=[], round=Math.round, {sin,cos,PI,abs}=Math;
const inks={
  ink:'13162c', carbon:'20243d', slate:'383952', steel:'656983', rim:'a4b6d0', chrome:'e0f4ff',
  deep:'1d2a50', navy:'293f78', cobalt:'365ca4', blue:'4b83cf', sky:'79b7f4', ice:'afe1ff',
  bronze:'9c372c', red:'f45a27', fire:'ff9834', sun:'ffdb57', hot:'fff7ae',
  hairline:'54496d', shadow:'756e99', ash:'9c97c2', lilac:'c2bedf', pearl:'e2e0f4', snow:'fffbff',
  umber:'693643', rose:'b6676b', blush:'eb9389', tan:'f3ada1', skin:'ffd1bc', silk:'ffe5d1'
};
let grid,ox,oy,s;
function origin(x=0,y=0,sign=1){ox=64+x;oy=64+y;s=sign}
function dot(c,x,y){
  const col=round(ox+s*x), row=round(oy+y);
  if(!inks[c] || col<1 || col>=N-1 || row<1 || row>=N-1) throw Error([frames.length,c,col,row]);
  grid[row][col]=c;
}
function rect(c,x,y,w,h){
  for(let j=0;j<h;j++)for(let i=0;i<w;i++)dot(c,x+i,y+j);
}
function line(c,...v){
  for(let i=2;i<v.length;i+=2){
    const x=v[i-2],y=v[i-1],dx=v[i]-x,dy=v[i+1]-y,n=Math.max(1,Math.ceil(abs(dx)),Math.ceil(abs(dy)));
    for(let k=0;k<=n;k++)dot(c,x+k*dx/n,y+k*dy/n);
  }
}
function poly(c,...v){
  const ys=v.filter((_,i)=>i%2);
  for(let y=Math.ceil(Math.min(...ys));y<=Math.max(...ys);y++){
    let cuts=[];
    for(let i=0;i<v.length;i+=2){
      let j=(i+2)%v.length,a=v[i+1],b=v[j+1];
      if((y<a)!=(y<b))cuts.push(v[i]+(y-a)*(v[j]-v[i])/(b-a));
    }
    cuts.sort((a,b)=>a-b);
    for(let i=0;i<cuts.length;i+=2)for(let x=Math.ceil(cuts[i]);x<=cuts[i+1];x++)dot(c,x,y);
  }
  line(c,...v,v[0],v[1]);
}
function oval(c,x,y,w,h=w){
  for(let j=-h;j<=h;j++){
    let a=round(w*Math.sqrt(1-j*j/(h*h)));
    rect(c,x-a,y+j,2*a+1,1);
  }
}
function tile(draw){
  grid=Array.from({length:N},()=>Array(N).fill(null));
  origin();
  draw();
  const edged=grid.map((row,y)=>row.map((c,x)=>c||(
    row[x-1]||row[x+1]||grid[y-1]?.[x]||grid[y+1]?.[x]?'ink':null)));
  frames.push(edged);
}
function turbine(x,y,r){
  oval('ink',x,y,r+2);
  oval('steel',x,y,r+1);
  oval('rim',x,y-1,r);
  oval('bronze',x,y,r-1);
  oval('red',x,y,r-2);
  for(let i=0;i<8;i++){
    let a=i*PI/4;
    line('fire',x+cos(a)*2,y+sin(a)*2,x+cos(a+.35)*(r-2),y+sin(a+.35)*(r-2));
  }
  oval('sun',x,y,2);
  rect('hot',x-1,y-1,2,2);
  line('chrome',x-r+1,y-3,x-r+3,y-5);
}
// Hinged blue pauldrons. The reactor travels round the casing and disappears aft.
function shoulder(yaw,side){
  const f=cos(yaw), t=sin(yaw)*side;
  const x=round(3-7*t), y=round(1+2*abs(t));
  oval('carbon',0,1,13,13);
  poly('navy',-13,-8,-9,-15,0,-18,9,-14,17,-3,18,1,11,8,8,17,5,15,1,7,-9,4,-15,8,-14,-1);
  poly('cobalt',-14,-6,-9,-14,0,-18,10,-13,17,-3,6,-5,-5,-2,-15,5);
  poly('blue',-13,-9,-6,-15,2,-16,10,-12,16,-5,7,-8,-5,-4,-14,1);
  poly('sky',-13,-9,-7,-15,1,-17,7,-15,-3,-10,-12,-6);
  poly('ice',-9,-13,-2,-17,2,-17,-5,-14,-12,-9);
  line('chrome',-6,-15,0,-17);
  line('deep',-12,-6,-2,-10,7,-15);
  line('sky',7,-13,13,-7,16,-6);
  poly('deep',-15,7,-11,-1,-5,-4,5,-4,17,0,11,6,8,16,5,13,4,6,-7,1);
  poly('cobalt',5,-3,16,-1,10,4,8,13,6,11,8,4);
  line('blue',6,-3,15,-2);
  line('navy',10,4,14,1);
  line('red',8,9,8,12);dot('sun',8,10);
  line('carbon',-12,-4,-9,-7,-6,-7);
  line('ice',-10,-4,-7,-6);
  if(f>-.2) turbine(x-2,y+2,7);
  else{
    poly('deep',x-8,0,x+4,-3,x+7,4,x-5,8);
    for(let i=0;i<3;i++)line(i===1?'fire':'steel',x-5+i*3,1-i,x-3+i*3,5-i);
  }
}
// The wrist pivot sits in the gauntlet, nine world units behind the claw target.
function fist(closed){
  poly('ink',-11,-12,-5,-14,11,-16,13,7,8,16,-9,16,-13,7);
  poly('navy',-11,-12,2,-9,10,-19,14,-7,11,8,7,13,-6,10,-13,11,-12,1);
  poly('cobalt',-11,-11,2,-8,10,-18,13,-7,8,6,5,10,-6,7,-12,9);
  poly('blue',-11,-11,-5,-9,2,-9,10,-18,7,-9,-3,-3,-6,6,-11,8);
  poly('sky',-10,-11,2,-9,9,-16,6,-10,-5,-6,-10,-9);
  line('ice',-10,-11,-5,-10,0,-10);
  line('sky',-5,-5,-9,5);
  poly('ink',11,-15,14,-8,10,4,6,-2);
  for(let i=0;i<3;i++){
    const x=11-i*2,y=-13+i*5;
    line('sun',x,y,x+2,y+5);line('fire',x-1,y+1,x+1,y+5);
  }
  line('deep',-12,8,-6,6,6,9);
  line('red',-10,5,-10,7);dot('sun',-10,5);
  poly('carbon',-10,13,-6,9,4,10,10,13,8,19,2,21,-9,18);
  line('blue',-7,12,-4,10,3,11,7,13);
  // The open hand has four separately stepped steel talons.
  for(let i=3;i>=0;i--){
    let x=-5+5*i, y=16+(i===3?-2:i===0?-1:0);
    let k=closed?-1:i-1;
    poly('ink',x-3,y,x-3+k,y+6,x-1+k,y+8,x+2+k,y+7,x+2,y);
    poly('slate',x-2,y,x+1,y,x+1+k,y+5,x-1+k,y+6);
    line(i===3?'blue':'steel',x-2,y+1,x+1,y+1);
    if(!closed) {
      poly('steel',x-2+k,y+6,x+1+k,y+6,x-3+2*k,y+12);
      line('chrome',x-2+k,y+6,x-3+2*k,y+11);
    }else line('carbon',x-2,y+4,x,y+5);
  }
  poly('ink',-11,13,-6,12,0,17,-2,21,-8,19,-11,16);
  poly('steel',-10,13,-6,13,-1,17,-4,18,-9,16);
  line('rim',-9,13,-6,13,-2,16);
  line('chrome',-8,13,-6,13);
  poly('blue',8,12,11,10,12,15,10,19,8,18);
}
function boot(){
  poly('ink',-9,-18,6,-18,8,-9,5,8,10,15,8,19,-5,19,-7,14,-6,5,-10,-9);
  poly('navy',-8,-16,6,-17,7,-8,3,8,-6,8,-7,-6);
  poly('cobalt',-7,-6,1,-3,1,6,-5,10);
  line('blue',-5,-5,-4,5);
  poly('blue',-10,-12,-7,-17,3,-14,9,-21,8,-10,3,-4,-6,-6);
  poly('sky',-8,-14,-5,-16,3,-13,8,-19,6,-13,0,-10);
  line('ice',2,-12,8,-19);
  poly('deep',-9,-11,0,-7,8,-12,5,-5,0,-3,-6,-5);
  line('red',-6,-8,-1,-5,5,-8);line('sun',-4,-8,0,-6,4,-8);
  poly('blue',-6,4,-2,7,4,4,6,9,1,12,-6,10);
  poly('navy',-5,10,2,8,8,12,9,16,5,17,-5,17);
  poly('cobalt',-4,11,2,9,7,14,5,15,-4,15);
  line('sky',-3,11,0,10,4,14);
  line('steel',-4,17,5,17,8,16);
}

// Draw facial landmarks in the same rotating frame as the parting and antennae.
function eye(x,y,d,w){
  origin(x,y,d);
  line('hairline',-2,-1,1,-2,w-1,-5);
  line('rose',-1,-1,2,-2);
  poly('snow',-1,2,1,1,w-1,0,w-1,2,w-3,4,0,4);
  rect('bronze',0,1,w-2,4);
  rect('fire',1,2,w-4,3);
  line('sun',1,4,w-4,4);
  rect('bronze',2,2,1,2);
  line('ink',-2,2,1,0,w-2,0,w+1,-1);
  line('ink',0,2,1,1,w,1);
  dot('ink',w-1,2);
  dot('snow',1,2);dot('hot',3,3);
  line('tan',1,5,w,5);
}
function fin(x,y,d,bend){
  origin(x,y,d);
  poly('ink',-3,1,-4,-5,1,-9,6+bend,-20,6+bend,-12,3,-3,1,2);
  poly('navy',-2,0,-3,-5,2,-9,6+bend,-19,5+bend,-12,2,-3);
  poly('blue',-3,-5,2,-10,6+bend,-18,3,-9,1,-6);
  line('ice',2,-10,5+bend,-17);
  line('deep',-3,-4,3,-8);
  line('red',0,-4,2,-6);dot('sun',1,-5);
  line('steel',-2,1,0,1);
}
function head(yaw){
  const t=sin(yaw), f=cos(yaw), shift=round(-10*t);
  const up=round(3*t), cy=-21+up;
  if(f>-.55)fin(-round(18*f+4*t),-19-round(t*5),-1,0);
  origin(0,cy);
  // Short silver bob, two-tone shadow under the fringe.
  oval('hairline',0,-1,19,17);oval('shadow',0,-1,18,16);
  poly('hairline',-18,-4,-17,10,-13,15,-13,12,-7,17,6,15,11,17,16,10,18,-4);
  poly('shadow',-17,-4,-16,9,-13,13,-14,7,-8,15,-2,13,6,14,11,16,16,8,17,-4);
  oval('ash',0,-2,18,16);
  oval('lilac',-1,-4,16,13);
  oval('pearl',-2,-7,13,10);
  poly('snow',-14,-8,-11,-13,-6,-16,1,-16,-5,-15,-10,-12);
  line('snow',0,-16,5,-15,10,-12);
  line('ash',-15,0,-14,-6,-10,-11);
  if(f>-.31){
    const w=round(15-7*t), left=Math.max(-17,shift-w), right=shift+w;
    origin(0,cy);
    poly('umber',left,-3,shift-1,-11,right,-4,right,7,right-4,11,shift,16,left+4,11,left,6);
    poly('tan',left+1,-2,shift,-10,right,-3,right-1,7,right-5,11,shift,15,left+3,10);
    poly('skin',left+1,0,shift-2,-7,right-2,0,right-2,7,right-5,10,shift,14,left+3,9);
    if(f>.55)eye(shift-round(6*f),cy+1,-1,round(4+3*f));
    const nearEye=shift+round(6*f);
    eye(nearEye,cy+1,1,6+round(f));
    origin(shift,cy);
    line('rose',-1,10,1,10);dot('silk',0,11);
    // Long asymmetrical centre bang curves across the brow.
    poly('shadow',-3,-12,1,-12,5,-4,3,1,4,4,2,2,1,0,-1,-7,-4,-4,-7,-2,-10,-2,-13,2,-11,-6);
    poly('lilac',-3,-14,2,-11,4,-5,2,1,3,3,2,2,-1,-9,-5,-4,-10,-3,-13,0,-10,-9);
    poly('pearl',-4,-13,0,-11,-6,-6,-11,-5,-9,-10);
    line('snow',-9,-8,-6,-10,-3,-11);
    line('pearl',0,-11,2,-8,4,-2);
    line('ash',-3,-13,1,-12,5,-8);
    line('pearl',-2,-14,-6,-13,-10,-9);
    line('snow',0,-12,2,-10,3,-7);
    line('shadow',-1,-8,0,-3,2,3,5,6,7,6);
    line('ash',0,-8,1,-3,3,2);
    if(f>.6){
      poly('ash',-15,-5,-10,-8,-13,0,-13,7,-10,10,-14,8,-16,4);
      line('pearl',-14,-5,-15,1,-14,5);
    }
    origin(0,cy);
    const edge=Math.max(right,nearEye+7);
    poly('shadow',edge-2,-9,13,-7,16,5,13,13,10,15,11,11,edge-2,14,edge,7);
    poly('ash',edge-2,-10,12,-9,15,-5,15,6,12,12,13,4,edge-1,12,edge+1,4);
    poly('lilac',edge-3,-12,8,-13,13,-8,13,-2,10,5,10,-3,edge,7,edge+1,-1);
    line('pearl',edge-3,-12,edge,-8,edge+1,-3,edge,4);
    line('snow',edge-1,-8,edge,-6);
    line('shadow',edge+2,-7,edge+4,-1,edge+3,6,edge,11);
    line('hairline',edge,-3,edge+1,3,edge-1,10);
  }else{
    for(let i=-2;i<=2;i++){
      let x=i*6;
      poly('ash',x-3,0,x+2,-5,x+4,7,x,14-abs(i),x-1,8,x-3,11);
      line('lilac',x-2,-5,x+1,-2,x+2,5,x,11);
      line('shadow',x+3,5,x+2,10,x,14-abs(i));
    }
    poly('pearl',-13,-6,-6,-14,2,-15,10,-10,13,-3,6,-6,9,1,4,-3,2,-1,-4,-4,-8,-1,-7,-5);
    line('snow',-11,-7,-7,-10,-2,-11,1,-10);
    line('lilac',-2,-14,4,-12,7,-8);
    line('snow',3,-9,7,-7);
  }
  origin(0,cy);
  line('lilac',13,-10,16,-5,17,1,16,6);
  line('ash',15,7,13,11,10,14);
  line('pearl',12,-6,14,-2,14,3);
  if(f<-.55)fin(round(15*f-5*t),-22+round(t*5),-1,0);
  for(const d of [-1,1]){
    origin(0,cy,d);
    line('shadow',17,3,17,9,16,13,12,17);
    line('lilac',17,2,16,9,13,14);
    line('ash',18,4,19,9,21,11);
    line('snow',13,-9,15,-6);
  }
  const earX=round(17*abs(f)+5*t);
  origin(earX,cy+1);
  oval('deep',0,0,3,4);oval('steel',0,0,2,3);rect('fire',0,-2,2,4);dot('sun',0,-1);
  fin(earX,cy+1,1,round(4*t));
}
function torso(yaw){
  const t=sin(yaw),f=cos(yaw),x=round(-17*t);
  for(const d of [-1,1]){
    origin(0,0,d);
    const end=round(25*abs(f)),dy=round(17*t*d*Math.sign(f));
    for(const j of [-3,1,5]){
      const cable=[8,j,16,j+3,end,j+dy-2];
      line('ink',8,j-1,16,j+2,end,j+dy-3);
      line('ink',8,j+2,16,j+5,end,j+dy);
      line('steel',...cable);
      line('rim',8,j+1,16,j+4,end,j+dy-1);
    }
  }
  origin();
  poly('ink',-11,-4,11,-4,15,8,10,18,15,29,7,35,0,36,-7,35,-15,29,-10,18,-15,8);
  for(const d of [-1,1]){
    origin(0,0,d);
    poly('slate',3,5,14,2,11,14,8,18,12,25,6,22,4,16);
    poly('navy',7,31,12,22,17,26,19,33,13,36,9,34);
    poly('blue',12,23,16,26,17,32,12,29,9,32);
    line('sky',14,26,16,30);
    // Smaller arms hang inside the two heavy external manipulators.
    poly('carbon',12,1,19,3,17,17,22,25,19,31,15,28,13,15);
    poly('skin',11,0,16,0,18,4,16,8,12,5);
    poly('navy',15,5,20,3,20,10,16,14,14,9);
    line('blue',15,6,19,4,19,7);
    line('steel',16,13,17,18);
    poly('cobalt',16,17,20,15,22,24,19,26,16,24);
    line('sky',17,18,19,17,20,19);
    line('rim',17,24,20,25);rect('slate',18,27,3,2);
  }
  if(f>.38){
    origin(round(-4*t),0);
    poly('rose',-8,4,8,4,7,17,11,26,6,32,0,30,-6,32,-11,26,-7,17);
    poly('skin',-6,8,6,8,5,17,9,25,6,30,0,28,-6,30,-9,25,-5,17);
    line('blush',0,18,0,19);
    for(const d of [-1,1]){
      origin(round(-4*t),0,d);
      poly('ink',1,4,9,-1,14,7,12,13,7,15,4,13,9,10,7,6);
      poly('tan',1,6,6,4,10,7,10,11,7,13,2,13,0,10);
      oval('skin',5,9,4,3);
      line('silk',5,7,7,7);
      line('rim',10,5,12,8,12,10);
      poly('carbon',0,26,8,20,12,22,6,29,2,33,0,33);
      line('steel',3,25,9,21);
    }
    poly('red',-3,26,3,26,0,29);line('sun',-2,26,1,26);
  }else if(f>-.38){
    poly('navy',-10,0,7,2,10,13,6,22,11,27,-7,29,-10,14);
    poly('carbon',-5,2,7,4,8,13,3,25,-2,24,-1,14);
    poly('cobalt',-10,2,-5,5,-6,12,-10,18,-13,9);
    line('sky',-10,3,-7,5,-8,10);
    for(let j=0;j<3;j++)line('steel',-1,11+j*3,5,9+j*3);
    line('fire',-8,20,-4,24);
  }else{
    rect('navy',-8,0,17,22);
    for(let j=0;j<4;j++){
      line('sky',-7,5+j*4,0,7+j*4,7,5+j*4);
      line('deep',-7,6+j*4,0,8+j*4,7,6+j*4);
    }
    rect('carbon',-2,1,5,19);rect('fire',-1,5,3,8);
    rect('sun',0,5,1,6);
  }
  if(f>.05)turbine(x,round(4*f),5);
  head(yaw);
}

// Slot zero is shared by the field guide and inspection card.
function assemble(body,arm,hand,foot,triad){
  frames.length=0;
  frames.push(null);
  tile(()=>body(0));
  tile(()=>arm(0,1));
  tile(()=>hand(false));
  tile(()=>hand(true));
  tile(foot);
  for(let i=1;i<=24;i++){
    const yaw=i*PI/24;
    tile(()=>body(yaw));
    tile(()=>arm(yaw,-1));
    tile(()=>arm(yaw,1));
  }
  if(triad)for(const pulse of [false,true])for(const k of ['volt','frost','dusk'])tile(()=>charm(k,pulse));
  frames[0]=portrait(triad);
}
function portrait(triad=false){
  const result=Array.from({length:N},()=>Array(N).fill(null));
  function place(frame,x,y,d){
    grid=frames[frame];
    for(let j=0;j<N;j++)for(let i=0;i<N;i++){
      const v=grid[j][i];
      if(v) result[y+j-64][x+d*(i-64)]=v;
    }
  }
  const cy=triad?69:56;
  for(let d of [-1,1]){
    place(5,64+(triad?16:12)*d,cy+(triad?32:40),d);
    place(2,64+34*d,cy-5,d);
    place(triad?3:4,64+38*d,cy+20,d);
  }
  place(1,64,cy,1);
  if(triad){
    place(78,18,cy-33,1);
    place(79,64,cy-53,1);
    place(80,110,cy-33,1);
  }
  return result;
}

function word(n){const b=Buffer.alloc(4); b.writeUInt32BE(n>>>0); return b}
function chunk(id,bytes){
  const data=Buffer.concat([Buffer.from(id),bytes]);
  return Buffer.concat([word(bytes.length),data,word(z.crc32(data))]);
}
function write(file){
const header=Buffer.concat([word(6*N),word(frames.length/6*N),Buffer.from([8,6,0,0,0])]);
const raw=[];
for(let f=0;f<frames.length;f+=6)for(let y=0;y<N;y++){
  const row=[0];
  for(const frame of frames.slice(f,f+6))for(const c of frame[y]){
    const n=c?parseInt(inks[c],16):0;
    row.push(n>>16,n>>8&255,n&255,c?255:0);
  }
  raw.push(Buffer.from(row));
}
const png=Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',header),
  chunk('IDAT',z.deflateSync(Buffer.concat(raw),{level:9})),chunk('IEND',Buffer.alloc(0))]);
fs.writeFileSync(path.resolve(__dirname,'../factory/art/'+file),png);
}
assemble(torso,shoulder,fist,boot,false);
write('patrol_iron.png');

// The last row contains two shimmer phases of each detachable charm.
Object.assign(inks,{
  deep:'142c40', navy:'1a4256', cobalt:'24637a', blue:'3989a0', sky:'5fb2c4', ice:'99dee6',
  tarnish:'503638', brass:'825230', ochre:'b87e3d', gold:'e4b75f', straw:'ffe298', glint:'fff7c9',
  volt:['86381e','d56a16','ffab16','ffe337','ffffa5'],
  frost:['18368b','245fcf','239eff','5befff','c1ffff'],
  dusk:['533090','261446','0e0827','9044ed','f28aff']
});
for(const k of ['volt','frost','dusk']) inks[k].forEach((v,i)=>inks[k+i]=v);
function charm(k,pulse){
  oval('ink',0,0,11);
  oval(k+0,0,0,10);
  oval(k+1,0,-1,9);
  oval(k+2,-1,-2,8,7);
  line(k+3,-9,2,-8,5,-4,8,2,9,7,6,9,2);
  line(k+4,-9,-2,-7,-6,-3,-9,2,-9,6,-7);
  if(k==='volt'){
    poly('volt1',0,-7,6,-7,2,-2,7,-2,-4,8,-2,2,-7,2);
    poly('snow',0,-7,5,-7,0,-1,5,-1,-4,8,-1,1,-6,1);
    line('volt4',3,-6,-2,0,2,0,-3,6);
    line('volt3',-9,pulse?0:-2,-14,1,-12,-3,-15,-2);
    line('glint',7,-5,12,-8,11,-4,15,-6);
  }else if(k==='frost'){
    for(let j=0;j<6;j++){
      const a=j*PI/3, x=sin(a), y=cos(a);
      line('frost4',0,0,x*7,y*7);
      for(let t of [-1,1])line('snow',4*x,4*y,5*x+2*y*t,5*y-2*x*t);
      line('snow',0,0,4*x,4*y);
    }
    oval('snow',0,0,2);
    for(let t of [-1,1]){
      poly('frost3',t*9,-3,t*14,-6,t*12,0,t*10,2);
      line('frost4',t*10,-3,t*14,-6,t*12,-2);
    }
  }else{
    oval('dusk3',0,0,8);
    oval('dusk4',-1,-1,7);
    oval('dusk2',1,-2,7);
    line('dusk3',-13,6,-10,6,-3,4,7,-1,12,-5,13,-4,12,-2,8,1);
    line('dusk4',-12,7,-6,6,5,1,11,-3);
    dot('snow',3,-5);
  }
  const x=pulse?5:-5, y=pulse?4:-6;
  line('snow',x-1,y,x+1,y);
  line('snow',x,y-1,x,y+1);
  dot(k+4,-x,-y);
  const t=pulse?1:-1;
  line(k+3,11*t,8,13*t,8);line(k+4,12*t,7,12*t,9);
  dot('snow',12*t,8);dot(k+4,-10*t,-10);
}
function automaton(yaw){
  const t=sin(yaw),f=cos(yaw),x=round(-12*t),hx=round(-6*t);
  // Scalloped cape with a ribbed motor and a glass boiler.
  oval('deep',round(5*t),8,29-round(10*t),22);
  for(const d of [-1,1]){
    origin(0,0,d);
    poly('navy',4,5,26-8*t,0,23-8*t,23,12,32,7,26);
    poly('cobalt',13,13,25-8*t,6,19-7*t,23,11,29);
    line('blue',24-8*t,8,19-7*t,21,12,27);
  }
  origin();
  oval('ink',0,21,13,9);oval('slate',0,21,10,8);
  rect('carbon',-8,18,17,7);
  for(let i=-6;i<=6;i+=4)rect('steel',i,19,2,5);
  oval('ink',0,6,18,14);
  oval('cobalt',0,6,16,13);
  oval('blue',-2,6,13,11);
  if(f>-.15){
    const r=round(5+7*Math.max(0,f));
    oval('sky',x,5,r,10);
    oval('blue',x,7,r-2,8);
    line('ice',x-r,5,x-r+1,2,x-1,-1);
    line('navy',x-r+2,11,x-2,15,x+5,14);
    oval('ice',x-2,4,3,4);
    rect('chrome',x-3,2,2,3);
    line('sky',x+2,10,x+4,9,x+4,7);
  }else{
    oval('deep',7*t,6,10,12);
    for(let i=0;i<4;i++)line('steel',7*t-6,1+3*i,7*t+6,1+3*i);
  }
  // Folds cross near the right shoulder, moving around the neck with yaw.
  const seam=round(f*11-13*t);
  poly('deep',-30,-4,-22,-12,0,-15,18,-13,29,-6,26,7,seam,0,-12,4,-25,3);
  poly('cobalt',-29,-5,-21,-11,3,-14,22,-11,28,-5,25,5,seam,-1,-9,2,-23,1);
  line('navy',seam,-6,17,0,25,3);
  poly('blue',-27,-6,-21,-10,-6,-12,seam,-9,20,-11,seam,-5,-5,0,-21,-1);
  line('sky',-24,-6,-16,-4,-7,-4,seam,-8);
  line('navy',-26,-4,-18,-2,-9,-2,seam,-7);
  line('sky',-19,-9,-14,-7,-8,-6);
  line('ice',-21,-6,-18,-5);
  oval('ink',hx,-13,10,5);
  for(let j=0;j<3;j++){
    oval('slate',hx,-14-j*3,8,2);
    line('steel',hx-6,-14-j*3,hx-2,-13-j*3);
  }
  // Cable loop behind the three-lobed mask.
  origin(hx,-25);
  for(let a=0;a<PI;a+=.06){
    const h=round(14*cos(a)),v=round(14-14*sin(a));
    oval('ink',h,v,3);oval('slate',h,v,2);dot('steel',h-1,v-1);
  }
  oval('carbon',0,0,13,11);oval('steel',0,-2,11,8);
  for(let i=0;i<4;i++)line('carbon',-10,-5+i*3,10,-5+i*3);
  if(f<-.4){
    oval('ink',8*t,0,6,7);oval('ochre',8*t,0,5,6);
    oval('brass',8*t,0,3,4);rect('carbon',8*t-1,-3,3,6);
    return;
  }
  origin(hx-round(8*t),-25);
  const w=round(15-9*t*t);
  for(const d of [-1,1]){
    origin(hx-round(8*t),-25,d);
    oval('ochre',w-4,0,5,9);
    oval('gold',w-4,-2,5,7);
    oval('straw',w-4,-4,4,5);
    line('glint',w-6,-7,w-4,-8,w-2,-7);
    line('brass',w-1,0,w+1,-1);
    poly('ochre',0,-5,w,2,w-2,7,0,13);
    poly('straw',0,-5,w-1,1,w-4,7,0,11);
    line('gold',w-1,2,w-3,5);
  }
  origin(hx-round(8*t),-25);
  oval('ochre',0,-4,7,9);oval('gold',-1,-5,6,8);
  oval('straw',0,-6,5,6);line('glint',-4,-10,-2,-12,2,-12);
  oval('ochre',0,-7,3);oval('cobalt',0,-7,2);
  rect('ice',-1,-8,2,2);
  if(f<-.1)return;
  const r=round(7-4*t*t);
  origin(hx-round(11*t),-22);
  oval('gold',0,0,r+2,8);oval('brass',0,0,r+1,7);
  oval('deep',0,0,r,7);oval('cobalt',0,0,r-1,6);
  oval('blue',0,1,r-1,5);oval('sky',0,2,r-2,4);
  line('ice',-r+2,3,0,5,r-2,3);
  oval('ice',-1,-2,2,2);rect('snow',-2,-4,2,3);
  dot('chrome',r-2,1);
}
function mantle(yaw,side){
  const d=side*cos(yaw),v=round(side*sin(yaw)*3);
  origin(0,v);
  // Brass upper arms under the wrap.
  poly('brass',-7,0,7,0,11,12,7,20,-5,23,-11,14);
  poly('gold',-4,1,5,0,9,12,4,17,-6,20,-10,13);
  poly('straw',-4,4,0,4,-4,14,-9,13);
  line('ochre',-10,13,-4,15,8,11);
  oval('brass',0,16,6,5);oval('ochre',0,15,4,4);
  line('glint',-3,14,0,12,2,13);
  origin(0,v,d<0?-1:1);
  const a=round(13-4*abs(sin(yaw)));
  poly('deep',-16,-5,-5,-8,6,-6,a,3,a-1,10,4,13,-4,11,-15,4);
  poly('cobalt',-16,-5,-5,-8,5,-6,a,3,a-2,9,4,11,-6,8,-15,4);
  poly('blue',-14,-5,-6,-7,3,-5,a-1,3,3,6,-13,1);
  line('sky',-10,-5,-4,-5,2,-3,a-1,4);
  line('navy',-10,3,2,8,a-2,8);
  line('ice',-8,-5,-5,-5);
}
function pincer(closed){
  origin();
  poly('brass',-12,2,-5,-9,6,-10,13,-3,9,6,5,9,-10,9);
  poly('ochre',-12,2,-4,-9,5,-10,12,-3,6,4,-8,8);
  poly('gold',-9,0,-4,-9,4,-9,8,-4,5,1,-8,6);
  poly('straw',-8,0,-4,-8,-1,-8,-4,1);
  line('glint',-5,-7,-8,-1);
  oval('brass',0,6,7,5);oval('ink',0,6,5,4);
  oval('ochre',0,6,3,3);rect('straw',-2,4,3,2);
  for(const d of [-1,1]){
    origin(0,0,d);
    const end=closed?1:6;
    poly('brass',1,6,8,4,12,9,12,14,end,21,end+1,14,4,11,0,10);
    poly('gold',2,6,8,5,11,9,11,14,end,20,end+3,13,5,9,1,9);
    line('straw',3,6,7,6,10,9,10,13);
    line('glint',7,6,9,8);
  }
}
function sabatons(){
  poly('brass',-11,-19,2,-18,9,-9,4,0,-7,0,-13,-12);
  poly('gold',-10,-18,0,-17,5,-10,1,-6,-6,-6);
  oval('ink',1,-5,8,7);oval('ochre',1,-5,6,5);
  poly('tarnish',-6,7,9,8,12,13,21,18,20,21,0,21,-6,19);
  poly('brass',-6,7,9,8,12,13,20,18,5,18,1,15,-6,17);
  poly('ochre',4,13,12,13,18,17,7,17);
  line('gold',9,14,14,15);
  poly('brass',-6,-7,9,-9,16,4,13,11,1,15,-10,11);
  poly('ochre',-6,-7,8,-9,15,4,11,9,1,13,-9,10);
  poly('gold',-5,-7,4,-8,9,6,1,12,-9,9);
  poly('straw',-4,-5,0,-6,2,9,-6,8);
  line('glint',-3,-4,-5,6);
  line('brass',-6,-5,1,-3,10,-6);
  line('straw',1,-2,10,-5);
}

assemble(automaton,mantle,pincer,sabatons,true);
write('patrol_iron_triad.png');
