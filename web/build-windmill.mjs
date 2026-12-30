// Mesma torre de madeira, reboco e telhas nos dois motores. Eixo local +X.
const tower=[];
const part=(x,y,z,w,h,d,color,tilt=0)=>tower.push([x,y,z,w,h,d,tilt,'#'+color]);
const oak='673826',wood='aa6238',honey='e9974b',glass='63bdae',cream='ffe8b4';
part(0,1.03,0,1.09,.12,1.09,oak);
part(0,1.14,0,.92,.105,.92,wood);
part(0,1.58,0,.83,.79,.83,'ecbf88');
part(0,2,0,.91,.13,.91,oak);
part(0,2.15,0,.73,.2,.73,cream);
for(const side of [-1,1]){
    for(const end of [-1,1]){
        part(side*.389,1.56,end*.389,.099,.86,.099,oak);
        part(side*.39,1.885,end*.39,.107,.054,.107,honey);
    }
    part(side*.423,1.53,0,.035,.406,.326,oak);
    part(side*.445,1.54,0,.028,.293,.23,glass);
    part(side*.463,1.54,0,.024,.302,.041,oak);
    part(side*.468,1.55,0,.026,.298,.04,wood,Math.PI/2);
    part(0,1.52,side*.425,.295,.36,.032,oak);
    part(0,1.52,side*.444,.201,.248,.026,glass);
    part(0,1.52,side*.465,.032,.271,.021,wood);
    part(0,1.52,side*.465,.215,.039,.022,wood);
    part(0,1.33,side*.447,.39,.047,.118,honey);
}
part(.58,1.87,0,.43,.153,.153,oak);
for(const [i,color] of ['672d2b','aa3d2d','d6542d','bf402b','e36632'].entries()){
    const w=1.12-i*.198;
    part(0,2.27+i*.121,0,w,.129,w,color);
}
part(0,2.86,0,.158,.167,.158,honey);
part(0,2.957,0,.088,.053,.088,cream);

// Ícone de 32 px. A silhueta cobre um pixel inteiro na redução de 16 px.
const palette={k:'382028',b:oak,w:wood,y:honey,c:cream,t:glass,r:'b33f2e',o:'e86232',s:'ae7655',g:'ffe080'};
const cells=Array.from({length:32},()=>Array(32).fill('.'));
const dot=(x,y,c)=>{if(cells[y]?.[x])cells[y][x]=c};
function rect(x,y,w,h,c){for(let j=0;j<h;j++)for(let i=0;i<w;i++)dot(x+i,y+j,c)}
rect(10,13,12,15,'b');rect(11,13,10,15,'c');rect(18,13,3,15,'s');
rect(9,19,14,2,'w');rect(8,27,16,3,'b');rect(9,27,14,1,'y');
rect(14,22,4,5,'b');rect(15,23,2,3,'t');rect(10,21,2,6,'w');rect(20,21,2,6,'w');
for(let i=0;i<8;i++)rect(15-i,4+i,2*i+2,2,i%2?'r':'o');
rect(15,2,2,3,'g');rect(8,12,16,1,'b');
for(let blade=0;blade<4;blade++){
    const put=(a,b,c)=>{
        for(let r=0;r<blade;r++)[a,b]=[-b-1,a];
        dot(16+a,14+b,c);
    };
    for(let i=1;i<=10;i++){
        for(let j=-1;j<=(i>3?3:0);j++)put(i,-i+j,j===-1?'b':j===0?'y':i===10||i===4?'r':'c');
    }
}
rect(13,11,6,6,'b');rect(14,12,4,4,'y');rect(15,13,2,2,'g');
for(let y=0;y<32;y++)for(let x=0;x<32;x++){
    if(cells[y][x]==='.'&&[[1,0],[-1,0],[0,1],[0,-1]].some(([a,b])=>palette[cells[y+a]?.[x+b]]&&cells[y+a][x+b]!=='k'))dot(x,y,'k');
}
export const mill={tower,hub:[.806,1.87,0],scale:.202,palette,icon:cells.map(r=>r.join(''))};
