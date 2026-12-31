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
// Uma única pá com lona, nervuras e engate de cobre.
for(let i=0;i<25;i++){
    const x=3+i,y=28-i;
    const w=i<6?2:8;
    for(let j=0;j<w;j++)dot(x,y+j,j===0?'b':j===1?'y':i===24||i===8?'r':j===w-1||i===15?'w':'c');
}
rect(3,25,5,5,'b');rect(4,26,3,3,'o');rect(5,27,2,1,'g');
for(let y=0;y<32;y++)for(let x=0;x<32;x++){
    if(cells[y][x]==='.'&&[[1,0],[-1,0],[0,1],[0,-1]].some(([a,b])=>palette[cells[y+a]?.[x+b]]&&cells[y+a][x+b]!=='k'))dot(x,y,'k');
}
export const mill={tower,hub:[.806,1.87,0],scale:.202,palette,icon:cells.map(r=>r.join(''))};
