// node tool/build_arena_sfx.cjs
// Offline foley for 全信对决. Render one PCM sprite and a seek table. All times
// in the patch definitions below are milliseconds. No DSP runs in the game.
'use strict';
const fs=require('node:fs'),path=require('node:path');
const out=path.resolve(__dirname,'../assets/games/arena');
const rate=44100,tau=Math.PI*2,samples=ms=>Math.round(ms*rate/1000);
const chunks=[],index={};
let track,seed=98765,offset=0;
function rand(){
  seed=(Math.imul(seed,1664525)+1013904223)>>>0;
  return seed/4294967296;
}
function layer(at,length,signal){
  const start=samples(at),end=Math.min(track.length,start+samples(length));
  for(let i=start;i<end;i++)track[i]+=signal((i-start)*1000/rate);
}
// Band-pass filtered air / friction, with a short linear attack and an
// exponential tail. Compensate the gain for the filter's bandwidth.
function noise(at,level,hz,q,decay,attack=.25){
  const w=tau*hz/rate,a=Math.sin(w)/(2*q),b=a/(1+a);
  const c=2*Math.cos(w)/(1+a),d=(1-a)/(1+a);
  let x1=0,x2=0,y1=0,y2=0;
  layer(at,attack+decay*6,t=>{
    const x=rand()*2-1,y=b*(x-x2)+c*y1-d*y2;
    x2=x1;x1=x;y2=y1;y1=y;
    return y*level/Math.sqrt(b)*Math.min(t/attack,1)*Math.exp(-Math.max(t-attack,0)/decay);
  });
}
// A decaying resonant mode. The initial drop models tension relaxing after
// contact; it is confined to the leading few milliseconds of a body hit.
function mode(at,level,hz,decay,drop=0,fall=7){
  const phase=rand()*tau;
  layer(at,decay*6,t=>level*Math.min(1,t/.5)*Math.exp(-t/decay)*
    Math.sin(phase+tau*(hz*t+drop*fall*(1-Math.exp(-t/fall)))/1000));
}
function patch(name,length,build){
  seed=Array.from(name).reduce((n,c)=>Math.imul(33,n)+c.charCodeAt(0),5381);
  track=new Float64Array(samples(length));build();
  // Sparse early reflections give close impacts a room without washing out
  // the next hit. High-pass DC and subsonics, then soft saturate and fade.
  const taps=[13.4,21.7,32.9,49.3,77,93.8].map(samples);
  let lp=0,peak=0,power=0;
  for(let i=track.length-1;i>=0;i--){
    for(let j=0;j<taps.length&&taps[j]<i;j++)
      track[i]+=track[i-taps[j]]*(j%2?-1:1)*.12*Math.pow(.73,j);
  }
  for(let i=0;i<track.length;i++){
    lp+=.005*(track[i]-lp);
    track[i]=(track[i]-lp)*Math.min(1,(track.length-i-1)/samples(24));
    peak=Math.max(peak,Math.abs(track[i]));
    power+=track[i]**2;
  }
  const drive=Math.min(3/peak,.18/Math.sqrt(power/track.length));
  const bytes=Buffer.alloc(track.length*2);
  for(let i=0;i<track.length;i++)bytes.writeInt16LE(Math.round(30000*Math.tanh(track[i]*drive)),2*i);
  index[name]=[offset/rate,track.length/rate];
  chunks.push(bytes,Buffer.alloc(samples(12)*2));
  offset+=track.length+samples(12);
}
function crack(t,v=1){
  noise(t,.86*v,2900,.95,3);noise(t+1,.6*v,1220,1.1,10);
  noise(t+2,.38*v,6100,1.5,7);noise(t+7,.39*v,560,1.6,12);
}
function body(t,hz,v=1){
  mode(t,.93*v,hz,47,hz*1.95,9);mode(t+2,.46*v,hz*1.79,25,190,12);
  noise(t,.69*v,hz*2.8,1.45,22);noise(t+4,.6*v,hz*1.34,2,31);
  noise(t+9,.37*v,760,1.5,18);
}
function grit(t,n,span,hz,g){
  for(let j=0;j<n;j++){
    const u=rand();
    noise(t+span*u,g*(1-u*.77)*(.5+rand()),hz*(.6+rand()),1+rand()*4,.8+rand()*6);
  }
}
function air(t,v,hz,peak,tail){
  noise(t,.66*v,hz,1.7,tail,peak);
  noise(t+peak*.22,.38*v,hz*3.1,1.4,tail*.56,peak*.76);
  noise(t+peak*.65,.68*v,hz*.5,1.8,tail,peak*.59);
  noise(t+peak*1.3,.32*v,hz*.26,2,tail*.86,tail*.38);
}
function ring(t,hz,v,decay){
  [1,1.47,2.38,3.21,4.92,6.58,8.72].forEach((r,i)=>{
    if(r*hz<16000)mode(t+rand()*2,v/(1+i*.38),r*hz,decay/(1+i*.16));
  });
}
function splinters(t,n,span,v){
  for(let i=0;i<n;i++){
    const hz=1750+rand()*4200,at=t+rand()*span;
    mode(at,v*(rand()+.25),hz,13+rand()*60);
    mode(at,.45*v,hz*1.42,24);noise(at,v*1.7,hz,1,3);
  }
}
function chain(t,n,spacing){
  for(let i=0;i<n;i++){
    const at=t+i*spacing+rand()*6;
    ring(at,1020+rand()*490,.16,23);
    noise(at,.35,3300,1.4,6);noise(at+2,.21,820,1.7,10);
  }
}
function flame(t,v=1){
  noise(t,v,186,1,85,8);noise(t,.64*v,460,1,58,4);
  noise(t,.32*v,1950,.7,86,5);grit(t,42,240,2700,.36*v);
}
function thunder(t){
  for(let i=0;i<6;i++){
    const at=t+rand()*126;
    noise(at,.85,1200+rand()*3200,.8,4);noise(at+2,.45,530,1,11);
    mode(at,.17,96,25,400,2);
  }
  grit(t,56,160,5800,.3);
}
function splash(t){
  noise(t,.75,610,.76,59,8);noise(t+6,.49,4000,.87,96,17);
  for(let i=0;i<70;i++)mode(t+rand()*210,.075+rand()*.12,590+rand()*2380,4+rand()*9,-300,7);
}
function pluck(t,hz,v=1){
  // Inharmonic strings, a second detuned course, pick scrape and wood cavity.
  for(let i=1;i<=22;i++){
    const amp=v*Math.sin(i*.63)/Math.pow(i,.76),f=hz*i*Math.sqrt(1+i*i*.00017);
    mode(t,amp,f,175/(1+.135*i),f*.008,23);
    mode(t+3,amp*.49,f*1.003,153/(1+.115*i));
  }
  noise(t,1.21*v,3430,1.2,7);noise(t+6,.52*v,1720,3.2,19);noise(t+2,.42*v,830,1.5,14);
  mode(t,.58*v,438,32);mode(t,.45*v,196,40);grit(t+1,14,36,3790,.27*v);
}
for(const [name,hz] of [['fist',121],['knuckle',148],['palm',99]]){
  patch(name,230,()=>{crack(0);body(3,hz);grit(5,9,32,1600,.22);});
}
patch('heavy',465,()=>{crack(0,1.3);body(4,94,1.35);noise(5,.6,390,1,46);
  crack(27,.44);mode(12,.94,62,105,71,17);grit(18,32,150,1060,.47);});
