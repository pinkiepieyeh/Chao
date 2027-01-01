import assert from 'node:assert/strict';
import {mkdtemp, readFile, writeFile, rm} from 'node:fs/promises';
import {readFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawn} from 'node:child_process';
import {compileCard, validateKeyword, docsURL, schemas} from '../server/src/validation.js';

if (!process.env.GODOT_BIN) throw new Error('Set GODOT_BIN to the Godot editor executable.');
const root = fileURLToPath(new URL('..', import.meta.url));
const keywords = await Promise.all(['core_blitz', 'core_guard'].map(async name => JSON.parse(await readFile(new URL(`examples/keywords/${name}.json`, docsURL), 'utf8'))));
const base = kind => ({schema_version:'1.0.0', ruleset_version:'frontline-1', name:'跨运行时边界', flavor_text:'', kind, unit_class:kind === 'unit' ? 'artillery' : null, cost:1, operation_cost:kind === 'unit' ? 1 : 0, attack:kind === 'unit' ? 2 : 0, health:kind === 'unit' ? 4 : 0, keywords:[], play_target:null, abilities:[], tokens:[], appearance:{emblem:kind === 'unit' ? 'artillery' : 'order'}});
const corpus = [];
function add(name, definition, catalog = keywords) {
  let expected;
  try {
    const registry = Object.fromEntries(catalog.map(def => [`${def.id}@${def.version}`, {...validateKeyword(def, {allowBuiltin:true}), registry_status:'approved'}]));
    const compiled = compileCard(definition, registry);
    expected = {ok:true, definition_hash:compiled.definition_hash, compiled_program_hash:compiled.compiled_program_hash};
  } catch { expected = {ok:false}; }
  corpus.push({name, definition, keywords:catalog, expected});
}
for (const kind of ['unit','order']) for (const trigger of schemas.card.definitions.ability.properties.trigger.enum) {
  for (const target of ['self','chosen','own_hq','enemy_hq','all_friendly_units','all_enemy_units','random_friendly_unit','random_enemy_unit']) {
    const examples = [
      {op:'destroy',target},
      ...['any','infantry','tank','artillery','fighter','bomber','hq','invalid'].flatMap(against => ['attack','retaliation','both','invalid'].flatMap(applies_to => [0,1,2,4,5].map(multiplier => ({op:'set_combat_damage_multiplier',target,against,applies_to,multiplier,duration:'battle'})))),
      ...[0,1,2,4,5,true,1.5].flatMap(attacks => ['battle','end_of_turn'].map(duration => ({op:'set_attack_limit', target, attacks, duration}))),
      ...[-5,-4,-1,0,1,4,5,true,0.5].flatMap(cost_delta => ['battle','end_of_turn'].map(duration => ({op:'modify_operation_cost', target, cost_delta, duration}))),
    ];
    for (const effect of examples) {
      const definition = base(kind);
      definition.play_target = target === 'chosen' ? {side:'ally',row:'any'} : null;
      definition.abilities = [{trigger,effects:[effect]}];
      add(`${kind}/${trigger}/${JSON.stringify(effect)}`, definition);
    }
  }
}
const fight = JSON.parse(await readFile(new URL('examples/keywords/example_fight.json', docsURL), 'utf8'));
for (const [op, field, ranges] of [['set_attack_limit','attacks',[[1,4],[0,4],[1,5],[2,2]]], ['modify_operation_cost','cost_delta',[[-4,-1],[1,4],[-1,1],[0,0],[-5,-1],[4,5]]]]) {
  for (const [minimum, maximum] of ranges) for (const value of [-5,-4,-1,0,1,2,4,5]) {
    const keyword = structuredClone(fight);
    keyword.parameters = {n:{type:'integer', minimum, maximum}};
    keyword.implementation.abilities[0].effects = [{op,target:'self',[field]:{param:'n'},duration:'battle'}];
    const definition = base('unit'); definition.keywords = [{id:keyword.id,version:1,params:{n:value}}];
    add(`template/${op}/${minimum}..${maximum}/${value}`, definition, [...keywords,keyword]);
  }
}
for(const counter_trigger of ['enemy_unit_deployed','enemy_order_played','enemy_hq_attacked','enemy_unit_acted','enemy_unit_moved_to_front','enemy_unit_ability_triggered','unit_attack_changed',null,'invalid'])
 for(const trigger of ['on_reveal','on_play','on_death'])
  for(const effect of [{op:'cancel_action'},...['self','chosen','trigger_unit','enemy_hq'].map(target=>({op:'damage',target,amount:2}))]){
   const c={...base('counter'),counter_trigger,appearance:{emblem:'counter'},abilities:[{trigger,effects:[effect]}]};
   add('counter/'+JSON.stringify({counter_trigger,trigger,effect}),c);
   const template={...structuredClone(fight),id:'custom.counter_parity',implementation:{kind:'template',abilities:c.abilities}};
   const withTemplate={...c,abilities:[],keywords:[{id:template.id,version:1,params:{}}]};
   add('counter template/'+JSON.stringify({counter_trigger,trigger,effect}),withTemplate,[...keywords,template]);
  }
for(const rarity of ['standard','limited','special','elite','invalid',null])add('rarity/'+rarity,{...base('unit'),rarity});
for (const kind of ['unit','order']) for (const trigger of ['on_play','on_death','own_turn_end'])
 for (const target of ['chosen','random_enemy_unit']) for (const selector of [undefined,{side:'enemy',row:'any'},{side:'ally',row:'front'},{side:'enemy',row:'bad'}])
  for (const amount of [1,10,11,{stat:'source_base_health'},{stat:'current_health'},{stat:'source_base_health',formula:'x'},{}]) {
   const c=base(kind);c.abilities=[{trigger,...(selector?{target:selector}:{}),effects:[{op:'damage',target,amount}]}];
   c.play_target=trigger==='on_play'&&target==='chosen'?{side:'enemy',row:'any'}:null;
   add('dynamic direct/'+JSON.stringify(c),c);
   const template={...structuredClone(fight),implementation:{kind:'template',abilities:c.abilities}};
   add('dynamic template/'+JSON.stringify(c),{...c,abilities:[],keywords:[{id:template.id,version:1,params:{}}]},[...keywords,template]);
  }
