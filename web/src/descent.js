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
        if(s===3)return 'Você restaurou o Jardim Petrificado.';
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
export function waypoint(p,i,s){
    const goal=center(destination(i,s));
    const [x,y,z]=p;
    if(x<-103&&z<-32&&y<40){
        if(!i)return center(data.turns.at(-1));
        return Math.abs(z-goal[2])<14?goal:[-111.5,goal[1],goal[2]];
    }
    if(!i&&x<-96&&z<-17)return center(data.turns[x<-102?1:0]);
    const path=data.approach.slice();
    if(i||s>0)path.push(mine.key);
    if(i||s>1)path.push(mine.arena);
    if(i)path.push(...data.turns);
    let best=Infinity,chosen=goal;
    for(let n=0;n<path.length;n++){
        const a=center(path[n]),b=path[n+1]?center(path[n+1]):goal;
        const v=b.map((x,k)=>x-a[k]);
        const t=Math.min(1,Math.max(0,v.reduce((sum,x,k)=>sum+x*(p[k]-a[k]),0)/d2(a,b)));
        const dist=d2(p,a.map((x,k)=>x+t*v[k]));
        if(dist<=best){
            best=dist;
            chosen=t===0&&dist>25?a:b;
            if(d2(p,b)<6.25)chosen=path[n+2]?center(path[n+2]):goal;
        }
    }
    return chosen;
}

export function descentPage(state,tr,close){
    const $=id=>document.getElementById(id);
    let tracking=false,at,goal=-1;
    const portrait=i=>'data:image/png;base64,'+images[i];
    function draw(){
        const states=readDescent(state),next=nextObjective(states);
        const count=states.slice(0,6).filter(n=>n===3).length;
        $('sealCount').textContent=tr('Selos')+'   '+count+' / 6';
        $('nextName').textContent=states[6]===3?tr('Pórtico restaurado'):tr('Próximo objetivo')+'  /  '+rooms[next].boss;
        $('trackGoal').disabled=states[6]===3;
        $('trackGoal').textContent=tr(tracking?'Ocultar guia':'Seguir objetivo')+'   ·   '+rooms[next].boss;
        $('trackGoal').onclick=()=>{tracking=!tracking;goal=-1;$('guide').hidden=true;close()};
        function show(i){
            const s=states[i],[x,y,z]=destination(i,s);
            $('descent').style.setProperty('--tint','#'+page(i).tint);
            $('portrait').src=portrait(i);
            $('chamber').textContent='0'+(i+1)+'   /   '+tr(rooms[i].name);
            $('guardian').textContent=rooms[i].boss;
            $('sealStatus').textContent=tr(action(i,s))+'   ·   X '+x+'   Y '+y+'   Z '+z;
            $('clue').textContent=tr(clue(i,s));
            $('tactic').textContent=tr(page(i).tip);
            $('how').textContent=tr('Como enfrentar').toUpperCase();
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
        if(states[6]===3){tracking=false;$('guide').hidden=true;return}
        if(goal!==i){goal=i;$('guideFace').src=portrait(i)}
        at=waypoint(p,i,states[i]);
        const dist=Math.round(Math.sqrt(d2(at,p)));
        $('guide').hidden=false;
        $('direction').hidden=dist<=2;
        const line='J  ·  '+rooms[i].boss+'   /   '+dist+' m\n'+tr(action(i,states[i]));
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
