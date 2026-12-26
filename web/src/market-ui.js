import village from '../../assets/living/village.json' with {type:'json'};
import { tiles } from './blocks.js';
export const people=village.people;
const $=id=>document.getElementById(id);
let locale='pt_BR';
export const tr=pt=>CATALOG[pt]?.[['en','es','zh_CN'].indexOf(locale)]??pt;
export function translateUI(changed) {
    const labels=[];
    const roots=['screen','pause','market','loading','inventory'];
    for(const id of roots) {
        const w=document.createTreeWalker($(id),NodeFilter.SHOW_TEXT);
        while(w.nextNode()){
            const node=w.currentNode,word=node.textContent.trim();
            if(!word) continue;
            const m=word.match(/^([A-Z] · )(.+)$/);
            if(CATALOG[m?.[2]??word]) labels.push([node,m?.[1]??'',m?.[2]??word]);
        }
    }
    try {const saved=localStorage.getItem('cuboterra.web.language');
        if(['pt_BR','en','es','zh_CN'].includes(saved)) $('lang').value=saved} catch {}
    function apply(){
        locale=$('lang').value;
        document.documentElement.lang=locale.replace('_','-');
        document.title='Cuboterra · '+tr('Mundo Vivo');
        $('brand').querySelector('small').textContent=tr('Mundo Vivo').toUpperCase()+' · 0.1.4';
        $('pause').querySelector('small').textContent='CUBOTERRA  /  '+tr('Mundo Vivo').toUpperCase();
        for(const [node,prefix,word] of labels) node.textContent=prefix+tr(word);
        for(const [id,key] of [['gear','Opções'],['help','Ajuda']]) {
            $(id).title=tr(key);
            $(id).setAttribute('aria-label',tr(key));
        }
        document.querySelector('canvas').setAttribute('aria-label',tr('Mundo de Cuboterra'));
        changed();
    }
    $('lang').onchange=()=>{apply();try{localStorage.setItem('cuboterra.web.language',locale)}catch{}};
    apply();
}

export function merchantPanel(market,icon,state,setOpen) {
    let id=-1;
    const status={ready:'Trocar',empty:'Volte ao amanhecer',short:'Faltam itens',locked:'Faça duas trocas',full:'Libere espaço na mochila.'};
    function draw() {
        const p=people[id],s=market.stalls[id];
        $('merchant').textContent=p.name+' · '+tr(p.job);
        $('rank').textContent=s.trades>=2?tr('Oferta especial liberada'):tr('Confiança  %d / 2').replace('%d',s.trades);
        $('deals').replaceChildren();
        p.offers.forEach(([cost,n,gain,q],j)=>{
            const row=document.createElement('div');
            row.className='deal';
            function item(id,count,pay) {
                const box=document.createElement('div'),title=document.createElement('div');
                box.className='item';
                title.textContent=count+' × '+tr(village.items[id]);
                if(pay) {
                    const small=document.createElement('small');
                    small.textContent=tr('Na mochila  %d').replace('%d',market.bag[id]??0);
                    title.append(small);
                }
                box.append(icon(tiles[id],tiles[id],id>=256||[24,29,30].includes(id)),title);
                return box;
            }
            const stock=document.createElement('small'),arrow=document.createElement('b'),action=document.createElement('button');
            arrow.textContent='→';
            stock.textContent=s.stock[j]+'/4';
            const state=market.available(id,j);
            action.textContent=tr(status[state]);
            action.disabled=state!=='ready';
            action.onclick=()=>{
                if(!market.trade(id,j)) return;
                $('line').textContent=tr('Troca concluída.')+'  +'+q+' '+tr(village.items[gain]);
                draw();
            };
            row.append(item(cost,n,true),arrow,item(gain,q,false),stock,action);
            $('deals').append(row);
        });
    }
    function chat(){
        const {lines,route}=people[id];
        const n=market.stalls[id].line++%(lines.length+1);
        $('line').textContent=tr(n?lines[n-1]:(state.lanterns&route.bit?route.after:route.before));
    }
    function close(){
        $('market').hidden=true;
        id=-1;
        setOpen(false);
    }
    $('chat').onclick=chat;
    $('back').onclick=close;
    return {isOpen:()=>id>=0,close,open(i){id=i;setOpen(true);$('market').hidden=false;draw();chat();$('chat').focus()}};
}
