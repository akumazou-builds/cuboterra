import {validEnergy,validElectricDevices} from './energy.js';
import {validWater} from './waterworks.js';
import {validWindmills} from './windmills.js';
import {validItem,fits,furnaceFits} from './inventory.js';
import {names} from './blocks.js';

const PREFIX='cuboterra.014.world.';
export const demoLight=(seed,enabled)=>enabled&&seed===121126;
export const saveKey=(slot,demo)=>PREFIX+(demo?'demo.':'')+slot;
export const resolveSaveSlot=slot=>['1','2','3'].includes(slot)?slot:'1';
const xyz=key=>/^-?\d+,-?\d+,-?\d+$/.test(key);
function verify(ok){if(!ok)throw Error('Invalid world')}
export function validate(s) {
    verify(s?.version===1&&Number.isInteger(s.seed)&&s.seed>=0&&s.seed<=2147483647);
    if(s.secondary!==undefined)verify(typeof s.secondary==='boolean');
    if(s.weatherDays!==undefined)verify(Number.isFinite(s.weatherDays)&&s.weatherDays>=0);
    verify(s.biomeChunks===undefined||[0,32,64].includes(s.biomeChunks));
    for(const n of [s.placed,s.collected])verify(n===undefined||Number.isSafeInteger(n)&&n>=0);
    verify(s.turtles===undefined||Number.isInteger(s.turtles)&&s.turtles>=0&&s.turtles<=7);
    if(s.aquatic_homes!==undefined)verify(Array.isArray(s.aquatic_homes)&&s.aquatic_homes.length<=24
        &&s.aquatic_homes.every(row=>Array.isArray(row)&&row.length===4&&row.every(Number.isSafeInteger)
            &&row[0]>=0&&row[0]<5&&Math.abs(row[1])<1e7&&Math.abs(row[3])<1e7&&row[2]>-256&&row[2]<=511));
    verify(s.lanterns===undefined||s.lanterns===15||(Number.isInteger(s.lanterns)&&s.lanterns>=0&&s.lanterns<=7));
    verify(Array.isArray(s.slots)&&s.slots.length===41&&s.slots.every((a,i)=>validItem(a)&&(!a||fits(i,a.id))));
    verify(Array.isArray(s.pose)&&s.pose.length===5&&s.pose.every(x=>Number.isFinite(x)&&Math.abs(x)<1e7)&&s.pose[1]>=-254&&s.pose[1]<515);
    verify(Number.isInteger(s.selected)&&s.selected>=0&&s.selected<9&&typeof s.creative==='boolean');
    verify(Number.isFinite(s.hour)&&s.hour>=0&&s.hour<24&&[s.hp,s.food].every(n=>Number.isFinite(n)&&n>=0&&n<=20));
    verify(Array.isArray(s.edits)&&s.edits.every(([k,v])=>xyz(k)&&Number(k.split(',')[1])>-256&&Number(k.split(',')[1])<=511&&Number.isInteger(v)&&(v===0||v===255||v<255&&Object.hasOwn(names,v)&&v!==28)));
    if(s.energy!==undefined)verify(validEnergy(s.energy,new Map(s.edits)));
    if(s.electricDevices!==undefined)verify(validElectricDevices(s.electricDevices,s.energy,new Map(s.edits)));
    if(s.water!==undefined)verify(validWater(s.water,new Map(s.edits)));
    if(s.lighthouse!==undefined)verify(typeof s.lighthouse?.off==='boolean'&&Array.isArray(s.lighthouse.charge)&&
        s.lighthouse.charge.length===2&&s.lighthouse.charge.every(n=>Number.isInteger(n)&&n>=0&&n<=12));
    if(s.windmills!==undefined)verify(validWindmills(s.windmills,new Map(s.edits)));
    if(s.axes!==undefined){
        const edits=new Map(s.edits);
        verify(Array.isArray(s.axes)&&s.axes.length<=edits.size&&s.axes.every(([k,a])=>
            [1,2].includes(a)&&[13,14,15,55,64].includes(edits.get(k))));
    }
    verify(Array.isArray(s.free)&&s.free.every(xyz));
    verify(Array.isArray(s.stalls)&&[3,4].includes(s.stalls.length)&&s.stalls.every(t=>Number.isSafeInteger(t.trades)&&t.trades>=0&&Number.isSafeInteger(t.line)&&t.line>=0&&Array.isArray(t.stock)&&t.stock.length===5&&t.stock.every(n=>Number.isInteger(n)&&n>=0&&n<=4)));
    verify(s.boxes&&Object.entries(s.boxes).every(([k,v])=>xyz(k)&&Array.isArray(v)&&v.length===27&&v.every(validItem)));
    if(s.furnaces!==undefined)verify(s.furnaces && typeof s.furnaces==='object' && !Array.isArray(s.furnaces)
        &&Object.entries(s.furnaces).every(([k,v])=>xyz(k)&&Array.isArray(v)&&v.length===3
            &&v.every((item,i)=>validItem(item)&&(!item||furnaceFits(i,item.id)))));
    verify(Array.isArray(s.villagers)&&s.villagers.length===s.stalls.length&&s.villagers.every(pos=>pos.length===3&&pos.every(n=>Number.isFinite(n)&&Math.abs(n)<500)));
    verify(s.enemies.length<=8&&s.enemies.every(m=>Array.isArray(m)&&m.length===4&&m.every(Number.isFinite)&&m[3]>0&&m[3]<=20));
    if(s.archers!==undefined)verify(Array.isArray(s.archers)&&s.archers.length===s.enemies.length&&s.archers.every(a=>typeof a==='boolean'));
    if(s.realms!==undefined){
        verify(Array.isArray(s.realms)&&s.realms.length===6&&s.realms.every(v=>Number.isInteger(v)&&v>=0&&v<=2));
        if(s.realms[5])verify(s.bell===3&&s.realms.slice(0,5).every(v=>v===2));
    }
    if(s.bell!==undefined)verify(Number.isInteger(s.bell)&&s.bell>=0&&s.bell<=3);
    if(s.galleryVisited!==undefined)verify(typeof s.galleryVisited==='boolean');
    return s;
}
export function readSave(key,store=localStorage) {
    const raw=store.getItem(key);
    return raw?validate(JSON.parse(raw)):null;
}
export function writeSave(key,data,store=localStorage){
    const json=JSON.stringify(validate(data));
    store.setItem(key,json);
}

// Cada sessão só pode apagar a chave do seu próprio mundo. Impedir
// gravações do documento antigo antes de navegar ou receber pagehide.
export function createSaveSession(key,store) {
    let resetting=false;
    const storage=()=>store??globalThis.localStorage;
    const canReset=/^cuboterra\.014\.world\.(?:demo\.)?[123]$/.test(key);
    return {
        canReset,
        get resetting(){return resetting},
        write(data){
            if(resetting)return false;
            writeSave(key,data,storage());
            return true;
        },
        reset(){
            if(!canReset)throw Error('Invalid world slot');
            if(resetting)return;
            resetting=true;
            try{
                // Preflight only; if access is blocked, retain normal saving behavior.
                const target=storage();
                target.getItem(key);
                target.removeItem(key);
            }catch(error){
                resetting=false;
                throw error;
            }
        }
    };
}
