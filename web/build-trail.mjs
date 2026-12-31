// node web/build-trail.mjs. Inclusive voxel boxes read by both engines.
import {writeFile} from 'node:fs/promises';
import {mill} from './build-windmill.mjs';
import trail from '../assets/living/trail.json' with {type:'json'};
import {names} from './src/blocks.js';

const plan=[];
function box(id,x,y,z,X=x,Y=y,Z=z){
    if(x>X||y>Y||z>Z||id&&!names[id]) throw Error([id,x,y,z,X,Y,Z].join());
    plan.push([x,y,z,X,Y,Z,id]);
}
function oct(id,x,y,z,r,h=1){
    const bevel=Math.ceil(r*.5);
    for(let dz=-r;dz<=r;dz++){
        const w=Math.min(r,2*r-bevel-Math.abs(dz));
        box(id,x-w,y,z+dz,x+w,y+h-1,z+dz);
    }
}
function lantern(x,y,z){
    box(64,x,y,z,x,y+1,z);
    box(24,x,y+2,z);
}
// Moinho. Vigas aparentes, sótão, alpendre e bordas de flores.
// A empena da casa começa em x=-7, z=28. A limpeza só avança sobre o caminho.
box(0,-20,65,18,-8,92,32);
box(0,-7,65,18,-6,92,27);
oct(2,-13,54,25,8,10);
oct(1,-13,64,25,8);
for(const z of [22,23,27]){
    for(let x=-9;x<=1;x++) box((x+z)%3?29:30,x,65,z);
}
box(5,-11,64,24,5,64,26);
const startOfTower=plan.length;
oct(65,-13,64,25,4,2);
oct(62,-13,66,25,4,4);
oct(64,-13,69,25,4);
oct(62,-13,70,25,3,5);
oct(64,-13,74,25,3);
for(let i=0;i<4;i++){
    oct(66,-13,75+i,25,4-i);
}
box(64,-13,79,25,-13,80,25);
for(const sign of [-1,1]){
    for(const k of [-2,2]){
        box(64,-13+sign*4,65,25+k,-13+sign*4,69,25+k);
        box(64,-13+k,65,25+sign*4,-13+k,69,25+sign*4);
        box(64,-13+sign*3,70,25+k,-13+sign*3,74,25+k);
    }
    box(20,-13,66,25+sign*4,-13,67,25+sign*4);
    box(20,-13,71,25+sign*3,-13,72,25+sign*3);
    lantern(-6,65,25+sign*2);
}
oct(0,-13,65,25,3,4);
box(0,-11,65,24,-9,67,26);
box(15,-16,65,24,-16,65,26);
box(24,-16,66,25);
box(25,-15,65,23);
box(66,-9,68,23,-9,68,27);
box(64,-10,trail.hub[1],25,...trail.hub);
const endOfTower=plan.length;
// Horta pequena atrás do moinho: corredor de grama livre para a casa.
// Os mesmos blocos naturais dos dois motores abastecem as receitas.
box(2,-20,64,21,-19,64,23);
box(71,-20,65,21,-19,65,23);
box(2,-20,64,27,-19,64,29);
box(33,-20,65,27,-19,65,29);

