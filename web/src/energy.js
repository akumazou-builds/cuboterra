import {solid} from './blocks.js';
import plan from '../../assets/living/lighthouse.json' with {type:'json'};

export const key=row=>row.slice(0,3).join(',');
export const moduleAt=id=>id===254||id===255;
export const WIND_GENERATOR=440,WIND_BLADE=439,HYDRO_GENERATOR=442,ELECTRIC_LAMP=443;
export const electricalRole=id=>({254:0,440:1,442:4,443:3})[id];
export const electricalItem=role=>({1:WIND_GENERATOR,3:ELECTRIC_LAMP,4:HYDRO_GENERATOR})[role]??254;
export const faces=[[0,0,1],[1,0,0],[0,0,-1],[-1,0,0],[0,1,0],[0,-1,0]];
const installed=new Set(plan.nodes.map(key)),switchKey=key(plan.switch);
const storage=plan.nodes.filter(r=>r[3]===2).map(key);
const capacity=12,limit=128-installed.size;
const active=(world,x,z)=>!world.chunkAt||!!world.chunkAt(x,z)?.blocks;
const roles=['Condutor','Eólica','Bateria','Lâmpada','Hidrelétrica'];

// O rotor só aproveita células correntes reais nas seis faces. Uma fonte
// estável (inclusive em rios naturais), água distante e o cache de um
// chunk descarregado não podem fornecer energia.
export function hydraulicIntakes(world,x,y,z,flow){
    let mask=0;
    for(let i=0;i<faces.length;i++){
        const [dx,dy,dz]=faces[i],a=x+dx,b=y+dy,c=z+dz;
        if(active(world,a,c)&&flow?.has([a,b,c].join(','))&&world.block(a,b,c)===23)mask|=1<<i;
    }
    return mask;
}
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

// Optional dedicated device records preserve the five-field legacy electrical rows.
export function validElectricDevices(devices,rows,edits){
    if(!Array.isArray(devices)||devices.length>limit||!Array.isArray(rows))return false;
    const modules=new Map(rows.map(row=>[key(row),row])),seen=new Set();
    for(const row of devices){
        if(!Array.isArray(row)||row.length!==7||!row.every(Number.isSafeInteger))return false;
        const k=key(row),[x,y,z,role,face,blades,paid]=row;
        if(seen.has(k)||installed.has(k)||!moduleAt(edits.get(k))||modules.get(k)?.[3]!==role||
            ![0,1,2,3,4].includes(role)||face<0||face>3||blades<0||blades>3||
            paid<0||paid>blades||(role!==1&&(blades!==0||paid!==0)))return false;
        seen.add(k);
    }
    return true;
}
export function rotorPlane(device){
    const [x,y,z,role,face]=device,[dx,,dz]=faces[face],r=role===1?3:1,cells=[];
    for(let v=-r;v<=r;v++)for(let u=-r;u<=r;u++)cells.push([x+dx+u*dz,y+v,z+dz-u*dx]);
    return cells;
}
function rotorClear(world,device){
    const hydro=device[3]===4;
    return rotorPlane(device).every(([x,y,z])=>{
        if(!active(world,x,z)||y<=-256||y>511)return false;
        const id=world.block(x,y,z);
        return id===0||(hydro&&id===23);
    });
}
function skyClear(world,x,y,z){
    for(let h=y+1;h<=511;h++)if(solid(world.block(x,h,z)))return false;
    return true;
}
// Undershot wheel: actual horizontal water crossing the lower paddles.
// The rotor axis is the placement normal; positive sign is +u in its plane.
export function dedicatedHydraulicDirection(world,device,flow,clear){
    if(!clear||!flow?.through)return 0;
    const [x,y,z,,face]=device,[dx,,dz]=faces[face];
    let balance=0;
    for(let u=-1;u<=1;u++){
        const pos=[x+dx+u*dz,y-1,z+dz-u*dx];
        if(world.block(...pos)!==23||!flow.has(key(pos)))continue;
        const d=flow.through(key(pos));
        if(!d||d[1]!==0||d[0]*dx+d[2]*dz!==0)continue;
        balance+=Math.sign(d[0]*dz-d[2]*dx);
    }
    return Math.sign(balance);
}

