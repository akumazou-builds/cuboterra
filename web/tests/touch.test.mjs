import {canRing,lights} from '../src/vigil.js';
import {switchHand} from '../src/inventory.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {joystick,useTouch} from '../src/touch.js';
import {preferences,remap,frameLimit,graphicsSize} from '../src/preferences.js';
import {forecast} from '../src/weather.js';
import {createPlayer} from '../src/player.js';
import {PerspectiveCamera,Scene} from 'three';

test('site e iPhone usam uma seleção de entrada com sobrescrita explícita',()=>{
    const opts=new URLSearchParams(),ios={userAgent:'iPhone'};
    assert.equal(useTouch(opts,false,ios),true);
    assert.equal(useTouch(opts,false,{platform:'MacIntel',maxTouchPoints:5}),true);
    assert.equal(useTouch(opts,false,{platform:'Win32',maxTouchPoints:0}),false);
    assert.equal(useTouch(new URLSearchParams('touch=0'),true,ios),false);
    assert.equal(useTouch(new URLSearchParams('touch=1'),false,{}),true);
});

test('controle analógico tem zona morta, diagonal limitada e corrida na borda',()=>{
    assert.equal(joystick(3,1,40).x,0);
    assert.equal(joystick(12,14,40).sprint,false);
    const pad=joystick(45,-38,40);
    assert.equal(pad.sprint,true);
    assert.ok(Math.abs(Math.hypot(pad.x,pad.y)-1)<1e-5);
    assert.ok(Math.abs(Math.hypot(pad.dx,pad.dy)-40)<1e-5);
});

test('limites guardados respeitam as faixas de vídeo, som, câmera e jogo',()=>{
    const mobile=preferences(true,{fov:122,viewMotion:74,radius:0,master:-20,quality:6,dayMinutes:99,uiScale:0});
    assert.deepEqual([mobile.fov,mobile.viewMotion,mobile.radius,mobile.master,mobile.dayMinutes,mobile.uiScale],[110,75,2,0,60,75]);
    assert.equal(preferences(true).radius,6);
    const desktop=preferences(false);
    assert.equal(desktop.radius,16);
    assert.equal(frameLimit(mobile,false),15);
    assert.equal(frameLimit({...mobile,fpsLimit:2},true),45);
    assert.deepEqual(graphicsSize(1920,1080,1,desktop,false),[1920,1080]);
    assert.deepEqual(graphicsSize(390,844,3,{...mobile,resolution:1},true),[591,1280]);
    assert.equal(remap({...mobile.keys,KeyW:'KeyZ'},'KeyZ'),'KeyW');
    assert.equal(remap({...mobile.keys,KeyW:'KeyZ'},'KeyW'),'');
});

test('um toque curto pula, a corrida retém a velocidade e o eixo invertido responde',()=>{
    const options=preferences(true),camera=new PerspectiveCamera();
    camera.position.set(0,2.62,0);
    const world={update(){},chunkAt:()=>({blocks:true}),block:(x,y)=>y<=0?3:0};
    const p=createPlayer({camera,scene:new Scene()},world,()=>false,options);
    p.step(1/60);
    p.pad.y=-1;p.pad.sprint=true;p.step(1/60);
    p.pad.sprint=false;p.step(1/60);
    assert.ok(p.running);
    options.keepSprint=false;p.step(1/60);assert.ok(!p.running);
    p.pad.tap=true;
    for(let i=0;i<10;i++)p.step(1/60);
    assert.ok(camera.position.y>3.5&&!p.grounded&&!p.pad.tap);
    options.invertY=true;
    p.look(0,.2);
    assert.equal(camera.rotation.x,.2);
    p.toggle();p.pad.jump=true;
    const y=camera.position.y;
    p.step(.05);assert.ok(camera.position.y>y);
    p.pad.jump=false;p.pad.descend=true;
    p.step(.05);assert.ok(Math.abs(camera.position.y-y)<.001);
});

test('a previsão da seed 121126 começa limpa e cobre as cinco condições do Godot',()=>{
    assert.equal(forecast(0,0,0),0);
    assert.equal(forecast(100,500,1.99),0);
    assert.equal(new Set(Array.from({length:64},(_,i)=>forecast(0,0,i*2))).size,5);
    assert.equal(forecast(-15000,-18000,0),forecast(-15000,-18000,128));
});

test('as seis lanternas contam só os selos coletados e o sino exige praça e Odran',()=>{
    const s={bell:2,realms:[1,1,1,1,1,0]},square=[8,65,29];
    assert.equal(lights(s),0);
    s.bell=3;
    assert.equal(lights(s),1);
    for(let i=0;i<5;i++){
        s.realms[i]=2;
        assert.equal(lights(s),2**(i+2)-1);
    }
    s.realms[5]=1;
    assert.equal(canRing(s,square),false);
    s.realms[5]=2;
    assert.equal(lights(s),127);
    assert.equal(canRing(s,[8,65,19]),false);
    assert.equal(canRing(s,[8,65,20]),true);
    assert.equal(canRing(s,square),true);
    s.realms[3]=1;
    assert.equal(canRing(s,square),false);
});

test('alternar mão acompanha a ferramenta sem fundir, dividir ou perder runas',()=>{
    const slots=Array(41).fill(null);
    const tool={id:267,n:1,hp:17,runes:{efficiency:2}};
    const shield={id:371,n:1,hp:43};
    slots[3]=tool;
    slots[36]=shield;
    let left=switchHand(slots,3,false);
    assert.equal(left,true);
    assert.equal(slots[36],tool);
    assert.equal(slots[3],shield);
    left=switchHand(slots,3,left);
    assert.equal(left,false);
    assert.equal(slots[36],shield);
    assert.equal(slots[3],tool);
    assert.equal(switchHand(slots,5,left),true);
    assert.equal(slots[36],shield);
    assert.equal(slots[5],null);
});

test('a defesa nova conserva teclas do perfil anterior',()=>{
    const old=preferences(true).keys;
    delete old.KeyX;
    old.KeyW='KeyX';
    const keys=preferences(true,{keys:old}).keys;
    assert.equal(keys.KeyW,'KeyX');
    assert.notEqual(keys.KeyX,'KeyX');
    assert.equal(new Set(Object.values(keys)).size,Object.keys(keys).length);
});