patch('rupture',450,()=>{crack(0);crack(11,.73);crack(29,.48);grit(8,35,177,2000,.49);
  noise(10,.5,350,1.3,62);noise(35,.41,120,1,97);});
patch('wind',195,()=>air(0,1,820,44,27));
patch('rush',350,()=>air(0,1,540,91,59));
patch('swing',317,()=>{air(0,1,295,65,48);chain(4,4,31);});
patch('links',446,()=>{chain(0,9,26);air(20,.55,670,65,41);chain(261,3,24);});
patch('iron',526,()=>{
  crack(0);body(2,79,1.42);noise(0,.95,285,1,55);noise(15,.56,109,2,94);
  ring(2,252,.32,78);chain(25,4,38);grit(8,39,189,1450,.34);
});
patch('stone',557,()=>{body(0,84);noise(2,.7,330,1,64);noise(8,.44,97,2,135);grit(2,76,327,960,.48);});
patch('guard',285,()=>{noise(0,.82,820,1.7,11);noise(0,.71,4100,1,7);ring(1,723,.45,43);mode(2,.48,215,35);});
patch('bell',940,()=>{ring(2,302,.52,290);ring(0,303.7,.44,190);noise(0,.87,1500,.7,9);mode(0,.6,119,118);});
patch('edge',183,()=>{air(0,.78,2050,29,19);noise(9,.39,5800,2,17);ring(12,1870,.076,35);});
patch('pierce',226,()=>{crack(0);noise(3,.61,3300,2,22);air(0,.74,1760,16,31);ring(2,1470,.16,42);});
patch('draw',405,()=>{air(0,.71,1760,64,42);ring(27,866,.18,97);ring(43,1290,.14,49);grit(7,17,129,5000,.24);});
patch('ember',302,()=>{flame(0);crack(0,.62);});
patch('flare',596,()=>{air(0,.88,330,85,54);flame(57);flame(153,.45);});
patch('eruption',847,()=>{body(0,74);flame(0);flame(84,.75);flame(201,.53);noise(17,.71,98,1.4,212);});
patch('ice',372,()=>{
  crack(0);noise(3,.48,980,.82,28);ring(1,1580,.21,36);
  splinters(4,23,145,.21);grit(1,39,115,3560,.55);splinters(128,6,77,.084);
});
patch('shatter',645,()=>{crack(0);noise(0,.83,780,1,45);grit(0,54,128,2600,.47);
  splinters(1,37,245,.29);splinters(214,11,168,.12);});
