import {names,tiles} from './blocks.js';

export const extras={
    256:['Graveto',48],258:['Lingote de ferro',50],260:['Lingote de cobre',52],263:['Maçã',55],264:['Carne crua',56],265:['Carne assada',57],
    266:['Frutas silvestres',58],
    367:['Pão camponês',187],368:['Torta de maçã',188],369:['Tortinha silvestre',189],370:['Ensopado de cogumelos',190],
    267:['Picareta de madeira',59,60],268:['Picareta de pedra',60,132],269:['Picareta de ferro',61,250],
    270:['Machado de madeira',62,59],271:['Machado de pedra',63,131],272:['Machado de ferro',64,250],
    273:['Pá de madeira',65,59],274:['Pá de pedra',66,131],275:['Pá de ferro',67,250],
    276:['Espada de madeira',68,60],277:['Espada de pedra',69,132],278:['Espada de ferro',70,250],
    287:['Capacete de ferro',132,100],288:['Peitoral de ferro',133,140],289:['Calças de ferro',134,120],290:['Botas de ferro',135,90],
    361:['Arco',205,180],362:['Flecha',206],371:['Escudo',191,160],
    372:['Balde',372],373:['Balde de água',373],
    389:['Selo do Sino Partido',312],390:['Selo da Raiz Desperta',313],391:['Selo do Prisma',314],
    392:['Selo da Maré',315],393:['Selo da Magnetita',316],394:['Selo da Brasa',317],
    433:['Ovo de tartaruga',359],434:['Ovo de peixe-palhaço',360],435:['Ovo de salmão',361],
    436:['Ovo de carpa',362],437:['Ovo de betta',363],438:['Balão a gás',364],439:['Pá de moinho',366],
    440:['Gerador eólico',367],442:['Gerador hidrelétrico',369],443:['Lâmpada elétrica',370]
};
for(const [key,[name,tile]] of Object.entries(extras)){names[key]=name;tiles[key]=tile}
export const recipes=[
    [15,4,[[13,1]]],[15,4,[[14,1]]],[15,4,[[55,1]]],[256,4,[[15,2]]],[24,4,[[256,1],[8,1]]],
    [25,1,[[15,4]]],[26,1,[[3,8]]],[27,1,[[15,8]]],
    [267,1,[[15,3],[256,2]]],[268,1,[[3,3],[256,2]]],[269,1,[[258,3],[256,2]]],
    ...[15,3,258].flatMap((material,i)=>[
        [270+i,1,[[material,3],[256,2]]],[273+i,1,[[material,1],[256,2]]]
    ]),
    [276,1,[[15,2],[256,1]]],[277,1,[[3,2],[256,1]]],[278,1,[[258,2],[256,1]]],
    [361,1,[[256,3],[16,3]]],[362,6,[[256,2],[5,1]]],[371,1,[[15,6],[258,1]]],
    ...[5,8,7,4].map((n,i)=>[287+i,1,[[258,n]]]),
    [367,1,[[71,3]]],[368,1,[[263,2],[71,2]]],
    [369,1,[[266,2],[71,2]]],[370,1,[[49,1],[50,1],[71,1]]],
    [439,1,[[15,3],[256,1],[260,1]]],
    [372,1,[[258,3]]],
    [440,1,[[260,2],[258,2],[15,1]]],
    [442,1,[[15,4],[258,2],[260,1]]],
    [443,1,[[20,2],[260,1],[258,1]]],
    [254,2,[[260,1],[20,1],[258,1]]],
    [438,2,[[16,3],[20,1],[256,2],[24,1]]]
];
// Valores de fome do ItemDB Godot. Comida não cura a vida diretamente.
const FOOD=Object.freeze({263:4,264:3,265:8,266:2,367:5,368:9,369:7,370:8});
export const foodValue=id=>FOOD[id]||0;
export function eatFood(inv,state,slot){
    const points=foodValue(inv.slots[slot]?.id);
    if(!points||state.creative||state.food>=20||!inv.use(slot))return false;
    state.food=Math.min(20,state.food+points);
    return true;
}
// Trigo é uma pilha normal; o arbusto nativo fornece duas frutas em Sobrevivência.
export const harvestDrop=(id,n,creative=false)=>id===33&&!creative?[266,2]:[id,n];
export const recipeNeedsBench=id=>id===367||id===439||id===254||id===372||(id===440||id===442);
export const smelting=[[260,1,[[12,1],[8,1]]],[258,1,[[9,1],[8,1]]],[265,1,[[264,1],[8,1]]],[20,2,[[4,2],[8,1]]]];
export const limit=id=>id===438||id===439?8:id===372||id===373||(id>=389&&id<=394)||extras[id]?.[2]?1:64;
export function furnaceFits(i,id) {
    return i===0 ? smelting.some(([, ,cost])=>cost[0][0]===id)
        : i===1 ? id===8 : i===2 && smelting.some(([out])=>out===id);
}
export function smelt(oven,[id,n,cost],apply=true) {
    const [input,fuel,output]=oven;
    if(input?.id!==cost[0][0] || input.n<cost[0][1] || fuel?.id!==8 || fuel.n<cost[1][1])return false;
    if(output && (output.id!==id || output.n+n>limit(id)))return false;
    if(apply){
        for(let i=0;i<2;i++)if((oven[i].n-=cost[i][1])===0)oven[i]=null;
        oven[2]=stack(id,(output?.n||0)+n);
    }
    return true;
}
export const stack=(id,n=1)=>({id,n,hp:extras[id]?.[2]||0});
export const fits=(i,id)=>i<37 || i-37===id-287;
export const enchantments={
    efficiency:['Eficiência',5],unbreaking:['Durabilidade',3],fortune:['Fortuna',3]
};
export const roman=['','I','II','III','IV','V'];
export const pick=id=>id>=267&&id<=269;
export const tool=id=>id>=267&&id<=275;
export const accepts=(id,key)=>tool(id)&&Object.hasOwn(enchantments,key)&&(key!=='fortune'||pick(id));
function validRunes({id,runes,hp}){
    return runes===undefined || hp>0&&tool(id)&&!!runes&&typeof runes==='object'&&!Array.isArray(runes)&&
        Object.entries(runes).every(([k,v])=>accepts(id,k)&&Number.isInteger(v)&&v>0&&v<=enchantments[k][1]);
}
export function miningTime(item,id){
    if([24,29,30,31,49,50].includes(id))return 0;
    const stone=[3,7,8,9,10,11,12,18,19,26,46,47,65,66].includes(id);
    const wood=[13,14,15,25,27,51,55,64].includes(id);
    const soil=[1,2,4,5,6,48].includes(id);
    const match=tool(item?.id)&&(pick(item.id)?stone:item.id<=272?wood:soil);
    if(!match)return stone?2.5:wood?2:soil ? .75 : .32;
    const hardness=(id>=8&&id<=12||id===46||id===47)?3:stone?1.5:wood?2:.6;
    return 1.5*hardness/([2,4,6][(item.id-267)%3]*(1+.35*(item.runes?.efficiency||0)));
}
export function yieldCount(item,id,natural){
    const rank=item?.runes?.fortune;
    if(!rank||!natural||!pick(item.id)||!(id===8||item.id===269&&(id===11||id===46)))return 1;
    return Math.random()<rank*.2?2:1;
}
export function validItem(item){
    return item===null || Number.isInteger(item?.id)&&Object.hasOwn(names,item.id)&&Number.isInteger(item.n)&&item.n>0&&item.n<=limit(item.id)
        &&Number.isInteger(item.hp)&&item.hp>=0&&item.hp<=(extras[item.id]?.[2]||0)&&validRunes(item);
}
export function inventory(saved){
    const slots=saved||Array(41).fill(null);
    const count=id=>slots.slice(0,36).reduce((sum,s)=>sum+(s?.id===id?s.n:0),0);
    function insert(list,id,n) {
        for(let i=0;i<36&&n;i++)if(list[i]?.id===id){
            const amount=Math.min(n,limit(id)-list[i].n);
            list[i].n+=amount;n-=amount;
        }
        for(let i=0;i<36&&n;i++)if(!list[i]){
            const amount=Math.min(n,limit(id));list[i]=stack(id,amount);n-=amount;
        }
        return !n;
    }
    function exchange(costs,id,n,apply=true){
        const copy=slots.map(s=>s&&{...s});
        for(let [key,amount] of costs){
            for(let i=35;i>=0&&amount;i--)if(copy[i]?.id===key){
                const qty=Math.min(amount,copy[i].n);
                copy[i].n-=qty;amount-=qty;
                if(!copy[i].n)copy[i]=null;
            }
            if(amount)return false;
        }
        if(n&&!insert(copy,id,n))return false;
        if(apply)slots.splice(0,slots.length,...copy);
        return true;
    }
    function enchant(i,key,creative=false){
        const item=slots[i];
        if(!item?.hp||!accepts(item.id,key))return false;
        const level=(item.runes?.[key]||0)+1;
        if(level>enchantments[key][1]||!creative&&!exchange([[260,level]],0,0))return false;
        slots[i].runes={...item.runes,[key]:level};
        return true;
    }
    function use(i,wear=false){
        const s=slots[i];
        if(!s)return false;
        if(wear){
            if(!s.hp)return false;
            if(s.runes?.unbreaking&&Math.random()>=1/(1+s.runes.unbreaking))return true;
            if(--s.hp===0)slots[i]=null;
        }
        else if(--s.n===0)slots[i]=null;
        return true;
    }
    // A pilha em movimento continua no slot de origem até o depósito.
    // Fechar a tela ou salvar durante a divisão nunca remove itens.
    function transfer(from,to,amount=Infinity,box=[],swap=true) {
        const a=from<41?slots:box,b=to<41?slots:box;
        const x=from<41?from:from-41,y=to<41?to:to-41;
        const one=a[x],two=b[y];
        if(!one||from===to||x<0||y<0||y>=b.length||to<41&&!fits(to,one.id))return 0;
        if(box.length===3 && to>=41 && (y===2||!furnaceFits(y,one.id)))return 0;
        if(!two || two.id===one.id && one.hp===two.hp && limit(one.id)>1){
            const moved=Math.min(amount,one.n,limit(one.id)-(two?.n||0));
            if(moved<=0)return 0;
            if(two)two.n+=moved;
            else b[y]={...one,n:moved};
            one.n-=moved;
            if(!one.n)a[x]=null;
            return moved;
        }
        if(box.length===3 && from>=41 && (x===2||!furnaceFits(x,two.id)))return 0;
        if(swap && amount>=one.n && (from>=41||fits(from,two.id))){
            a[x]=two;b[y]=one;
            return one.n;
        }
        return 0;
    }
    function hand(box=[]) {
        let from=-1,n=0;
        const at=i=>i<41?slots[i]:box[i-41];
        const cancel=()=>{from=-1;n=0};
        function quick(i){
            const [start,end]=i>=36?[0,36]:box.length?[41,41+box.length]:i<9?[9,36]:[0,9];
            for(const empty of [false,true]){
                for(let j=start;j<end&&at(i);j++){
                    if((at(j)==null)===empty)transfer(i,j,Infinity,box,false);
                }
            }
        }
        function click(i,right=false,shift=false){
            const target=at(i);
            if(!n){
                if(!target)return;
                if(shift&&!right)return quick(i);
                from=i;
                n=right?Math.ceil(target.n/2):target.n;
            }else{
                if(from===i)n=right?n-1:0;
                else n-=transfer(from,i,right?1:n,box,!right);
                if(!n)cancel();
            }
        }
        function visible(i){
            const stack=at(i);
            if(i!==from)return stack;
            return stack.n>n?{...stack,n:stack.n-n}:null;
        }
        return {click,visible,cancel,get from(){return from},get held(){return n?{...at(from),n}:null}};
    }
    return {slots,count,exchange,transfer,hand,use,enchant,add:(id,n=1)=>exchange([],id,n),take:(id,n=1)=>exchange([[id,n]],0,0)};
}

// Como no Godot, ao alternar a mão o item acompanha o gesto. O outro
// espaço recebe a pilha anterior inteira, inclusive runas e desgaste.
export function switchHand(slots,selected,secondary){
    const from=secondary?36:selected,to=secondary?selected:36;
    if(slots[from])[slots[from],slots[to]]=[slots[to],slots[from]];
    return !secondary;
}