for (const op of ['modify_stacks','set_stacks']) for (const amount of [-11,-10,-1,0,1,10,11,true,1.5]) for(const stack of ['heavy_armor','poison']) {
 const c=base('unit');c.abilities=[{trigger:'on_play',effects:[{op,target:'self',stack,amount,duration:'battle'}]}];add('stack/'+JSON.stringify(c),c);
}
for(const op of ['modify_stacks','set_stacks'])for(const [minimum,maximum] of [[-10,-1],[-1,1],[0,0],[0,10],[1,10],[10,11]])for(const value of [-10,-1,0,1,10,11]){
 const kw={...structuredClone(fight),parameters:{x:{type:'integer',minimum,maximum}},implementation:{kind:'template',abilities:[{trigger:'on_play',effects:[{op,target:'self',stack:'heavy_armor',amount:{param:'x'},duration:'battle'}]}]}};
 const c={...base('unit'),keywords:[{id:kw.id,version:1,params:{x:value}}]};add('stack template/'+JSON.stringify({op,minimum,maximum,value}),c,[...keywords,kw]);
}
for(const op of ['search_deck','summon_from_deck'])for(const card_name of ['玉石','',' 玉石','玉\n石','玉'.repeat(33)])for(const amount of [1,3,0,4,true,{param:'n'}]){
 const effect={op,card_name,amount},c=base('unit');c.abilities=[{trigger:'on_death',effects:[effect]}];add('deck direct/'+JSON.stringify(effect),c);
 const kw={...structuredClone(fight),parameters:typeof amount==='object'?{n:{type:'integer',minimum:1,maximum:3}}:{},implementation:{kind:'template',abilities:c.abilities}};
 add('deck keyword/'+JSON.stringify(effect),{...c,abilities:[],keywords:[{id:kw.id,version:1,params:typeof amount==='object'?{n:2}:{}}]},[...keywords,kw]);
}
for(const kind of ['unit','order','counter'])for(const trigger of ['on_play','on_summon','on_death','on_reveal'])for(const op of ['summon','create_card'])for(const target of ['self','chosen','enemy_hq']){
 const token={token_id:'child',name:'子卡',kind,cost:0,operation_cost:kind==='unit'?1:0,unit_class:kind==='unit'?'infantry':null,attack:kind==='unit'?2:0,health:kind==='unit'?3:0,keywords:[],abilities:[{trigger,effects:[{op:'damage',target,amount:2}],...(['on_summon','on_death'].includes(trigger)&&target==='chosen'?{target:{side:'enemy',row:'any'}}:{})}],play_target:trigger==='on_play'&&target==='chosen'?{side:'enemy',row:'any'}:null,...(kind==='counter'?{counter_trigger:'enemy_order_played'}:{})};
 const e={op,token_id:'child',amount:1,...(op==='summon'?{row:'support'}:{player:'owner'})};
 add('generated/'+JSON.stringify({kind,trigger,op,target}),{...base('unit'),tokens:[token],abilities:[{trigger:'on_play',effects:[e]}]});
 const kw={...structuredClone(fight),id:'custom.generator',parameters:{},implementation:{kind:'template',abilities:[{trigger:'on_play',effects:[e]}]}};
 add('generated keyword/'+JSON.stringify({kind,trigger,op,target}),{...base('unit'),tokens:[token],keywords:[{id:kw.id,version:1,params:{}}]},[...keywords,kw]);
}
const armor=JSON.parse(await readFile(new URL('examples/keywords/standard_heavy_armor.json',docsURL),'utf8'));
for(const op of ['summon','create_card'])for(const maximum of [2,3,4])for(const value of [1,2,3]){
 const token={token_id:'child',name:'子卡',unit_class:'infantry',attack:1,health:3,keywords:[]};
 const kw={...structuredClone(fight),parameters:{n:{type:'integer',minimum:1,maximum}},implementation:{kind:'template',abilities:[{trigger:'on_play',effects:[{op,token_id:'child',amount:{param:'n'},...(op==='summon'?{row:'support'}:{player:'owner'})}]}]}};
 add('generation range/'+JSON.stringify({op,maximum,value}),{...base('unit'),tokens:[token],keywords:[{id:kw.id,version:1,params:{n:value}}]},[...keywords,kw]);
}
for(const x of [1,3,10,11]){
 const token={token_id:'child',name:'重甲子卡',unit_class:'infantry',attack:1,health:3,keywords:[{id:armor.id,version:1,params:{x}}]};
 add('token registered armor/'+x,{...base('unit'),tokens:[token],abilities:[{trigger:'on_play',effects:[{op:'summon',token_id:'child',amount:1,row:'support'}]}]},[...keywords,armor]);
}
// 0.11.0 mechanics: new ops, summoned targets, random summons, value sources, cost limits and filters.
{
 const tokens=[{token_id:'a',name:'甲',unit_class:'infantry',attack:1,health:3,keywords:[]},{token_id:'b',name:'乙',unit_class:'infantry',attack:2,health:2,keywords:[]}];
 const summonA={op:'summon',token_id:'a',amount:1,row:'support'};
 for(const kind of ['unit','order','counter'])for(const counter_trigger of (kind==='counter'?['enemy_hq_attacked','enemy_unit_attacked','enemy_order_played','enemy_unit_acted']:[undefined]))for(const trigger of (kind==='counter'?['on_reveal']:['on_play','on_death','enemy_unit_entered']))for(const effects of [
  [summonA,{op:'redirect_attack',target:'summoned'}],[{op:'redirect_attack',target:'random_friendly_unit'}],[{op:'redirect_attack',target:'summoned'}],
  [summonA,{op:'fight',source:'summoned',target:'random_enemy_unit'}],[{op:'fight',source:'summoned',target:'random_enemy_unit'}],
  [summonA,{op:'move_unit',target:'summoned',row:'front'}],[{op:'move_unit',target:'self',row:'front'}],[{op:'move_unit',target:'trigger_unit',row:'support'}],
  [{op:'swap_position',target:'random_friendly_unit',with:'self'}],[{op:'swap_position',target:'trigger_unit',with:'self'}],
  [{op:'grant_action',target:'self',action:'attack',attack_target:'trigger_unit'}],[{op:'grant_action',target:'self',action:'attack'}],[{op:'grant_action',target:'self',action:'move'}],[{op:'grant_action',target:'self',action:'move',attack_target:'enemy_hq'}],[summonA,{op:'grant_action',target:'summoned',action:'attack',attack_target:'random_enemy_target'}],
  [{op:'summon',token_ids:['a','b'],amount:1,row:'support',position:'beside_hq'}],[{op:'summon',token_id:'a',token_ids:['a','b'],amount:1,row:'support'}],[{op:'summon',amount:1,row:'support'}],
  [{op:'draw',player:'owner',amount:{stat:'hand_shortfall'}}],[{op:'draw',player:'owner',amount:1,filter:{kind:'unit',unit_classes:['tank'],sins:['wrath',null],min_cost:2,max_cost:15,keyword_id:'core.guard'}}],
  [{op:'gain_hq_defense',player:'owner',amount:{stat:'friendly_draws_this_game'}}],[{op:'damage',target:'enemy_hq',amount:{unit_stat:{target:'trigger_unit',stat:'attack'}}}],
 ]){
  const c={...base(kind),tokens,abilities:[{trigger,effects}],...(kind==='counter'?{counter_trigger,appearance:{emblem:'counter'}}:{})};
  add('0110/'+JSON.stringify({kind,counter_trigger,trigger,effects}),c);
 }
 for(const cost of [12,15,20,21])add('cost/'+cost,{...base('unit'),cost});
 for(const cost_reduction of [{per_draw:true,amount:1},{per_unit:{side:'ally',row:'any'},amount:1},{per_draw:true,per_unit:{side:'ally',row:'any'},amount:1},{amount:1}])add('cost_reduction/'+JSON.stringify(cost_reduction),{...base('unit'),cost:15,cost_reduction});
 for(const [counter_trigger,counter_filter] of [['unit_attack_changed',{side:'own',direction:'down'}],['unit_attack_changed',null],['enemy_hq_attacked',{side:'own'}],['unit_attack_changed',{row:'sideways'}]])add('counter_filter/'+JSON.stringify({counter_trigger,counter_filter}),{...base('counter'),counter_trigger,counter_filter,appearance:{emblem:'counter'},abilities:[{trigger:'on_reveal',effects:[{op:'gain_hq_defense',player:'owner',amount:1}]}]});
 for(const [trigger,event_filter] of [['unit_attack_changed',{side:'enemy',row:'front',direction:'up'}],['unit_attack_changed',undefined],['on_play',{side:'any'}]])add('event_filter/'+JSON.stringify({trigger,event_filter}),{...base('unit'),abilities:[{trigger,...(event_filter?{event_filter}:{}),effects:[{op:'gain_hq_defense',player:'owner',amount:1}]}]});
 for(const stat of ['friendly_units_played_this_game','enemy_units_played_this_game','friendly_draws_this_game','hand_shortfall'])add('premise/'+stat,{...base('unit'),abilities:[{trigger:'on_play',premise:{test:'compare',left:{stat},cmp:'eq',right:1},effects:[{op:'gain_hq_defense',player:'owner',amount:1}]}]});
}
// 0.12.0 mechanics: forbid_play, play-cost auras, removed abilities, selected targets, counter return, kredit slots.
{
 const selectThree={op:'select_units',side:'enemy',min:3,max:3};
 for(const kind of ['unit','order','field'])for(const trigger of ['on_play','while_active','own_counter_returned','own_kredit_slot_gained','enemy_kredit_slot_gained','on_death'])for(const effects of [
  [{op:'forbid_play',player:'opponent',card_kinds:['order','field']}],[{op:'forbid_play',player:'owner',card_kinds:['unit']}],[{op:'forbid_play',player:'opponent',card_kinds:[]}],[{op:'forbid_play',player:'opponent',card_kinds:['order','order']}],
  [{op:'modify_play_cost',cost_delta:-1,filter:{kind:'order'},first_each_turn:true}],[{op:'modify_play_cost',cost_delta:1}],[{op:'modify_play_cost',cost_delta:0}],[{op:'modify_play_cost',cost_delta:-1,first_each_turn:false}],[{op:'modify_play_cost',cost_delta:-1,filter:{card_name:' 空格 '}}],
  [{op:'remove_abilities',target:'chosen',trigger:'on_death',duration:'battle'}],[{op:'remove_abilities',target:'all_enemy_units',trigger:'own_turn_start',duration:'end_of_turn'}],[{op:'remove_abilities',target:'self',trigger:'on_death',duration:'battle'}],[{op:'remove_abilities',target:'chosen',trigger:'while_active',duration:'battle'}],
  [selectThree,{op:'damage',target:'selected_units',amount:3}],[{op:'damage',target:'selected_units',amount:3}],[selectThree,{op:'heal',target:'selected_units',amount:2}],[selectThree,{op:'modify_stats',target:'selected_units',attack_delta:1,health_delta:0,duration:'end_of_turn'}],[selectThree,{op:'remove_keyword',target:'selected_units',keyword_id:'core.guard'}],[selectThree,{op:'grant_keyword',target:'selected_units',keyword_id:'core.guard',keyword_version:1,duration:'end_of_turn'}],[selectThree,{op:'suppress',target:'selected_units'}],[selectThree,{op:'return_to_hand',target:'selected_units'}],
  [{op:'modify_hand_cost',selection:'event_card',cost_set:0,duration:'hand'}],[{op:'modify_hand_cost',selection:'event_card',cost_delta:-5,duration:'hand',filter:{kind:'counter'}}],[{op:'modify_hand_cost',selection:'all',cost_set:0,duration:'end_of_turn',filter:{kind:'order'}}],[{op:'modify_hand_cost',selection:'all',cost_set:0,cost_delta:-1,duration:'hand'}],[{op:'modify_hand_cost',selection:'all',duration:'hand'}],
  [{op:'modify_kredit_slots',player:'owner',amount:1}],[{op:'draw',player:'owner',amount:{stat:'friendly_kredit_slots'}}],[{op:'damage',target:'enemy_hq',amount:{stat:'enemy_kredit_slots'}}],
  [{op:'modify_stacks',target:'self',stack:'heavy_armor',amount:1,duration:'battle'}],[{op:'modify_stacks',target:'self',stack:'heavy_armor',amount:1,duration:'end_of_turn'}],[{op:'set_stacks',target:'self',stack:'heavy_armor',amount:2,duration:'match'}],[{op:'grant_keyword',target:'self',keyword_id:'core.guard',keyword_version:1,duration:'battle'}],[{op:'grant_keyword',target:'self',keyword_id:'core.guard',keyword_version:1,duration:'end_of_turn'}],[{op:'modify_stacks',target:'self',stack:'poison',amount:1,duration:'battle'}],
 ]){
  for(const premise of [undefined,{test:'compare',left:{stat:'friendly_kredit_slots'},cmp:'gte',right:3}]){
   const ability={trigger,effects,...(premise?{premise}:{})};
   if(effects.some(e=>e.target==='chosen'))ability.target={side:'enemy',row:'any',timing:trigger==='on_play'?'deploy':'trigger'};
   add('0120/'+JSON.stringify({kind,ability}),{...base(kind),abilities:[ability]});
  }
 }
 for(const stat of ['friendly_kredit_slots','enemy_kredit_slots'])add('premise/'+stat,{...base('unit'),abilities:[{trigger:'on_play',premise:{test:'compare',left:{stat},cmp:'gte',right:5},effects:[{op:'draw',player:'owner',amount:1}]}]});
 const hq={...base('hq'),health:20,draw_rule:{base:1},abilities:[]};
 for(const trigger of ['own_counter_returned','own_kredit_slot_gained','enemy_kredit_slot_gained'])add('hq/'+trigger,{...hq,abilities:[{trigger,effects:[{op:'draw',player:'owner',amount:1}]}]});
}
// 0.13.0 mechanics: multi-trigger counters, destroyed-count tiers, summoned targets.
{
 const reveal=effects=>({trigger:'on_reveal',effects});
 for(const counter_trigger of [['enemy_unit_deployed','enemy_order_played'],['enemy_order_played','enemy_hq_attacked'],['enemy_hq_attacked','enemy_unit_attacked'],['unit_attack_changed','enemy_unit_acted'],['enemy_order_played','enemy_order_played'],['enemy_order_played'],[],['bogus','enemy_order_played']])
  for(const effects of [[{op:'gain_hq_defense',player:'owner',amount:1}],[{op:'cancel_action'}],[{op:'redirect_attack',target:'random_friendly_unit'}],[{op:'damage',target:'trigger_unit',amount:1}],[{op:'damage',target:'attack_target',amount:1}]])
   for(const counter_filter of [undefined,{side:'own'}])
    add('0130/counter/'+JSON.stringify({counter_trigger,effects,counter_filter}),{...base('counter'),appearance:{emblem:'counter'},counter_trigger,...(counter_filter?{counter_filter}:{}),abilities:[reveal(effects)]});
 const tokens=[{token_id:'g',name:'巨像',unit_class:'infantry',attack:2,health:2,keywords:[]}];
 const sel={op:'select_units',side:'ally',min:1,max:5},kill={op:'destroy',target:'selected_units'},sum={op:'summon',token_id:'g',amount:1,row:'support'};
 const buff={op:'modify_stats',target:'summoned',attack_delta:4,health_delta:4,duration:'battle'},fury={op:'grant_keyword',target:'summoned',keyword_id:'core.fury',keyword_version:1,duration:'battle'},bomber={op:'grant_unit_class',target:'summoned',unit_class:'bomber',duration:'battle'};
 for(const kind of ['order','unit'])for(const effects of [
  [sel,kill,sum,{op:'if_destroyed',tiers:[{min:1,effects:[buff]},{min:2,effects:[fury]},{min:3,effects:[bomber]},{min:4,effects:[buff]},{min:5,effects:[fury]}]}],
  [sel,kill,sum,{op:'if_destroyed',tiers:[{min:2,effects:[buff]},{min:2,effects:[fury]}]}],
  [sel,kill,sum,{op:'if_destroyed',tiers:[{min:3,effects:[buff]},{min:1,effects:[fury]}]}],
  [sel,sum,{op:'if_destroyed',tiers:[{min:1,effects:[buff]}]},kill],
  [sel,kill,{op:'if_destroyed',tiers:[{min:1,effects:[{op:'draw',player:'owner',amount:1}]}]}],
  [sel,kill,{op:'if_destroyed',tiers:[]}],[sel,kill,{op:'if_destroyed',tiers:[{min:6,effects:[buff]}]}],
  [sum,buff],[sum,fury],[sum,bomber],[buff],[{...sel,max:6},kill],[{...sel,min:5,max:5},kill],
 ])add('0130/tiers/'+JSON.stringify({kind,effects}),{...base(kind),tokens,abilities:[{trigger:'on_play',effects}]});
 for(const amount of [1,3,-3])add('0130/slots/'+amount,{...base('order'),abilities:[{trigger:'on_play',effects:[{op:'modify_kredit_slots',player:'owner',amount}]}]});
}
// 0.14.0: not_chosen and destroyed totals.
{
 const buff={op:'modify_stats',target:'chosen',attack_delta:{stat:'destroyed_attack_total'},health_delta:{stat:'destroyed_health_total'},duration:'battle'};
 for(const kind of ['order','unit'])for(const play_target of [{side:'ally',row:'any'},null])for(const effects of [
  [{op:'destroy',target:'all_friendly_units',unit_filter:{not_chosen:true}},buff],
  [{op:'destroy',target:'all_units',unit_filter:{not_chosen:true,row:'front'}},buff],
  [buff,{op:'destroy',target:'all_enemy_units'}],
  [{op:'damage',target:'all_enemy_units',amount:1,unit_filter:{not_chosen:true}}],
  [{op:'destroy',target:'all_friendly_units',unit_filter:{not_chosen:false}}],
  [{op:'destroy',target:'all_enemy_units'},{op:'draw',player:'owner',amount:{stat:'destroyed_attack_total'}}],
 ])add('0140/'+JSON.stringify({kind,play_target,effects}),{...base(kind),play_target,abilities:[{trigger:'on_play',effects}]});
 for(const category of ['large','normal','small','huge',null])add('0140/category/'+category,{...base('unit'),category});
 add('0140/ability-target',{...base('unit'),abilities:[{trigger:'own_turn_start',target:{side:'ally',row:'any',timing:'trigger'},effects:[{op:'destroy',target:'all_friendly_units',unit_filter:{not_chosen:true}}]}]});
}
// 0.15.0: random selection, attack rank, salvage, whole hand, opponent's zones, new keywords.
{
 const kw=(id,version=1)=>({id,version,params:{}});
 const order=(effects,play_target=null)=>({...base('order'),play_target,abilities:[{trigger:'on_play',effects}]});
 const selR={op:'select_units',side:'enemy',min:1,max:1,random:true};
 for(const effects of [
  [selR,{op:'damage',target:'selected_units',amount:4,unit_filter:{unit_classes:['fighter','bomber']}},{op:'destroy',target:'selected_units',unit_filter:{unit_classes:['infantry']}}],
  [{...selR,max:2}],[{op:'select_units',side:'any',min:2,max:2,random:true},{op:'heal',target:'selected_units',amount:2}],
  [{op:'destroy',target:'all_units',unit_filter:{attack_rank:'lowest'},salvage:true}],[{op:'damage',target:'all_enemy_units',amount:1,unit_filter:{attack_rank:'highest'}}],[{op:'destroy',target:'all_units',unit_filter:{attack_rank:'middle'}}],
  [{op:'remove_hand',player:'owner'}],[{op:'remove_hand',player:'opponent',card_name:'甲'}],[{op:'remove_hand',player:'owner',card_name:' 甲'}],
  [{op:'transfer_card',from:'opponent',source:'hand',destination:'hand',mode:'move',selection:'chosen',reveal:3,amount:1}],
  [{op:'transfer_card',from:'opponent',source:'hand',destination:'hand',mode:'copy',selection:'random',amount:1,hand_cost_delta:-1}],
  [{op:'transfer_card',from:'opponent',player:'opponent',source:'hand',destination:'hand',mode:'copy',selection:'random',amount:1}],
  [{op:'transfer_card',from:'opponent',source:'self',destination:'hand',mode:'copy',selection:'random',amount:1}],
  [{op:'transfer_card',source:'deck',destination:'hand',mode:'move',selection:'random',reveal:3,amount:1}],
  [{op:'transfer_card',source:'deck',destination:'deck',mode:'copy',selection:'random',amount:1,hand_cost_delta:-1}],
  [{op:'salvage_copy',player:'owner'}],
  [{op:'grant_keyword',target:'all_friendly_units',keyword_id:'core.unpinnable',keyword_version:1,duration:'battle'}],[{op:'grant_keyword',target:'all_friendly_units',keyword_id:'core.poisonous',keyword_version:1,duration:'end_of_turn'}],
 ]){add('0150/order/'+JSON.stringify(effects),order(effects));}
 add('0150/grant-salvage',order([{op:'damage',target:'chosen',amount:1},{op:'grant_ability',target:'chosen',duration:'end_of_turn',ability:{trigger:'on_death',effects:[{op:'salvage_copy',player:'opponent'}]}}],{side:'enemy',row:'any'}));
 add('0150/modify-cards-keyword',{...base('unit'),abilities:[{trigger:'on_death',effects:[{op:'modify_cards',player:'owner',zones:['hand'],filter:{card_name:'甲'},duration:'match',grant_abilities:[{trigger:'on_play',effects:[{op:'grant_keyword',target:'self',keyword_id:'core.unpinnable',keyword_version:1,duration:'battle'}]}]}]}]});
 for(const version of [1,2,3])add('0150/salvage-v'+version,{...base('unit'),keywords:[kw('core.salvage',version)]});
 for(const id of ['core.unpinnable','core.poisonous'])add('0150/kw/'+id,{...base('unit'),keywords:[kw(id)]});
 add('0150/aura-keyword',{...base('unit'),abilities:[{trigger:'while_active',premise:{test:'compare',left:{count_units:{side:'ally',keyword_id:'core.guard',adjacent_to:'self'}},cmp:'gte',right:1},effects:[{op:'modify_stats',target:'self',attack_delta:1,health_delta:0,duration:'battle'}]}]});
 add('0150/aura-attack',{...base('unit'),abilities:[{trigger:'while_active',premise:{test:'compare',left:{count_units:{side:'ally',attack:{cmp:'gte',value:3}}},cmp:'gte',right:1},effects:[{op:'modify_stats',target:'self',attack_delta:1,health_delta:0,duration:'battle'}]}]});
 // 0.16.0: #184 remove_extrinsic_stats, #175 cost_above_discarded.
 const pick={side:"any",row:"any"};
 for(const effects of [
  [{op:"remove_extrinsic_stats",target:"chosen"}],[{op:"remove_extrinsic_stats",target:"chosen",durations:["battle","end_of_turn"]}],
  [{op:"remove_extrinsic_stats",target:"chosen",durations:["match"],keep_capacity:false,clear_stacks:true}],
  [{op:"remove_extrinsic_stats",target:"chosen",durations:["all"]}],[{op:"remove_extrinsic_stats",target:"chosen",durations:["all","match"]}],
  [{op:"remove_extrinsic_stats",target:"chosen",durations:["battle","battle"]}],[{op:"remove_extrinsic_stats",target:"chosen",durations:[]}],
  [{op:"remove_extrinsic_stats",target:"chosen",durations:["forever"]}],[{op:"remove_extrinsic_stats",target:"own_hq"}],
 ])add("0160/order/"+JSON.stringify(effects),order(effects,pick));
 for(const effects of [[{op:"remove_extrinsic_stats",target:"all_enemy_units"}],[{op:"remove_extrinsic_stats",target:"selected_units",keep_capacity:false}]])add("0160/order/"+JSON.stringify(effects),order(effects));
 add("0160/aura",{...base("unit"),abilities:[{trigger:"while_active",effects:[{op:"remove_extrinsic_stats",target:"all_enemy_units"}]}]});
 const draw={op:"transfer_card",source:"deck",destination:"hand",mode:"move",selection:"random",amount:1,filter:{cost_above_discarded:true}};
 const discard={op:"discard",player:"owner",amount:1};
 for(const [name,effects] of Object.entries({
  ok:[discard,draw],missing:[draw],late:[draw,discard],two:[{...discard,amount:2},draw],chosen:[{...discard,selection:"chosen"},draw],
  choice:[{op:"choose_effect",options:[{label:"甲",effects:[discard,draw]},{label:"乙",effects:[{op:"gain_hq_defense",player:"owner",amount:1}]}]}],
  choice_missing:[{op:"choose_effect",options:[{label:"甲",effects:[draw]},{label:"乙",effects:[discard]}]}],
  before_choice:[discard,{op:"choose_effect",options:[{label:"甲",effects:[draw]},{label:"乙",effects:[{op:"gain_hq_defense",player:"owner",amount:1}]}]}],
  false_flag:[{...draw,filter:{cost_above_discarded:false}}],
 }))add("0160/higher-cost/"+name,order(effects));
 // 0.17.0: sound slots take a built-in preset or an uploaded hash.
 for(const [name,sounds] of Object.entries({preset:{attack:"builtin:cannon",death:"builtin:explosion_large"},hash:{attack:"a".repeat(64)},unknown:{attack:"builtin:nope"},prefix:{attack:"builtin:"},mixed:{play:"builtin:summon",damage:"b".repeat(64)}}))
  add("0170/sounds/"+name,{...base("unit"),media:{sounds}});
 // 0.18.0: prefixes, levels, player counters, breach and rampage.
 const tok=(id,name,extra={})=>({token_id:id,name,unit_class:'infantry',attack:2,health:3,keywords:[],...extra});
 const ego={token_id:'ego',name:'E.G.O.',kind:'order',cost:2,operation_cost:0,unit_class:null,attack:0,health:0,keywords:[],play_target:null,abilities:[{trigger:'on_play',effects:[{op:'draw',player:'owner',amount:1}]}]};
 const count=(at_zero,amount=-1)=>({op:'modify_player_counter',player:'owner',counter:'逆卡巴拉',amount,initial:3,...(at_zero?{at_zero}:{})});
 const pool={op:'breach',pool:{player:'owner',filter:{prefix:'异想体'}}};
 for(const [name,extra] of Object.entries({
  prefixes:{prefixes:['异想体','黑森林']},too_many:{prefixes:['一','二','三','四']},spaced:{prefixes:[' 员工']},long:{prefixes:['一二三四五六七八九']},dup:{prefixes:['甲','甲']},
  level:{level:3},risk:{level:5,level_style:'risk'},style_only:{level_style:'risk'},level0:{level:0},level6:{level:6},
  rampage:{rampage:{target:'lowest_health'}},halve:{rampage:{action:'halve_health'}},strike:{rampage:{action:'strike_supports',amount:2}},strike_missing:{rampage:{action:'strike_supports'}},amount_extra:{rampage:{amount:2}},
  reward:{rampage:{reward_token:'ego'},tokens:[ego]},reward_missing:{rampage:{reward_token:'ego'}},
 }))add('0180/identity/'+name,{...base('unit'),...extra});
 for(const [name,effects] of Object.entries({builtin:{attack:'builtin:attack_tank',death:'builtin:death_vehicle'},hash:{hit:'ab'.repeat(32),play:'builtin:order_friendly'},all:{play:'builtin:field',deploy:'builtin:summon',attack:'builtin:attack_generic',hit:'builtin:hit_small',heal:'builtin:heal',death:'builtin:death_unit',trigger:'builtin:trigger'},slot:{move:'builtin:summon'},unknown:{attack:'builtin:nuke'},upper:{attack:'AB'.repeat(32)},short:{attack:'ab'},recipe:{attack:{format:'chao-vfx-v1',layers:[]}},empty:{}}))add('0180/effects/'+name,{...base('unit'),media:{effects}});
 add('0180/effects/token',{...base('unit'),tokens:[tok('t','衍生',{media:{effects:{death:'builtin:death_vehicle'}}})],abilities:[{trigger:'on_play',effects:[{op:'summon',token_id:'t',amount:1,row:'support'}]}]});
 add('0180/effects/order',{...order([{op:'draw',player:'owner',amount:1}]),media:{effects:{play:'builtin:order_enemy'},sounds:{play:'builtin:gong'}}});
 add('0180/identity/order-rampage',{...order([{op:'draw',player:'owner',amount:1}]),rampage:{}});
 add('0180/identity/order-level',{...order([{op:'draw',player:'owner',amount:1}]),prefixes:['E.G.O.'],level:2});
 add('0180/identity/token',{...base('unit'),tokens:[tok('t','衍生',{prefixes:['异想体'],level:2,level_style:'risk',rampage:{action:'halve_health'}})],abilities:[{trigger:'on_play',effects:[{op:'summon',token_id:'t',amount:1}]}]});
 add('0180/identity/token-style',{...base('unit'),tokens:[tok('t','衍生',{level_style:'risk'})],abilities:[{trigger:'on_play',effects:[{op:'summon',token_id:'t',amount:1}]}]});
 for(const [name,effects] of Object.entries({
  plain:[count()],zero:[count(undefined,0)],pool:[count([{effects:[pool]}])],
  branches:[count([{premise:{test:'compare',left:{stack_count:{target:'self',stack:'赐福'}},cmp:'gte',right:12},effects:[{op:'breach',token_id:'w'}]},{effects:[pool]}])],
  nested:[count([{effects:[count([{effects:[pool]}])]}])],
  four_branches:[count([{effects:[pool]},{effects:[pool]},{effects:[pool]},{effects:[pool]}])],
  bad_premise:[count([{premise:{test:'compare',left:{stat:'nope'},cmp:'gte',right:1},effects:[pool]}])],
  set:[{op:'set_player_counter',player:'opponent',counter:'逆卡巴拉',amount:2}],set_big:[{op:'set_player_counter',player:'owner',counter:'x',amount:100}],
  long_name:[{...count(),counter:'一二三四五六七八九十一二三四五六七'}],
  then_summoned:[count([{effects:[{op:'breach',token_id:'w'},{op:'modify_stats',target:'summoned',attack_delta:1,health_delta:0,duration:'battle'}]}])],
  summoned_first:[count([{effects:[{op:'modify_stats',target:'summoned',attack_delta:1,health_delta:0,duration:'battle'},{op:'breach',token_id:'w'}]}])],
  breach_both:[{op:'breach',token_id:'w',pool:{player:'owner',filter:{prefix:'异想体'}}}],breach_none:[{op:'breach'}],breach_bad_token:[{op:'breach',token_id:'nope'}],
  breach_spare:[{op:'breach',token_id:'w',spare_prefix:'员工',player:'opponent'}],
  breach_pool_both:[{op:'breach',pool:{player:'both',filter:{prefix:'异想体',sins:['pride',null]}}}],
  heal_count:[{op:'heal',target:'all_units',amount:1},{op:'modify_stacks',target:'self',stack:'赐福',amount:{stat:'healed_units'},duration:'battle'}],
 }))add('0180/counter/'+name,{...base('unit'),tokens:[tok('w','白夜',{prefixes:['异想体']})],abilities:[{trigger:'after_action',effects}]});
 for(const [name,premise] of Object.entries({
  counter:{test:'compare',left:{player_counter:{player:'owner',counter:'逆卡巴拉'}},cmp:'lte',right:1},
  counter_bad:{test:'compare',left:{player_counter:{player:'both',counter:'逆卡巴拉'}},cmp:'lte',right:1},
  healed:{test:'compare',left:{stat:'healed_units'},cmp:'gte',right:1},
  level:{test:'compare',left:{unit_stat:{target:'self',stat:'level'}},cmp:'gte',right:3},
  rampant:{test:'unit_state',target:'self',state:'is_rampant'},
  count_prefix:{test:'compare',left:{count_units:{side:'ally',prefix:'黑森林',distinct_by:'name'}},cmp:'gte',right:2},
  count_levels:{test:'compare',left:{count_units:{side:'ally',min_level:2,max_level:4,rampant:false,without_prefix:'异想体'}},cmp:'gte',right:1},
  matches:{test:'unit_matches',target:'self',filter:{prefix:'员工'}},
  hand_prefix:{test:'hand_contains',player:'owner',filter:{prefix:'E.G.O.'}},
 }))add('0180/premise/'+name,{...base('unit'),abilities:[{trigger:'own_turn_start',premise,effects:[{op:'draw',player:'owner',amount:1}]}]});
 for(const [name,f] of Object.entries({prefix:{prefix:'员工'},without:{without_prefix:'异想体'},levels:{min_level:2,max_level:5},rampant:{rampant:true},bad_level:{min_level:0}}))
  add('0180/unit-filter/'+name,order([{op:'damage',target:'all_enemy_units',amount:1,unit_filter:f}]));
 add('0180/play-target',order([{op:'damage',target:'chosen',amount:1}],{side:'ally',row:'any',prefix:'员工',min_level:3}));
 for(const [name,filter] of Object.entries({prefix:{prefix:'E.G.O.'},kind:{prefix:'研发',kind:'order'}}))add('0180/hand-cost/'+name,order([{op:'modify_hand_cost',selection:'chosen',filter,cost_delta:-1,min_cost:1,duration:'hand'}]));
 add('0180/hand-cost/raise',order([{op:'modify_hand_cost',selection:'chosen',filter:{prefix:'E.G.O.'},cost_delta:1,min_cost:1,duration:'hand'}]));
 add('0180/draw-prefix',order([{op:'draw',player:'owner',amount:1,filter:{prefix:'异想体'}}]));
 add('0180/transform-keep',{...order([{op:'transform',target:'chosen',token_id:'f',inherit:'none',keep_state:true}],{side:'ally',row:'any',prefix:'员工'}),tokens:[tok('f','E.G.O. 形态')]});
 add('0180/trigger-accident',{...base('unit'),abilities:[{trigger:'own_accident_resolved',effects:[{op:'draw',player:'owner',amount:1}]}]});
 // 0.20.2: #188 swap two selected units, #189 granted return_to_hand, #185 grant_ability summoned + triggers,
 // #186 granted template keywords, #187 death-event queries and summon row trigger_unit, #193 side-free counter events.
 const two=(extra={})=>({op:'select_units',side:'ally',min:2,max:2,...extra});
 const swap={op:'swap_position',target:'selected_units',with:'each_other'};
 for(const [name,effects] of Object.entries({
  ok:[two(),swap],any_same:[two({side:'any',same_controller:true}),swap],any:[two({side:'any'}),swap],enemy:[two({side:'enemy'}),swap],
  one_two:[two({min:1}),swap],three:[two({min:3,max:3}),swap],missing:[swap],self_with:[two(),{...swap,with:'self'}],
  random:[two({random:true,same_controller:true,side:'any'}),swap],flag_false:[two({side:'any',same_controller:false}),swap],
 }))add('0202/swap/'+name,order(effects));
 add('0202/swap/chosen-each',order([{op:'swap_position',target:'chosen',with:'each_other'}],{side:'ally',row:'any'}));
 add('0202/swap/unit-self',{...base('unit'),abilities:[{trigger:'on_play',effects:[two(),swap]}]});
 const grant=(target,trigger,effects,duration='battle')=>({op:'grant_ability',target,duration,ability:{trigger,effects}});
 const plus={op:'modify_stats',target:'self',attack_delta:2,health_delta:0,duration:'battle'};
 for(const trigger of ['after_attacked','own_unit_died','enemy_unit_died','own_turn_end','on_death'])for(const effect of [plus,{op:'return_to_hand',target:'self'},{op:'return_to_hand',target:'random_enemy_unit'},{op:'return_to_hand',target:'chosen'},{op:'return_to_hand',target:'self',cost_delta:-1,duration:'hand'},{op:'return_to_hand',target:'all_enemy_units',unit_filter:{unit_classes:['tank']}}]){
  add(`0202/grant/chosen/${trigger}/${JSON.stringify(effect)}`,order([grant('chosen',trigger,[effect])],{side:'ally',row:'any'}));
  add(`0202/grant/summoned/${trigger}/${JSON.stringify(effect)}`,{...order([{op:'summon',token_id:'t',amount:1,row:'support'},grant('summoned',trigger,[effect])]),tokens:[tok('t','衍生')]});
 }
 add('0202/grant/summoned-missing',order([grant('summoned','after_attacked',[plus])]));
 const registered=['standard_shelter','standard_charge'].map(n=>JSON.parse(readFileSync(new URL(`registered/${n}.json`,docsURL),'utf8')));
 const firstStrike={schema_version:'1.0.0',ruleset_version:'frontline-1',id:'custom.kw_ab3b1c9d84cf4551a485',version:1,name:'先攻',aliases:[],description:'主动攻击时先结算战斗伤害。',parameters:{},implementation:{kind:'template',abilities:[{trigger:'on_play',effects:[{op:'set_combat_priority',target:'self',applies_to:'attack',duration:'battle'}]}]}};
 const withKeywords=[...keywords,...registered,firstStrike];
 const shelter=(extra={})=>({op:'grant_keyword',target:'summoned',keyword_id:'standard.shelter',keyword_version:1,params:{n:2},duration:'battle',...extra});
 const summonT={op:'summon',token_id:'t',amount:1,row:'support'};
 for(const [name,extra] of Object.entries({
  ok:{},n10:{params:{n:10}},n11:{params:{n:11}},n0:{params:{n:0}},none:{params:{}},missing:{params:undefined},extra:{params:{n:2,x:1}},text:{params:{n:'two'}},
  turn:{duration:'end_of_turn'},match:{duration:'match'},v2:{keyword_version:2},unknown:{keyword_id:'standard.nope'},charge:{keyword_id:'standard.charge',params:{n:3}},
  first:{keyword_id:'custom.kw_ab3b1c9d84cf4551a485',params:{}},first_turn:{keyword_id:'custom.kw_ab3b1c9d84cf4551a485',params:{},duration:'end_of_turn'},
  bad_id:{keyword_id:'other.shelter'},core_params:{keyword_id:'core.guard',keyword_version:2,params:{n:1}},core_empty:{keyword_id:'core.guard',keyword_version:2,params:{}},
  filter:{unit_filter:{unit_classes:['tank']}},
 }))for(const [target,lead] of [['summoned',[summonT]],['all_friendly_units',[]],['chosen',[]],['self',[]]]){
  const effect=shelter({...extra,target});if(effect.params===undefined)delete effect.params;
  add(`0202/keyword/${target}/${name}`,{...order([...lead,effect],target==='chosen'?{side:'ally',row:'any'}:null),tokens:[tok('t','衍生')],kind:target==='self'?'unit':'order',...(target==='self'?{unit_class:'artillery',operation_cost:1,attack:2,health:4,appearance:{emblem:'artillery'},abilities:[{trigger:'after_attack',effects:[effect]}]}:{})},withKeywords);
 }
 add('0202/keyword/aura',{...base('unit'),abilities:[{trigger:'while_active',effects:[shelter({target:'all_friendly_units'})]}]},withKeywords);
 add('0202/keyword/schedule',order([{op:'schedule',trigger:'next_own_turn_start',effects:[shelter({target:'all_friendly_units'})]}]),withKeywords);
 add('0202/keyword/choice',order([{op:'choose_effect',options:[{label:'甲',effects:[shelter({target:'all_friendly_units'})]},{label:'乙',effects:[{op:'draw',player:'owner',amount:1}]}]}]),withKeywords);
 for(const target of ['summoned','chosen'])for(const op of [{op:'modify_stacks',stack:'庇护',amount:2,duration:'battle'},{op:'set_stacks',stack:'庇护',amount:2,duration:'battle'},{op:'set_combat_priority',applies_to:'attack',duration:'battle'},{op:'set_attack_limit',attacks:2,duration:'battle'}])
  add(`0202/summoned-target/${target}/${op.op}`,{...order(target==='summoned'?[summonT,{...op,target}]:[{...op,target}],target==='chosen'?{side:'ally',row:'any'}:null),tokens:[tok('t','衍生')]});
 add('0202/summoned-target/missing',order([{op:'modify_stacks',target:'summoned',stack:'庇护',amount:2,duration:'battle'}]));
 const died=(trigger,premise,effects,extra={})=>({...base('unit'),tokens:[tok('w','狼灵')],abilities:[{trigger,...(premise?{premise}:{}),effects,...extra}]});
 const wolf={op:'summon',token_id:'w',amount:1,row:'trigger_unit'};
 const draw1={op:'draw',player:'owner',amount:1};
 for(const trigger of ['own_unit_died','enemy_unit_died','on_death','on_play','after_attacked','own_unit_deployed']){
  add(`0202/died/${trigger}/summon`,died(trigger,null,[wolf]));
  add(`0202/died/${trigger}/summon-hq`,died(trigger,null,[{...wolf,position:'beside_hq'}]));
  add(`0202/died/${trigger}/matches`,died(trigger,{test:'unit_matches',target:'trigger_unit',filter:{unit_classes:['tank']}},[draw1]));
  add(`0202/died/${trigger}/side`,died(trigger,{test:'unit_side',target:'trigger_unit',side:'ally'},[draw1]));
  add(`0202/died/${trigger}/stat`,died(trigger,{test:'compare',left:{unit_stat:{target:'trigger_unit',stat:'attack'}},cmp:'gte',right:3},[draw1]));
  add(`0202/died/${trigger}/read`,died(trigger,null,[{op:'modify_stats',target:'self',attack_delta:{unit_stat:{target:'trigger_unit',stat:'base_attack'}},health_delta:0,duration:'battle'}]));
  add(`0202/died/${trigger}/target`,died(trigger,null,[{op:'damage',target:'trigger_unit',amount:1}]));
 }
 add('0202/died/scheduled',died('own_unit_died',null,[{op:'schedule',trigger:'next_own_turn_start',effects:[wolf]}]));
 add('0202/died/field',{...base('field'),unit_class:null,tokens:[tok('w','狼灵')],appearance:{emblem:'field'},abilities:[{trigger:'own_unit_died',premise:{test:'unit_matches',target:'trigger_unit',filter:{unit_classes:['tank']}},effects:[wolf]}]});
 const counter=(counter_trigger,counter_filter,effects,extra={})=>({...base('counter'),appearance:{emblem:'counter'},counter_trigger,...(counter_filter===undefined?{}:{counter_filter}),abilities:[{trigger:'on_reveal',effects,...extra}]});
 const events=['unit_deployed','unit_entered_hand','unit_moved','unit_attacks','unit_attacked','unit_died','unit_ability_triggered','unit_liberated','unit_retreated','order_played','order_entered_hand','counter_placed','counter_entered_hand','field_played','field_entered_hand','field_ability_triggered','unit_attack_changed','enemy_order_played','enemy_unit_deployed','unit_exploded'];
 for(const event of events){
  for(const [name,filter] of Object.entries({none:undefined,nul:null,own:{side:'own'},enemy:{side:'enemy'},any:{side:'any'},front:{row:'front'},support:{side:'enemy',row:'support'},up:{direction:'up'},down_any:{direction:'any',side:'own'}}))add(`0202/counter/${event}/${name}`,counter(event,filter,[draw1]));
  for(const [name,effects] of Object.entries({cancel:[{op:'cancel_action'}],redirect:[{op:'redirect_attack',target:'random_friendly_unit'}],trigger:[{op:'damage',target:'trigger_unit',amount:1}],attack_target:[{op:'damage',target:'attack_target',amount:1}],grant_trigger:[{op:'grant_action',target:'random_friendly_unit',action:'attack',attack_target:'trigger_unit'}]}))add(`0202/counter/${event}/effect/${name}`,counter(event,undefined,effects));
  add(`0202/counter/${event}/premise`,counter(event,undefined,[draw1],{premise:{test:'unit_matches',target:'trigger_unit',filter:{unit_classes:['tank']}}}));
  add(`0202/counter/${event}/read`,counter(event,undefined,[{op:'damage',target:'random_enemy_unit',amount:{unit_stat:{target:'trigger_unit',stat:'attack'}}}]));
  add(`0202/counter/${event}/mixed`,counter([event==='enemy_unit_deployed'?'unit_died':'enemy_unit_deployed',event],{side:'enemy'},[draw1]));
 }
}
{ // 0.20.5
 const reg=n=>JSON.parse(readFileSync(new URL('registered/'+n+'.json',docsURL),'utf8'));
 const builtins=JSON.parse(readFileSync(new URL('builtin_keywords.json',docsURL),'utf8'));
 const all=[...keywords,...builtins.filter(b=>!keywords.some(k=>k.id===b.id&&k.version===b.version)),...['standard_free_scatter','standard_combo','standard_opener'].map(reg)];
 const orderOf=(effects,extra={})=>({...base('order'),play_target:null,abilities:[{trigger:'on_play',effects}],...extra});
 const unitOf=(trigger,effects,extra={})=>({...base('unit'),abilities:[{trigger,effects,...extra}]});
 const hit=(target,amount=1)=>({op:'damage',target,amount}),draw={op:'draw',player:'owner',amount:1};
 const kwRef=(id,params={},abilities)=>({id,version:1,params,...(abilities?{abilities}:{})});
 for(const id of ['core.overflow','core.pierce','core.spell_power','core.resurrect'])for(const kind of ['unit','order','counter','field'])for(const params of [{},{n:0},{n:1},{n:10},{n:11}])
  add('0205/kw/'+id+'/'+kind+'/'+JSON.stringify(params),{...(kind==='unit'?unitOf('on_play',[draw]):orderOf([draw],{kind,...(kind==='counter'?{counter_trigger:'enemy_order_played',appearance:{emblem:'counter'},abilities:[{trigger:'on_reveal',effects:[draw]}]}:kind==='field'?{appearance:{emblem:'field'},abilities:[{trigger:'own_turn_start',effects:[draw]}]}:{})})),keywords:[kwRef(id,params)]},all);
 for(const id of ['core.overflow','core.pierce','core.spell_power','core.resurrect','core.guard'])for(const duration of ['battle','end_of_turn','match',undefined])for(const op of ['grant_keyword','remove_keyword'])for(const version of [1,2,undefined]){
  const e={op,target:'all_friendly_units',keyword_id:id};if(duration)e.duration=duration;if(version)e.keyword_version=version;
  add('0205/'+op+'/'+id+'/'+duration+'/'+version,orderOf([e]),all);
 }
 for(const n of [0,1,20,21])add('0205/free_scatter/'+n,orderOf([],{abilities:[],keywords:[kwRef('standard.free_scatter',{n})]}),all);
 for(const target of ['random_enemy_target','random_enemy_unit','all_enemy_units','enemy_hq','chosen'])for(const amount of [0,1,30,31,{stat:'friendly_unit_count'}])add('0205/scatter/'+target+'/'+JSON.stringify(amount),orderOf([{op:'scatter_damage',target,amount}]));
 add('0205/scatter/if_killed',orderOf([{op:'scatter_damage',target:'random_enemy_unit',amount:3},{op:'if_killed',effects:[draw]}]));
 for(const [name,effects] of Object.entries({hit:[hit('all_enemy_units')],scatter:[{op:'scatter_damage',target:'random_enemy_unit',amount:2}],mixed:[hit('all_enemy_units'),draw],draw:[draw],nested:[{op:'repeat_while_killed',effects:[hit('all_enemy_units')]}],killed:[hit('all_enemy_units'),{op:'if_killed',effects:[draw]}],empty:[],many:Array(5).fill(hit('all_enemy_units')),chosen:[hit('chosen')]}))for(const max of [undefined,0,1,16,17])
  add('0205/repeat/'+name+'/'+max,orderOf([{op:'repeat_while_killed',effects,...(max===undefined?{}:{max_times:max})}],name==='chosen'?{play_target:{side:'enemy',row:'any'}}:{}));
 for(const trigger of ['on_play','own_turn_start','while_active','own_unit_died'])add('0205/repeat/trigger/'+trigger,unitOf(trigger,[{op:'repeat_while_killed',effects:[hit('all_enemy_units')]}]));
 for(const trigger of ['own_token_unit_deployed','enemy_token_unit_deployed','own_token_unit_summoned','enemy_token_unit_summoned','own_hq_damaged','enemy_hq_damaged'])for(const kind of ['unit','field','order','counter'])for(const [name,effect] of Object.entries({draw,trigger:hit('trigger_unit'),amount:hit('enemy_hq',{stat:'event_damage'})})){
  const spec=kind==='unit'?unitOf(trigger,[effect]):{...orderOf([effect]),kind,...(kind==='counter'?{counter_trigger:'enemy_order_played'}:{}),appearance:{emblem:kind},abilities:[{trigger,effects:[effect]}]};
  add('0205/trigger/'+trigger+'/'+kind+'/'+name,spec);
 }
 const triggers=['next_own_turn_start','next_opponent_turn_start','next_own_unit_entered','next_own_unit_attacked_hq','next_own_hq_damaged','next_enemy_hq_damaged','next_own_order_played'];
 for(const trigger of triggers)for(const repeat of [undefined,'once','each_turn','each_event'])for(const during of [undefined,'own_turn','opponent_turn','invalid'])for(const [name,effect] of Object.entries({draw,unit:{op:'modify_stats',target:'trigger_unit',attack_delta:1,health_delta:0,duration:'battle'},amount:hit('enemy_hq',{stat:'event_damage'})})){
  const e={op:'schedule',trigger,effects:[effect]};if(repeat)e.repeat=repeat;if(during)e.during=during;
  add('0205/schedule/'+trigger+'/'+repeat+'/'+during+'/'+name,orderOf([e]));
 }
 for(const parity of ['odd','even','other'])for(const [name,effect] of Object.entries({hand:{op:'modify_hand_cost',selection:'all',cost_delta:-1,duration:'hand',filter:{cost_parity:parity}},discard:{op:'discard',player:'owner',amount:1,filter:{cost_parity:parity}},draw:{...draw,filter:{cost_parity:parity}}}))add('0205/parity/'+name+'/'+parity,orderOf([effect]));
 for(const parity of ['odd','even'])add('0205/parity/aura/'+parity,unitOf('while_active',[{op:'modify_play_cost',player:'owner',cost_delta:-1,filter:{cost_parity:parity}}]));
 const compare=(left,right=1)=>({premise:{test:'compare',left,cmp:'gte',right}});
 for(const side of ['friendly','enemy']){
  for(const [name,extra] of Object.entries({none:{},parity:{filter:{cost_parity:'odd'}},kind:{filter:{kind:'order'}},sin:{filter:{sin:'wrath'}},unit:{unit_filter:{keyword_id:'core.guard'}},empty:{filter:{}}})){
   add('0205/history/cards/'+side+'/'+name,orderOf([draw],{abilities:[{trigger:'on_play',effects:[draw],...compare({stat:side+'_cards_played_this_game',...extra})}]}));
   add('0205/history/amount/'+side+'/'+name,orderOf([hit('enemy_hq',{stat:side+'_cards_played_this_game',...extra})]));
  }
  for(const [name,extra] of Object.entries({none:{},guard:{unit_filter:{keyword_id:'core.guard'}},token:{unit_filter:{generated_by:'token'}},named:{unit_filter:{card_name:'甲'}},cost:{unit_filter:{cost:{cmp:'gte',value:3}}},side:{unit_filter:{adjacent_to:'self'}},guarded:{unit_filter:{guarded_by:{cmp:'gte',value:1}}},wrong:{filter:{kind:'unit'}},empty:{unit_filter:{}}})){
   add('0205/history/units/'+side+'/'+name,orderOf([draw],{abilities:[{trigger:'on_play',effects:[draw],...compare({stat:side+'_units_entered_this_game',...extra})}]}));
   add('0205/history/units-amount/'+side+'/'+name,orderOf([{op:'modify_stats',target:'all_friendly_units',attack_delta:{stat:side+'_units_entered_this_game',...extra},health_delta:0,duration:'battle'}]));
  }
 }
 for(const filter of [{generated_by:'token'},{generated_by:'other'},{guarded_by:{cmp:'gte',value:1}},{guarded_by:{cmp:'eq',value:2}},{guarded_by:{cmp:'gte',value:3}},{guarded_by:{value:1}}]){
  const key=JSON.stringify(filter);
  add('0205/filter/order/'+key,orderOf([{op:'heal',target:'all_friendly_units',amount:1,unit_filter:filter}]));
  add('0205/filter/aura/'+key,unitOf('while_active',[{op:'modify_stats',target:'all_friendly_units',attack_delta:1,health_delta:0,unit_filter:filter}]));
  add('0205/filter/premise/'+key,unitOf('on_play',[draw],{premise:{test:'unit_matches',target:'self',filter}}));
  add('0205/filter/target/'+key,orderOf([hit('chosen')],{play_target:{side:'enemy',row:'any',unit_filter:filter}}));
 }
 for(const test of ['combo','first_card'])for(const kind of ['unit','order','field','counter'])for(const trigger of ['on_play','own_turn_start','on_death','on_reveal'])for(const wrap of [false,true]){
  const premise=wrap?{test:'not',item:{test}}:{test};
  add('0205/'+test+'/'+kind+'/'+trigger+'/'+wrap,{...(kind==='unit'?base('unit'):{...orderOf([draw]),kind,...(kind==='counter'?{counter_trigger:'enemy_order_played'}:{}),appearance:{emblem:kind}}),abilities:[{trigger,premise,effects:[draw]}]});
 }
 for(const id of ['standard.combo','standard.opener'])for(const kind of ['unit','order'])for(const test of ['combo','first_card',null])for(const wrap of [false,true]){
  const premise=!test?null:wrap?{test:'all',items:[{test},{test:'turn_owner',side:'owner'}]}:{test};
  add('0205/'+id+'/'+kind+'/'+test+'/'+wrap,{...base(kind),play_target:null,abilities:[],keywords:[kwRef(id,{},[{trigger:'on_play',...(premise?{premise}:{}),effects:[draw]}])]},all);
 }
}
{ // 0.20.6
 const token={token_id:'t',name:'影魔',unit_class:'infantry',attack:1,health:1,keywords:[]};
 const orderOf=(effects,extra={})=>({...base('order'),play_target:null,abilities:[{trigger:'on_play',effects}],...extra});
 const unitOf=(trigger,effects,extra={},body={})=>({...base('unit'),abilities:[{trigger,effects,...extra}],...body});
 const counterOf=(counter_trigger,filter,effects,extra={})=>({...base('order'),kind:'counter',appearance:{emblem:'counter'},play_target:null,counter_trigger,...(filter===undefined?{}:{counter_filter:filter}),abilities:[{trigger:'on_reveal',effects,...extra}]});
 const hit=(target,amount=1)=>({op:'damage',target,amount}),draw={op:'draw',player:'owner',amount:1},destroy={op:'destroy',target:'all_enemy_units'};
 const copy=(extra={})=>({op:'transfer_card',source:'event_card',destination:'hand',mode:'copy',selection:'top',amount:1,...extra});
 const isKind={premise:{test:'event_card',filter:{kind:'counter'}}};
 const triggers=['own_card_drawn','enemy_card_drawn','any_card_drawn','own_card_discarded','enemy_card_discarded','any_card_discarded'];
 const discards=['unit_entered_discard','order_entered_discard','counter_entered_discard','field_entered_discard'],hands=['unit_entered_hand','order_entered_hand','counter_entered_hand','field_entered_hand'];
 const body=(kind,ability)=>kind==='unit'?{...base('unit'),abilities:[ability]}:{...orderOf([draw]),kind,...(kind==='counter'?{counter_trigger:'enemy_order_played'}:{}),...(kind==='hq'?{cost:0,health:20,draw_rule:{base:1}}:{}),appearance:{emblem:kind},abilities:[ability]};
 const remove=(extra={})=>({op:'remove_hand',player:'opponent',target:'trigger_card',...extra});
 for(const trigger of triggers)for(const kind of ['unit','hq','field','order','counter']){
  for(const [name,effect] of Object.entries({draw,trigger:hit('trigger_unit'),cost:{op:'gain_kredits',amount:{stat:'event_card_cost'}},event_damage:hit('enemy_hq',{stat:'event_damage'}),remove:remove(),copy:copy()}))add('0206/trigger/'+trigger+'/'+kind+'/'+name,body(kind,{trigger,effects:[effect]}));
  for(const [name,extra] of Object.entries({premise:isKind,limit:{limit:1,limit_scope:'turn'},occurrence:{occurrence:2},target:{target:{side:'enemy',row:'any',timing:'trigger'}}}))add('0206/trigger/'+trigger+'/'+kind+'/with/'+name,body(kind,{trigger,effects:[draw],...extra}));
 }
 for(const trigger of ['on_play','own_order_played','on_kill','on_death','own_unit_died','own_turn_start','own_counter_triggered','own_counter_returned','enemy_card_played','while_active'])for(const [name,effect] of Object.entries({remove:remove(),named:remove({card_name:'甲'}),cost:{op:'gain_kredits',amount:{stat:'event_card_cost'}},copy:copy(),cost0:copy({hand_cost:0}),cost12:copy({hand_cost:12}),cost13:copy({hand_cost:13}),negative:copy({hand_cost:-1}),both:copy({hand_cost:1,hand_cost_delta:1}),deck:copy({hand_cost:1,destination:'deck'}),move:copy({mode:'move'}),premise:draw}))add('0206/event/'+trigger+'/'+name,unitOf(trigger,[effect],name==='premise'?isKind:{}));
 for(const event of [...discards,...hands,'unit_died','order_played','unit_attacks','counter_placed','enemy_order_played'])for(const [name,filter] of Object.entries({none:undefined,side:{side:'enemy'},row:{row:'front'},direction:{direction:'up'},destroy:{cause:'destroy'},combat:{side:'own',cause:'combat'},damage:{cause:'damage'},any:{cause:'any'},other:{cause:'trigger_death'}})){
  add('0206/counter/'+event+'/'+name,counterOf(event,filter,[draw]));
  if(name==='none')for(const [key,effect,extra] of [['trigger',hit('trigger_unit')],['remove',remove()],['copy',copy()],['cancel',{op:'cancel_action'}],['cost',{op:'gain_kredits',amount:{stat:'event_card_cost'}}],['card',draw,isKind],['cause',draw,{premise:{test:'destroyed_by',cause:'combat'}}]])add('0206/counter/'+event+'/effect/'+key,counterOf(event,undefined,[effect],extra));
 }
 for(const [name,events] of Object.entries({discards,hands,mixed:['unit_entered_hand','unit_died'],died:['unit_died','order_entered_discard']}))for(const [key,effect] of Object.entries({draw,remove:remove(),trigger:hit('trigger_unit')}))for(const filter of [undefined,{side:'own'},{row:'front'},{cause:'destroy'}])add('0206/counter_list/'+name+'/'+key+'/'+JSON.stringify(filter),counterOf(events,filter,[effect]));
 for(const trigger of ['on_play','on_death','own_unit_died','enemy_unit_died','own_turn_start','on_kill'])for(const kind of ['unit','field'])for(const cause of [undefined,'destroy','combat','damage','any','trigger_death'])for(const classes of [undefined,['tank'],[]])add('0206/destroyed_by/'+trigger+'/'+kind+'/'+cause+'/'+JSON.stringify(classes),body(kind,{trigger,premise:{test:'destroyed_by',...(cause?{cause}:{}),...(classes?{unit_classes:classes}:{})},effects:[draw]}));
 const filters={min:{min_cost:{stat:'destroyed_card_cost'}},both:{kind:'unit',min_cost:{stat:'destroyed_card_cost'},max_cost:{stat:'destroyed_card_cost'}},mixed:{min_cost:2,max_cost:{stat:'destroyed_card_cost'}},name:{not_destroyed_name:true},false:{not_destroyed_name:false},event:{max_cost:{stat:'event_card_cost'}},other:{max_cost:{stat:'friendly_unit_count'}},empty:{}};
 for(const [name,filter] of Object.entries(filters))for(const [where,effect] of Object.entries({draw:{...draw,filter},discard:{op:'discard',player:'owner',amount:1,filter},deploy:{op:'transfer_card',source:'deck',destination:'support',mode:'move',selection:'random',amount:1,entry:'deploy',filter:{kind:'unit',...filter}},hand:{op:'transfer_card',source:'deck',destination:'hand',mode:'move',selection:'random',amount:1,filter},drawn:{op:'if_drawn',filter,match:'any',effects:[draw]},cost:{op:'modify_hand_cost',selection:'all',cost_delta:-1,duration:'hand',filter}})){
  add('0206/filter/'+name+'/'+where+'/after',orderOf([destroy,draw,effect]));
  add('0206/filter/'+name+'/'+where+'/before',orderOf([draw,effect,destroy]));
  add('0206/filter/'+name+'/'+where+'/event',unitOf('own_order_played',[draw,effect]));
  add('0206/filter/'+name+'/'+where+'/later',orderOf([destroy,{op:'schedule',trigger:'next_own_turn_start',effects:[draw,effect]}]));
 }
 for(const [name,filter] of Object.entries(filters)){
  add('0206/filter/'+name+'/hand_contains',orderOf([draw],{abilities:[{trigger:'on_play',premise:{test:'hand_contains',player:'owner',filter},effects:[draw]}]}));
  add('0206/filter/'+name+'/aura',unitOf('while_active',[{op:'modify_play_cost',player:'owner',cost_delta:-1,filter}]));
 }
 for(const [name,effects] of Object.entries({after:[destroy,hit('enemy_hq',{stat:'destroyed_card_cost'})],before:[hit('enemy_hq',{stat:'destroyed_card_cost'}),destroy],branch:[destroy,{op:'choose_effect',options:[{label:'甲',effects:[{op:'gain_kredits',amount:{stat:'destroyed_card_cost'}}]},{label:'乙',effects:[draw]}]}],later:[destroy,{op:'schedule',trigger:'next_own_turn_start',effects:[{op:'gain_kredits',amount:{stat:'destroyed_card_cost'}}]}],event:[{op:'gain_kredits',amount:{stat:'event_card_cost'}}]}))for(const kind of ['order','unit'])add('0206/destroyed_cost/'+kind+'/'+name,kind==='order'?orderOf(effects):unitOf('on_play',effects));
 for(const parity of [undefined,'odd'])for(const filter of [undefined,{},{kind:'counter'},{kind:'unit',cost_parity:'odd'}])for(const match of [undefined,'any','all'])for(const before of [true,false])add('0206/if_drawn/'+parity+'/'+JSON.stringify(filter)+'/'+match+'/'+before,orderOf([...(before?[draw]:[]),{op:'if_drawn',...(parity?{parity}:{}),...(filter?{filter}:{}),...(match?{match}:{}),effects:[draw]}]));
 for(const kind of ['unit','order','counter','field'])for(const trigger of ['on_play','on_reveal','own_turn_start','on_death'])for(const [name,extra] of Object.entries({plain:{},cost:{cost_delta:-1,duration:'hand'},filter:{unit_filter:{unit_classes:['tank']}}}))for(const target of ['self','chosen'])add('0206/return/'+kind+'/'+trigger+'/'+name+'/'+target,{...body(kind,{trigger,effects:[{op:'return_to_hand',target,...extra}]}),...(target==='chosen'&&kind!=='counter'?{play_target:{side:'ally',row:'any'}}:{})});
 for(const wrap of ['schedule','if_killed','choose_effect']){const back={op:'return_to_hand',target:'self'};add('0206/return/wrapped/'+wrap,orderOf([hit('all_enemy_units'),wrap==='schedule'?{op:'schedule',trigger:'next_own_turn_start',effects:[back]}:wrap==='if_killed'?{op:'if_killed',effects:[back]}:{op:'choose_effect',options:[{label:'甲',effects:[back]},{label:'乙',effects:[draw]}]}]));}
 for(const kind of ['order','unit','counter'])add('0206/token/'+kind,orderOf([{op:'create_card',token_id:'t',amount:1,player:'owner'}],{tokens:[kind==='unit'?{...token,abilities:[{trigger:'any_card_drawn',effects:[draw]}]}:{...token,kind,unit_class:null,attack:0,health:0,cost:1,play_target:null,...(kind==='counter'?{counter_trigger:'order_entered_discard',counter_filter:{side:'enemy'}}:{}),abilities:[{trigger:kind==='counter'?'on_reveal':'on_play',effects:[kind==='counter'?draw:{op:'return_to_hand',target:'self'}]}]}]}));
}
{ // 0.20.7
 const evolveWord=JSON.parse(readFileSync(new URL('registered/standard_evolve.json',docsURL),'utf8')),library=JSON.parse(readFileSync(new URL('shared_tokens.json',docsURL),'utf8')),all=[...keywords,evolveWord];
 const draw={op:'draw',player:'owner',amount:1},gain={op:'gain_hq_defense',player:'owner',amount:1},hit=target=>({op:'damage',target,amount:1});
 const orderOf=(effects,extra={})=>({...base('order'),play_target:null,abilities:[{trigger:'on_play',effects}],...extra});
 const unitToken=(id,extra={})=>({token_id:id,name:'衍生'+id,unit_class:'tank',attack:2,health:2,keywords:[],...extra});
 const cardToken=(id,kind,abilities,extra={})=>({token_id:id,name:'衍生'+id,kind,unit_class:null,attack:0,health:0,cost:1,operation_cost:0,play_target:null,keywords:[],abilities,...(kind==='counter'?{counter_trigger:'enemy_order_played'}:{}),...extra});
 const shell=(kind,abilities,extra={})=>kind==='unit'?{...base('unit'),abilities,...extra}:{...base('order'),kind,play_target:null,abilities,...(kind==='counter'?{counter_trigger:'enemy_order_played'}:{}),...(kind==='hq'?{cost:0,health:20,draw_rule:{base:1}}:{}),appearance:{emblem:kind},...extra};
 for(const trigger of ['own_card_developed','enemy_card_developed','any_card_developed'])for(const kind of ['unit','hq','field','order','counter'])for(const [name,extra] of Object.entries({plain:{},premise:{premise:{test:'event_card',filter:{kind:'counter'}}},limit:{limit:1,limit_scope:'turn'},trigger:{effects:[hit('trigger_unit')]},remove:{effects:[{op:'remove_hand',player:'owner',target:'trigger_card'}]},copy:{effects:[{op:'transfer_card',source:'event_card',destination:'hand',mode:'copy',selection:'top',amount:1}]},cost:{effects:[{op:'gain_kredits',amount:{stat:'event_card_cost'}}]}}))add('0207/developed/'+trigger+'/'+kind+'/'+name,shell(kind,[{trigger,effects:[draw],...extra}]));
 // #216
 const goalOf=(goal={},extra={})=>({...base('order'),play_target:null,abilities:[],rarity:'elite',goal:{trigger:'own_card_developed',count:6,reward:[{trigger:'own_card_developed',effects:[draw]}],...goal},...extra});
 for(const trigger of schemas.card.definitions.ability.properties.trigger.enum){
  add('0207/goal/trigger/'+trigger,goalOf({trigger}));
  add('0207/goal/reward/'+trigger,goalOf({reward:[{trigger,effects:[gain]}]}));
  add('0207/goal/premise/'+trigger,goalOf({trigger,premise:{test:'event_card',filter:{kind:'order'}}}));
  add('0207/goal/unit_premise/'+trigger,goalOf({trigger,premise:{test:'unit_matches',target:'trigger_unit',filter:{unit_classes:['tank']}}}));
 }
 for(const [name,extra] of Object.entries({plain:{},cost:{cost:2},free:{cost:0},rarity:{rarity:'special'},none:{rarity:undefined},abnormal:{rarity:'abnormality'},abilities:{abilities:[{trigger:'on_play',effects:[draw]}]},target:{play_target:{side:'enemy',row:'any'},abilities:[{trigger:'on_play',effects:[hit('chosen')]}]},lonely_target:{play_target:{side:'enemy',row:'any'}},scheduled:{abilities:[{trigger:'next_own_turn_start',effects:[draw]}]}})){const card=goalOf({},extra);if(card.rarity===undefined)delete card.rarity;add('0207/goal/card/'+name,card);}
 for(const kind of ['unit','counter','field','hq'])add('0207/goal/kind/'+kind,{...shell(kind,kind==='unit'||kind==='hq'?[]:[{trigger:kind==='counter'?'on_reveal':'on_play',effects:[draw]}]),rarity:'elite',goal:goalOf().goal});
 for(const count of [0,1,99,100,1.5,'3'])add('0207/goal/count/'+count,goalOf({count}));
 const rewards={two:[{trigger:'own_turn_start',effects:[draw]},{trigger:'while_active',effects:[{op:'modify_play_cost',cost_delta:-1,filter:{kind:'order'}}]}],five:Array(5).fill({trigger:'own_turn_start',effects:[draw]}),empty:[],chosen:[{trigger:'own_turn_start',effects:[hit('chosen')]}],target:[{trigger:'own_turn_start',target:{side:'enemy',row:'any',timing:'trigger'},effects:[hit('chosen')]}],deploy:[{trigger:'own_turn_start',target:{side:'enemy',row:'any'},effects:[hit('chosen')]}],self:[{trigger:'own_turn_start',effects:[hit('self')]}],aura:[{trigger:'while_active',effects:[{op:'modify_stats',target:'all_friendly_units',attack_delta:1,health_delta:0,duration:'battle'}]}],summon:[{trigger:'own_turn_start',effects:[{op:'summon',row:'support',token_id:'t',amount:1}]}],missing:[{trigger:'own_turn_start',effects:[{op:'summon',row:'support',token_id:'nobody',amount:1}]}],many:[{trigger:'own_turn_start',effects:Array(8).fill(draw)},{trigger:'own_turn_end',effects:Array(8).fill(draw)},{trigger:'own_card_drawn',effects:Array(8).fill(gain)},{trigger:'own_unit_died',effects:Array(8).fill(gain)}],word:[{trigger:'own_unit_entered',effects:[{op:'grant_keyword',target:'trigger_unit',keyword_id:'core.blitz',keyword_version:1,duration:'end_of_turn'}]}],unknown:[{trigger:'own_unit_entered',effects:[{op:'grant_keyword',target:'trigger_unit',keyword_id:'custom.nobody',keyword_version:1,duration:'end_of_turn'}]}],switch:[{trigger:'own_turn_start',effects:[{op:'switch_form',to:'breach'}]}],evolve:[{trigger:'own_turn_start',target:{side:'ally',row:'any',timing:'trigger'},effects:[{op:'evolve',target:'chosen',cost_delta:1}]}]};
 for(const [name,reward] of Object.entries(rewards))for(const tokens of [[],[unitToken('t',{cost:3})]])for(const abilities of [[],[{trigger:'on_play',effects:Array(6).fill(draw)}]])add('0207/goal/rewards/'+name+'/'+tokens.length+'/'+abilities.length,goalOf({reward},{tokens,abilities}));
 // #222
 for(const [name,tokens] of Object.entries({none:[],unpriced:[unitToken('t')],priced:[unitToken('t',{cost:4})],order:[cardToken('o','order',[{trigger:'on_play',effects:[draw]}])],mixed:[unitToken('t'),unitToken('u',{cost:9})]})){
  for(const cost_delta of [0,1,10,11,-1])for(const side of ['ally','enemy','any'])for(const kind of ['order','unit','field'])add('0207/evolve/'+name+'/'+cost_delta+'/'+side+'/'+kind,shell(kind,[{trigger:'on_play',effects:[{op:'evolve',target:'chosen',cost_delta}]}],{play_target:{side,row:'any'},tokens}));
  for(const n of [0,1,3,10,11])for(const play_target of [null,{side:'ally',row:'any'},{side:'ally',row:'any',include_hq:true},{side:'enemy',row:'any'}])add('0207/evolve/word/'+name+'/'+n+'/'+JSON.stringify(play_target),orderOf([],{abilities:[],keywords:[{id:'standard.evolve',version:1,params:{n}}],play_target,tokens}),all);
 }
 for(const target of ['self','chosen','trigger_unit','all_friendly_units'])for(const extra of [{},{inherit:'permanent'},{inherit:'none',keep_state:true},{inherit:'all'}])for(const trigger of ['on_play','on_reveal','own_turn_start'])for(const own of [undefined,{side:'ally',row:'any',timing:'trigger'},{side:'any',row:'any',timing:'trigger'}])add('0207/evolve/shape/'+target+'/'+trigger+'/'+JSON.stringify([extra,own]),shell(trigger==='on_reveal'?'counter':'unit',[{trigger,...(own?{target:own}:{}),effects:[{op:'evolve',target,cost_delta:2,...extra}]}],{play_target:trigger==='on_play'&&!own?{side:'ally',row:'any'}:null,tokens:[unitToken('t',{cost:4})]}));
 // #224
 for(const entry of library)for(const [name,token] of Object.entries({ref:{token_id:'s',shared:{id:entry.id,version:entry.version}},full:{token_id:'s',...entry.token,shared:{id:entry.id,version:entry.version}},plain:{token_id:'s',...entry.token},changed:{token_id:'s',...entry.token,name:'改名',shared:{id:entry.id,version:entry.version}},partial:{token_id:'s',name:entry.token.name,shared:{id:entry.id,version:entry.version}},version:{token_id:'s',shared:{id:entry.id,version:99}},unknown:{token_id:'s',shared:{id:'nobody',version:1}},nameless:{shared:{id:entry.id,version:entry.version}},bare:{token_id:'s',shared:{id:entry.id}},text:{token_id:'s',shared:'guerrilla'}}))add('0207/shared/'+entry.id+'/'+name,orderOf([{op:'create_card',player:'owner',token_id:'s',amount:1}],{tokens:[token]}));
 // #225
 for(const amount of [0,1,5,6,true,'2'])for(const kind of ['unit','order','counter','field','hq'])add('0207/queue/'+amount+'/'+kind,shell(kind,[{trigger:kind==='counter'?'on_reveal':kind==='hq'?'own_turn_start':'on_play',effects:[{op:'queue_counters',amount}]}]));
 for(const trigger of ['on_death','while_active','on_kill','own_turn_start'])add('0207/queue/trigger/'+trigger,shell('unit',[{trigger,effects:[{op:'queue_counters',amount:1}]}]));
 // #209
 const forms={unit:unitToken('b'),rampant:unitToken('b',{rampage:{action:'halve_health'}}),order:cardToken('b','order',[{trigger:'on_play',effects:[draw]}]),counter:cardToken('b','counter',[{trigger:'on_reveal',effects:[draw]}]),field:cardToken('b','field',[{trigger:'own_turn_end',effects:[draw]}])};
 for(const kind of ['unit','order','counter','field','hq'])for(const [form,token] of Object.entries(forms))for(const trigger of ['on_play','on_reveal','on_damaged','on_death','on_leave','own_turn_end','own_card_drawn','while_active','next_own_turn_start'])for(const [name,effect] of Object.entries({breach:{op:'switch_form',to:'breach'},token:{op:'switch_form',to:'breach',token_id:'b',keep_state:true,spare_prefix:'异想体'},missing:{op:'switch_form',to:'breach',token_id:'nobody'},contain:{op:'switch_form',to:'contain'}}))add('0207/switch/'+[kind,form,trigger,name].join('/'),shell(kind,[{trigger,effects:[effect]}],{rarity:'abnormality',abnormality:{breach_token:'b'},tokens:[token]}));
 for(const rarity of ['standard','elite','abnormality',undefined])for(const abnormality of [undefined,{breach_token:'b'},{breach_token:'b',return_on_leave:'contain'},{breach_token:'b',return_on_leave:'hand'},{breach_token:'nobody'},{}])for(const effects of [[draw],[{op:'switch_form',to:'breach'}],[{op:'switch_form',to:'contain'}]])for(const generated of [false,true]){const card=shell('unit',[{trigger:'on_damaged',effects}],{tokens:[forms.unit]});if(rarity)card.rarity=rarity;if(abnormality)card.abnormality=abnormality;if(generated)card.deck_building='generated_only';add('0207/abnormality/'+JSON.stringify([rarity,abnormality,effects[0].to,generated]),card);}
 for(const kind of ['unit','order','counter','field'])for(const effect of [{op:'switch_form',to:'contain'},{op:'switch_form',to:'contain',token_id:'b'},{op:'switch_form',to:'contain',spare_prefix:'甲'},{op:'switch_form',to:'contain',keep_state:true},{op:'switch_form',to:'breach'}])for(const trigger of ['on_play','on_reveal','on_damaged','own_turn_end','on_death'])for(const rarity of ['abnormality','elite'])add('0207/switch/back/'+[kind,JSON.stringify(effect),trigger,rarity].join('/'),shell('unit',[],{rarity,...(rarity==='abnormality'?{abnormality:{breach_token:'b'}}:{}),tokens:[kind==='unit'?unitToken('b',{abilities:[{trigger,effects:[effect]}]}):cardToken('b',kind,[{trigger,effects:[effect]}])]}));
 for(const wrap of [e=>[{op:'modify_player_counter',player:'owner',counter:'收容',amount:-1,initial:3,at_zero:[{effects:[e]}]}],e=>[{op:'schedule',trigger:'next_own_turn_start',effects:[e]}],e=>[{op:'choose_effect',options:[{label:'甲',effects:[e]},{label:'乙',effects:[draw]}]}],e=>[{op:'set_player_counter',player:'owner',counter:'收容',amount:3},e]])for(const kind of ['unit','order','counter','field'])add('0207/switch/wrapped/'+kind+'/'+JSON.stringify(wrap(0)),shell(kind,[{trigger:kind==='counter'?'on_reveal':'on_play',effects:wrap({op:'switch_form',to:'breach'})}],{rarity:'abnormality',abnormality:{breach_token:'b'},tokens:[forms.unit]}));
 add('0207/veteran',shell('unit',[],{rarity:'abnormality',abnormality:{breach_token:'b'},veteran:{token_id:'b'},tokens:[forms.unit]}));
}
{ // 0.20.8
 const draw={op:'draw',player:'owner',amount:1},gain={op:'gain_hq_defense',player:'owner',amount:1},hit=(target,amount=1)=>({op:'damage',target,amount}),foe={side:'enemy',row:'any'},ally={side:'ally',row:'any'},now={timing:'trigger'};
 const orderOf=(effects,extra={})=>({...base('order'),play_target:null,abilities:[{trigger:'on_play',effects}],...extra});
 const shell=(kind,abilities,extra={})=>kind==='unit'?{...base('unit'),play_target:null,abilities,...extra}:{...base('order'),kind,play_target:null,abilities,...(kind==='counter'?{counter_trigger:'enemy_unit_deployed'}:{}),...(kind==='hq'?{cost:0,health:20,draw_rule:{base:1}}:{}),appearance:{emblem:kind},...extra};
 const kinds=['unit','order','counter','field','hq'],total={stat_total:{cmp:'lte',value:8}},triggers=schemas.card.definitions.ability.properties.trigger.enum;
 // #243
 for(const trigger of ['own_unit_targeted','enemy_unit_targeted'])for(const kind of kinds)for(const [name,extra] of Object.entries({plain:{},event:{premise:{test:'event_card',filter:{kind:'order'}}},unit:{premise:{test:'unit_matches',target:'trigger_unit',filter:{unit_classes:['tank']}}},hit:{effects:[hit('trigger_unit')]},read:{effects:[hit('enemy_hq',{unit_stat:{target:'trigger_unit',stat:'attack'}})]},limit:{limit:1,limit_scope:'turn'},nth:{occurrence:2},self:{event_scope:'self'},other:{event_scope:'other'},target:{target:{...foe,...now},effects:[hit('chosen')]},late:{target:foe,effects:[hit('chosen')]},hand:{zone:'hand',effects:[{op:'modify_hand_cost',selection:'self',cost_delta:-1,duration:'hand'}]}}))add('0208/targeted/'+trigger+'/'+kind+'/'+name,shell(kind,[{trigger,effects:[draw],...extra}]));
 // #244
 for(const source of [undefined,'self','summoned','play_target'])for(const play_target of [null,foe,ally,{...ally,include_hq:true},{side:'any',row:'any'}])for(const [name,target] of Object.entries({none:undefined,foe:{...foe,...now},deploy:foe,ally:{...ally,...now},hq:{...foe,...now,include_hq:true}}))for(const kind of ['order','unit','field'])add('0208/fight/'+source+'/'+JSON.stringify(play_target)+'/'+name+'/'+kind,shell(kind,[{trigger:'on_play',...(target?{target}:{}),effects:[{op:'fight',target:'chosen',...(source?{source}:{})}]}],{play_target}));
 for(const target of ['chosen','random_enemy_unit'])for(const trigger of ['on_play','own_turn_start','on_death'])add('0208/fight/shape/'+target+'/'+trigger,orderOf([],{play_target:ally,abilities:[{trigger,target:{...foe,...now},effects:[{op:'fight',source:'play_target',target}]}]}));
 // #245
 for(const keyword_id of ['core.alpine','core.guard','core.smokescreen','core.shock'])for(const kind of ['unit','field','hq'])for(const target of ['self','all_friendly_units','adjacent_to_self'])add('0208/aura/'+keyword_id+'/'+kind+'/'+target,shell(kind,[{trigger:'while_active',effects:[{op:'grant_keyword',target,keyword_id,keyword_version:1,duration:'battle'}]}]));
 // #246 #248
 for(const source of ['any','external','self'])for(const event_scope of [undefined,'self','other'])for(const kind of kinds)add('0208/attack_change/'+source+'/'+event_scope+'/'+kind,shell(kind,[{trigger:kind==='counter'?'on_reveal':'unit_attack_changed',event_filter:{direction:'up',source},...(event_scope?{event_scope}:{}),effects:[draw]}]));
 for(const trigger of triggers)for(const effects of [[{op:'modify_hand_cost',selection:'self',cost_delta:-2,duration:'hand'}],[draw]])add('0208/hand/'+trigger+'/'+effects[0].op,shell('unit',[{trigger,zone:'hand',effects}]));
 // #249
 const cheaper=[{trigger:'while_active',effects:[{op:'modify_play_cost',cost_delta:-1,filter:{kind:'unit'}}]},{trigger:'while_active',effects:[{op:'modify_operation_cost',target:'all_friendly_units',cost_delta:-1,duration:'battle'}]}];
 const grants={cheaper,turn:[{trigger:'own_turn_start',effects:[draw]}],five:Array(5).fill({trigger:'own_turn_start',effects:[draw]}),empty:[],target:[{trigger:'own_turn_start',target:{...foe,...now},effects:[hit('chosen')]}],chosen:[{trigger:'own_turn_start',effects:[hit('chosen')]}],self:[{trigger:'own_turn_start',effects:[{op:'suppress',target:'self'}]}],nested:[{trigger:'own_turn_start',effects:[{op:'grant_hq_ability',abilities:cheaper}]}],token:[{trigger:'own_turn_start',effects:[{op:'create_card',token_id:'t',amount:1,player:'owner'}]}],heavy:Array(4).fill({trigger:'own_turn_start',effects:Array(4).fill(draw)}),silence:[{trigger:'while_active',effects:[{op:'suppress_deploy',player:'opponent'}]}]};
 const token={token_id:'t',name:'衍生',unit_class:'tank',attack:2,health:2,keywords:[]};
 for(const [name,abilities] of Object.entries(grants))for(const kind of kinds)for(const tokens of [[],[token]])add('0208/grant_hq/'+name+'/'+kind+'/'+tokens.length,shell(kind,[{trigger:kind==='counter'?'on_reveal':kind==='hq'?'own_turn_start':'on_play',effects:[{op:'grant_hq_ability',abilities}]}],{tokens}));
 for(const trigger of triggers)add('0208/grant_hq/trigger/'+trigger,orderOf([{op:'grant_hq_ability',abilities:[{trigger,effects:[gain]}]}]));
 add('0208/grant_hq/budget',orderOf([{op:'grant_hq_ability',abilities:grants.heavy},{op:'grant_hq_ability',abilities:grants.heavy}]));
 add('0208/grant_hq/later',orderOf([],{abilities:[{trigger:'next_own_turn_start',effects:[{op:'grant_hq_ability',abilities:cheaper}]}]}));
 // #250 #256
 for(const effect of [{op:'suppress_deploy'},{op:'cap_unit_damage',max:'source_base_attack'},{op:'cap_unit_damage'}])for(const player of ['owner','opponent','both','any'])for(const kind of kinds)for(const trigger of ['while_active','on_play','on_reveal','own_turn_start'])add('0208/standing/'+JSON.stringify(effect)+'/'+player+'/'+kind+'/'+trigger,shell(kind,[{trigger,effects:[{...effect,player}]}]));
 for(const premise of [{test:'unit_state',target:'self',state:'in_front'},{test:'compare',left:{stat:'friendly_unit_count'},cmp:'gte',right:2},{test:'compare',left:{stat:'hand_count'},cmp:'gte',right:2}])add('0208/standing/premise/'+premise.test+'/'+JSON.stringify(premise.left??''),shell('unit',[{trigger:'while_active',premise,effects:[{op:'suppress_deploy',player:'both'}]}]));
 // #252
 for(const target of ['self','chosen','trigger_unit','attack_target'])for(const extra of [{},{side:'ally'},{side:'enemy',unique:true},{side:'any',rank:'lowest'},{stat:'health'},{stat:'cost'},{unique:1}])for(const [where,make] of Object.entries({order:p=>orderOf([hit('chosen')],{play_target:foe,abilities:[{trigger:'on_play',premise:p,effects:[hit('chosen')]}]}),unit:p=>shell('unit',[{trigger:'after_attack',premise:p,effects:[draw]}]),aura:p=>shell('unit',[{trigger:'while_active',premise:p,effects:[{op:'modify_stats',target:'self',attack_delta:1,health_delta:0,duration:'battle'}]}]),not:p=>shell('unit',[{trigger:'on_kill',premise:{test:'not',item:p},effects:[draw]}]),cost:p=>({...base('unit'),cost_override:{premise:p,value:1}})}))add('0208/rank/'+target+'/'+JSON.stringify(extra)+'/'+where,make({test:'unit_rank',target,stat:'attack',rank:'highest',...extra}));
 for(const side of ['ally','enemy','any','both'])for(const stat of ['attack','health'])add('0208/max_stat/'+side+'/'+stat,orderOf([],{play_target:foe,abilities:[{trigger:'on_play',premise:{test:'compare',left:{unit_stat:{target:'chosen',stat}},cmp:'eq',right:{max_unit_stat:{side,stat}}},effects:[{op:'destroy',target:'chosen'}]}]}));
 for(const attack_rank of ['highest','lowest'])for(const target of ['chosen','all_units','all_enemy_units'])add('0208/attack_rank/'+attack_rank+'/'+target,orderOf([{op:'destroy',target,unit_filter:{attack_rank}}],{play_target:target==='chosen'?foe:null}));
 // #253
 const read={unit_stat:{target:'self',stat:'attack'}},front={test:'unit_state',target:'self',state:'in_front'};
 for(const trigger of ['after_move','after_attack','on_death','own_turn_start','on_play','while_active'])for(const premise of [undefined,front,{test:'unit_rank',target:'self',stat:'attack',rank:'highest'},{test:'unit_state',target:'chosen',state:'damaged'},{test:'event_card',filter:{kind:'unit'}}])for(const [name,effect] of Object.entries({damage:hit('enemy_hq',read),heal:{op:'heal',target:'own_hq',amount:read},draw:{op:'draw',player:'owner',amount:read},defense:{op:'gain_hq_defense',player:'owner',amount:{unit_stat:{target:'chosen',stat:'attack'}}},fixed:draw})){
  const ability={trigger,...(premise?{premise}:{}),effects:[effect]};
  add('0208/granted/'+trigger+'/'+JSON.stringify(premise)+'/'+name,orderOf([{op:'grant_ability',target:'chosen',duration:'match',ability}],{play_target:ally}));
  add('0208/granted_cards/'+trigger+'/'+JSON.stringify(premise)+'/'+name,orderOf([{op:'modify_cards',player:'owner',zones:['hand'],filter:{kind:'unit'},duration:'match',grant_abilities:[ability]}]));
 }
 // #254
 for(const value of [0,8,200,201,-1,1.5])for(const cmp of ['lte','eq','gt','is'])add('0208/total/value/'+value+'/'+cmp,orderOf([hit('chosen')],{play_target:{...foe,stat_total:{cmp,value}}}));
 for(const [name,card] of Object.entries({area:orderOf([{op:'destroy',target:'all_units',unit_filter:total}]),chosen:orderOf([{op:'destroy',target:'chosen',unit_filter:total}],{play_target:foe}),pick:orderOf([{op:'select_units',side:'enemy',min:1,max:2,unit_filter:total},hit('selected_units')]),count:orderOf([hit('enemy_hq',{count_units:{side:'enemy',row:'any',...total}})]),premise:orderOf([draw],{abilities:[{trigger:'on_play',premise:{test:'compare',left:{count_units:{side:'enemy',row:'any',...total}},cmp:'gte',right:1},effects:[draw]}]}),matches:orderOf([hit('chosen')],{play_target:foe,abilities:[{trigger:'on_play',premise:{test:'unit_matches',target:'chosen',filter:total},effects:[hit('chosen')]}]}),aura:shell('unit',[{trigger:'while_active',effects:[{op:'modify_stats',target:'all_friendly_units',attack_delta:1,health_delta:0,duration:'battle',unit_filter:total}]}]),aura_premise:shell('unit',[{trigger:'while_active',premise:{test:'compare',left:{count_units:{side:'enemy',row:'any',...total}},cmp:'gte',right:1},effects:[{op:'modify_stats',target:'self',attack_delta:1,health_delta:0,duration:'battle'}]}]),trigger:shell('unit',[{trigger:'own_unit_entered',target:{...foe,...now,...total},effects:[hit('chosen')]}])}))add('0208/total/'+name,card);
 // #255
 const destroy={op:'destroy',target:'all_units',unit_filter:total};
 for(const times of [1,2,16,17,{stat:'destroyed_count'},{stat:'event_damage'}])for(const before of [[],[destroy],[hit('all_units')]])for(const selector of [foe,{...foe,include_hq:true},{...foe,...now},{side:'any',row:'front',...total},null])for(const [name,effects] of Object.entries({hit:[hit('chosen',3)],two:[hit('chosen'),{op:'retreat',target:'chosen'}],free:[draw],empty:[],killed:[hit('chosen'),{op:'if_killed',effects:[draw]}],destroy:[{op:'destroy',target:'chosen'}],fight:[{op:'fight',source:'summoned',target:'chosen'}]}))add('0208/repeat/'+JSON.stringify(times)+'/'+before.length+(before[0]?.op??'')+'/'+JSON.stringify(selector)+'/'+name,orderOf([...before,{op:'repeat_target',times,selector,effects}]));
 for(const kind of kinds)for(const trigger of ['on_play','on_reveal','own_turn_start','on_death','while_active'])add('0208/repeat/where/'+kind+'/'+trigger,shell(kind,[{trigger,effects:[{op:'repeat_target',times:2,selector:foe,effects:[hit('chosen')]}]}]));
 add('0208/repeat/ability_repeat',orderOf([],{abilities:[{trigger:'on_play',repeat:2,effects:[{op:'repeat_target',times:2,selector:foe,effects:[hit('chosen')]}]}]}));
 add('0208/repeat/after_target',orderOf([hit('chosen'),{op:'repeat_target',times:2,selector:foe,effects:[hit('chosen')]}],{play_target:foe}));
 add('0208/repeat/lonely_target',orderOf([{op:'repeat_target',times:2,selector:foe,effects:[hit('chosen')]}],{play_target:foe}));
 // #258 - #261
 for(const size of [1,12,13,24,25]){const tokens=Array.from({length:size},(_,i)=>({...token,token_id:'t'+i,name:'衍生'+i}));add('0208/tokens/'+size,orderOf([{op:'develop',source:'tokens',token_ids:tokens.map(t=>t.token_id)}],{tokens}));}
}
// PARITY_SHARD=2/4 runs the second of four parts, so several can run side by side.
const [shard,shards]=(process.env.PARITY_SHARD||'1/1').split('/').map(Number);
// PARITY_FILTER=0205/ keeps the cases whose name starts with it.
const picked=corpus.filter(c=>c.name.startsWith(process.env.PARITY_FILTER||"")).filter((_,i)=>i%shards===shard-1);
const dir = await mkdtemp(join(tmpdir(), 'frontline-mechanics-parity-'));
try {
  const path = join(dir,'corpus.json'); await writeFile(path,JSON.stringify(picked));
  const child = spawn(process.env.GODOT_BIN,['--headless','--path',root,'--script','tests/test_engine.gd'],{windowsHide:true,env:{...process.env,FRONTLINE_PARITY_INPUT:path},stdio:['ignore','pipe','pipe']});
  let output = ''; child.stdout.on('data',data => output += data); child.stderr.on('data',data => output += data);
  const timer = setTimeout(() => child.kill(),Number(process.env.PARITY_TIMEOUT_MS || 60000)); timer.unref();
  const code = await new Promise((resolve,reject) => { child.on('error',reject); child.on('exit',resolve); }); clearTimeout(timer);
  assert.equal(code,0,output); assert.match(output,new RegExp(`PARITY: ${picked.length} checks, 0 failures`)); assert.doesNotMatch(output,/SCRIPT ERROR/);
  console.log(output.trim());
} finally { await rm(dir,{recursive:true,force:true}); }