patch('frost',655,()=>{air(0,1,1000,84,110);splinters(13,27,310,.11);grit(28,49,220,5300,.2);});
patch('spark',242,()=>{crack(0);thunder(0);});
patch('storm',903,()=>{crack(0);thunder(0);thunder(93);body(12,78);noise(29,.83,106,1,227);noise(110,.54,315,1,120);});
patch('water',439,()=>{body(0,110);splash(0);});
patch('surf',878,()=>{air(0,.94,480,115,120);splash(88);splash(206);splash(312);noise(18,.51,140,1,122);});
patch('silk',356,()=>{for(let i=0;i<5;i++)air(i*35,1-i*.13,1320+i*270,18,18);grit(14,22,119,3970,.16);});
patch('petal',451,()=>{air(0,.78,1800,23,39);splinters(2,8,108,.09);noise(8,.43,1000,1.4,40);ring(3,782,.06,62);ring(67,1174,.055,58);});
patch('pulse',368,()=>{body(0,162);pluck(0,293.66,.84);pluck(14,440,.48);});
for(const [i,hz] of [196,246.94,293.66,392].entries())patch('string'+(i+1),633,()=>pluck(0,hz));
patch('chord',765,()=>[146.83,220,293.66,440].forEach((f,i)=>pluck(12*i,f,.86)));
patch('tremolo',781,()=>{for(let i=0;i<8;i++)pluck(i*53,i<5?392:293.66,1-.05*i);});
patch('phoenix',1100,()=>{air(0,1,510,130,159);flame(94,.55);[196,294,392,587,784].forEach((f,i)=>pluck(i*39,f));
  splinters(160,27,455,.08);});
patch('swell',924,()=>{air(0,1,230,218,103);air(114,.52,970,106,71);noise(125,.72,92,1.8,142,104);});
patch('drum',643,()=>{body(0,82);mode(1,1,98,139,44,9);mode(2,.51,179,104);noise(5,.31,215,3,126);});
patch('click',100,()=>{noise(0,.5,2300,1.6,3);mode(0,.43,596,10);mode(0,.35,328,16);});
// Gauntlet discharge, rising magnetic whine and delayed low thunder.
patch('arcSnap',238,()=>{crack(0);grit(2,29,78,4780,.46);
  mode(2,.6,218,31,700,4);noise(12,.48,1250,2,22);grit(58,17,55,3180,.27);});
