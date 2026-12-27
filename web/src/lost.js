import * as T from 'three';
import models from '../../assets/living/lost.json' with {type:'json'};

// Unidades de 5 cm, frente em -Z, mesmas articulações do Godot.
const cube=new T.BoxGeometry(),colors=[];
for(let i=0;i<cube.attributes.normal.count;i++){
    const shade=.88+.12*cube.attributes.normal.getY(i)+.04*cube.attributes.normal.getX(i);
    colors.push(shade,shade,shade);
}
cube.setAttribute('color',new T.Float32BufferAttribute(colors,3));
const color=new T.Color(),part=new T.Object3D(),matrix=new T.Matrix4();
export function lostModel(archer){
    const joints={},rows=[];
    for(const [name,[origin,boxes]] of Object.entries(archer?models.archer:models.miner)){
        const pivot=joints[name]=new T.Object3D();
        pivot.position.fromArray(origin).multiplyScalar(.05);
        for(const [x,y,z,w,h,d,ink] of boxes){
            part.position.set(x,y,z).multiplyScalar(.05);
            part.scale.set(w,h,d).multiplyScalar(.05);
            part.updateMatrix();
            rows.push([pivot,part.matrix.clone(),parseInt(ink,16)]);
        }
    }
    const body=new T.InstancedMesh(cube,new T.MeshBasicMaterial({vertexColors:true}),rows.length);
    body.boundingSphere=new T.Sphere(new T.Vector3(0,1,0),1.65);
    body.instanceMatrix.setUsage(T.DynamicDrawUsage);
    rows.forEach((row,i)=>body.setColorAt(i,color.setHex(row[2])));
    const pivots=Object.values(joints);
    let bow;
    if(archer){
        bow=new T.InstancedMesh(cube,body.material,13);
        const center=new T.Vector3(0,-.62,0);
        for(let i=-6;i<=6;i++){
            part.position.set(0,-.62+.009*i*i,i*.096);
            part.scale.set(.061,.064,.115);
            part.rotation.x=-i*.18;
            part.updateMatrix();
            bow.setMatrixAt(i+6,part.matrix);
            bow.setColorAt(i+6,color.setHex(Math.abs(i)===5?0xfbc25f:0x915333));
        }
        part.rotation.x=0;
        body.add(bow);
        const string=new T.Mesh(cube,new T.MeshBasicMaterial({color:0xffdeab}));
        string.scale.set(.012,.012,1.14);
        bow.add(string);
        string.position.copy(center);string.position.y+=.32;
    }
    let phase=0;
    function pose(dt,walk,draw,hurt){
        phase+=dt*(walk?6:.95);
        const swing=Math.sin(phase)*(walk?.58:0);
        joints.leg_l.rotation.x=swing;
        joints.leg_r.rotation.x=-swing;
        joints.arm_l.rotation.set(archer?(draw?1.38:.4):1.21-swing*.52,archer&&draw?-.84:0,0);
        joints.arm_r.rotation.set(archer?(draw?1.53:.8):.91+swing*.4+1.55*draw,archer&&draw?.36:0,0);
        joints.head.rotation.set(-.16*draw+(hurt?.12:0),0,(archer?.03:.14)+Math.sin(phase)*.03);
        joints.jaw.position.y=1.41-.055*draw-.012*Math.abs(Math.sin(phase));
        if(bow){bow.position.copy(joints.arm_r.position);bow.rotation.copy(joints.arm_r.rotation)}
        for(const pivot of pivots)pivot.updateMatrix();
        for(let i=0;i<rows.length;i++){
            const [pivot,local]=rows[i];
            body.setMatrixAt(i,matrix.multiplyMatrices(pivot.matrix,local));
        }
        body.instanceMatrix.needsUpdate=true;
        body.material.color.setHex(hurt?0xff785b:0xffffff);
    }
    return {body,pose,dispose(){
        body.traverse(node=>{if(node.isInstancedMesh)node.dispose();if(node.material!==body.material)node.material.dispose()});
        body.material.dispose();
    }};
}
