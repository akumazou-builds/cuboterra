import trail from '../../assets/living/trail.json' with {type:'json'};
import data from '../../assets/living/descent.json' with {type:'json'};
import images from '../../assets/living/portraits.json' with {type:'json'};
import mine from '../../assets/living/bell_mine.json' with {type:'json'};
import map from '../../assets/living/realms.json' with {type:'json'};

const rooms=[{boss:'Brocaço',name:'Mina do Sino Partido'},...map.halls];
const page=i=>data.pages[i];
export function readDescent({bell,realms}){
    return [bell,...realms.slice(0,5).map(n=>n+1),realms[5]===2?3:realms[5]];
}
export function nextObjective(states){
    const pending=states.indexOf(2);
    if(pending>=0)return pending;
    const missing=states.findIndex(n=>n!==3);
    return missing===-1?6:missing;
}
function action(i,s){
    if(i===6&&s!==1)return s===3?'Pórtico restaurado':'Abrir o ritual';
    return ['Buscar a chave','Desafiar','Selo no pedestal','Selo registrado'][s];
}
function clue(i,s){
    if(i===6){
        if(s===3)return 'O Jardim floresceu. Na praça da vila, abra o diário e toque o sino.';
        return s?'O ritual está aberto. Use o altar leste do Jardim.':'Registre os seis selos e use o altar oeste do Jardim.';
    }
    if(s===2)return 'Use o pedestal dourado com espaço livre na mochila.';
    if(s===3)return 'O selo já conta para o ritual, mesmo fora da mochila.';
    if(i===0)return s?'Entre pelo portão aberto e atravesse a arena.':'Desça a espiral da mina. A chave fica a oeste da Galeria Perdida.';
    return i===1?'Do tesouro, vire ao norte, a oeste e ao norte de novo.':'Siga para norte pela passagem entre os salões.';
}
export function destination(i,s){
    if(!i)return [mine.key,mine.arena,mine.treasure,mine.treasure][s];
    const [x,y,z]=rooms[i].at;
    const [dx,dz]=i===6&&!s?[-5,0]:s===2?page(i).prize:page(i).altar;
    return [x+dx,y,z+dz];
}

const center=([x,y,z])=>[x+.5,y,z+.5];
const d2=(a,b)=>(a[0]-b[0])**2+(a[1]-b[1])**2+(a[2]-b[2])**2;
// Mesmos degraus e cotovelos nos dois sentidos. O desvio só abre após o Brocaço.
function passage(bypass){
    return bypass?[...data.approach,...data.bypass,...data.turns.slice(1)]:
        [...data.approach,mine.arena,...data.turns];
}
function halls(count){
    return map.halls.slice(0,count).flatMap(({at:[x,y,z]},j)=>
        j===2?data.lakeBank:[[x,y,z+8],[x,y,z],[x,y,z-8]]);
}
const exits=[false,true].map(bypass=>[...passage(bypass),...halls(map.halls.length)].reverse().concat(data.plazaRoad));
export function homeward(p,unlocked){
    const bypass=unlocked&&(p[2]<-17||p[0]<-94||p[0]>-78);
    return follow(p,exits[Number(bypass)],center(trail.home.at));
}
function homeHint([x,,z]){
    if(z>0)return 'Siga para a praça';
    if(x>-60)return 'Suba a espiral';
    if(z<-145&&z>-173)return 'Contorne o lago';
    if(z<-24)return 'Volte pelos salões';
    return z<-18?'Atalho do sino':'Galeria Perdida';
}
export function waypoint(p,i,s){
    const goal=center(destination(i,s));
    const [x,y,z]=p;
    if(!i){
        if(x<-103&&z<-32&&y<40)return center(data.turns.at(-1));
        if(x<-96&&z<-17)return center(data.turns[x<-102?1:0]);
        return follow(p,s>1?[...data.approach,mine.arena]:data.approach,goal);
    }
    let path=passage(x>-78||(z<-17&&z>-25)).concat(halls(i-1));
    const [cx,cy,cz]=rooms[i].at;
    if(i!==3&&Math.abs(z-goal[2])<6&&Math.abs(y-cy)<4)return goal;
    if(z<goal[2]&&y<40){
        path=halls(map.halls.length).filter(node=>node[2]<cz-12).reverse();
        if(i===3)path.push(...data.lakeBank.slice(1).reverse());
    }
    if(i!==3&&Math.abs(goal[0]-cx-.5)>1)path.push([cx,cy,goal[2]-.5]);
    return follow(p,path,goal);
}
function follow(p,path,goal){
    let best=Infinity,chosen=goal;
    for(let n=0;n<path.length;n++){
        const a=center(path[n]),b=path[n+1]?center(path[n+1]):goal;
        const v=b.map((x,k)=>x-a[k]);
        const t=Math.min(1,Math.max(0,v.reduce((sum,x,k)=>sum+x*(p[k]-a[k]),0)/d2(a,b)));
        const dist=d2(p,a.map((x,k)=>x+t*v[k]));
        if(dist<=best){
            best=dist;
            chosen=t===0&&dist>25?a:b;
            if(d2(p,b)<1.44)chosen=path[n+2]?center(path[n+2]):goal;
        }
    }
    return chosen;
}

