import * as T from 'three';
import {names,tiles,solid} from './blocks.js';
import {recipes,smelting,smelt,extras,stack} from './inventory.js';
import {tr} from './market-ui.js';
const $=id=>document.getElementById(id);
export function adventure(stage,world,inv,saved,icon,say){
    const {camera,scene}=stage,p=camera.position;
    const state={hp:saved?.hp??20,food:saved?.food??20,hour:saved?.hour??9,boxes:saved?.boxes??{},creative:saved?.creative??false};
    state.furnaces=saved?.furnaces??{};
    let hand=inv.hand(),oven=null,station=0,charge=0,wait=0,age=0,shield=false;
    const painted=new Set();
    const enemies=[],dir=new T.Vector3();
    function spawn(x,y,z,hp=12){
        const body=new T.Group();
        function part(w,h,d,x,y,z,color){
            const m=new T.Mesh(new T.BoxGeometry(w,h,d),new T.MeshBasicMaterial({color}));
            m.position.set(x,y,z);body.add(m);
        }
        part(.6,.77,.31,0,1,0,0x28565c);part(.55,.55,.52,0,1.62,0,0x668450);
        for(const s of [-1,1]){
            part(.25,.65,.25,.15*s,.32,0,0x283048);
            part(.19,.2,.75,.4*s,1.23,.28,0x597047);
            part(.12,.07,.04,.13*s,1.65,.26,0xffbb51);
        }
        body.position.set(x,y,z);scene.add(body);enemies.push({body,hp,hit:0});
    }
    for(const e of saved?.enemies||[])spawn(...e);
    const clear=m=>{scene.remove(m.body);m.body.children.forEach(c=>{c.geometry.dispose();c.material.dispose()});enemies.splice(enemies.indexOf(m),1)};
    function attack(id,slot,hit){
        camera.getWorldDirection(dir);
        const bow=id===361;
        let best=bow?36:4,target;
        for(const m of enemies){
            const v=m.body.position.clone().sub(p);v.y+=1;
            const d=dir.dot(v);
            if(d<0||d>best||v.lengthSq()-d*d>.47)continue;
            let blocked=false;
            for(let k=.2;k<d-.2;k+=.2)if(solid(world.block(Math.floor(p.x+dir.x*k),Math.floor(p.y+dir.y*k),Math.floor(p.z+dir.z*k)))){blocked=true;break}
            if(!blocked){target=m;best=d}
        }
        if(!target)return false;
        if(charge>0)return true;
        if(bow&&!inv.take(362)){say(tr('Flecha')+' × 0');return true}
        charge=bow?.7:.36;
        target.hp-=({276:4,277:5,278:6,361:8})[id]||2;
        inv.use(slot,true);target.hit=.16;
        if(target.hp<=0){clear(target);inv.add(263);say('+1 '+tr(names[263]))}
        else say('♥ '+target.hp);
        return true;
    }
    let heat=0;
    function tick(dt,death){
        heat-=dt;
        if(!state.creative && p.y<2 && heat<=0 && world.block(Math.floor(p.x),Math.floor(p.y-1.61),Math.floor(p.z))===45){
            heat=.65;
            state.hp=Math.max(0,state.hp-4);
            if(!state.hp){state.hp=state.food=20;death();return}
        }
        age+=dt;charge-=dt;wait-=dt;
        const night=state.hour<5||state.hour>=19;
        if(!night&&p.y>50)while(enemies.length)clear(enemies[0]);
        if((night||p.y<45)&&!state.creative&&enemies.length<3&&wait<=0){
            wait=4;
            camera.getWorldDirection(dir);
            const x=Math.floor(p.x+dir.x*7),z=Math.floor(p.z+dir.z*7);
            for(let y=Math.floor(p.y);y>p.y-7;y--){
                if(solid(world.block(x,y,z))&&!world.block(x,y+1,z)&&!world.block(x,y+2,z)){spawn(x+.5,y+1,z+.5);break}
            }
        }
        if(age>25){age=0;state.food=Math.max(0,state.food-1);if(state.food>14)state.hp=Math.min(20,state.hp+1)}
        for(const m of [...enemies]){
            const a=m.body.position,d=Math.hypot(p.x-a.x,p.z-a.z);
            if(d>48){clear(m);continue}
            m.body.rotation.y=Math.atan2(p.x-a.x,p.z-a.z);
            m.hit-=dt;m.body.children[1].material.color.setHex(m.hit>0?0xce583c:0x668450);
            if(d>1.25){
                const x=a.x+(p.x-a.x)*dt*1.65/d,z=a.z+(p.z-a.z)*dt*1.65/d;
                for(const y of [a.y,a.y+1,a.y-1]){
                    const cell=h=>world.block(Math.floor(x),h,Math.floor(z));
                    if(!cell(y)&&!cell(y+1)&&solid(cell(y-1))){a.set(x,y,z);break}
                }
            }else if(Math.abs(p.y-a.y-1.62)<1.6&&m.hit<=0&&!state.creative){
                m.hit=1.1;
                if(shield&&inv.slots[36]?.id===371)inv.use(36,true);
                else{
                    state.hp=Math.max(0,state.hp-Math.max(1,3-Math.floor(inv.slots.slice(37).filter(Boolean).length/2)));
                    for(let i=37;i<41;i++)inv.use(i,true);
                    if(!state.hp){state.hp=state.food=20;death();break}
                }
            }
        }
        const hud='♥ '+state.hp+'/20    ◆ '+state.food+'/20    '+String(Math.floor(state.hour)).padStart(2,'0')+':'+String(Math.floor(state.hour%1*60)).padStart(2,'0');
        if($('vitals').textContent!==hud)$('vitals').textContent=hud;
    }
    function drawItem(b,s){
        if(!s)return;
        b.append(icon(tiles[s.id],tiles[s.id],s.id>=256||s.id===24));
        b.title=tr(names[s.id]);
        const q=document.createElement('small');
        q.textContent=s.hp||s.n;
        b.append(q);
    }
    function moveHand(e){
        const cursor=$('held');
        cursor.style.left=Math.min(e.clientX+6,window.innerWidth-48)+'px';
        cursor.style.top=Math.min(e.clientY+6,window.innerHeight-48)+'px';
    }
    $('inventory').onpointermove=e=>{
        if(!hand.held)return;
        moveHand(e);
        if(!(e.buttons&2))return;
        const button=e.target.closest('#grid [data-slot]');
        if(!button)return;
        const i=Number(button.dataset.slot);
        if(painted.has(i))return;
        painted.add(i);
        hand.click(i,true);
        draw();
    };
    $('grid').oncontextmenu=e=>e.preventDefault();
    function draw(){
        const cursor=$('held');
        cursor.replaceChildren();
        cursor.hidden=!hand.held;
        drawItem(cursor,hand.held);
        const root=$('grid');root.replaceChildren();
        const title=text=>{const h=document.createElement('strong');h.textContent=tr(text);root.append(h)};
        function slot(i,parent=root){
            const b=document.createElement('button');
            b.className='slot'+(i===hand.from?' active':'');
            b.dataset.slot=i;
            drawItem(b,hand.visible(i));
            b.onclick=e=>{moveHand(e);hand.click(i,false,e.shiftKey);draw()};
            b.onmousedown=e=>{
                if(e.button!==2)return;
                e.preventDefault();
                moveHand(e);
                painted.clear();
                painted.add(i);
                hand.click(i,true);
                draw();
            };
            parent.append(b)
        }
        title('Mochila');for(let i=9;i<36;i++)slot(i);
        title('Barra rápida');for(let i=0;i<9;i++)slot(i);
        title('Mão esquerda');for(let i=36;i<41;i++)slot(i);
        if(station===27){title('Baú');for(let i=41;i<68;i++)slot(i)}
        const list=$('recipes'),header=document.createElement('h2');
        header.textContent=tr(station===26?'Fornalha':'Receitas');list.replaceChildren(header);
        if(oven){
            const row=document.createElement('div');
            row.className='furnace';
            for(const [i,label] of ['Entrada','Combustível','Saída'].entries()){
                const item=document.createElement('div');
                item.append(tr(label));
                slot(41+i,item);
                row.append(item);
            }
            root.append(row);
        }
        for(const recipe of oven?smelting:recipes){
            const [id,n,cost]=recipe;
            const staged=oven?.some(Boolean);
            const make=apply=>staged?smelt(oven,recipe,apply):inv.exchange(cost,id,n,apply);
            const b=document.createElement('button');
            b.disabled=!make(false);
            b.textContent=n+' × '+tr(names[id])+'  ←  '+cost.map(([a,q])=>q+' '+tr(names[a])).join(' + ');
            b.prepend(icon(tiles[id],tiles[id],id>=256||id===24));
            b.onclick=e=>{
                hand.cancel();
                for(let j=0;j<(e.shiftKey?64:1);j++)if(!make(true))break;
                if(staged&&e.shiftKey)hand.click(43,false,true);
                draw();
            };
            list.append(b);
        }
    }
    return {state,draw,attack,tick,guard:v=>shield=v,enemies:()=>enemies.map(m=>[...m.body.position.toArray(),m.hp]),
        open(id,key){
            station=id;
            oven=id===26?(state.furnaces[key]??=[null,null,null]):null;
            hand=inv.hand(id===27?(state.boxes[key]??=Array(27).fill(null)):oven??[]);
            painted.clear();
            draw();
        }};
}
