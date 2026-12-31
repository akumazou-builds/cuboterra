import {solid} from './blocks.js';
import plan from '../../assets/living/lighthouse.json' with {type:'json'};

export const key=row=>row.slice(0,3).join(',');
export const moduleAt=id=>id===254||id===255;
export const faces=[[0,0,1],[1,0,0],[0,0,-1],[-1,0,0],[0,1,0],[0,-1,0]];
const installed=new Set(plan.nodes.map(key)),switchKey=key(plan.switch);
const storage=plan.nodes.filter(r=>r[3]===2).map(key);
const capacity=12,limit=128-installed.size;
const active=(world,x,z)=>!world.chunkAt||!!world.chunkAt(x,z)?.blocks;
const roles=['Condutor','Eólica','Bateria','Lâmpada','Hidrelétrica'];
export function validEnergy(rows,edits){
    if(!Array.isArray(rows)||rows.length>limit)return false;
    const seen=new Set(installed);
    for(const row of rows){
        if(!Array.isArray(row)||(row.length!==5&&!(row.length===6&&row[3]===0&&row[5]===1))||!row.every(Number.isSafeInteger))return false;
        const k=key(row),[x,y,z,role,charge]=row;
        if(seen.has(k)||!moduleAt(edits.get(k))||Math.max(Math.abs(x),Math.abs(z))>=1e7||y<=-256||y>511||
            role<0||role>4||charge<0||charge>(role===2?capacity:0))return false;
        seen.add(k);
    }
    return true;
}

// As baterias do farol conservam o formato antigo do save. O balanço usa
// uma única lista para ambos, inclusive quando há ramais feitos pelo jogador.
export function supply(world,state,advance,wind=3,outputs=null,status=null,flow=new Set()){
    const nodes=new Map(),changes=[],tower=state.lighthouse;
    outputs?.clear();
    status?.clear();
    for(const row of [...plan.nodes,...(state.energy||[])]){
        const [x,y,z,role]=row,k=key(row);
        if(!active(world,x,z))continue;
        const id=world.block(x,y,z);
        if(!moduleAt(id)){
            if(storage.includes(k))tower.charge[storage.indexOf(k)]=0;
            continue;
        }
        if(role!==3&&id===255)changes.push([x,y,z,254]);
        if(tower.off&&k===switchKey)continue;
        if(row[5]){
            status?.set(k,{row,generation:0,demand:0,reserve:0,max:0});
            continue;
        }
        nodes.set(k,installed.has(k)?[x,y,z,role,role===2?tower.charge[storage.indexOf(k)]:0]:row);
    }
    for(const [start,first] of nodes){
        nodes.delete(start);
        const group=[first];
        for(const [x,y,z] of group)for(const [dx,dy,dz] of faces){
            const k=[x+dx,y+dy,z+dz].join(',');
            if(nodes.has(k)){group.push(nodes.get(k));nodes.delete(k)}
        }
        group.sort((a,b)=>a[0]-b[0]||a[1]-b[1]||a[2]-b[2]);
        let generation=0;
        const batteries=[],lamps=[];
        for(const row of group){
            const [x,y,z,role]=row;
            let output=0;
            if(role===1){
                let sky=true;
                for(let h=y+1;h<=511;h++)if(solid(world.block(x,h,z))){sky=false;break}
                if(sky)output=typeof wind==='function'?wind(x,z):wind;
            }
            if(role===4&&faces.some(([a,b,c])=>flow.has([x+a,y+b,z+c].join(','))&&world.block(x+a,y+b,z+c)===23))output=4;
            if(role===1||role===4)outputs?.set(key(row),output);
            generation+=output;
            if(role===2)batteries.push(row);
            if(role===3)lamps.push(row);
        }
        let available=generation;
        if(advance)for(const row of batteries){
            const delta=Math.max(-row[4],Math.min(capacity-row[4],available-lamps.length));
            row[4]+=delta;
            available-=delta;
            const i=storage.indexOf(key(row));
            if(i!==-1)tower.charge[i]=row[4];
        }
        for(const [x,y,z] of lamps){
            const lit=available-- > 0?255:254;
            if(world.block(x,y,z)!==lit)changes.push([x,y,z,lit]);
        }
        if(status){
            const reserve=batteries.reduce((s,r)=>s+r[4],0);
            for(const row of group)status.set(key(row),{row,generation,demand:lamps.length,reserve,max:batteries.length*capacity});
        }
    }
    if(changes.length)world.editBatch(changes);
    return world.block(...plan.lamp)===255;
}

export function circuits(world,state,ui){
    const statuses=new Map(),outputs=new Map();
    const rows=state.energy??=[];
    const players=new Map(rows.map(r=>[key(r),r]));
    const canPlace=pos=>installed.has(key(pos))||players.size<limit;
    let dirty=true;
    function placed(pos){
        const k=key(pos);
        if(!installed.has(k)&&!players.has(k)&&players.size<limit){
            const row=[...pos,0,0];
            players.set(k,row);
            rows.push(row);
        }
        dirty=true;
    }
    // Módulos antigos fora da torre eram blocos sem entidade.
    for(const [k,id] of world.edits)if(moduleAt(id)&&!installed.has(k)&&!players.has(k))placed(k.split(',').map(Number));
    function removed(pos){
        const k=key(pos);
        if(players.has(k)){rows.splice(rows.indexOf(players.get(k)),1);players.delete(k)}
        if(storage.includes(k))state.lighthouse.charge[storage.indexOf(k)]=0;
        dirty=true;
    }
    function toggle(pos){
        const row=players.get(key(pos));
        if(!row||row[3]!==0||!moduleAt(world.block(...pos)))return false;
        if(row[5])row.pop();else row.push(1);
        ui.say(ui.tr(row[5]?'Condutor · circuito aberto':'Condutor · circuito fechado'));
        dirty=true;
        return true;
    }
    function cycle(pos){
        const row=players.get(key(pos));
        if(!row||!moduleAt(world.block(...pos)))return false;
        if(row[5])return toggle(pos);
        row[3]=(row[3]+1)%roles.length;
        row[4]=0;
        dirty=true;
        const hint=['Use um lingote de cobre para abrir o circuito','Deixe o céu livre','Guarda até 12','Consome 1/s','Conduza água corrente até uma face'];
        ui.say(ui.tr(roles[row[3]])+' · '+ui.tr(hint[row[3]]));
        return true;
    }
    function describe(pos){
        const k=key(pos),s=statuses.get(k);
        if(!s)return k===switchKey?ui.tr('Farol · ligar'):'';
        if(s.row[5])return ui.tr('Circuito aberto · Usar para ligar');
        const role=s.row[3];
        const label=ui.tr(roles[role])+(role===2?' '+s.row[4]+'/12':outputs.has(k)?' '+outputs.get(k)+'/s':'');
        return label+' · +'+s.generation+' −'+s.demand+'/s'+(s.max&&(role!==2||s.max>capacity)?' · '+s.reserve+'/'+s.max:'');
    }
    return {outputs,statuses,canPlace,placed,removed,cycle,toggle,describe,
        get dirty(){return dirty},settle(advance,wind,flow){
            dirty=false;
            if(!rows.length&&!active(world,78,35)){
                statuses.clear();
                outputs.clear();
                return false;
            }
            return supply(world,state,advance,wind,outputs,statuses,flow);
        }};
}