// Caminho em degraus e ponte de madeira com três vãos.
for(let x=24;x<=73;x++){
    const height=x<42?64-Math.floor((x-24)/3):x>67?61:58+Math.min(3,Math.floor((x-41)/3));
    const bridge=x>=42&&x<=71;
    box(0,x,height+1,31,x,88,35);
    if(!bridge){
        box(2,x,49,31,x,height-1,35);
        box(1,x,height,31,x,height,35);
    }
    box(bridge?15:5,x,height,32,x,height,34);
    for(const z of [31,35]){
        if(bridge){
            const d=Math.min((x-42)%10,10-(x-42)%10);
            box(64,x,height-1-Math.max(0,3-d),z,x,height,z);
            box(66,x,height+1,z);
        }
        if((x-42)%10===0){
            box(65,x,43,z,x,height,z);
            lantern(x,height+1,z);
        }
    }
}
// Abertura do guarda-corpo ao norte da ponte e descida para o píer.
box(0,54,62,31,56,64,31);
for(let z=30;z>=23;z--){
    const y=57+Math.floor((z-23)/2);
    box(15,54,y,z,56,y,z);
    for(const x of [53,57]){
        box(64,x,y,z,x,y+1,z);
        if(z%3===0)box(14,x,44,z,x,y-1,z);
    }
}
box(15,51,57,20,59,57,23);
for(const x of [51,59]){
    for(const z of [20,23]){
        box(14,x,44,z,x,58,z);
        box(24,x,59,z);
    }
    box(64,x,58,21,x,58,22);
}
for(const x of [52,58]){
    box(64,x,58,23,x,61,23);
    box(24,x,62,23);
}
box(64,53,61,23,57,61,23);
box(66,52,62,24,58,62,24);
box(66,52,62,22,58,62,22);
box(66,51,63,23,59,63,23);

// Farol, balcão envidraçado e cerejeira inclinada sobre a enseada.
oct(0,78,62,35,9,30);
oct(65,78,47,35,7,14);
oct(1,78,61,35,7);
box(5,72,61,33,77,61,35);
oct(65,78,61,35,5,2);
for(let k=0;k<6;k++) oct(k%2?66:62,78,63+k*3,35,4-Math.floor(k/2),3);
oct(0,78,62,35,3,5);
box(0,73,62,34,76,65,36);
// Escada em caracol de madeira dentro da torre. Um salto por degrau.
box(0,77,62,34,79,81,36);
const ring=[[1,0],[1,1],[0,1],[-1,1],[-1,0],[-1,-1],[0,-1],[1,-1]];
for(let i=0;i<19;i++){
    const [dx,dz]=ring[i%8];
    box(15,78+dx,62+i,35+dz);
}
box(64,78,62,35,78,80,35);
for(const a of [-1,1]){
    box(64,74,62,35+2*a,74,65,35+2*a);
    box(66,73,66,35+2*a,74,66,35+2*a);

}
box(66,73,66,33,73,66,37);
box(15,78,62,37,80,62,37);
box(20,78,64,39,79,65,39);
for(const z of [32,38]) lantern(73,62,z);
for(let k=0;k<3;k++) box(20,74+k,67+k*6,35,74+k,68+k*6,35);
oct(64,78,81,35,4);
for(const [x,z] of [[79,35],[79,36],[78,36]])box(0,x,81,z);
oct(20,78,82,35,3,3);
oct(0,78,82,35,2,3);
for(const i of [-1,1])for(const j of [-1,1]){
    box(64,78+i*2,82,35+j*2,78+i*2,84,35+j*2);

}
for(let k=0;k<4;k++)oct(66,78,85+k,35,4-k);
box(64,78,89,35,78,90,35);
box(66,79,90,35,81,90,35);
box(66,79,89,35,80,89,35);
// Rede do Farol da Sakura. As cinco funções usam a numeração de EnergyGrid.
const lighthouse={nodes:[],switch:[75,63,33],lamp:[78,82,35],base:[76,64,33],deck:[76,81,33],
    period:12,range:66,lens:[],glow:[],control:[],turbine:[],wires:[]};
