import test from 'node:test';
import assert from 'node:assert/strict';
import {compileCard,expandSharedTokens,rulesText} from '../src/validation.js';
import {makePrompt} from '../src/provider.js';
import {referenceTemplates,freezeReferenceTemplates} from '../src/card_references.js';

const order=(effects,extra={})=>({schema_version:'1.0.0',ruleset_version:'frontline-1',name:'测试指令',flavor_text:'',kind:'order',unit_class:null,cost:1,operation_cost:0,attack:0,health:0,keywords:[],play_target:null,tokens:[],abilities:[{trigger:'on_play',effects}],appearance:{emblem:'order'},...extra});
const edict=i=>({name:'厂令'+i,kind:'order',unit_class:null,cost:0,operation_cost:0,attack:0,health:0,keywords:[],play_target:null,abilities:[{trigger:'on_play',effects:[{op:'draw',player:'owner',amount:1}]}]});
const ids=Array.from({length:12},(_,i)=>'edict'+i);
const file={name:'一号文件',kind:'order',unit_class:null,cost:0,operation_cost:0,attack:0,health:0,keywords:[],play_target:null,abilities:[{trigger:'on_play',effects:[{op:'develop',source:'tokens',token_ids:ids}]}]};
const make=[{op:'create_card',token_id:'file_one',amount:1,player:'owner'}];

test('#258 #259 #260 a shared token brings the shared tokens it uses',()=>{
 const library=[...ids.map((id,i)=>({id,version:1,token:edict(i)})),{id:'file_one',version:1,requires:ids.map(id=>({id,version:1})),token:file}];
 const card=order(make,{tokens:[{token_id:'file_one',shared:{id:'file_one',version:1}}]});
 expandSharedTokens(card,library);
 assert.deepEqual(card.tokens.map(t=>t.token_id),['file_one',...ids]);assert.equal(card.tokens[3].name,'厂令2');
 expandSharedTokens(card,library);assert.equal(card.tokens.length,13,'expanding again adds nothing');
});
test('#261 one card holds the pointer and twelve edicts, and no more than 24 tokens',()=>{
 const tokens=[{token_id:'file_one',...file},...ids.map((id,i)=>({token_id:id,...edict(i)}))];
 assert.ok(compileCard(order(make,{tokens}),{}).definition_hash);
 assert.throws(()=>compileCard(order(make,{tokens:[...tokens,...Array.from({length:12},(_,i)=>({token_id:'x'+i,...edict(i)}))]}),{}));
});
test('#258 a published card with its own pool is frozen into the card that generates it',()=>{
 const source=compileCard({...order(file.abilities[0].effects,{name:'一号文件'}),tokens:ids.map((id,i)=>({token_id:id,...edict(i)}))},{});
 const state={cards:{a:[{card_id:'a',revision:1,definition:source.definition,compiled_program:source.compiled_program}]}},catalog=referenceTemplates(state,'将一号文件加入手牌');
 const frozen=freezeReferenceTemplates(order([{op:'create_card',token_id:catalog[0].token_id,amount:1,player:'owner'}]),catalog);
 assert.equal(frozen.tokens.length,13);assert.ok(compileCard(frozen,{}).definition_hash);
});
test('the new rules are described on the card and taught to the model',()=>{
 const text=rulesText(compileCard(order([{op:'grant_hq_ability',abilities:[{trigger:'while_active',effects:[{op:'modify_play_cost',cost_delta:-1,filter:{kind:'unit'}}]}]}]),{}).definition);
 assert.match(text,/本局对局中，己方获得/);
 const prompt=makePrompt('card',[]);for(const word of ['grant_hq_ability','suppress_deploy','repeat_target','unit_rank','own_unit_targeted'])assert.ok(prompt.includes(word),word);
});
