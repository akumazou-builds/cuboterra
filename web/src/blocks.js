export const tiles = {
    1:0,2:2,3:3,4:4,5:5,6:6,7:8,8:10,9:11,10:12,11:13,12:14,13:15,14:17,15:19,16:20,17:21,18:22,
    19:23,20:24,23:27,24:28,25:29,26:31,27:33,28:35,29:36,30:37,31:38,33:40,45:255,46:41,47:42,48:43,49:44,50:45,51:46,52:47,55:184,56:185,62:235,64:237,65:238,66:239,71:244,254:253,255:254
};
export const names = {
    1:'Grama',2:'Terra',3:'Rocha',4:'Areia',5:'Cascalho',6:'Neve',7:'Arenito',
    8:'Carvão',9:'Ferro',10:'Ouro',11:'Diamante',12:'Cobre',13:'Tronco',14:'Pinheiro',15:'Tábuas',
    16:'Folhas',17:'Acículas',18:'Pedra lisa',19:'Tijolos',20:'Vidro',23:'Água',24:'Tocha',25:'Bancada',26:'Fornalha',27:'Baú',28:'Rocha matriz',
    29:'Papoula',30:'Margarida',31:'Capim',33:'Arbusto de frutas',45:'Lava',46:'Deborita',47:'Platina',
    48:'Micélio',49:'Cogumelo vermelho',50:'Cogumelo castanho',51:'Haste de fungo gigante',52:'Chapéu de fungo gigante',
    55:'Cerejeira',56:'Flores de cerejeira',62:'Reboco',64:'Viga',65:'Pedra rústica',66:'Telhas',71:'Trigo',254:'Módulo elétrico'
};
export const plant = id => id===24 || id===49 || id===50 || id===33 || id===71 || (id>=29 && id<=31);
export const solid = id => !!id && id!==23 && id!==45 && !plant(id);
export const leaf = id => id===16 || id===17 || id===56;
export const key = (x,z) => x+','+z;
export const blockIndex = (x,y,z,min) => (y-min)*256+(z&15)*16+(x&15);

// Primeiro bloco aceito ao longo do raio. Um segmento usa direção = fim - início e limite 1.
export function firstBlock(world,start,direction,limit,accept,includeOrigin=false) {
    const cells=[Math.floor(start.x),Math.floor(start.y),Math.floor(start.z)];
    if(includeOrigin){
        const id=world.block(...cells);
        if(accept(id,cells))return {cells,id};
    }
    const sign=[],next=[],stride=[];
    for(let i=0;i<3;i++){
        const d=direction.getComponent(i);
        sign[i]=Math.sign(d);
        stride[i]=1/Math.abs(d);
        next[i]=d?(cells[i]+Number(d>0)-start.getComponent(i))/d:Infinity;
    }
    for(;;){
        const axis=next[0]<next[1]?(next[0]<next[2]?0:2):(next[1]<next[2]?1:2);
        if(next[axis]>limit)return;
        cells[axis]+=sign[axis];
        next[axis]+=stride[axis];
        const id=world.block(...cells);
        if(accept(id,cells)){
            const previous=cells.slice();
            previous[axis]-=sign[axis];
            return {cells,previous,id};
        }
    }
}
