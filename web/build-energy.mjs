// Geometria local em blocos, centrada no módulo. A face de referência olha para +Z.
// Cada motor instancia apenas as faces livres e liga os visores à carga real.
import {writeFileSync} from 'node:fs';
const ink='#332632',iron='#394154',teal='#287373',patina='#59ac98',copper='#d77842',
    brass='#ffbc61',oak='#855035',nut='#563327',gold='#ffdd92',dark='#172535',aqua='#5dfac6';
const box=(x,y,z,w,h,d,c,a=0)=>[x,y,z,w,h,d,a,c];
const face=(x,y,w,h,c,t=0)=>box(x,y,.512+t,w,h,.026,c);
const panels=[];
for(let role=0;role<5;role++){
    const p=[face(0,0,.999,.999,ink)];
    for(let i=-2;i<=2;i++)p.push(face(i*.188,0,.18,.91,
        [i%2?oak:'#975d3f',teal,iron,nut,'#26516a'][role],.01));
    if(role===0){
        p.push(face(0,0,.27,.27,ink,.037),face(0,0,.21,.21,copper,.052),face(0,0,.14,.14,dark,.066));
    }else for(const s of [-1,1]){
        p.push(face(0,.412*s,.99,.105,copper,.026),face(0,.438*s,.99,.036,brass,.041),
            face(.412*s,0,.075,.85,nut,.029));
        for(const t of [-1,1])p.push(face(.41*t,.412*s,.069,.068,iron,.052));
    }
    panels.push(p);
}
const breaker=[face(0,0,.34,.42,dark,.07),face(0,0,.22,.34,brass,.083),
    face(0,-.07,.165,.16,ink,.106),face(0,.096,.19,.115,'#ff4d35',.146)];
const horizontal=[],vertical=[];
for(const s of [-1,1]){
    horizontal.push(face(.3,s*.055,.4,.079,ink,.03),face(.3,s*.055,.4,.044,copper,.044));
    vertical.push(face(s*.055,.3,.079,.4,ink,.03),face(s*.055,.3,.044,.4,copper,.044));
    panels[1].push(face(s*.29,0,.08,.58,patina,.03));
    panels[2].push(face(s*.27,0,.073,.61,teal,.04),face(s*.27,.25,.073,.1,brass,.05));
    panels[4].push(face(s*.32,0,.047,.65,patina,.038));
}
horizontal.push(face(.355,0,.055,.208,iron,.06));
vertical.push(face(0,.355,.208,.055,iron,.06));
for(let i=-2;i<=2;i++)panels[1].push(face(0,i*.116,.4,.09,ink,.04),face(0,i*.116+.025,.4,.03,patina,.055));
panels[2].push(face(0,0,.45,.68,copper,.034),face(0,0,.366,.628,dark,.05));
panels[3].push(face(0,0,.76,.73,iron,.045));
const light=[false,true].map(on=>[
    face(0,0,.65,.65,on?'#ffb341':'#436374',.06),face(0,0,.54,.55,on?'#ffed97':'#688085',.071),
    face(-.11,.12,.16,.19,on?'#fffdef':'#9bbabc',.08),
    ...[-1,1].flatMap(s=>[face(s*.223,0,.036,.67,nut,.097),face(0,s*.222,.67,.035,nut,.098)])
]);
const gauges=Array.from({length:7},(_,lvl)=>Array.from({length:6},(_,i)=>
    face(0,i*.098-.245,.286,.066,i>=lvl?'#304656':(lvl<=1?'#ff8851':aqua),.066)));
const wheel=[];
for(let i=0;i<12;i++){
    const a=i*Math.PI/6;
    const bar=(r,x,w,h,d,col)=>box(x,r*Math.cos(a),r*Math.sin(a),w,h,d,col,a);
    wheel.push(bar(.319,0,.11,.074,.183,copper),bar(.378,0,.148,.067,.11,patina));
    if(i%2===0)wheel.push(bar(.165,0,.09,.29,.049,oak));
}
wheel.push(box(0,0,0,.18,.179,.179,brass),box(0,0,0,.21,.106,.106,iron));
const cap=[box(0,.508,0,.97,.027,.97,iron),box(0,.526,0,.82,.024,.82,teal)];
const terminals=[-1,1].flatMap(s=>[box(s*.24,.571,0,.19,.099,.21,dark),
    box(s*.24,.639,0,.142,.07,.15,s===1?'#f55d39':'#51bdcf'),box(s*.24,.68,0,.08,.02,.023,gold)]);
terminals.push(box(.24,.68,0,.023,.02,.08,gold));
const round=(_,n)=>typeof n==='number'?+n.toFixed(5):n;
writeFileSync(new URL('../assets/living/energy_models.json',import.meta.url),
    JSON.stringify({panels,breaker,horizontal,vertical,wire:[face(0,0,.09,.09,copper,.081),face(0,0,.09,.09,gold,.081)],
        cap,terminals,wheel,light,gauges},round)+'\n');
