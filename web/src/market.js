// Estoque da sessão. Blocos gratuitos da barra não viram moeda quando
// quebrados, inclusive depois de descarregar e gerar o chunk novamente.
export function createMarket(people) {
    const bag={12:2};
    const creative=new Set();
    const stalls=people.map(p=>({stock:p.offers.map(()=>4),trades:0,line:0}));
    function available(i,j) {
        const stall=stalls[i], offers=people[i].offers;
        const [cost,n]=offers[j];
        if(j===offers.length-1 && stall.trades<2) return 'locked';
        if(!stall.stock[j]) return 'empty';
        return (bag[cost]??0)>=n ? 'ready':'short';
    }
    function trade(i,j) {
        if(available(i,j)!=='ready') return false;
        const [cost,n,gain,q]=people[i].offers[j];
        bag[cost]-=n;
        bag[gain]=(bag[gain]??0)+q;
        stalls[i].stock[j]--;
        stalls[i].trades++;
        return true;
    }
    return {
        bag,stalls,available,trade,
        dawn(){for(const stall of stalls) stall.stock.fill(4)},
        place(cells){creative.add(cells.join(','))},
        mine(cells,id) {
            if(creative.delete(cells.join(','))) return 0;
            return bag[id]=(bag[id]??0)+1;
        }
    };
}
