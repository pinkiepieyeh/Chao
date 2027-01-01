import assert from 'node:assert/strict';
import {mkdtemp,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createApp} from '../server/src/index.js';
import {seedFactions} from '../server/test/faction_fixture.js';
// 0.20.8: two-target fights, repeat_target, standing effects, target events and 24 tokens in the workshop editor.
const {default:puppeteer}=await import(pathToFileURL(process.env.PUPPETEER_CORE??'C:/Users/ASUS/Desktop/桌面/Project Sun/Web/card-submission/node_modules/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js'));
const dataDir=await mkdtemp(join(tmpdir(),'frontline-0208-'));
const app=await createApp({dataDir,host:'127.0.0.1',port:0,centralMode:true,inviteToken:'local-save-test-only-123456789',matches:false,browserOrigins:['http://127.0.0.1:38118'],provider:{configured:false}});
let browser;
try{
 await seedFactions(app.service.store);await app.listen(38118);
 const user=await app.auth.accounts.register({username:'Tester0208',password:'test-password-12345'},'local');
 browser=await puppeteer.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--no-first-run']});
 const page=await browser.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message));await page.setViewport({width:1440,height:1050});page.setDefaultTimeout(8000);
 await page.goto(`http://127.0.0.1:38118/workshop/#login=${app.auth.browserSession(user.owner_id).code}&route=edit`,{waitUntil:'networkidle0'});
 const click=s=>page.$eval(s,n=>n.click()),spec=()=>page.$eval('#card-json',n=>JSON.parse(n.value));
 const set=(s,v)=>page.$eval(s,(n,v)=>{if(n.tagName==='SELECT'&&![...n.options].some(o=>o.value===v))throw new Error('no option '+v);n.value=v;n.dispatchEvent(new Event('input',{bubbles:true}));n.dispatchEvent(new Event('change',{bubbles:true}));},v);
 const open=()=>page.$$eval('details',n=>n.forEach(d=>{d.open=true;}));
 const save=async name=>{await set('[data-base="name"]',name);await click('[data-action="save-card"]');await page.waitForFunction(()=>document.querySelector('#notice').textContent.trim().length>0);const text=await page.$eval('#notice',n=>n.textContent);const card=Object.values(app.service.store.state.cards).map(v=>v.at(-1)).find(c=>c.definition.name===name);assert.ok(card,name+': '+text);return card;};
 const fresh=async kind=>{await click('button[data-action="new-card"]');await click(`[data-kind="${kind}"]`);await open();if(!(await page.$('[data-trigger="0"]'))){await click('[data-action="add-ability"]');await open();}};
 await fresh('order');await set('[data-effect="op"]','fight');await open();await set('[data-effect="source"]','play_target');await open();
 let card=await spec();assert.equal(card.play_target.side,'ally');assert.deepEqual(card.abilities[0].target,{side:'enemy',row:'any',timing:'trigger'});
 assert.match((await save('网页交战')).rules_text,/所选友方单位与所选敌方单位交战/);
 await fresh('order');await set('[data-effect="op"]','repeat_target');await open();
 card=await spec();assert.equal(card.abilities[0].effects[0].times,2);assert.equal(card.play_target,null);
 await set('[data-repeat-times]','3');assert.equal((await spec()).abilities[0].effects[0].times,3);
 await page.screenshot({path:join(process.env.SHOT_DIR??tmpdir(),'web0208-repeat.png'),fullPage:true});
 assert.match((await save('网页连点')).rules_text,/重复3次，选择1个敌方单位/);
 await fresh('order');await set('[data-effect="op"]','grant_hq_ability');assert.match((await save('网页持续')).rules_text,/本局对局中，己方获得/);
 await fresh('unit');await set('[data-trigger="0"]','while_active');await open();await set('[data-effect="op"]','suppress_deploy');await open();await set('[data-effect="player"]','both');
 assert.deepEqual((await spec()).abilities[0].effects,[{op:'suppress_deploy',player:'both'}]);assert.match((await save('网页静默')).rules_text,/双方单位的部署效果不生效/);
 await fresh('unit');await set('[data-trigger="0"]','own_unit_targeted');await open();await set('[data-event-scope]','self');assert.match((await save('网页成为目标')).rules_text,/被敌方效果指定为目标/);
 await fresh('unit');for(let i=0;i<13;i++){await click('[data-action="add-token"]');}assert.equal((await spec()).tokens.length,13);
 assert.deepEqual(errors,[]);console.log('WORKSHOP_0208_PASS');
}finally{await browser?.close();await app.close();await rm(dataDir,{recursive:true,force:true});}
