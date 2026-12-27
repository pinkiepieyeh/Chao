import assert from 'node:assert/strict';
import {mkdtemp,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createApp} from '../server/src/index.js';
import {seedFactions} from '../server/test/faction_fixture.js';
// 0.20.7: goal cards, 异想体 forms, shared tokens and evolve in the workshop editor.
const {default:puppeteer}=await import(pathToFileURL(process.env.PUPPETEER_CORE??'C:/Users/ASUS/Desktop/桌面/Project Sun/Web/card-submission/node_modules/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js'));
const dataDir=await mkdtemp(join(tmpdir(),'frontline-0207-'));
const app=await createApp({dataDir,host:'127.0.0.1',port:0,centralMode:true,inviteToken:'local-save-test-only-123456789',matches:false,browserOrigins:['http://127.0.0.1:38117'],provider:{configured:false}});
let browser;
try{
 await seedFactions(app.service.store);await app.listen(38117);
 const user=await app.auth.accounts.register({username:'Tester0207',password:'test-password-12345'},'local');
 browser=await puppeteer.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--no-first-run']});
 const page=await browser.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message));await page.setViewport({width:1440,height:1050});page.setDefaultTimeout(8000);
 await page.goto(`http://127.0.0.1:38117/workshop/#login=${app.auth.browserSession(user.owner_id).code}&route=edit`,{waitUntil:'networkidle0'});
 const click=s=>page.$eval(s,n=>n.click()),spec=()=>page.$eval('#card-json',n=>JSON.parse(n.value));
 const set=(s,v)=>page.$eval(s,(n,v)=>{n.value=v;n.dispatchEvent(new Event('input',{bubbles:true}));n.dispatchEvent(new Event('change',{bubbles:true}));},v);
 const open=()=>page.$$eval('details',n=>n.forEach(d=>{d.open=true;}));
 const save=async name=>{await set('[data-base="name"]',name);await click('[data-action="save-card"]');await page.waitForFunction(()=>document.querySelector('#notice').textContent.trim().length>0);const text=await page.$eval('#notice',n=>n.textContent);assert.match(text,/已保存/,name+'：'+text);return app.catalog.cards(user.owner_id).cards.find(c=>c.definition.name===name);};
 await click('[data-kind="order"]');await open();await click('[data-action="add-goal"]');await open();
 await set('[data-goal="count"]','4');await set('[data-goal="trigger"]','own_order_played');
 let card=await spec();assert.deepEqual([card.rarity,card.cost,card.goal.count,card.goal.trigger],['elite',1,4,'own_order_played']);
 const goal=await save('网页目标');assert.match(goal.rules_text,/累计4次/);
 await page.screenshot({path:join(process.env.SHOT_DIR??tmpdir(),'web0207-goal.png'),fullPage:true});
 await click('button[data-action="new-card"]');await open();
 await set('[data-base="rarity"]','abnormality');await open();
 await click('[data-action="add-token"]');await open();const id=(await spec()).tokens[0].token_id;
 await set('[data-abnormality="breach_token"]',id);await open();await set('[data-abnormality="return_on_leave"]','contain');
 card=await spec();assert.deepEqual(card.abnormality,{breach_token:id,return_on_leave:'contain'});
 await set('[data-add-shared]','guerrilla@1');await open();card=await spec();assert.equal(card.tokens[1].name,'游击队员');assert.deepEqual(card.tokens[1].shared,{id:'guerrilla',version:1});
 await page.screenshot({path:join(process.env.SHOT_DIR??tmpdir(),'web0207-form.png'),fullPage:true});
 assert.equal((await save('网页异想')).definition.abnormality.breach_token,id);
 await open();await set('[data-token="attack"][data-index="1"]','3');card=await spec();assert.equal(card.tokens[1].shared,undefined,'an edited shared token becomes its own');
 await set('[data-base="rarity"]','standard');assert.equal((await spec()).abnormality,undefined);
 assert.deepEqual(errors,[]);console.log('WORKSHOP_0207_PASS');
}finally{await browser?.close();await app.close();await rm(dataDir,{recursive:true,force:true});}