function moduleAt(x,y,z,role=0){
    if(!role){
        const original=plan.findLast(([a,b,c,d,e,f])=>x>=a&&x<=d&&y>=b&&y<=e&&z>=c&&z<=f);
        lighthouse.wires.push([x,y,z,original?.[6]||64,[]]);
    }
    box(254,x,y,z);
    lighthouse.nodes.push([x,y,z,role]);
}
// Duas tomadas de vento a céu aberto sobre a mureta. Acumuladores antes da chave.
box(65,71,60,33,73,62,33);
for(let x=71;x<=78;x++)moduleAt(x,63,33,x===73||x===74?2:0);
for(const x of [71,72])moduleAt(x,64,33,1);
for(let y=64;y<=81;y++)moduleAt(78,y,33);
moduleAt(78,81,34);
moduleAt(78,81,35);
moduleAt(77,81,33);
for(const point of [lighthouse.lamp,lighthouse.base,lighthouse.deck])moduleAt(...point,3);
const brass='#e19a48',rim='#743e2f',copper='#c36032',verdigris='#278a82',cream='#fff0b1';
const part=(list,x,y,z,w,h,d,c)=>list.push([x,y,z,w,h,d,0,c]);
for(const side of [-1,1]){
    part(lighthouse.lens,0,side*.66,0,1.52,.13,1.52,rim);
    part(lighthouse.lens,0,side*.55,0,1.42,.10,1.42,brass);
    part(lighthouse.lens,side*.63,0,.04,.15,1.12,1.28,copper);
    part(lighthouse.lens,side*.63,0,-.67,.18,1.15,.13,verdigris);
    part(lighthouse.lens,side*.38,0,-.74,.075,1.1,.1,brass);
    part(lighthouse.glow,0,side*.35,-.71,1.08,.21,.14,cream);
    part(lighthouse.glow,side*.73,0,-.1,.05,.19,.72,'#ffc052');
}
// Dois fios de cobre sobre isoladores de porcelana. A parede original
// continua sob cada trecho e o intervalo acompanha a célula que foi cortada.
const sheath='#38252b',ivory='#fff1cf',polished='#ffac54';
for(const [x,y,z,,pieces] of lighthouse.wires){
    const X=x+.5,Y=y+.5,Z=z+.5;
    const add=(a,b,c,w,h,d,color)=>part(pieces,a,b,c,w,h,d,color);
    function vertical(out,bracket){
        const face=Z+.5*out;
        for(const sign of [-1,1]){
            const u=X+sign*.124;
            add(u,Y,face+out*.074,.086,1,.085,sheath);
            add(u,Y,face+out*.117,.061,1,.025,sign===1?copper:brass);
            add(u-.017,Y,face+out*.131,.013,1,.007,polished);
        }
        if(bracket){
            add(X,Y,face+out*.03,.52,.095,.074,rim);
            for(const sign of [-1,1]){
                const u=X+.124*sign;
                add(u,Y,face+out*.096,.145,.124,.13,ivory);
                add(u,Y,face+out*.104,.155,.045,.15,brass);
            }
        }
    }
    if(y===63){
        for(const sign of [-1,1]){
            const v=Y+.124*sign;
            const left=x===71?X-.12:x, right=x===78?X+sign*.124:x+1;
            add((left+right)/2,v,34.074,right-left,.086,.085,sheath);
            add((left+right)/2,v,34.117,right-left,.061,.025,sign===1?copper:brass);
            if(x===78||x===71||x===72||x===76){
                const u=X+.124*sign;
                add(u,(v+64)/2,34.074,.086,64-v+.08,.085,sheath);
                add(u,(v+64)/2,34.117,.061,64-v+.06,.025,sign===1?copper:brass);
                if(x!==78)add(u,64,34,.072,.072,.25,brass);
            }
            if(x===77)add(X,v,34.096,.105,.142,.14,ivory);
        }
    }else if(y<=80){
        vertical(1,y%3===0);
        // A face externa começa no recuo do último andar.
        if(y>=75)vertical(-1,y===75||y===78||y===80);
    }else{
        for(const sign of [-1,1]){
            const u=X+.124*sign;
            if(z===33){
                const v=Y+sign*.124;
                const left=x;
                const right=x===78?u:x+1;
                add((left+right)/2,v,34.07,right-left,.088,.08,sheath);
                add((left+right)/2,v,34.115,right-left,.06,.022,brass);
                if(x===78){
                    add(u,Y,34.07,.088,1,.08,sheath);
                    add(u,Y,34.115,.06,1,.022,brass);
                }
            }else{
                const d=z===35?.12:1;
                add(u,82.043,z+d*.5,.086,.076,d,sheath);
                add(u,82.087,z+d*.5,.06,.02,d,brass);
            }
        }
    }
}
// Turbinas de eixo vertical. Cada conjunto cabe no bloco livre sobre a tomada.
part(lighthouse.turbine,0,.06,0,.38,.12,.38,rim);
part(lighthouse.turbine,0,.49,0,.1,.86,.1,copper);
part(lighthouse.turbine,0,.92,0,.2,.08,.2,brass);
for(const side of [-1,1]){
    const y=.52+side*.31;
    part(lighthouse.turbine,0,y,0,.76,.06,.055,brass);
    part(lighthouse.turbine,0,y,0,.055,.06,.76,brass);
    // Bordas de latão e duas velas em degraus de cada lado do eixo.
    for(let i=0;i<5;i++){
        const height=.284+i*.118,offset=side*(i-2)*.052;
        const color=i===0||i===4?brass:i===2?'#ffe3ac':verdigris;
        part(lighthouse.turbine,side*.336,height,offset,.08,.119,.207,color);
        part(lighthouse.turbine,side*.286,height,offset+side*.099,.16,.119,.049,copper);
        part(lighthouse.turbine,-offset,height,side*.336,.207,.119,.08,color);
        part(lighthouse.turbine,-offset-side*.099,height,side*.286,.049,.119,.16,copper);
    }
}
part(lighthouse.lens,0,0,.63,1.23,1.21,.24,verdigris);
part(lighthouse.lens,0,0,.79,.74,.74,.13,brass);
part(lighthouse.lens,0,0,.89,.43,.43,.09,rim);
part(lighthouse.lens,0,-.86,0,.52,.37,.52,brass);
part(lighthouse.glow,0,0,-.78,1.12,.53,.22,'#ffffed');
part(lighthouse.control,0,0,.53,.87,.92,.12,rim);
part(lighthouse.control,0,0,.61,.71,.74,.07,brass);
part(lighthouse.control,0,0,.66,.50,.55,.08,'#322233');
box(55,75,62,40,75,65,40);
for(const [x,y,z,r] of [[74,66,40,3],[77,67,41,3],[76,69,40,2],[72,65,42,2]]){
    box(55,Math.min(75,x),65,40,Math.max(75,x),y, z);
    oct(56,x,y,z,r,2);
    oct(56,x,y+2,z,r-1);
}

