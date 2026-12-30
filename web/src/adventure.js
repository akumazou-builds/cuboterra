import {livingRealms} from './realms.js';
import {bellMine} from './bell.js';
import {lostModel} from './lost.js';
import * as T from 'three';
import {names,tiles,solid,firstBlock} from './blocks.js';
import {recipes,recipeNeedsBench,smelting,smelt,extras,stack,accepts,tool,enchantments,roman} from './inventory.js';
import {tr} from './market-ui.js';
const $=id=>document.getElementById(id);

// Same solo attack timings and existing item's base damage as the native game.
// Slot 36 is the secondary hand relative to the preferred-hand UI setting.
const meleeDamage={267:2,268:3,269:4,270:3,271:4,272:5,273:1.5,274:2.5,275:3.5,276:4,277:5,278:6};
const secondaryCooldown={267:1.1,268:1.1,269:1.1,270:1.7,271:1.7,272:1.7,273:.8,274:.8,275:.8,276:1,277:1,278:1};
export function attackSpec(id,slot){
    const secondary=slot===36;
    if(id===361)return {hand:Number(secondary),damage:5,cooldown:.85};
    return {hand:Number(secondary),damage:(meleeDamage[id]??1)*(secondary?.7:1),
        cooldown:secondary?(secondaryCooldown[id]??.45):.45};
}
export function attackRecovery(){
    // Keep the timers separate across item changes and hand switches.
    const remaining=[0,0];
    return {
        ready:spec=>remaining[spec.hand]<=0,
        consume:spec=>{remaining[spec.hand]=spec.cooldown},
        tick:dt=>{for(let i=0;i<2;i++)remaining[i]=Math.max(0,remaining[i]-dt);}
    };
}
export function adventure(stage,world,inv,saved,icon,say,commit,player,mobile=false){
    const {camera,scene}=stage,p=camera.position;
    const state={hp:saved?.hp??20,food:saved?.food??20,hour:saved?.hour??9,boxes:saved?.boxes??{},creative:saved?.creative??false};
    state.bell=saved?.bell??0;
    const bell=bellMine(stage,world,inv,state,say,commit,clearShot);
    state.realms=saved?.realms??Array(6).fill(0);
    const realms=livingRealms(stage,world,inv,state,say,commit,player.pull);
    state.furnaces=saved?.furnaces??{};
    let hand=inv.hand(),oven=null,station=0,wait=0,age=0,shield=-1;
    const cooldowns=attackRecovery();
    const painted=new Set();
    const enemies=[],dir=new T.Vector3();
    const falling=[];
    let visited=!!saved?.galleryVisited;
    function spawn(x,y,z,hp=12,archer=false){
        const rig=lostModel(archer);
        rig.body.position.set(x,y,z);
        scene.add(rig.body);
        enemies.push({...rig,archer,hp,hit:0,cooldown:.45,draw:0,elapsed:1});
    }
    (saved?.enemies||[]).forEach((e,i)=>spawn(...e,!!saved.archers?.[i]));
    function remove(m){scene.remove(m.body);m.dispose()}
    function clear(m,fall=false){
        enemies.splice(enemies.indexOf(m),1);
        if(fall){m.elapsed=0;falling.push(m)}
        else remove(m);
    }
    function open(x,y,z){
        return solid(world.block(x,y-1,z))&&!world.block(x,y,z)&&!world.block(x,y+1,z);
    }
    const segment=new T.Vector3();
    function clearShot(start,end){
        return !firstBlock(world,start,segment.subVectors(end,start),1,solid,true);
    }
    const line=new T.Mesh(new T.BoxGeometry(.022,.022,.65),new T.MeshBasicMaterial({color:0xffce78}));
    scene.add(line);line.visible=false;
    const from=new T.Vector3(),to=new T.Vector3();
    let flight=0;
    function attack(id,slot,hit){
        camera.getWorldDirection(dir);
        const bow=id===361;
        let best=bow?32:4,target;
        const boss=bell.target()||realms.target();
        for(const m of boss?[...enemies,boss]:enemies){
            const point=m.weak?.();
            const v=m.body.position.clone().sub(p);v.y+=1;
            if(point){
                const w=point.clone().sub(p),t=dir.dot(w);
                if(t>0&&t<best&&w.lengthSq()-t*t<.29**2&&clearShot(p,point)){
                    target=m;best=t;continue;
                }
            }
            const d=dir.dot(v);
            if(d<0||d>best||v.lengthSq()-d*d>(m===boss?.86:.47))continue;
            if(clearShot(p,v.add(p))){target=m;best=d}
        }
        if(!target&&!bow)return false;
        const spec=attackSpec(id,slot);
        if(!cooldowns.ready(spec))return true;
        if(bow&&!state.creative&&!inv.take(362)){say(tr('Flecha')+' × 0');return true}
        cooldowns.consume(spec);
        const {damage}=spec;
        if(!state.creative)inv.use(slot,true);
        if(!target)return true;
        if(target===boss){boss.hurt(damage);return true}
        target.hp-=damage;target.hit=.16;target.draw=0;
        if(target.hp<=0){clear(target,true);const loot=target.archer?362:263;if(inv.add(loot))say('+1 '+tr(names[loot]))}
        else say('♥ '+target.hp);
        return true;
    }
    function damage(amount){
        if(shield>=0&&inv.slots[shield]?.id===371){
            inv.use(shield,true);
            if(!inv.slots[shield])shield=-1;
            return;
        }
        state.hp=Math.max(0,state.hp-Math.max(1,amount-Math.floor(inv.slots.slice(37).filter(Boolean).length/2)));
        for(let i=37;i<41;i++)inv.use(i,true);
    }
    let heat=0;
    function tick(dt,death){
        heat-=dt;
        if(!state.creative && p.y<2 && heat<=0 && world.block(Math.floor(p.x),Math.floor(p.y-1.61),Math.floor(p.z))===45){
            heat=.65;
            state.hp=Math.max(0,state.hp-4);
            if(!state.hp){state.hp=state.food=20;death();return}
        }
        bell.tick(dt,amount=>{
            const before=state.hp;
            damage(amount);
            if(state.hp>0&&state.hp<before){player.stun();say(tr('Atordoado!'))}
        });
        realms.tick(dt,damage);
        if(!state.hp){state.hp=state.food=20;death();return}
        const hint=bell.hint(mobile)||realms.hint(mobile);
        if($('bellHint').textContent!==hint)$('bellHint').textContent=hint;
        age+=dt;cooldowns.tick(dt);wait-=dt;
        if(flight>0){
            flight=Math.max(0,flight-dt);
            line.position.lerpVectors(from,to,1-flight/.17);
            line.visible=flight>0;
        }
        for(let i=falling.length-1;i>=0;i--){
            const m=falling[i];m.elapsed+=dt;
            m.body.rotation.x=-Math.min(1,m.elapsed/.32)*1.48;
            if(m.elapsed>.4){remove(m);falling.splice(i,1)}
        }
        if(!visited&&Math.abs(p.x+58)<12&&Math.abs(p.z+12)<10&&Math.abs(p.y-33)<6&&enemies.length<=1
            &&world.block(-61,32,-14)===15&&world.block(-57,32,-13)===64){
            visited=true;
            if(open(-57,32,-10))spawn(-56.5,32,-9.5);
            if(open(-61,33,-12))spawn(-60.5,33,-11.5,10,true);
            say(tr('A Galeria Perdida • Siga os dormentes até o veio de ouro.'));
        }
        state.galleryVisited=visited;
        const night=state.hour<5||state.hour>=19;
        if(!night&&p.y>50)while(enemies.length)clear(enemies[0]);
        if((night||p.y<45)&&!realms.near&&!(p.x>-103&&p.x<-44&&Math.abs(p.z+12)<13&&Math.abs(p.y-33)<7)&&!state.creative&&enemies.length<3&&wait<=0){
            wait=4;
            camera.getWorldDirection(dir);
            const x=Math.floor(p.x+dir.x*7),z=Math.floor(p.z+dir.z*7);
            for(let y=Math.floor(p.y);y>p.y-7;y--){
                if(open(x,y+1,z)){spawn(x+.5,y+1,z+.5,12,enemies.length===1);break}
            }
        }
        if(age>25){age=0;state.food=Math.max(0,state.food-1);if(state.food>14)state.hp=Math.min(20,state.hp+1)}
        for(const m of [...enemies]){
            const a=m.body.position,d=Math.hypot(p.x-a.x,p.z-a.z);
            if(d>48){clear(m);continue}
            m.body.rotation.y=Math.atan2(a.x-p.x,a.z-p.z);
            m.hit-=dt;m.cooldown-=dt;m.elapsed+=dt;
            const canHit=!state.creative&&d<=(m.archer?14:1.35)&&Math.abs(p.y-a.y-1.62)<(m.archer?7:1.35);
            const walk=!state.creative&&d>(m.archer?9:1.25)&&!m.draw;
            if(walk){
                const x=a.x+(p.x-a.x)*dt*1.65/d,z=a.z+(p.z-a.z)*dt*1.65/d;
                for(const y of [a.y,a.y+1,a.y-1]){
                    if(open(Math.floor(x),y,Math.floor(z))){a.set(x,y,z);break}
                }
            }
            if(!canHit||m.cooldown>0||m.hit>0)m.draw=0;
            else m.draw+=dt/(m.archer?.8:.45);
            if(m.elapsed>=1/30||m.draw>=1){
                m.pose(m.elapsed,walk,m.draw,m.hit>0);
                m.elapsed=0;
            }
            if(m.draw>=1){
                m.draw=0;
                const origin=a.clone();origin.y+=1.16;
                if(!clearShot(origin,p))continue;
                m.cooldown=m.archer?2.25:1.85;
                if(m.archer){
                    stage.cue('bone',a.x,a.y,a.z);
                    from.copy(origin);to.copy(p);
                    line.position.copy(from);line.lookAt(to);line.visible=true;flight=.17;
                }
                damage(3);
                if(!state.hp){state.hp=state.food=20;death();break}
            }
        }
        const hud='♥ '+state.hp+'/20    ◆ '+state.food+'/20    '+String(Math.floor(state.hour)).padStart(2,'0')+':'+String(Math.floor(state.hour%1*60)).padStart(2,'0');
        if($('vitals').textContent!==hud)$('vitals').textContent=hud;
    }
    let active=0;
    function drawEnchants(){
        const row=$('enchants'),item=inv.slots[active];
        row.hidden=!!station;
        if(station)return;
        const label=document.createElement('span');
        label.textContent=tr('Encantar')+' · '+(tool(item?.id)?tr(names[item.id])+' · '+
            (state.creative?tr('Criativo'):tr('Cobre')+' × '+inv.count(260)):tr('Equipe uma picareta, um machado ou uma pá na mão ativa.'));
        row.replaceChildren(label);
        if(!tool(item?.id))return;
        for(const [key,[title,max]] of Object.entries(enchantments)){
            if(!accepts(item.id,key))continue;
            const next=(item.runes?.[key]||0)+1,b=document.createElement('button');
            b.dataset.enchant=key;
            b.disabled=!!hand.held||next>max||(!state.creative&&inv.count(260)<next);
            b.textContent=tr(title)+' '+roman[Math.min(max,next)]+(next>max?' ✓':state.creative?'':' · '+tr('%d cobre').replace('%d',next));
            b.onclick=()=>{
                if(!hand.held&&inv.enchant(active,key,state.creative)){draw();commit()}
            };
            row.append(b);
        }
    }
    function drawItem(b,s){
        if(!s)return;
        b.append(icon(tiles[s.id],tiles[s.id],s.id>=256||s.id===24));
        b.title=tr(names[s.id]);
        for(const [k,n] of Object.entries(s.runes||{}))b.title+='\n'+tr(enchantments[k][0])+' '+roman[n];
        const q=document.createElement('small');
        q.textContent=(s.runes?'✦ ':'')+(s.hp||s.n);
        b.append(q);
    }
    function moveHand(e){
        const cursor=$('held');
        cursor.style.left=Math.min(e.clientX+6,window.innerWidth-48)+'px';
        cursor.style.top=Math.min(e.clientY+6,window.innerHeight-48)+'px';
    }
    $('inventory').onpointermove=e=>{
        if(!hand.held||e.pointerType==='touch')return;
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
        drawEnchants();
        const cursor=$('held');
        cursor.replaceChildren();
        cursor.hidden=!hand.held;
        drawItem(cursor,hand.held);
        $('holding').textContent=hand.held?hand.held.n+' × '+tr(names[hand.held.id]):'';
        const root=$('grid');root.replaceChildren();
        const title=text=>{const h=document.createElement('strong');h.textContent=tr(text);root.append(h)};
        function slot(i,parent=root){
            const b=document.createElement('button');
            b.className='slot'+(i===hand.from?' active':'');
            b.dataset.slot=i;
            drawItem(b,hand.visible(i));
            b.onclick=e=>{
                const mode=$('tapMode').value;
                moveHand(e);
                hand.click(i,mode==='split',mode==='quick'||e.shiftKey);
                draw();
            };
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
            if(!oven&&recipeNeedsBench(id)&&station!==25)continue;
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
    return {state,bell,realms,draw,attack,tick,archers:()=>enemies.map(m=>m.archer),guard:(v,i=36)=>shield=v?i:-1,get blocking(){return shield>=0},enemies:()=>enemies.map(m=>[...m.body.position.toArray(),m.hp]),
        open(id,key,index=0){
            $('tapMode').value='move';
            active=index;
            station=id;
            oven=id===26?(state.furnaces[key]??=[null,null,null]):null;
            hand=inv.hand(id===27?(state.boxes[key]??=Array(27).fill(null)):oven??[]);
            painted.clear();
            draw();
        }};
}