// As baterias do farol conservam o formato antigo do save. O balanço usa
// uma única lista para ambos, inclusive quando há ramais feitos pelo jogador.
export function supply(world,state,advance,wind=3,outputs=null,status=null,flow=new Set(),intakes=null,devices=null,geometry=null,hydraulicDirections=null){
    const nodes=new Map(),changes=[],tower=state.lighthouse;
    devices??=new Map((state.electricDevices||[]).map(row=>[key(row),row]));
    outputs?.clear();
    status?.clear();
    intakes?.clear();
    hydraulicDirections?.clear();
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
            const k=key(row),device=devices.get(k),check=geometry?.get(k);
            if(role===1){
                const ready=!device||device[5]===3&&(check?.clear??rotorClear(world,device));
                if(ready&&(check?.sky??skyClear(world,x,y,z)))output=typeof wind==='function'?wind(x,z):wind;
            }
            if(role===4){
                const direction=device?dedicatedHydraulicDirection(world,device,flow,check?.clear??rotorClear(world,device)):0;
                const mask=device?(direction?1<<device[4]:0):hydraulicIntakes(world,x,y,z,flow);
                intakes?.set(k,mask);
                if(device)hydraulicDirections?.set(k,direction);
                if(mask)output=4;
            }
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
    const statuses=new Map(),outputs=new Map(),intakes=new Map(),hydraulicDirections=new Map();
    const rows=state.energy??=[],deviceRows=state.electricDevices??=[];
    const players=new Map(rows.map(r=>[key(r),r])),devices=new Map(deviceRows.map(r=>[key(r),r]));
    const geometry=new Map(),watch=new Map(),rotorCells=new Map(),skyColumns=new Map(),chunkUsers=new Map(),pending=new Set();
    const canPlace=(pos,dedicated=false)=>installed.has(key(pos))?!dedicated:players.size<limit;
    let dirty=true,revision=null;
    const chunkKey=(x,z)=>[Math.floor(x/16),Math.floor(z/16)].join(',');
    function index(map,id,k){
        if(!map.has(id))map.set(id,new Set());
        map.get(id).add(k);
    }
    function unindex(map,id,k){
        const set=map.get(id);
        if(set&&set.delete(k)&&!set.size)map.delete(id);
    }
    function track(device){
        const [x,y,z,role]=device;
        if(role!==1&&role!==4)return;
        const k=key(device),cells=rotorPlane(device),points=cells.map(key);
        const chunks=[...new Set([[x,y,z],...cells].map(([a,,b])=>chunkKey(a,b)))];
        const column=role===1?[x,z].join(','):null;
        watch.set(k,{points,chunks,column,signature:null});
        for(const ck of chunks)index(chunkUsers,ck,k);
        for(const pos of points)index(rotorCells,pos,k);
        if(column!==null)index(skyColumns,column,k);
        pending.add(k);
    }
    function untrack(k){
        const record=watch.get(k);
        if(!record)return;
        for(const pos of record.points)unindex(rotorCells,pos,k);
        for(const ck of record.chunks)unindex(chunkUsers,ck,k);
        if(record.column!==null)unindex(skyColumns,record.column,k);
        watch.delete(k);pending.delete(k);geometry.delete(k);
    }
    for(const device of devices.values())track(device);
    world.onEdit?.(changes=>{
        for(const [x,y,z] of changes){
            for(const k of rotorCells.get([x,y,z].join(','))??[])pending.add(k);
            for(const k of skyColumns.get([x,z].join(','))??[])if(y>devices.get(k)[1])pending.add(k);
        }
    });
    world.onChunk?.((x,z)=>{
        const ck=[x,z].join(',');
        for(const k of chunkUsers.get(ck)??[]){
            const record=watch.get(k);
            // The worker also reports normal remeshes of already-loaded chunks.
            // Those edits were already handled by onEdit.
            if(record.signature?.[record.chunks.indexOf(ck)]!=='1')pending.add(k);
        }
    });
    function refreshGeometry(){
        if(world.revision!==revision||world.revision===undefined){
            revision=world.revision;
            // Unloading has no onChunk notification; compare only the handful
            // of chunk flags touched by each rotor, not terrain columns.
            for(const [k,record] of watch){
                const signature=record.chunks.map(ck=>{
                    const [a,b]=ck.split(',').map(Number);
                    return +active(world,a*16,b*16);
                }).join('');
                if(!world.onEdit||signature!==record.signature)pending.add(k);
                record.signature=signature;
            }
        }
        let changed=false;
        for(const k of pending){
            const device=devices.get(k);
            if(!device)continue;
            const [x,y,z,role]=device;
            const loaded=active(world,x,z),clear=loaded&&rotorClear(world,device);
            const sky=role===1&&device[5]===3&&loaded&&skyClear(world,x,y,z);
            const prev=geometry.get(k);
            if(!prev||prev.clear!==clear||prev.sky!==sky)changed=true;
            geometry.set(k,{clear,sky});
        }
        pending.clear();
        if(changed)dirty=true;
        return changed;
    }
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
    function configureDevice(pos,role,face=0){
        const k=key(pos),row=players.get(k);
        if(!row||row[3]!==0||row[4]!==0||row[5]||devices.has(k)||!moduleAt(world.block(...pos))||![0,1,3,4].includes(role)||!Number.isInteger(face)||face<0||face>3)return false;
        const device=[...pos,role,face,0,0];
        row.splice(3,row.length-3,role,0);
        devices.set(k,device);deviceRows.push(device);track(device);
        dirty=true;
        return true;
    }
    function installBlade(pos,creative=false){
        const device=devices.get(key(pos));
        if(device?.[3]!==1||device[5]>=3||!moduleAt(world.block(...pos)))return false;
        device[5]++;
        if(!creative)device[6]++;
        if(device[5]===3)pending.add(key(pos));
        dirty=true;
        return true;
    }
    function detachBlade(pos){
        const device=devices.get(key(pos));
        if(device?.[3]!==1||!device[5]||!moduleAt(world.block(...pos)))return -1;
        const paid=device[6]===device[5]?1:0;
        device[5]--;device[6]-=paid;
        dirty=true;
        return paid;
    }
    function removed(pos){
        const k=key(pos),device=devices.get(k);
        if(players.has(k)){rows.splice(rows.indexOf(players.get(k)),1);players.delete(k)}
        if(device){deviceRows.splice(deviceRows.indexOf(device),1);devices.delete(k);untrack(k)}
        if(storage.includes(k))state.lighthouse.charge[storage.indexOf(k)]=0;
        dirty=true;
        return device??null;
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
        const device=devices.get(key(pos));
        if(device&&device[3]!==0&&device[3]!==2)return false;
        row[3]=device?(row[3]===0?2:0):(row[3]+1)%roles.length;
        if(device)device[3]=row[3];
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
        const device=devices.get(k),check=geometry.get(k);
        const blades=device&&role===1?' · '+ui.tr('Pás no eixo · %d/3').replace('%d',device[5]):'';
        const blocked=device&&(role===1||role===4)&&check&&!check.clear?' · '+ui.tr('Rotor obstruído'):'';
        const label=ui.tr(roles[role])+(role===2?' '+s.row[4]+'/12':outputs.has(k)?' '+outputs.get(k)+'/s':'')+blades+blocked;
        return label+' · +'+s.generation+' −'+s.demand+'/s'+(s.max&&(role!==2||s.max>capacity)?' · '+s.reserve+'/'+s.max:'');
    }
    // Chamado só quando a revisão do mundo muda. Compara as tomadas dos
    // módulos ativos, mesmo quando o balde ou a colocação de bloco já
    // atualizou waterworks antes deste quadro. Não faz varredura do terreno.
    function waterChanged(flow){
        const rotorChanged=refreshGeometry();
        for(const [k,old] of intakes){
            const {row}=statuses.get(k)||{},device=devices.get(k);
            const direction=device?dedicatedHydraulicDirection(world,device,flow,geometry.get(k)?.clear):0;
            if(!row||!active(world,row[0],row[2])||!moduleAt(world.block(...row.slice(0,3)))||
                (device?(direction?1<<device[4]:0):hydraulicIntakes(world,row[0],row[1],row[2],flow))!==old||
                (device&&direction!==hydraulicDirections.get(k))){
                dirty=true;
                return true;
            }
        }
        return rotorChanged;
    }
    return {outputs,statuses,intakes,hydraulicDirections,devices,geometry,canPlace,placed,configureDevice,installBlade,detachBlade,removed,cycle,toggle,describe,waterChanged,
        get dirty(){return dirty},settle(advance,wind,flow){
            refreshGeometry();
            dirty=false;
            if(!rows.length&&!active(world,78,35)){
                statuses.clear();
                outputs.clear();
                intakes.clear();hydraulicDirections.clear();
                return false;
            }
            return supply(world,state,advance,wind,outputs,statuses,flow,intakes,devices,geometry,hydraulicDirections);
        }};
}