// Jardim. Entrada ao nível do piso da galeria, sem degrau no túnel.
for(let dz=-6;dz<=6;dz++){
    const w=Math.round(Math.sqrt(43-dz*dz));
    const z=-21+dz;
    box(3,-43-w,30,z,-43+w,31,z);
    box(0,-43-w,32,z,-43+w,35+w,z);
}
box(5,-48,31,-19,-46,31,-10);
box(0,-48,32,-19,-46,35,-10);
for(const z of [-13,-17]){
    for(const x of [-48,-45]){
        box(14,x,31,z,x,35,z);
        if(x===-45) box(24,-46,32,z);
    }
    box(64,-48,35,z,-45,35,z);
}
// Cornijas e pilares quebram a silhueta da câmara. A raridade do minério
// continua vinculada à profundidade, inclusive sob os cristais decorativos.
for(const [x,z,h] of [[-45,-26,2],[-41,-26,4],[-38,-23,3],[-48,-23,3],[-39,-17,2],[-43,-26,1]]){
    box(3,x-1,31,z-1,x+1,32,z+1);
    box(3,x,32,z,x,32+h,z);
    box(9,x,32+h,z);
    box(3,x,39-h,z,x,41,z);
    box(8,x,39-h,z);
    box(24,x,33+h,z);
}
for(const [x,y,z] of trail.crystals){
    box(12,x,31,z,x,y,z);
    box(9,x-1,y,z);
    if(y>32) box(3,x-1,32,z,x-1,y-1,z);
    box(0,x,y+1,z,x,y+2,z);
    box(24,x-1,y+1,z);
}
box(9,-43,31,-23);
box(12,-43,31,-22,-41,31,-22);
// Cada peça decorativa usa centro, dimensões, rotação em X e cor.
const rotor=[],geode=[];
for(let i=0;i<4;i++){
    const a=i*Math.PI/2;
    function sail(y,z,w,h,d,color){
        // Preserve the hub, but leave a generous radial gap to the neighboring house.
        const span=.88;
        rotor.push([0,span*(y*Math.cos(a)-z*Math.sin(a)),span*(z*Math.cos(a)+y*Math.sin(a)),w,h*span,d*span,a,color]);
    }
    sail(3,0,.32,6,.23,'#62372a');
    sail(3.75,.76,.14,4.35,1.3,'#ffe9b4');
    sail(5.55,.76,.16,.42,1.3,'#c44132');
    sail(2.02,.76,.16,.24,1.3,'#c44132');
    for(const n of [1.55,3.5,5.98])sail(n,.75,.24,.12,1.64,'#8a4a31');
    sail(3.75,1.44,.21,4.56,.12,'#8a4a31');
}
rotor.push([.06,0,0,.75,.92,.92,0,'#bf6a32'],[.46,0,0,.14,.46,.46,0,'#ffd575']);
for(const [x,z,tilt,len,c,t] of [
    [0,0,.075,1.64,'#8e6be2','#dabaff'],[.19,.18,.52,.89,'#1dc3b8','#a4fffa'],
    [-.14,-.12,-.44,1.1,'#4275da','#8ae9ff'],[.26,-.12,-.32,.62,'#b649be','#ffc1f4']
]){
    for(const [offset,h,w,color] of [[.46,.96,.31,c],[.98,.14,.235,t],[1.08,.10,.12,t]]){
        geode.push([x,offset*len*Math.cos(tilt),z+offset*len*Math.sin(tilt),w,h*len,w,tilt,color]);
    }
}
// O kit usa exatamente os blocos da torre, inclusive o piso. O ponto de
// colocação é a soleira. A horta e os postes do caminho são externos.
const blocks=new Map();
for(const [x,y,z,X,Y,Z,id] of plan.slice(startOfTower,endOfTower)){
    for(let a=x;a<=X;a++)for(let b=y;b<=Y;b++)for(let c=z;c<=Z;c++){
        if(a> -9)continue;
        const cell=[a+9,b-64,c-25];
        if(id)blocks.set(cell.join(','),[...cell,id]);
        else blocks.delete(cell.join(','));
    }
}
const swept=[];
let radius=0;
for(const [,y,z,,h,d,a] of rotor)for(const j of [-1,1])for(const k of [-1,1]){
    radius=Math.max(radius,Math.hypot(y+j*h/2*Math.cos(a)-k*d/2*Math.sin(a),
        z+j*h/2*Math.sin(a)+k*d/2*Math.cos(a)));
}
for(let y=-6;y<=6;y++)for(let z=-6;z<=6;z++){
    if(Math.hypot(Math.max(0,Math.abs(y)-.5),Math.max(0,Math.abs(z)-.5))<radius+.15)swept.push([1,9+y,z]);
}
mill.sailParts=8;
mill.full={blocks:[...blocks.values()],swept,hub:[trail.hub[0]+9,trail.hub[1]-64,trail.hub[2]-25]};
for(const [file,data] of [['lighthouse',lighthouse],['trail_plan',plan],['trail_models',{rotor,geode}],['windmill',mill]]){
    await writeFile(new URL('../assets/living/'+file+'.json',import.meta.url),JSON.stringify(data)+'\n');
}
