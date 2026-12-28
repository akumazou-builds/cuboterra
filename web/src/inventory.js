import {names,tiles} from './blocks.js';

export const extras={
    25:['Bancada',29],26:['Fornalha',31],27:['Baú',33],
    256:['Graveto',48],258:['Lingote de ferro',50],260:['Lingote de cobre',52],263:['Maçã',55],264:['Carne crua',56],265:['Carne assada',57],
    267:['Picareta de madeira',59,60],268:['Picareta de pedra',60,132],269:['Picareta de ferro',61,250],
    276:['Espada de madeira',68,60],277:['Espada de pedra',69,132],278:['Espada de ferro',70,250],
    287:['Capacete de ferro',132,100],288:['Peitoral de ferro',133,140],289:['Calças de ferro',134,120],290:['Botas de ferro',135,90],
    361:['Arco',205,180],362:['Flecha',206],371:['Escudo',191,160],
    389:['Selo do Sino Partido',312],390:['Selo da Raiz Desperta',313],391:['Selo do Prisma',314],
    392:['Selo da Maré',315],393:['Selo da Magnetita',316],394:['Selo da Brasa',317],
    433:['Ovo de tartaruga',359],434:['Ovo de peixe-palhaço',360],435:['Ovo de salmão',361],
    436:['Ovo de carpa',362],437:['Ovo de betta',363],438:['Balão a gás',364]
};
for(const [key,[name,tile]] of Object.entries(extras)){names[key]=name;tiles[key]=tile}
export const recipes=[
    [15,4,[[13,1]]],[15,4,[[14,1]]],[15,4,[[55,1]]],[256,4,[[15,2]]],[24,4,[[256,1],[8,1]]],
    [25,1,[[15,4]]],[26,1,[[3,8]]],[27,1,[[15,8]]],
    [267,1,[[15,3],[256,2]]],[268,1,[[3,3],[256,2]]],[269,1,[[258,3],[256,2]]],
    [276,1,[[15,2],[256,1]]],[277,1,[[3,2],[256,1]]],[278,1,[[258,2],[256,1]]],
    [361,1,[[256,3],[16,3]]],[362,6,[[256,2],[5,1]]],[371,1,[[15,6],[258,1]]],
    ...[5,8,7,4].map((n,i)=>[287+i,1,[[258,n]]]),
    [438,2,[[16,3],[20,1],[256,2],[24,1]]]
];
export const smelting=[[260,1,[[12,1],[8,1]]],[258,1,[[9,1],[8,1]]],[265,1,[[264,1],[8,1]]],[20,2,[[4,2],[8,1]]]];
export const limit=id=>id===438?8:(id>=389&&id<=394)||extras[id]?.[2]?1:64;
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
export function validItem(item){
    return item===null || Number.isInteger(item?.id)&&Object.hasOwn(names,item.id)&&Number.isInteger(item.n)&&item.n>0&&item.n<=limit(item.id)
        &&Number.isInteger(item.hp)&&item.hp>=0&&item.hp<=(extras[item.id]?.[2]||0);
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
    function use(i,wear=false){
        const s=slots[i];
        if(!s)return false;
        if(wear){if(!s.hp)return false;if(--s.hp===0)slots[i]=null}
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
    return {slots,count,exchange,transfer,hand,use,add:(id,n=1)=>exchange([],id,n),take:(id,n=1)=>exchange([[id,n]],0,0)};
}
