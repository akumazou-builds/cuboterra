import {height,regionAt,surfaceBlock,forestRoots,SEA} from './terrain.js';
import {tile} from './mesh.js';

// Cada instância descreve uma face retangular em blocos, relativa à origem.
// Um só quadrilátero na GPU. Cada faixa tem setores com descarte independente.
class Faces {
    data=new Int16Array(8192);
    end=0;
    min=[Infinity,Infinity,Infinity];
    max=[-Infinity,-Infinity,-Infinity];
    add(x,y,z,w,h,d,texture,side){
        if(this.end===this.data.length){
            const next=new Int16Array(this.end*2);
            next.set(this.data);
            this.data=next;
        }
        const lo=this.min,hi=this.max;
        lo[0]=Math.min(lo[0],x);lo[1]=Math.min(lo[1],y);lo[2]=Math.min(lo[2],z);
        hi[0]=Math.max(hi[0],x+w);hi[1]=Math.max(hi[1],y+h);hi[2]=Math.max(hi[2],z+d);
        const a=this.data,i=this.end;
        a[i]=x;a[i+1]=y;a[i+2]=z;a[i+3]=texture;
        a[i+4]=w;a[i+5]=h;a[i+6]=d;a[i+7]=side;
        this.end+=8;
    }
    finish(){return {faces:this.data.slice(0,this.end),min:this.min,max:this.max}}
}

const bounds=[128,208,320,512,1024,2048,4096,8192];
const SEA_TOP=SEA+1;
function sector(x,z,level){
    if(level===0)return Math.floor((x+128)/64)+4*Math.floor((z+128)/64);
    return 8+level*8+Number(x<0)+2*Number(z<0)+4*Number(Math.abs(z)>Math.abs(x));
}
const inside=(x,z,limit)=>x>=-limit&&x<limit&&z>=-limit&&z<limit;

export function voxelHorizon(x0,z0,chunks,biomes,radius,seed=121126){
    const parts=[];
    const reach=chunks*16+80;
    // A câmera percorre até 48 blocos por eixo antes de trocar a origem.
    // A faixa em comum permite mover o recorte por chunk sem refazer a malha.
    const omit=Math.max(0,radius*16-96)**2;
    let inner=0;
    for(let level=0;inner<reach;level++){
        const size=1<<level;
        const outer=Math.min(bounds[level],Math.ceil(reach/size)*size);
        if(2*outer*outer<=omit){inner=outer;continue}
        const n=2*outer/size,stride=n+2;
        const heights=new Int16Array(stride*stride);
        const blocks=new Uint8Array(stride*stride);
        const mid=size>>1;
        // Uma célula extra em cada borda lê a altura da faixa mais grossa.
        for(let j=-1;j<=n;j++)for(let i=-1;i<=n;i++){
            const x=i*size-outer,z=j*size-outer,k=(j+1)*stride+i+1;
            if(inside(x,z,inner)||x*x+z*z<omit)continue;
            const w=inside(x,z,outer)?size:size*2;
            const wx=x0+Math.floor(x/w)*w+(w>>1),wz=z0+Math.floor(z/w)*w+(w>>1);
            const y=height(wx,wz,seed,biomes);
            heights[k]=Math.max(y+1,SEA_TOP);
            blocks[k]=y<SEA?23:surfaceBlock(wx,wz,y,seed,regionAt(wx,wz,seed,biomes));
        }
        for(let j=0;j<n;j++){
            const z=j*size-outer;
            let last=-1;
            for(let i=0;i<n;i++){
                const x=i*size-outer,k=(j+1)*stride+i+1,y=heights[k],id=blocks[k];
                if(!id||x*x+z*z>(reach+size)**2){last=-1;continue}
                const s=sector(x+mid,z+mid,level),part=parts[s]??=new Faces();
                // Agrupar topos coplanares, sem cruzar o recorte de um chunk.
                if(last>=0&&s===sector(x+mid-size,z+mid,level)&&x%16!==0&&blocks[k-1]===id&&heights[k-1]===y){
                    part.data[last+4]+=size;
                    part.max[0]=Math.max(part.max[0],x+size);
                }else{
                    last=part.end;
                    part.add(x,y,z,size,0,size,tile(id,0),0);
                }
                for(let face=2;face<=5;face++){
                    const near=k+(face===2?stride:face===3?-stride:face===4?1:-1);
                    const low=heights[near];
                    if(!low)continue;
                    if(y>low){
                        wall(part,x,z,size,low,y,id,face);
                    }else if(y<low&&(face===2?j===n-1:face===3?j===0:face===4?i===n-1:i===0)){
                        // Dividir a base do degrau maior em duas faces menores.
                        wall(part,x+(face===4?size:face===5?-size:0),z+(face===2?size:face===3?-size:0),
                            size,y,low,blocks[near],face^1);
                    }
                }
            }
        }
        inner=outer;
    }
    // Troncos e silhuetas das copas só na região em que são legíveis.
    for(let z=-240;z<240;z+=16)for(let x=-240;x<240;x+=16){
        if(x*x+z*z>240*240||x*x+z*z<omit)continue;
        forestRoots(x0+x,z0+z,seed,biomes,(wx,wz,y,h,trunk)=>{
            const a=wx-x0,b=wz-z0;
            const level=inside(a,b,128)?0:inside(a,b,208)?1:2;
            const part=parts[sector(a,b,level)]??=new Faces();
            const pine=trunk===14,leaf=pine?17:trunk===55?56:16;
            const high=y+(trunk===13?4:6)+((h>>>17)&3);
            box(part,a,y-1,b,1,high-y+1,trunk);
            if(pine){
                if(high-y>=8)box(part,a-3,high-6,b-3,7,1,leaf);
                box(part,a-2,high-4,b-2,5,2,leaf);
                box(part,a-1,high-2,b-1,3,3,leaf);
                box(part,a,high+1,b,1,1,leaf);
            }else{
                box(part,a-2,high-1,b-2,5,2,leaf);
                box(part,a-1,high+1,b-1,3,1,leaf);
                if(trunk===55)box(part,a-3,high-2,b-1,7,2,leaf);
            }
        },0);
    }
    return parts.filter(Boolean).map(p=>p.finish());
}

function wall(part,x,z,size,low,y,id,face){
    // A borda de grama ou neve ocupa só o bloco de cima.
    if(y-low>1&&(id===1||id===6)){
        part.add(x,low,z,size,y-low-1,size,tile(y-low>3?3:2,face),face);
        low=y-1;
    }
    part.add(x,low,z,size,y-low,size,tile(id,face),face);
}

function box(part,x,y,z,w,h,id){
    part.add(x,y+h,z,w,0,w,tile(id,0),0);
    for(let face=2;face<=5;face++)part.add(x,y,z,w,h,w,tile(id,face),face);
}
