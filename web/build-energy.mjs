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
// Dedicated manufacturable machines: shell overlays the one-block module.
// Rotating parts share a local YZ plane; +X is the projecting shaft axis.
// All colors/geometry are original; no change to wires, lamps or legacy rotor.
const machineBody=[];
for(let i=0;i<4;i++){
    const side=[face(0,0,.997,.997,ink),face(0,0,.927,.927,iron,.012)];
    for(let j=-2;j<=2;j++)side.push(face(j*.16,0,.152,.66,j%2?teal:'#326c70',.026));
    for(const j of [-1,1]){
        side.push(face(0,j*.412,.912,.13,oak,.026),face(0,j*.363,.894,.042,copper,.042));
        side.push(face(j*.415,0,.095,.808,oak,.027),face(j*.443,0,.025,.81,nut,.04));
        for(const k of [-1,1])side.push(face(j*.41,k*.41,.075,.075,iron,.042),face(j*.41,k*.41,.04,.04,brass,.054));
    }
    for(const b of side){
        let [x,y,z,w,h,d,a,c]=b;
        for(let j=0;j<i;j++)[x,z,w,d]=[z,-x,d,w];
        machineBody.push([x,y,z,w,h,d,a,c]);
    }
}
for(const s of [-1,1]){
    machineBody.push(box(0,.512*s,0,.997,.026,.997,ink),box(0,.529*s,0,.89,.02,.89,iron));
    for(let j=-1;j<=1;j++)machineBody.push(box(j*.25,.545*s,0,.22,.018,.75,oak));
    for(const j of [-1,1])machineBody.push(box(0,.557*s,j*.37,.81,.018,.055,copper));
}
// The static bearing bridges the face and the plane centered in its neighboring cell.
const machineAxle=[box(-.40,0,0,.22,.44,.44,iron),box(-.39,0,0,.23,.34,.34,brass),
    box(-.30,0,0,.31,.24,.24,dark),box(-.235,0,0,.27,.18,.18,copper)];
// At r along a spoke and t in the tangent direction, all boxes rotate about X.
const radial=(r,t,x,w,h,d,c,a)=>box(x,r*Math.cos(a)-t*Math.sin(a),r*Math.sin(a)+t*Math.cos(a),w,h,d,c,a);
const windHub=[box(0,0,0,.34,.43,.43,iron),box(.18,0,0,.08,.34,.34,copper),
    box(.23,0,0,.04,.19,.19,brass),box(-.205,0,0,.07,.31,.31,oak)];
const windBlades=[];
for(let i=0;i<3;i++){
    const a=i*Math.PI*2/3;
    // Hollow-looking sockets stay on the hub when a blade isn't installed.
    windHub.push(radial(.29,0,0,.29,.27,.24,iron,a),radial(.38,0,.145,.062,.14,.20,copper,a),
        radial(.393,0,.003,.031,.134,.13,dark,a));
    const blade=[radial(1.78,0,0,.155,2.78,.14,nut,a),radial(.62,0,.04,.20,.34,.18,oak,a)];
    // Stepped, slightly asymmetric wooden paddle: individual planks, iron bindings,
    // warm sapwood edges and dark central spar read at a distance.
    const lengths=[.39,.50,.62,.67,.61,.49];
    for(let j=0;j<lengths.length;j++){
        const r=1.04+j*.385,t=.085+j*.024,w=lengths[j];
        blade.push(radial(r,t,.02,.17,.38,w,j%2?'#a37349':'#c09360',a),
            radial(r,t+w*.42,.108,.042,.376,.045,'#d4ad78',a),
            radial(r,t-w*.43,.108,.044,.376,.043,oak,a));
    }
    for(const r of [.86,1.78,2.87])blade.push(radial(r,.13,.137,.050,.075,.48,iron,a),radial(r,.13,.164,.025,.035,.43,copper,a));
    blade.push(radial(3.18,.08,.022,.19,.33,.38,oak,a),radial(3.32,.08,.028,.20,.10,.24,iron,a));
    windBlades.push(blade);
}
// Medieval undershot wheel: 24-segment timber rings, doubled rims, twelve
// crosswise paddles and eight spokes. The maximum swept radius is <1.5 blocks.
const hydroWheel=[box(0,0,0,.73,.28,.28,nut),box(0,0,0,.54,.40,.40,oak),
    ...[-1,1].flatMap(s=>[box(s*.292,0,0,.08,.37,.37,iron),box(s*.35,0,0,.055,.24,.24,copper),box(s*.389,0,0,.04,.12,.12,brass)])];
for(let j=0;j<24;j++){
    const a=j*Math.PI/12;
    for(const s of [-1,1]){
        hydroWheel.push(radial(1.335,0,s*.247,.129,.20,.352,j%2?'#9c6a42':'#b17c4e',a),
            radial(1.414,0,s*.264,.14,.071,.377,iron,a),radial(1.417,0,s*.34,.026,.04,.048,copper,a));
        if(j%3===0)hydroWheel.push(radial(.762,0,s*.18,.13,1.09,.115,oak,a),
            radial(.67,0,s*.255,.035,.78,.048,'#b6824e',a));
    }
    if(j%2===0)hydroWheel.push(radial(1.205,0,0,.54,.32,.11,nut,a),
        radial(1.278,0,0,.48,.18,.135,'#b07c4f',a),radial(1.37,0,0,.55,.055,.135,oak,a));
}
const round=(_,n)=>typeof n==='number'?+n.toFixed(5):n;
writeFileSync(new URL('../assets/living/energy_models.json',import.meta.url),
    JSON.stringify({panels,breaker,horizontal,vertical,wire:[face(0,0,.09,.09,copper,.081),face(0,0,.09,.09,gold,.081)],
        cap,terminals,wheel,light,gauges,machineBody,machineAxle,windHub,windBlades,hydroWheel},round)+'\n');
