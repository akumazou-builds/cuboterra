// Estoque da sessão. Blocos gratuitos da barra não viram moeda quando
// quebrados, inclusive depois de descarregar e gerar o chunk novamente.
export function createMarket(people,inv,saved) {
    const bag=inv?new Proxy({},{get:(_,id)=>inv.count(Number(id))}):{260:2};
    const creative=new Set(saved?.free);
    const stalls=people.map(p=>({stock:p.offers.map(()=>4),trades:0,line:0}));
    if(saved) saved.stalls.forEach((s,i)=>Object.assign(stalls[i],s));
    function available(i,j) {
        const stall=stalls[i], offers=people[i].offers;
        const [cost,n]=offers[j];
        if(j===offers.length-1 && stall.trades<2) return 'locked';
        if(!stall.stock[j]) return 'empty';
        if((bag[cost]??0)<n)return 'short';
        return inv&&!inv.exchange([[cost,n]],offers[j][2],offers[j][3],false)?'full':'ready';
    }
    function trade(i,j) {
        if(available(i,j)!=='ready') return false;
        const [cost,n,gain,q]=people[i].offers[j];
        if(inv){if(!inv.exchange([[cost,n]],gain,q))return false}
        else {bag[cost]-=n;bag[gain]=(bag[gain]??0)+q}
        stalls[i].stock[j]--;
        stalls[i].trades++;
        return true;
    }
    return {
        bag,stalls,available,trade,creative,
        dawn(){for(const stall of stalls) stall.stock.fill(4)},
        place(cells){creative.add(cells.join(','))},
        mine(cells,id,n=1) {
            if(creative.delete(cells.join(','))) return 0;
            if(inv)return inv.add(id,n)?inv.count(id):0;
            return bag[id]=(bag[id]??0)+n;
        }
    };
}