function homeIcon(){
    const canvas=document.createElement('canvas');
    canvas.width=canvas.height=16;
    const ctx=canvas.getContext('2d');
    data.homeIcon.forEach((row,y)=>[...row].forEach((key,x)=>{
        if(data.ink[key]){
            ctx.fillStyle='#'+data.ink[key];
            ctx.fillRect(x,y,1,1);
        }
    }));
    return canvas.toDataURL();
}
export function descentPage(state,tr,close,say,mobile,vigil){
    const $=id=>document.getElementById(id);
    let tracking=false,returning=false,at,goal=-1,house;
    function toggle(home){
        tracking=!tracking||home!==returning;
        returning=tracking&&home;
        goal=-1;
        at=null;
        $('guide').hidden=true;
        close();
    }
    const portrait=i=>'data:image/png;base64,'+images[i];
    function draw(){
        const states=readDescent(state),next=nextObjective(states);
        const count=states.slice(0,6).filter(n=>n===3).length;
        $('sealCount').textContent=tr('Selos')+'   '+count+' / 6';
        $('nextName').textContent=states[6]===3?tr('Pórtico restaurado'):tr('Próximo objetivo')+'  /  '+rooms[next].boss;
        $('trackGoal').disabled=states[6]===3;
        $('trackGoal').textContent=tr(tracking&&!returning?'Ocultar guia':'Seguir objetivo')+'   ·   '+rooms[next].boss;
        $('trackGoal').onclick=()=>toggle(false);
        $('villageGuide').hidden=vigil.available();
        if(vigil.available()){
            $('trackGoal').textContent=tr('Tocar o sino');
            $('trackGoal').disabled=vigil.playing;
            $('trackGoal').onclick=()=>{
                if(!vigil.ring())return;
                tracking=returning=false;
                $('guide').hidden=true;
                at=null;
                close();
                say(tr('As sete luzes voltaram à Vila das Flores.'));
            };
        }
        $('villageGuide').textContent=tr(returning?'Ocultar volta':'Guia da vila');
        $('villageGuide').title=tr('Siga a saída da mina até a praça da vila.');
        $('villageGuide').onclick=()=>toggle(true);
        function show(i){
            const s=states[i],[x,y,z]=destination(i,s);
            $('descent').style.setProperty('--tint','#'+page(i).tint);
            $('portrait').src=portrait(i);
            $('chamber').textContent='0'+(i+1)+'   /   '+tr(rooms[i].name);
            $('guardian').textContent=rooms[i].boss;
            $('sealStatus').textContent=tr(action(i,s))+'   ·   X '+x+'   Y '+y+'   Z '+z;
            $('clue').textContent=tr(clue(i,s));
            const restored=i===6&&s===3;
            $('tactic').textContent=tr(restored?'Cada lanterna guarda a cor de um selo. A sétima luz vem do coração do sino.':page(i).tip);
            $('how').textContent=tr(restored?'Vigília dos Sete':'Como enfrentar').toUpperCase();
            for(const [j,b] of [...$('portraits').children].entries())b.setAttribute('aria-pressed',String(j===i));
        }
        $('portraits').replaceChildren(...rooms.map(({boss},i)=>{
            const b=document.createElement('button'),image=new Image(),badge=document.createElement('span');
            image.src=portrait(i);image.alt=boss;
            b.title=boss+' · '+tr(action(i,states[i]));
            badge.textContent=states[i]===3?'✓':states[i]===2?'!':i+1;
            b.classList.toggle('recorded',states[i]===3);
            b.append(image,badge);b.onclick=()=>show(i);return b;
        }));
        show(next);
    }
    function refresh(p){
        if(!tracking)return;
        const states=readDescent(state),i=nextObjective(states);
        const arrived=returning&&d2(p,trail.home.at)<=trail.home.radius**2;
        if(arrived||(!returning&&states[6]===3)){
            tracking=returning=false;
            $('guide').hidden=true;
            if(arrived)say(tr(vigil.available()?'Abra o diário na praça para tocar o sino.':'Você chegou à praça da vila.'));
            return;
        }
        if(goal!==(returning?7:i)){
            goal=returning?7:i;
            $('guide').classList.toggle('homeward',returning);
            $('guideFace').src=returning?(house??=homeIcon()):portrait(i);
        }
        at=returning?homeward(p,states[0]>=2):waypoint(p,i,states[i]);
        const dist=Math.round(Math.sqrt(d2(at,p)));
        $('guide').hidden=false;
        $('direction').hidden=dist<=1;
        const title=returning?tr('Vila das Flores'):rooms[i].boss;
        const hint=returning?homeHint(at):action(i,states[i]);
        const line=(mobile?'':'J  ·  ')+title+'   /   '+dist+' m\n'+tr(hint);
        if($('guideText').textContent!==line)$('guideText').textContent=line;
    }
    function rotate(camera){
        if(tracking&&at){
            const a=Math.atan2(at[0]-camera.position.x,camera.position.z-at[2])+camera.rotation.y;
            $('direction').style.transform='rotate('+a+'rad)';
        }
    }
    return {draw,refresh,rotate,get tracking(){return tracking}};
}
