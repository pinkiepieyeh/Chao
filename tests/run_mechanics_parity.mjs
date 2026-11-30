import assert from 'node:assert/strict';
import {mkdtemp, readFile, writeFile, rm} from 'node:fs/promises';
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
}
const dir = await mkdtemp(join(tmpdir(), 'frontline-mechanics-parity-'));
try {
  const path = join(dir,'corpus.json'); await writeFile(path,JSON.stringify(corpus));
  const child = spawn(process.env.GODOT_BIN,['--headless','--path',root,'--script','tests/test_engine.gd'],{windowsHide:true,env:{...process.env,FRONTLINE_PARITY_INPUT:path},stdio:['ignore','pipe','pipe']});
  let output = ''; child.stdout.on('data',data => output += data); child.stderr.on('data',data => output += data);
  const timer = setTimeout(() => child.kill(),Number(process.env.PARITY_TIMEOUT_MS || 60000)); timer.unref();
  const code = await new Promise((resolve,reject) => { child.on('error',reject); child.on('exit',resolve); }); clearTimeout(timer);
  assert.equal(code,0,output); assert.match(output,new RegExp(`PARITY: ${corpus.length} checks, 0 failures`)); assert.doesNotMatch(output,/SCRIPT ERROR/);
  console.log(output.trim());
} finally { await rm(dir,{recursive:true,force:true}); }