patch('induction',431,()=>{air(0,.9,621,130,94);air(40,.7,1490,157,61);
  for(let i=0;i<13;i++){const t=i*14;mode(t,.1+i*.016,163+5*i*i,17);grit(t,4,9,2410+i*112,.14);}
  noise(161,.52,149,1,68);});
patch('skyfall',1235,()=>{crack(0);thunder(0);grit(4,52,118,3890,.49);body(9,74);
  noise(18,.91,174,1,221);thunder(47);noise(71,.64,648,1,149);
  for(const t of [102,177,321,467]){body(t,67+t*.037,.51);noise(t,.43,128,1,179,17);}});
// Dry palm compression, short hardwood transients and a bronze temple bell.
patch('ironPalm',350,()=>{crack(0,.66);body(3,111);noise(3,.54,780,.96,31);
  mode(7,.52,195,60,110,12);air(1,.43,340,18,38);});
patch('mala',448,()=>{for(let i=0;i<11;i++){
  const t=i*19+rand()*12;
  noise(t,.49,1680,2,3);mode(t,.34,650+rand()*390,9,140,3);mode(t+1,.31,350+rand()*170,15);
}});
patch('bowl',804,()=>{noise(0,.43,2400,.9,5);ring(0,684,.39,193);mode(1,.35,691,225);});
patch('temple',1920,()=>{body(0,78);ring(5,126,.54,608);ring(9,252,.34,472);
  mode(2,.6,128,559);air(95,.56,406,161,330);noise(68,.33,120,3,437,39);});
patch('avalanche',1142,()=>{body(0,63);crack(0);body(38,78,.74);noise(8,1,144,.9,195);
  grit(15,68,305,1990,.46);grit(94,65,346,615,.51);ring(73,170,.3,324);});
// Tempered steel, a short double gulp and the dry latch before the moon breaks.
patch('jian',470,()=>{air(0,.88,2280,13,64);noise(17,.51,3400,2,20);
  mode(19,.38,1730,91,680,14);ring(32,1204,.24,125);});
patch('gourd',502,()=>{noise(0,.47,1280,2,18);
  for(const t of [41,217]){mode(t,.5,265,43,-154,23);mode(t+51,.38,179,60,168,48);
    noise(t,.27,620,3,51);}});
patch('scabbard',520,()=>{air(0,.42,2540,10,34);crack(43,.77);body(44,166);
  mode(44,.61,727,43);ring(44,1535,.34,136);});
patch('moonbreak',1540,()=>{crack(0);body(4,63);air(5,.72,945,26,148);
  grit(20,65,369,3170,.6);ring(51,328,.48,401);noise(116,.6,174,.8,312);});
const header=Buffer.alloc(44);
header.write('RIFF');header.writeUInt32LE(36+offset*2,4);header.write('WAVEfmt ',8);
header.writeUInt32LE(16,16);header.writeUInt16LE(1,20);header.writeUInt16LE(1,22);
header.writeUInt32LE(rate,24);header.writeUInt32LE(rate*2,28);
header.writeUInt16LE(2,32);header.writeUInt16LE(16,34);
header.write('data',36);header.writeUInt32LE(offset*2,40);
fs.writeFileSync(path.join(out,'sfx.wav'),Buffer.concat([header,...chunks]));
const entries=Object.entries(index).map(([k,[start,duration]])=>'  '+k+':['+start.toFixed(6)+','+duration.toFixed(6)+']');
fs.writeFileSync(path.join(out,'sfx_index.js'),'// Generated by tool/build_arena_sfx.cjs. Offset and duration in seconds.\nconst ArenaSfxIndex={\n'+entries.join(',\n')+'\n};\n');
