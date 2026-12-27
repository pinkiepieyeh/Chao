window.__ModuleLoader__.load({
  id: 'dsh-plugin-chao-card-studio',
  factory(require) {
    const React = require('react')
    const h = React.createElement

    const PANEL_ID = 'chao-card-studio'
    const API = '/chao-card-studio/api'

    /** 生成能力请求：模型偶尔不按 JSON 返回，后端会标 retryable，这里自动再试一次。 */
    async function requestAbilities(payload) {
      let last = {ok: false, error: '生成失败'}
      for (let attempt = 0; attempt < 3; attempt += 1) {
        try {
          const response = await fetch(API + '/abilities', {
            method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify(payload),
          })
          last = await response.json()
        } catch (error) {
          last = {ok: false, error: error.message}
        }
        if (last === null || typeof last !== 'object' || last.ok !== false || last.retryable !== true) return last
      }
      return last
    }

    const TEXT = {
      zh: {
        title: '做卡工坊',
        subtitle: '填表 → 写能力 → 校验 → 提交 PR',
        name: '卡牌名称', author: '署名',
        kind: '卡牌类型', unitClass: '兵种',
        cost: '部署费用', operationCost: '行动费用',
        attack: '攻击力', health: '防御力',
        rarity: '稀有度', faction: '阵营', sin: '罪孽',
        counterTriggers: '触发时机（可多选）',
        counterMultiHint: '0.20 起一张反制可以选多个触发时机（1–8 个）；「单位/指令/反制/场地」类不分敌我，用下面的触发方筛选。',
        counterGroupUnit: '单位相关', counterGroupOrder: '指令相关', counterGroupCounter: '反制相关', counterGroupField: '场地相关',
        counterPick: '选择触发时机', counterGroupOther: '其他（敌方专用）',
        counterCategory: '类别', counterEvent: '具体效果',
        counterAddTrigger: '＋ 添加触发方式',
        counterShorts: {
          unit_deployed: '部署时', unit_entered_hand: '加入手卡时', unit_moved: '移动', unit_attacks: '攻击时', unit_attacked: '被攻击时',
          unit_attack_changed: '攻击力变化', unit_died: '死亡', unit_ability_triggered: '效果发动', unit_liberated: '解放', unit_retreated: '撤退',
          order_played: '使用时', order_entered_hand: '加入手卡',
          counter_placed: '放置时', counter_entered_hand: '加入手卡',
          field_played: '放置时', field_entered_hand: '加入手卡', field_ability_triggered: '场地效果发动时',
        },
        counterMaps: label => `提交为「${label}」`,
        counterUnsupported: '请至少选择一个触发时机。',
        counterFilterHint: '触发方和阵线会写进卡牌的 counter_filter；攻击力变化还能筛变化方向。',
        counterFilterSide: '触发方', counterFilterRow: '所在阵线', counterFilterDirection: '变化方向',
        flavor: '风味文本', displayText: '卡面文本（可选）',
        keywords: '词条', builtin: '内置', custom: '自定义', keywordStack: '层数',
        abilities: '能力描述',
        abilitiesHint: '用中文写清什么时候、对谁、做什么，比如“部署时对所选敌方单位造成2点伤害”。我来编译成规则。',
        gen: '生成能力', generating: '生成中…', generated: '已生成规则，校验时会提交它', generatedShort: '已生成',
        clearAbilities: '清空能力',
        validate: '校验', submit: '校验并提交 PR', reset: '重置',
        idle: '填好字段后点“校验”。', pending: '待校验', working: '处理中…',
        valid: '校验通过', invalid: '校验未通过',
        submitted: '已创建 PR', failed: '提交失败',
        rules: '规则文本', errors: '问题', hash: '指纹',
        open: '打开 PR', needName: '请填写卡牌名称。', needAuthor: '请填写署名（1–64 字）。',
        needAbility: '先写下能力描述。',
        keywordHint: '选中即引用已登记版本，参数保持默认。',
        liberationTitle: '待解放：触发与解放后', liberationHint: '「待解放」是可配置词条：选触发方式（条件满足时 / 己方反制结算后 / 任意一方反制结算后），再选解放后变成哪张衍生卡（衍生卡自己定义解放后的数值与能力）。',
        liberationMode: '触发方式', liberationModeCondition: '条件满足时',
        liberationModeOwnCounter: '己方反制结算后', liberationModeAnyCounter: '任意一方反制结算后',
        liberationPremise: '触发前提（JSON）', liberationForm: '解放后变成', liberationNone: '（未选择衍生卡）',
        liberationNeedDerived: '先在「衍生卡」区打开开关并添加解放后的形态，这里才能选。',
        valueLabel: '估值（文档价）', valueClose: '与基准线接近。', valueNoKeywords: '无计价词条。',
        valueOver: n => `超出约 ${n} 费，建议降价或减身材。`, valueUnder: n => `低于基准约 ${n} 费。`,
        valueHint: '文档价是上限参考；拟合价（卡池现状）更宽松。',
        none: '（不选）', loading: '正在读取阵营与词条…',
        sectionBasic: '基本信息', sectionStats: '数值', sectionText: '文本', sectionKeywords: '词条', sectionAbilities: '能力',
        generatedDetails: '查看生成的规则 JSON',
        clarifyTitle: '模型想问清楚', clarifyHint: '生成能力时，描述含糊或现有机制做不到，模型会先向你追问，回答后继续生成。',
        qaTitle: '机制问答', qaHint: '点「生成能力」后，模型对效果有疑问会在这里提问；回答后继续生成，结果会写回左侧表单。',
        qaGenerating: '正在生成…', qaGenerated: '生成完成。', qaEmpty: '暂时没有问题。',
        qaIdlePlaceholder: '点「生成能力」后，模型有问题会在这里问你…',
        qaSend: '发送', qaClear: '清空对话', qaAsk: '模型在等你回答',
        qaChatPlaceholder: '问机制、判断能不能实现，或描述效果…',
        qaApplied: '已生成并写回左侧表单。',
        clarifyPlaceholder: '写清楚你希望的效果，或希望怎么折中…', clarifySend: '回答并继续', clarifyCancel: '先不回答',
        clarifyRounds: count => `已经追问并回答 ${count} 轮`,
        derived: '衍生卡', derivedOn: count => `已开启（${count} 张）`, derivedOff: '关闭',
        derivedOpen: '编辑衍生卡', derivedBack: '返回主卡', derivedTitle: '衍生卡',
        derivedHint: '先在主卡里定义子卡：能搜到现成卡就直接用，没搜到再手动填。子卡需要在主卡能力里用 create_card / summon 引用，否则不会被生成。',
        derivedAdd: '添加衍生卡', derivedRemove: '删除',
        derivedSearchPlaceholder: '输入卡名搜索现有卡…', derivedSearch: '搜索', derivedSearching: '搜索中…',
        derivedUse: '用这张卡', derivedSearchEmpty: '没有匹配的卡。', derivedSearchHint: '搜索卡库里的现有卡，命中就直接作为衍生卡，不用再写。',
        derivedCopied: name => `复制自《${name}》`, derivedNoDeck: '不可加入卡组',
        derivedLinks: '关联衍生卡（可互相引用）', derivedLinksHint: '点「获得」把另一张衍生卡加入手牌，点「变成」让这张卡变成它；生成能力时也会把同卡组所有 token_id 一起告诉模型。',
        derivedObtain: '获得此卡', derivedBecome: '变成此卡',
        derivedNoDeckHint: '打开后这张衍生卡不能加入卡组（默认打开）。',
        derivedName: '名称', derivedKind: '类型', derivedCost: '费用', derivedOperation: '行动费用',
        derivedAttack: '攻击力', derivedDefense: '防御力', derivedKeywords: '词条',
        derivedUnreferenced: '这张衍生卡还没有在主卡能力里被引用，校验会提示。',
        derivedEmpty: '还没有衍生卡，点下面的按钮添加。',
        counterTriggerShort: '触发方式',
        cardPreview: '卡面文本', selectedCount: count => `已选 ${count} 个词条`,
        updateCheck: '检查更新', updateChecking: '检查中…', updateCurrent: '已是最新',
        updateTo: version => `更新到 ${version}`, updateMany: count => `更新 ${count} 项`,
        updateManual: version => `有新版 ${version}`, updateApplying: '更新中…', updateDone: '已更新',
        updateFailed: '更新失败', updateDevHint: '本机目录链接安装，更新请覆盖目录或 git pull',
        updateExternal: '外部安装，只能手动更新', updateReady: '可更新', updateNoAsset: '这个版本没有安装包',
        updateDoneReload: '更新完成，面板会重新加载',
        catalogRefresh: '卡库更新', catalogRefreshing: '卡库更新中…',
        catalogRefreshHint: '立刻从 GitHub 拉最新卡库并刷新本机缓存（大约几十秒）。',
        autoPublish: '提交后自动合并并发布（新卡和改卡都适用）', autoPublishHint: '创建 PR → 等 GitHub 校验通过 → 自动合并 → 写进卡库推给所有玩家；制作新卡和修改老卡都适用（需要仓库写权限）。',
        published: '已合并并发布给所有玩家', publishedDirect: '已直接入库，玩家下次启动即可看到', publishVersion: version => `卡库 v${version}`,
        publishFailed: '已创建 PR，但自动发布没完成',
        modeNew: '制作新卡', modeEdit: '修改老卡',
        packTitle: '卡包', packHint: '校验通过的卡先收进卡包，最多 20 张，最后一起提交一个卡包 PR。',
        packName: '卡包名称', packDescription: '卡包简介（可选）',
        packEmpty: '卡包里还没有卡：先校验通过，再点「加入卡包」。',
        packAdd: '加入卡包', packAdding: '加入中…', packRemove: '移出', packCount: count => `${count} / 20`,
        packEdit: '修改', packEditing: name => `正在修改卡包里的《${name}》，改完点「保存到卡包」。`,
        packSaveEdit: '保存到卡包', packCancelEdit: '取消修改', packUpdated: name => `已更新卡包里的《${name}》`,
        packSubmit: '提交卡包 PR', packSubmitting: '提交中…', packFull: '卡包已经满了（20 张）。',
        packCleared: '已提交，卡包已清空',
        packNeedName: '先给卡包起个名字。', packNeedAuthor: '先填写署名。',
        packAdded: name => `已加入卡包：${name}`,
        packPr: count => `已提交 ${count} 张卡的卡包 PR`,
        editSearch: '搜索要修改的卡', editSearchPlaceholder: '输入卡名，例如：巨灵超组合',
        editSearching: '搜索中…', editLoad: '载入', editLoaded: (name, revision) => `正在修改《${name}》v${revision}`,
        editClear: '取消修改', editChoice: '匹配到多张卡，选一张：', editNotFound: '没有找到这张卡。',
      },
      en: {
        title: 'Card studio',
        subtitle: 'Fill → describe abilities → validate → open PR',
        name: 'Card name', author: 'Author',
        kind: 'Card kind', unitClass: 'Unit class',
        cost: 'Deploy cost', operationCost: 'Action cost',
        attack: 'Attack', health: 'Defense',
        rarity: 'Rarity', faction: 'Faction', sin: 'Sin',
        counterTriggers: 'Triggers (multi-select)',
        counterMultiHint: 'Pick 1–8 triggers; side-free events use the trigger-side filter below.',
        counterGroupUnit: 'Unit', counterGroupOrder: 'Order', counterGroupCounter: 'Counter', counterGroupField: 'Field',
        counterPick: 'Pick a trigger', counterGroupOther: 'Other (enemy only)',
        counterCategory: 'Category', counterEvent: 'Event',
        counterAddTrigger: '+ Add trigger',
        counterShorts: {
          unit_deployed: 'deployed', unit_entered_hand: 'added to hand', unit_moved: 'moved', unit_attacks: 'attacks', unit_attacked: 'attacked',
          unit_attack_changed: 'attack changed', unit_died: 'died', unit_ability_triggered: 'ability resolved', unit_liberated: 'liberated', unit_retreated: 'retreated',
          order_played: 'played', order_entered_hand: 'added to hand',
          counter_placed: 'placed', counter_entered_hand: 'added to hand',
          field_played: 'placed', field_entered_hand: 'added to hand', field_ability_triggered: 'field ability resolved',
        },
        counterHint: 'Compose when the counter resolves.',
        counterMaps: label => `Submits as "${label}"`,
        counterUnsupported: 'No trigger value matches this combination. Game 0.7.0 supports: enemy unit deployed / enemy order played / enemy unit attacked / enemy HQ attacked / enemy unit acted / enemy unit moved to front / enemy unit ability triggered / unit attack changed.',
        counterFilterHint: 'Row / class / unit action go into the generation description; for "unit attack changed" the side, row and direction are written as counter_filter.',
        counterFilterSide: 'Changed unit side', counterFilterRow: 'Changed unit row', counterFilterDirection: 'Change direction',
        flavor: 'Flavor text', displayText: 'Card-face text (optional)',
        keywords: 'Keywords', builtin: 'Built-in', custom: 'Custom', keywordStack: 'Stacks',
        abilities: 'Ability description',
        abilitiesHint: 'Describe when, whom and what in plain words; the rules are compiled for you.',
        gen: 'Generate abilities', generating: 'Generating…', generated: 'Rules generated; they are submitted with validation', generatedShort: 'Generated',
        clearAbilities: 'Clear abilities',
        validate: 'Validate', submit: 'Validate and submit PR', reset: 'Reset',
        idle: 'Fill the fields, then validate.', pending: 'Not validated', working: 'Working…',
        valid: 'Validation passed', invalid: 'Validation failed',
        submitted: 'Pull request created', failed: 'Submit failed',
        rules: 'Rules text', errors: 'Problems', hash: 'Fingerprint',
        open: 'Open PR', needName: 'Card name is required.', needAuthor: 'Author must be 1–64 characters.',
        needAbility: 'Describe the ability first.',
        keywordHint: 'Registered versions are attached automatically.',
        liberationTitle: 'Liberation: trigger and form', liberationHint: 'The 待解放 keyword is configurable: pick the trigger (condition met / after your counter resolves / after any counter resolves) and the derived card it becomes.',
        liberationMode: 'Trigger', liberationModeCondition: 'When a condition is met',
        liberationModeOwnCounter: 'After your counter resolves', liberationModeAnyCounter: 'After any counter resolves',
        liberationPremise: 'Trigger premise (JSON)', liberationForm: 'Liberates into', liberationNone: '(no derived card chosen)',
        liberationNeedDerived: 'Turn on the derived-cards section and add the liberated form first.',
        valueLabel: 'Value (doc pricing)', valueClose: 'Close to the baseline.', valueNoKeywords: 'No priced keywords.',
        valueOver: n => `About ${n} cost over budget; lower the cost or stats.`, valueUnder: n => `About ${n} cost below the baseline.`,
        valueHint: 'Doc pricing is the upper bound; the fitted pool average is looser.',
        none: '(none)', loading: 'Loading factions and keywords…',
        sectionBasic: 'Basics', sectionStats: 'Stats', sectionText: 'Text', sectionKeywords: 'Keywords', sectionAbilities: 'Abilities',
        generatedDetails: 'Show generated rules JSON',
        clarifyTitle: 'Needs your input', clarifyHint: 'When the description is ambiguous or the engine cannot express it, the model asks you first.',
        qaTitle: 'Mechanics Q&A', qaHint: 'When you generate abilities, the model asks follow-up questions here; answers continue generation and write back to the form.',
        qaGenerating: 'Generating…', qaGenerated: 'Generation finished.', qaEmpty: 'No questions right now.',
        qaIdlePlaceholder: 'After you generate, the model asks here…',
        qaSend: 'Send', qaClear: 'Clear chat', qaAsk: 'Waiting for your answer',
        qaChatPlaceholder: 'Ask about mechanics, feasibility, or describe an effect…',
        qaApplied: 'Generated and written back to the form.',
        clarifyPlaceholder: 'Describe what you want, or how to approximate…', clarifySend: 'Answer and continue', clarifyCancel: 'Skip',
        clarifyRounds: count => `${count} round(s) answered`,
        derived: 'Derived cards', derivedOn: count => `On (${count})`, derivedOff: 'Off',
        derivedOpen: 'Edit derived cards', derivedBack: 'Back to card', derivedTitle: 'Derived cards',
        derivedHint: 'Define sub-cards inside the parent: search an existing card and use it, or fill it in by hand. Reference it with create_card / summon in the parent abilities, or it is never generated.',
        derivedAdd: 'Add derived card', derivedRemove: 'Remove',
        derivedSearchPlaceholder: 'Search existing cards by name…', derivedSearch: 'Search', derivedSearching: 'Searching…',
        derivedUse: 'Use this card', derivedSearchEmpty: 'No match.', derivedSearchHint: 'Search the card library; a match becomes the derived card as-is.',
        derivedCopied: name => `Copied from "${name}"`, derivedNoDeck: 'Cannot join a deck',
        derivedLinks: 'Related derived cards (can reference each other)', derivedLinksHint: 'Use Obtain to add another derived card to your hand, or Become to transform this card into it; the generation context includes every token_id of the card.',
        derivedObtain: 'Obtain', derivedBecome: 'Become',
        derivedNoDeckHint: 'When on, this derived card cannot be added to a deck (default on).',
        derivedName: 'Name', derivedKind: 'Kind', derivedCost: 'Cost', derivedOperation: 'Action cost',
        derivedAttack: 'Attack', derivedDefense: 'Defense', derivedKeywords: 'Keywords',
        derivedUnreferenced: 'This derived card is not referenced by the parent abilities yet; validation will complain.',
        derivedEmpty: 'No derived cards yet.',
        counterTriggerShort: 'Trigger',
        cardPreview: 'Card-face text', selectedCount: count => `${count} keyword(s) selected`,
        updateCheck: 'Check updates', updateChecking: 'Checking…', updateCurrent: 'Up to date',
        updateTo: version => `Update to ${version}`, updateMany: count => `Update ${count} items`,
        updateManual: version => `New ${version}`, updateApplying: 'Updating…', updateDone: 'Updated',
        updateFailed: 'Update failed', updateDevHint: 'Linked dev install; overwrite the folder or git pull',
        updateExternal: 'External install; update manually', updateReady: 'Update available', updateNoAsset: 'No package in this release',
        updateDoneReload: 'Updated; the panel reloads itself',
        catalogRefresh: 'Sync catalog', catalogRefreshing: 'Syncing…',
        catalogRefreshHint: 'Fetch the latest catalog from GitHub now and refresh the local cache (takes a few seconds)',
        autoPublish: 'Auto-merge and publish after submit (new and edits)', autoPublishHint: 'Open a PR, wait for CI, merge it, then write the card into the catalog and push to all players; applies to new cards and edits (needs repository write access).',
        published: 'Merged and published to all players', publishedDirect: 'Published directly; players see it on the next launch', publishVersion: version => `catalog v${version}`,
        publishFailed: 'PR created, but auto-publish did not finish',
        modeNew: 'New card', modeEdit: 'Edit existing',
        packTitle: 'Card pack', packHint: 'Validated cards go into a pack (up to 20) and are submitted as one pack PR.',
        packName: 'Pack name', packDescription: 'Pack description (optional)',
        packEmpty: 'The pack is empty: validate a card, then add it.',
        packAdd: 'Add to pack', packAdding: 'Adding…', packRemove: 'Remove', packCount: count => `${count} / 20`,
        packEdit: 'Edit', packEditing: name => `Editing "${name}" in the pack; click "Save to pack" when done.`,
        packSaveEdit: 'Save to pack', packCancelEdit: 'Cancel edit', packUpdated: name => `Updated "${name}" in the pack`,
        packSubmit: 'Submit pack PR', packSubmitting: 'Submitting…', packFull: 'The pack is full (20 cards).',
        packCleared: 'Submitted; the pack has been cleared',
        packNeedName: 'Name the pack first.', packNeedAuthor: 'Fill in the author first.',
        packAdded: name => `Added to pack: ${name}`,
        packPr: count => `Submitted a pack PR with ${count} card(s)`,
        editSearch: 'Find a card to edit', editSearchPlaceholder: 'Card name, e.g. 巨灵超组合',
        editSearching: 'Searching…', editLoad: 'Load', editLoaded: (name, revision) => `Editing "${name}" v${revision}`,
        editClear: 'Cancel edit', editChoice: 'Several cards match; pick one:', editNotFound: 'No such card.',
      },
    }

    const KINDS = [
      ['unit', '单位'], ['order', '指令'], ['counter', '反制'], ['field', '场地'], ['hq', '总部'],
    ]
    const RARITIES = [['standard', '普通'], ['limited', '受限'], ['special', '特殊'], ['elite', '精英'], ['abnormality', '异想体']]
    const CLASSES = [['infantry', '步兵'], ['tank', '坦克'], ['artillery', '炮兵'], ['fighter', '战斗机'], ['bomber', '轰炸机']]

    // 卡牌估值：数据来自《巢战词条计价函数手册》和《巢战价值模型（拟合版）》。
    // 文档价按兵种和费用档给基准线与词条单价，作为新卡的「上限」参考。
    const VALUE_KEYWORD_PRICE = {
      infantry: {'1-3': [1.0, 0.67], '4-6': [0.6, 0.5], '7+': [0.5, 0.5]},
      tank: {'1-3': [0.33, 0.25], '4-6': [0.38, 0.3], '7+': [0.33, 0.29]},
      fighter: {'1-3': [1.0, 0.67], '4-6': [0.63, 0.5], '7+': [0.43, 0.43]},
      bomber: {'1-3': [1.0, 0.5], '4-6': [0.5, 0.4], '7+': [0.29, 0.25]},
    }
    const VALUE_KEYWORD_BASE = {
      infantry: {'1-3': 2, '4-6': 3, '7+': 4},
      tank: {'1-3': 1, '4-6': 1.5, '7+': 2},
      fighter: {'1-3': 2, '4-6': 2.5, '7+': 3},
      bomber: {'1-3': 2, '4-6': 2, '7+': 2},
    }
    const VALUE_BASELINE = {
      infantry: [5, 7, 9, 11, 13, 15, 17, 19],
      tank: [5, 6, 7, 8, 9, 10, 11, 12],
      fighter: [4, 5, 7, 8, 9, 10, 12, 13],
      bomber: [4, 6, 6, 8, 9, 11, 14, 16],
    }
    const VALUE_KEYWORD_KINDS = {
      'core.blitz': 'attack', 'core.ambush': 'attack', 'core.shock': 'attack',
      'core.salvage': 'salvage',
      'core.guard': 'defense', 'standard.heavy_armor': 'heavy',
      'core.smokescreen': 'fixed', 'core.immune': 'fixed', 'core.mobilize': 'fixed',
      'core.alpine': 'fixed', 'core.fury': 'fixed', 'core.poisonous': 'fixed',
      'core.untargetable': 'fixed', 'core.order_untargetable': 'fixed',
    }

    /** 估算一张单位卡按文档价的「攻+防」基准、词条价与超出点数。 */
    function estimateCard(form, keywordNameById) {
      if (form.kind !== 'unit') return null
      const cost = Math.round(num(form.cost))
      if (!Number.isFinite(cost) || cost < 1 || cost > 8) return null
      const isArtillery = form.unitClass === 'artillery'
      const cls = isArtillery ? 'tank' : form.unitClass
      if (VALUE_BASELINE[cls] === undefined) return null
      const scale = isArtillery ? 0.9 : 1
      const tier = cost <= 3 ? '1-3' : cost <= 6 ? '4-6' : '7+'
      const attack = num(form.attack)
      const health = num(form.health)
      const [attackPrice, defensePrice] = VALUE_KEYWORD_PRICE[cls][tier]
      const keywordBase = VALUE_KEYWORD_BASE[cls][tier] * scale
      let keywordTotal = 0
      const parts = []
      for (const id of form.keywords) {
        const kind = VALUE_KEYWORD_KINDS[id]
        let price = 0
        if (kind === 'attack') price = attackPrice * attack
        else if (kind === 'salvage') price = 0.4 * attackPrice * attack
        else if (kind === 'defense') price = defensePrice * health
        else if (kind === 'heavy') {
          const stacks = Number(form.keywordParams?.[id]?.x ?? 1)
          price = defensePrice * health * (Number.isFinite(stacks) ? stacks : 1)
        } else if (kind === 'fixed') price = keywordBase
        else continue
        price *= scale
        if (price > 0) {
          keywordTotal += price
          parts.push(`${keywordNameById?.[id] ?? id} +${price.toFixed(1)}`)
        }
      }
      let abilityGroups = 0
      let hasPremise = false
      try {
        const parsed = JSON.parse(form.abilities === '' ? '[]' : form.abilities)
        if (Array.isArray(parsed)) {
          abilityGroups = parsed.length
          hasPremise = parsed.some(group => group !== null && typeof group === 'object' && group.premise !== undefined)
        }
      } catch {
        abilityGroups = 0
      }
      let targetRestricted = false
      try {
        const target = JSON.parse(form.playTarget === '' ? 'null' : form.playTarget)
        targetRestricted = target !== null && typeof target === 'object'
      } catch {
        targetRestricted = false
      }
      // 词条和能力都是「价值」：攻+防 + 词条价 + 能力价，再和基准线比。
      // 拟合表里能力每条约占 0.35 点身材、目标受限再占 0.90 点，所以前者加回价值、后者扣价值。
      const modifiers = 0.35 * abilityGroups + (hasPremise ? 0.05 : 0) + (targetRestricted ? -0.9 : 0)
      const baseline = VALUE_BASELINE[cls][cost - 1]
      const body = attack + health
      const value = body + keywordTotal + modifiers
      return {
        body,
        baseline,
        keywordTotal,
        parts,
        abilityGroups,
        modifiers,
        value,
        over: value - baseline,
      }
    }
    const SINS = [['', '无罪孽'], ['wrath', '暴怒'], ['lust', '色欲'], ['sloth', '怠惰'], ['gluttony', '暴食'], ['gloom', '忧郁'], ['pride', '傲慢'], ['envy', '嫉妒']]
    // 反制的触发时机：0.20 起 counter_trigger 可以是单个值，也可以是 1–8 个值的数组（#137）；
    // 另外新增了 15 个「不分敌我」的事件（#193），用 counter_filter 里的 side / row 再筛。
    const COUNTER_TRIGGERS = [
      // 敌方专用（自带「对方」）
      ['enemy_unit_deployed', '对方部署单位后', 'enemy'],
      ['enemy_order_played', '对方打出指令时', 'enemy'],
      ['enemy_hq_attacked', '对方攻击己方总部时', 'enemy'],
      ['enemy_unit_attacked', '对方单位攻击后', 'enemy'],
      ['enemy_unit_acted', '对方单位主动行动后', 'enemy'],
      ['enemy_unit_moved_to_front', '对方单位主动移动到前线后', 'enemy'],
      ['enemy_unit_ability_triggered', '对方单位能力结算后', 'enemy'],
      // 不分敌我（侧由下面的「触发方」筛选）
      ['unit_deployed', '单位部署后', 'side'],
      ['unit_entered_hand', '单位卡加入手牌后', 'side'],
      ['unit_moved', '单位移动后', 'side'],
      ['unit_attacks', '单位发起攻击时', 'side'],
      ['unit_attacked', '单位被攻击时', 'side'],
      ['unit_died', '单位阵亡后', 'side'],
      ['unit_ability_triggered', '单位能力结算后', 'side'],
      ['unit_liberated', '单位解放后', 'side'],
      ['unit_retreated', '单位撤退后', 'side'],
      ['order_played', '指令打出时', 'side'],
      ['order_entered_hand', '指令卡加入手牌后', 'side'],
      ['counter_placed', '反制伏置后', 'side'],
      ['counter_entered_hand', '反制卡加入手牌后', 'side'],
      ['field_played', '场地放置后', 'side'],
      ['field_entered_hand', '场地卡加入手牌后', 'side'],
      ['field_ability_triggered', '场地效果结算后', 'side'],
      // 攻击力变化（方向可筛）
      ['unit_attack_changed', '单位攻击力变化时', 'attack'],
    ]
    const COUNTER_SIDE_FREE = COUNTER_TRIGGERS.filter(entry => entry[2] === 'side').map(entry => entry[0])
    // 能按阵线筛的：场上单位的事件（不含「加入手牌」），攻击力变化也算。
    const COUNTER_ROW_FREE = COUNTER_SIDE_FREE.filter(value => value.startsWith('unit_') && value !== 'unit_entered_hand')
    const COUNTER_TRIGGER_LABEL = new Map(COUNTER_TRIGGERS.map(entry => [entry[0], entry[1]]))
    // 面板里的分组（按作者的习惯排：单位 / 指令 / 反制 / 场地）。
    const COUNTER_GROUPS = [
      {kind: 'unit', triggers: ['unit_deployed', 'unit_entered_hand', 'unit_moved', 'unit_attacks', 'unit_attacked', 'unit_attack_changed', 'unit_died', 'unit_ability_triggered', 'unit_liberated', 'unit_retreated']},
      {kind: 'order', triggers: ['order_played', 'order_entered_hand']},
      {kind: 'counter', triggers: ['counter_placed', 'counter_entered_hand']},
      {kind: 'field', triggers: ['field_played', 'field_entered_hand', 'field_ability_triggered']},
    ]
    // 加号键里的「其他触发方式」：未经分组的事件（旧的敌方专用等）。
    const COUNTER_EXTRA = COUNTER_TRIGGERS.filter(entry => !COUNTER_GROUPS.some(group => group.triggers.includes(entry[0])))

    // 引导式选择：触发方 → 类别 → 具体效果。
    const COUNTER_CATEGORIES = [
      {kind: 'unit', label: '单位'},
      {kind: 'order', label: '指令'},
      {kind: 'counter', label: '反制'},
      {kind: 'field', label: '场地'},
    ]
    const COUNTER_CATEGORY_EVENTS = {
      unit: ['unit_deployed', 'unit_entered_hand', 'unit_moved', 'unit_attacks', 'unit_attacked', 'unit_attack_changed', 'unit_died', 'unit_ability_triggered', 'unit_liberated', 'unit_retreated'],
      order: ['order_played', 'order_entered_hand'],
      counter: ['counter_placed', 'counter_entered_hand'],
      field: ['field_played', 'field_entered_hand', 'field_ability_triggered'],
    }
    // 旧的「敌方专用」事件换算成不分敌我的事件（触发方补敌方）。
    const COUNTER_ENEMY_TO_EVENT = {
      enemy_unit_deployed: 'unit_deployed',
      enemy_order_played: 'order_played',
      enemy_hq_attacked: 'unit_attacked',
      enemy_unit_attacked: 'unit_attacked',
      enemy_unit_acted: 'unit_attacks',
      enemy_unit_moved_to_front: 'unit_moved',
      enemy_unit_ability_triggered: 'unit_ability_triggered',
    }
    function migrateCounterTriggers(triggers, filterSide) {
      const list = Array.isArray(triggers) ? triggers : triggers == null ? [] : [triggers]
      const hadEnemy = list.some(value => COUNTER_ENEMY_TO_EVENT[value] !== undefined)
      return {
        triggers: [...new Set(list.map(value => COUNTER_ENEMY_TO_EVENT[value] ?? value))]
          .filter(value => COUNTER_TRIGGER_LABEL.has(value)),
        side: filterSide ?? (hadEnemy ? 'enemy' : 'any'),
      }
    }
    const COUNTER_FILTER_SIDES = [['any', '任意一方'], ['own', '己方'], ['enemy', '敌方']]
    const COUNTER_FILTER_ROWS = [['any', '任意'], ['front', '前线'], ['support', '后援线']]
    const COUNTER_FILTER_DIRECTIONS = [['any', '任意'], ['up', '上升'], ['down', '下降']]

    function counterSelectedOf(form) {
      return Array.isArray(form.counterTriggers)
        ? form.counterTriggers.filter(value => COUNTER_TRIGGER_LABEL.has(value))
        : []
    }

    /** 折算成游戏认识的 counter_trigger：一个值是字符串，多个值是数组；一个都没选返回 null。 */
    function counterTriggerOf(form) {
      if (form.kind !== 'counter') return null
      const unique = [...new Set(counterSelectedOf(form))].slice(0, 8)
      if (unique.length === 0) return null
      return unique.length === 1 ? unique[0] : unique
    }

    /** 反制过滤条件：只对「攻击力变化」或「不分敌我」的触发有用；不适用时返回 null。 */
    function counterFilterOf(form) {
      const triggers = counterSelectedOf(form)
      if (!triggers.some(value => value === 'unit_attack_changed' || COUNTER_SIDE_FREE.includes(value))) return null
      const filter = {}
      if (form.counterFilterSide !== 'any') filter.side = form.counterFilterSide
      const rowAllowed = triggers.some(value => value === 'unit_attack_changed' || COUNTER_ROW_FREE.includes(value))
      if (form.counterFilterRow !== 'any' && rowAllowed) filter.row = form.counterFilterRow
      if (form.counterFilterDirection !== 'any' && triggers.includes('unit_attack_changed')) filter.direction = form.counterFilterDirection
      return Object.keys(filter).length > 0 ? filter : null
    }

    /** 旧草稿里的「触发方 + 触发动作 + …」换成触发时机列表。 */
    function migrateCounterDraft(draft) {
      if (Array.isArray(draft.counterTriggers)) return {}
      const action = draft.counterAction
      let trigger = null
      if (action === 'deploy_unit') trigger = 'enemy_unit_deployed'
      else if (action === 'play_order') trigger = 'enemy_order_played'
      else if (action === 'attack_changed') trigger = 'unit_attack_changed'
      else if (action === 'use_unit') {
        if (draft.counterUnitAction === 'attack_hq') trigger = 'enemy_hq_attacked'
        else if (draft.counterUnitAction === 'attack') trigger = 'enemy_unit_attacked'
        else if (draft.counterUnitAction === 'act') trigger = 'enemy_unit_acted'
        else if (draft.counterUnitAction === 'move') trigger = 'enemy_unit_moved_to_front'
        else if (draft.counterUnitAction === 'ability') trigger = 'enemy_unit_ability_triggered'
      }
      if (trigger === null && typeof draft.counterTrigger === 'string' && COUNTER_TRIGGER_LABEL.has(draft.counterTrigger)) {
        trigger = draft.counterTrigger
      }
      return trigger === null ? {} : {counterTriggers: [trigger]}
    }

    /** 给「生成能力」用的触发说明：模型据此写 on_reveal 的前提条件。 */
    function counterPartsOf(form) {
      const label = (list, value) => (list.find(entry => entry[0] === value) ?? [null, value])[1]
      const triggers = counterSelectedOf(form).map(value => COUNTER_TRIGGER_LABEL.get(value))
      const filter = counterFilterOf(form)
      return {
        triggers,
        side: label(COUNTER_FILTER_SIDES, filter?.side ?? 'any'),
        row: label(COUNTER_FILTER_ROWS, filter?.row ?? 'any'),
        direction: label(COUNTER_FILTER_DIRECTIONS, filter?.direction ?? 'any'),
        counter_trigger: counterTriggerOf(form),
      }
    }
    // 「待解放」是可配置词条：卡牌自己填触发前提，并指定解放后变成哪张衍生卡。
    const LIBERATE_KEYWORD_ID = 'custom.kw_c0d62ad295084948a1cb'
    const LIBERATE_PRESETS = [
      ['己方在场单位数 ≥ 1', {test: 'compare', left: {count_units: {side: 'ally'}}, cmp: 'gte', right: 1}],
      ['己方在场坦克数 ≥ 1', {test: 'compare', left: {count_units: {side: 'ally', unit_classes: ['tank']}}, cmp: 'gte', right: 1}],
      ['己方在场步兵数 ≥ 1', {test: 'compare', left: {count_units: {side: 'ally', unit_classes: ['infantry']}}, cmp: 'gte', right: 1}],
      ['敌方在场单位数 ≥ 1', {test: 'compare', left: {count_units: {side: 'enemy'}}, cmp: 'gte', right: 1}],
    ]
    const INITIAL = {
      name: '', author: '', kind: 'unit', unitClass: 'infantry',
      cost: 1, operationCost: 1, attack: 1, health: 1,
      rarity: 'standard', faction: '', sin: '', flavor: '', displayText: '',
      keywords: [], abilityText: '', abilities: '[]', playTarget: 'null',
      keywordParams: {},
      counterTriggers: [], counterGroup: 'unit', counterEvent: '',
      counterFilterSide: 'any', counterFilterRow: 'any', counterFilterDirection: 'any',
      liberation: {mode: 'condition', premise: '', tokenId: ''},
      derivedEnabled: false, tokens: [],
    }
    function pickText() {
      const lang = navigator.language || 'zh'
      return lang.toLowerCase().startsWith('en') ? TEXT.en : TEXT.zh
    }

    const t = pickText()

    // 窄窗口适配：inline style 没法写媒体查询，这里用类名补几条。
    const STYLE = [
      '.ccs-card,.ccs-card *{box-sizing:border-box}',
      '.ccs-body{scrollbar-gutter:stable}',
      '.ccs-ellipsis{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
      '.ccs-error{overflow-wrap:anywhere}',
      '@media (max-width:640px){',
      '.ccs-header{padding:10px 12px;gap:8px}',
      '.ccs-body{padding:14px 12px 16px;gap:18px}',
      '.ccs-footer{padding:10px 12px 12px}',
      '.ccs-grid{grid-template-columns:minmax(0,1fr)!important;gap:10px}',
      '}',
      '@media (max-width:420px){',
      '.ccs-brand{display:none}',
      '}',
    ].join('')

    // 只使用主题 token（--dsw-alias-*），并给每个 token 一个可读的兜底值，
    // 这样在深色 / 浅色主题、以及壁纸透明面板上都不会出现“白字贴在亮背景上”。
    // 强调色与状态色用固定值：部分壁纸主题会把 brand-primary 覆盖成白色，
    // 跟着 token 走会出现“白底白字”的按钮。
    const C = {
      text: 'var(--dsw-alias-label-primary, #e9edf3)',
      dim: 'var(--dsw-alias-label-secondary, rgba(233,237,243,.74))',
      faint: 'var(--dsw-alias-label-tertiary, rgba(233,237,243,.52))',
      line: 'var(--dsw-alias-border-l1, rgba(148,163,184,.28))',
      lineStrong: 'var(--dsw-alias-border-l2, rgba(148,163,184,.46))',
      accent: '#3f8ee6',
      ok: '#35b06a',
      bad: '#e0605c',
      warn: '#d9a03b',
      surface: 'var(--dsw-alias-bg-overlay, #161b24)',
      surface2: 'var(--dsw-alias-bg-layer-2, rgba(148,163,184,.12))',
    }

    // 半透明毛玻璃面板：壁纸仍然可见，但文字始终落在稳定的底色上。
    // 用 overlay token（浮层底色）而不是 layer-1，避免壁纸主题把底色做成半透明后
    // 表单文字落在亮色壁纸上。
    const glass = color => `color-mix(in srgb, ${color} 94%, transparent)`

    const styles = {
      root: {
        height: '100%', minHeight: 0, boxSizing: 'border-box',
        padding: '12px 18px 16px', display: 'flex', justifyContent: 'center',
        overflow: 'hidden', color: C.text,
      },
      card: {
        width: '100%', maxWidth: 940, height: '100%', minHeight: 0,
        display: 'flex', flexDirection: 'column', overflow: 'hidden',
        borderRadius: 16, border: `1px solid ${C.line}`,
        backgroundColor: C.surface,
        background: glass(C.surface),
        backdropFilter: 'blur(18px) saturate(125%)',
        WebkitBackdropFilter: 'blur(18px) saturate(125%)',
        boxShadow: '0 18px 60px rgba(0,0,0,.34)',
      },
      header: {
        flex: 'none', display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap', rowGap: 8,
        padding: '14px 20px', borderBottom: `1px solid ${C.line}`,
      },
      brand: {
        flex: 'none', width: 34, height: 34, borderRadius: 10,
        display: 'grid', placeItems: 'center',
        border: `1px solid ${C.line}`, background: C.surface2,
      },
      title: {fontSize: 15, fontWeight: 600, letterSpacing: 0.2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap'},
      subtitle: {fontSize: 11.5, color: C.dim, marginTop: 3, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap'},
      titleBox: {minWidth: 0, flex: '1 1 140px'},
      pill: color => ({
        flex: 'none', display: 'inline-flex', alignItems: 'center', gap: 6,
        padding: '5px 11px', borderRadius: 999, fontSize: 11.5, lineHeight: 1,
        color, border: `1px solid ${color}`, background: 'transparent', whiteSpace: 'nowrap',
      }),
      updateBtn: tone => {
        const filled = tone === 'accent' || tone === 'warn'
        return {
          marginLeft: 'auto', flex: 'none', display: 'inline-flex', alignItems: 'center', gap: 6,
          padding: '5px 12px', borderRadius: 999, fontSize: 11.5, lineHeight: 1, fontFamily: 'inherit',
          whiteSpace: 'nowrap', cursor: 'pointer',
          border: `1px solid ${filled ? 'transparent' : C.line}`,
          background: tone === 'accent' ? C.accent : tone === 'warn' ? C.warn : C.surface2,
          color: filled ? '#fff' : C.dim,
        }
      },
      updateDot: color => ({width: 5, height: 5, borderRadius: 999, background: color, flex: 'none'}),
      dot: color => ({width: 6, height: 6, borderRadius: 999, background: color, flex: 'none'}),
      body: {
        flex: 1, minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain',
        padding: '18px 20px 22px', display: 'flex', flexDirection: 'column', gap: 22,
      },
      sectionTitle: {
        fontSize: 11.5, fontWeight: 600, letterSpacing: 0.8, textTransform: 'uppercase',
        color: C.dim, marginBottom: 10, display: 'flex', alignItems: 'center', gap: 8,
      },
      grid: {
        display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(180px, 1fr))',
        gap: '12px 14px', alignItems: 'start',
      },
      label: {fontSize: 11.5, color: C.dim, marginBottom: 6, display: 'flex', alignItems: 'center', gap: 6},
      hint: {fontSize: 11, color: C.faint, lineHeight: 1.65, marginBottom: 8},
      input: {
        width: '100%', boxSizing: 'border-box', height: 34, padding: '0 10px',
        fontSize: 13, fontFamily: 'inherit', color: 'inherit',
        borderRadius: 9, border: `1px solid ${C.lineStrong}`, background: C.surface2,
        outlineOffset: 2,
      },
      textarea: {
        width: '100%', boxSizing: 'border-box', minHeight: 68, padding: '8px 10px',
        fontSize: 13, fontFamily: 'inherit', color: 'inherit', lineHeight: 1.65,
        borderRadius: 9, border: `1px solid ${C.lineStrong}`, background: C.surface2,
        resize: 'vertical', outlineOffset: 2,
      },
      chip: active => ({
        padding: '4px 10px', fontSize: 12, lineHeight: 1.5, borderRadius: 999, cursor: 'pointer',
        fontFamily: 'inherit', whiteSpace: 'nowrap',
        border: `1px solid ${active ? 'transparent' : C.lineStrong}`,
        background: active ? C.accent : 'transparent',
        color: active ? '#fff' : 'inherit',
      }),
      button: primary => ({
        padding: '7px 16px', minHeight: 34, fontSize: 13, fontFamily: 'inherit',
        borderRadius: 9, cursor: 'pointer', whiteSpace: 'nowrap', fontWeight: primary ? 500 : 400,
        border: `1px solid ${primary ? 'transparent' : C.lineStrong}`,
        background: primary ? C.accent : C.surface2,
        color: primary ? '#fff' : 'inherit',
      }),
      ghost: {padding: '7px 14px', minHeight: 34, fontSize: 13, fontFamily: 'inherit', borderRadius: 9,
        cursor: 'pointer', border: '1px solid transparent', background: 'transparent', color: 'inherit', opacity: 0.72},
      chipWrap: {display: 'flex', flexWrap: 'wrap', gap: 7},
      groupLabel: {fontSize: 11, color: C.faint, margin: '2px 0 7px'},
      footer: {
        flex: 'none', display: 'flex', flexDirection: 'column', gap: 10,
        padding: '12px 20px 14px', borderTop: `1px solid ${C.line}`,
        backgroundColor: C.surface, background: glass(C.surface),
      },
      actions: {display: 'flex', gap: 10, alignItems: 'center', flexWrap: 'wrap'},
      result: {fontSize: 12, lineHeight: 1.7, display: 'flex', flexDirection: 'column', gap: 6},
      resultHead: color => ({color, fontWeight: 600}),
      errorLine: {color: C.dim, display: 'flex', gap: 7, overflowWrap: 'anywhere', minWidth: 0},
      scrollBox: {
        maxHeight: 132, overflow: 'auto', whiteSpace: 'pre-wrap', wordBreak: 'break-word',
        fontSize: 12, lineHeight: 1.65, color: C.dim,
        background: C.surface2, borderRadius: 9, padding: '8px 10px', border: `1px solid ${C.line}`,
      },
      mono: {fontFamily: 'ui-monospace, SFMono-Regular, Menlo, monospace', fontSize: 11, color: C.faint},
      ellipsisText: {
        flex: 1, minWidth: 0, fontSize: 12, overflow: 'hidden',
        textOverflow: 'ellipsis', whiteSpace: 'nowrap',
      },
      details: {border: `1px solid ${C.line}`, borderRadius: 9, padding: '8px 10px', background: C.surface2},
      summary: {fontSize: 11.5, color: C.dim, cursor: 'pointer'},
    }

    const num = value => {
      const parsed = Number(value)
      return Number.isFinite(parsed) ? Math.trunc(parsed) : 0
    }

    function buildCard(form, keywordIndex) {
      // 非单位卡牌没有行动费用、攻击力和防御力，卡库里这类卡这三个值都是 0；
      // 唯一例外是总部（hq），它有防御力（总部血量）。
      const isUnit = form.kind === 'unit'
      const hasHealth = isUnit || form.kind === 'hq'
      const card = {
        schema_version: '1.0.0',
        ruleset_version: 'frontline-1',
        name: form.name.trim(),
        flavor_text: form.flavor,
        kind: form.kind,
        unit_class: isUnit ? form.unitClass : null,
        cost: num(form.cost),
        operation_cost: isUnit ? num(form.operationCost) : 0,
        attack: isUnit ? num(form.attack) : 0,
        health: hasHealth ? num(form.health) : 0,
        keywords: form.keywords.map(id => {
          const ref = {id, version: keywordIndex.get(id) ?? 1, params: form.keywordParams?.[id] ?? {}}
          // 「待解放」把触发方式 + 解放后的衍生卡写进词条自身的 abilities。
          if (id === LIBERATE_KEYWORD_ID) {
            const liberation = form.liberation ?? {}
            const effects = liberation.tokenId ? [{op: 'liberate', target: 'self', token_id: liberation.tokenId}] : null
            if (effects) {
              if (liberation.mode === 'own_counter') {
                ref.abilities = [{trigger: 'own_counter_triggered', effects}]
              } else if (liberation.mode === 'any_counter') {
                ref.abilities = [{trigger: 'any_counter_triggered', effects}]
              } else {
                try {
                  const premise = liberation.premise ? JSON.parse(liberation.premise) : null
                  if (premise) ref.abilities = [{trigger: 'when_condition', premise, effects}]
                } catch {
                  // 前提 JSON 不合法时先不写，交给校验提示。
                }
              }
            }
          }
          return ref
        }),
        play_target: JSON.parse(form.playTarget.trim() === '' ? 'null' : form.playTarget),
        abilities: [],
        tokens: form.derivedEnabled && Array.isArray(form.tokens)
          ? form.tokens.map(token => {
            const kind = token.kind ?? 'unit'
            return {
              token_id: token.token_id,
              name: String(token.name ?? '').trim(),
              kind,
              cost: num(token.cost),
              operation_cost: kind === 'unit' ? num(token.operation_cost) : 0,
              unit_class: kind === 'unit' ? token.unit_class ?? 'infantry' : null,
              attack: kind === 'unit' ? num(token.attack) : 0,
              health: kind === 'unit' ? num(token.health) : 0,
              keywords: Array.isArray(token.keywords) ? token.keywords : [],
              abilities: Array.isArray(token.abilities) ? token.abilities : [],
              play_target: token.play_target ?? null,
              counter_trigger: kind === 'counter' ? (token.counter_trigger || null) : null,
              // 衍生卡默认不可加入卡组，关掉开关才允许。
              deck_building: token.deck_building === 'allowed' ? 'allowed' : 'generated_only',
              rarity: token.rarity ?? 'standard',
              sin: token.sin === '' || token.sin === undefined ? null : token.sin,
              display_text: token.display_text ?? '',
              flavor_text: token.flavor_text ?? '',
            }
          })
          : [],
        appearance: {emblem: form.kind === 'unit' ? form.unitClass : form.kind},
        rarity: form.rarity,
        sin: form.sin === '' ? null : form.sin,
      }
      if (form.faction !== '') card.faction_id = form.faction
      if (form.displayText.trim() !== '') card.display_text = form.displayText
      // 反制牌的触发方式只在反制卡上出现，其他类型不带这个字段。
      if (form.kind === 'counter') {
        card.counter_trigger = counterTriggerOf(form)
        // 攻击力变化反制可以带一个过滤条件（阵营 / 位置 / 变化方向）。
        const counterFilter = counterFilterOf(form)
        if (counterFilter) card.counter_filter = counterFilter
      }
      const raw = form.abilities.trim()
      if (raw !== '' && raw !== '[]') {
        const parsed = JSON.parse(raw)
        if (!Array.isArray(parsed)) throw new Error('能力数据格式不对，请重新生成。')
        card.abilities = parsed
      }
      return card
    }

    function Field(props) {
      return h('div', {style: {minWidth: 0}},
        h('label', {style: styles.label}, props.label),
        props.children,
        props.hint ? h('div', {style: {fontSize: 11, color: C.faint, marginTop: 5}}, props.hint) : null)
    }

    function Section({title, children, aside}) {
      return h('section', null,
        h('div', {style: styles.sectionTitle},
          h('span', null, title),
          aside ?? null),
        children)
    }

    function StatusPill({kind}) {
      const map = {
        working: [t.working, C.warn],
        valid: [t.valid, C.ok],
        generated: [t.generatedShort, C.accent],
        invalid: [t.invalid, C.bad],
        submitted: [t.submitted, C.ok],
        failed: [t.failed, C.bad],
      }
      const [label, color] = map[kind] ?? [t.pending, C.faint]
      return h('span', {style: styles.pill(color)},
        h('span', {style: styles.dot(color)}),
        label)
    }

    function ResultBlock({result, t}) {
      if (result.kind === 'idle') return h('div', {style: {fontSize: 12, color: C.faint}}, t.idle)
      if (result.kind === 'working') return h('div', {style: {fontSize: 12, color: C.warn}}, t.working)

      if (result.kind === 'valid') {
        return h('div', {style: styles.result},
          h('div', {style: styles.resultHead(C.ok)}, t.valid),
          result.rules ? h('div', {style: styles.scrollBox}, result.rules) : null,
          result.hash ? h('div', {style: styles.mono}, `${t.hash} ${String(result.hash).slice(0, 12)}`) : null)
      }

      if (result.kind === 'invalid' || result.kind === 'failed') {
        const errors = result.errors ?? []
        return h('div', {style: styles.result},
          h('div', {style: styles.resultHead(C.bad)}, result.kind === 'invalid' ? t.invalid : t.failed),
          ...errors.slice(0, 6).map((error, index) => h('div', {key: index, style: styles.errorLine},
            h('span', {style: {color: C.bad, flex: 'none'}}, '•'),
            h('span', null, (error.path ? `${error.path}：` : '') + (error.message ?? '')))),
          result.link ? h('a', {
            href: result.link, target: '_blank', rel: 'noreferrer',
            style: {color: C.accent, fontSize: 12},
          }, 'GitHub') : null)
      }

      if (result.kind === 'published') {
        return h('div', {style: styles.result},
          h('div', {style: styles.resultHead(C.ok)}, t.publishedDirect),
          h('div', {style: {fontSize: 12, color: C.dim}},
            (result.count ? `${result.count} 张 · ` : '') + (result.catalogVersion ? t.publishVersion(result.catalogVersion) : '')))
      }
      if (result.kind === 'submitted') {
        return h('div', {style: styles.result},
          h('div', {style: styles.resultHead(C.ok)}, result.packCount ? t.packPr(result.packCount) : `${t.submitted} #${result.prNumber}`),
          h('a', {href: result.prUrl, target: '_blank', rel: 'noreferrer', style: {color: C.accent, fontSize: 12}}, t.open),
          result.publish
            ? h('div', {style: {fontSize: 12, color: result.publish.ok ? C.ok : C.warn}},
              result.publish.ok
                ? `${t.published}${result.publish.catalog_version ? ' · ' + t.publishVersion(result.publish.catalog_version) : ''}`
                : `${t.publishFailed}：${result.publish.reason ?? ''}`)
            : null)
      }
      return null
    }

    // 衍生卡的字段和主卡一致：基本信息 / 数值 / 文本 / 词条 / 能力，外加「不可加入卡组」。
    function KeywordPicker({selected, keywords, t, onChange}) {
      const byId = new Map(keywords.map(entry => [entry.id, entry]))
      const isSelected = id => selected.some(entry => entry.id === id)
      const toggle = id => {
        if (isSelected(id)) {
          onChange(selected.filter(entry => entry.id !== id))
          return
        }
        const entry = byId.get(id)
        const params = {}
        for (const [key, schema] of Object.entries(entry?.parameters ?? {})) {
          params[key] = Number.isFinite(Number(schema?.minimum)) ? Number(schema.minimum) : 1
        }
        onChange([...selected, {id, version: entry?.version ?? 1, params}])
      }
      const setParam = (id, key, value) => onChange(selected.map(entry => (
        entry.id === id ? {...entry, params: {...entry.params, [key]: value}} : entry
      )))
      const seenNames = new Set()
      const unique = keywords.filter(entry => {
        const name = entry.name ?? entry.id
        if (seenNames.has(name)) return false
        seenNames.add(name)
        return true
      })
      const group = regex => unique.filter(entry => regex.test(entry.id))
      const renderGroup = (title, list) => list.length === 0 ? null : h('div', {style: {marginBottom: 10}},
        h('div', {style: styles.groupLabel}, title),
        h('div', {style: styles.chipWrap},
          list.map(entry => h('button', {
            key: entry.id,
            type: 'button',
            title: `${entry.name ?? entry.id} · ${entry.id}`,
            style: styles.chip(isSelected(entry.id)),
            onClick: () => toggle(entry.id),
          }, entry.name ?? entry.id))))
      const parametric = selected
        .map(entry => ({entry, meta: byId.get(entry.id)}))
        .filter(item => item.meta !== undefined && item.meta.parameters !== undefined
          && Object.keys(item.meta.parameters).length > 0)

      return h('div', null,
        renderGroup(t.builtin, group(/^(core|standard)\./)),
        renderGroup(t.custom, group(/^(?!(core|standard)\.)/)),
        parametric.length === 0 ? null : h('div', {style: {marginTop: 2}},
          h('div', {style: styles.groupLabel}, t.keywordStack),
          h('div', {style: {display: 'flex', flexWrap: 'wrap', gap: 14, alignItems: 'center'}},
            parametric.map(({entry, meta}) => {
              const [key, schema] = Object.entries(meta.parameters)[0]
              const stored = entry.params?.[key]
              const value = Number.isFinite(Number(stored)) ? Number(stored) : (schema?.minimum ?? 1)
              return h('label', {key: entry.id, style: {display: 'flex', alignItems: 'center', gap: 6, fontSize: 12}},
                h('span', null, meta.name ?? entry.id),
                h('input', {
                  type: 'number',
                  min: schema?.minimum ?? 1,
                  max: schema?.maximum ?? 20,
                  value,
                  style: {...styles.input, width: 76},
                  onChange: event => {
                    const next = Number(event.target.value)
                    setParam(entry.id, key, Number.isFinite(next) ? next : (schema?.minimum ?? 1))
                  },
                }))
            }))))
    }

    function TokenEditor({token, index, keywords, t, tokens, onChange, onRemove, referenced}) {
      const [generating, setGenerating] = React.useState(false)
      const [genResult, setGenResult] = React.useState({kind: 'idle'})
      const [clarify, setClarify] = React.useState({rounds: [], question: '', answer: ''})
      const isUnit = token.kind === 'unit'
      const hasAbilities = Array.isArray(token.abilities) && token.abilities.length > 0
      const kindOptions = KINDS.filter(([value]) => value !== 'hq')
      const patch = values => onChange(values)
      // 同一张母卡下的其它衍生卡：可以互相引用（获得 / 变成）。
      const siblings = (Array.isArray(tokens) ? tokens : []).filter(entry => entry.token_id !== token.token_id)

      const tokenContext = () => ({
        name: token.name, kind: token.kind, unit_class: token.unit_class,
        cost: num(token.cost), operation_cost: num(token.operation_cost),
        attack: num(token.attack), health: num(token.health),
        counter_trigger: token.kind === 'counter' ? (token.counter_trigger || null) : null,
        keywords: (token.keywords ?? []).map(entry => entry.id),
        self_token_id: token.token_id,
        tokens: (Array.isArray(tokens) ? tokens : []).map(entry => ({token_id: entry.token_id, name: entry.name, kind: entry.kind})),
      })

      /** 直接把「获得另一张衍生卡 / 变成另一张衍生卡」写成这张卡的能力。 */
      function graftLink(link, mode) {
        const trigger = token.kind === 'counter' ? 'on_reveal' : 'on_play'
        const effect = mode === 'create'
          ? {op: 'create_card', player: 'owner', token_id: link.token_id, amount: 1}
          : {op: 'transform', target: 'self', token_id: link.token_id, inherit: 'none'}
        patch({abilities: [{trigger, effects: [effect]}], play_target: null})
        setGenResult({kind: 'generated'})
      }

      async function generate(answer) {
        if (String(token.abilityText ?? '').trim() === '') {
          return setGenResult({kind: 'invalid', message: t.needAbility})
        }
        const replied = typeof answer === 'string' && answer.trim() !== '' && clarify.question !== ''
        const rounds = replied
          ? [...clarify.rounds, {question: clarify.question, answer: answer.trim()}].slice(-6)
          : clarify.rounds
        if (replied) setClarify({rounds, question: '', answer: ''})
        setGenerating(true)
        setGenResult({kind: 'working'})
        try {
          const body = await requestAbilities({
            description: String(token.abilityText).trim(),
            card: tokenContext(),
            counter: null,
            clarifications: rounds,
          })
          if (body.ok) {
            patch({abilities: body.abilities, play_target: body.playTarget ?? null})
            setGenResult(Array.isArray(body.validation_errors) && body.validation_errors.length > 0
              ? {kind: 'invalid', message: `生成结果还有校验问题：${body.validation_errors.join('；')}`}
              : {kind: 'generated'})
            setClarify({rounds: [], question: '', answer: ''})
          } else if (body.needAnswer) {
            setClarify({rounds, question: body.question ?? '', answer: ''})
            setGenResult({kind: 'idle'})
          } else {
            setGenResult({kind: 'invalid', message: body.error ?? '生成失败'})
          }
        } catch (failure) {
          setGenResult({kind: 'invalid', message: failure.message})
        } finally {
          setGenerating(false)
        }
      }

      return h('div', {
        style: {border: `1px solid ${C.line}`, borderRadius: 10, padding: '12px 14px', display: 'flex', flexDirection: 'column', gap: 12},
      },
        h('div', {style: {display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap'}},
          h('div', {style: {fontSize: 12, fontWeight: 600, color: C.dim}}, `#${index + 1} · ${token.token_id}`),
          token.source ? h('div', {style: {fontSize: 11, color: C.ok}}, t.derivedCopied(token.source)) : null,
          h('button', {type: 'button', style: {...styles.ghost, marginLeft: 'auto', color: C.bad}, onClick: onRemove}, t.derivedRemove)),

        h('div', {style: styles.groupLabel}, t.sectionBasic),
        h('div', {className: 'ccs-grid', style: styles.grid},
          h(Field, {label: t.derivedName}, h('input', {
            style: styles.input, value: token.name, onChange: event => patch({name: event.target.value}),
          })),
          h(Field, {label: t.derivedKind}, h('select', {
            style: styles.input, value: token.kind, onChange: event => {
            const kind = event.target.value
            patch(kind === 'counter' && !token.counter_trigger
              ? {kind, counter_trigger: ''}
              : {kind})
          },
          }, kindOptions.map(([value, label]) => h('option', {key: value, value}, label)))),
          isUnit ? h(Field, {label: t.unitClass}, h('select', {
            style: styles.input, value: token.unit_class ?? 'infantry', onChange: event => patch({unit_class: event.target.value}),
          }, CLASSES.map(([value, label]) => h('option', {key: value, value}, label)))) : null,
          h(Field, {label: t.rarity}, h('select', {
            style: styles.input, value: token.rarity ?? 'standard', onChange: event => patch({rarity: event.target.value}),
          }, RARITIES.map(([value, label]) => h('option', {key: value, value}, label)))),
          h(Field, {label: t.sin}, h('select', {
            style: styles.input, value: token.sin ?? '', onChange: event => patch({sin: event.target.value}),
          }, SINS.map(([value, label]) => h('option', {key: value, value}, label)))),
          token.kind === 'counter' ? h(Field, {label: t.counterTriggerShort}, h('select', {
            style: styles.input, value: token.counter_trigger ?? '',
            onChange: event => patch({counter_trigger: event.target.value}),
          }, [h('option', {key: '', value: ''}, t.counterPick)].concat(COUNTER_TRIGGERS.map(([value, label]) => h('option', {key: value, value}, label))))) : null),

        h('div', {style: styles.groupLabel}, t.sectionStats),
        h('div', {className: 'ccs-grid', style: styles.grid},
          h(Field, {label: t.cost}, h('input', {
            style: styles.input, type: 'number', min: 0, max: 12, value: token.cost,
            onChange: event => patch({cost: event.target.value}),
          })),
          isUnit ? h(Field, {label: t.operationCost}, h('input', {
            style: styles.input, type: 'number', min: 0, max: 4, value: token.operation_cost,
            onChange: event => patch({operation_cost: event.target.value}),
          })) : null,
          isUnit ? h(Field, {label: t.attack}, h('input', {
            style: styles.input, type: 'number', min: 0, max: 20, value: token.attack,
            onChange: event => patch({attack: event.target.value}),
          })) : null,
          isUnit ? h(Field, {label: t.health}, h('input', {
            style: styles.input, type: 'number', min: 1, max: 20, value: token.health,
            onChange: event => patch({health: event.target.value}),
          })) : null),

        h('div', {style: styles.groupLabel}, t.sectionText),
        h('div', {className: 'ccs-grid', style: styles.grid},
          h(Field, {label: t.flavor}, h('input', {
            style: styles.input, maxLength: 120, value: token.flavor_text ?? '',
            onChange: event => patch({flavor_text: event.target.value}),
          }))),
        h(Field, {label: t.displayText}, h('textarea', {
          style: styles.textarea, maxLength: 2000, value: token.display_text ?? '',
          onChange: event => patch({display_text: event.target.value}),
        })),

        h('div', {style: styles.groupLabel}, t.keywords),
        h(KeywordPicker, {
          selected: Array.isArray(token.keywords) ? token.keywords : [],
          keywords, t,
          onChange: next => patch({keywords: next}),
        }),

        h('div', {style: styles.groupLabel}, t.sectionAbilities),
        h('div', {style: styles.hint}, t.abilitiesHint),
        h('textarea', {
          style: styles.textarea, value: token.abilityText ?? '',
          placeholder: '部署时对所选敌方单位造成 2 点伤害',
          onChange: event => patch({abilityText: event.target.value}),
        }),
        h('div', {style: {display: 'flex', gap: 10, marginTop: 8, alignItems: 'center', flexWrap: 'wrap'}},
          h('button', {type: 'button', style: styles.button(false), disabled: generating, onClick: () => generate()},
            generating ? t.generating : t.gen),
          hasAbilities ? h('button', {
            type: 'button', style: styles.ghost,
            onClick: () => patch({abilities: [], play_target: null}),
          }, t.clearAbilities) : null),
        genResult.kind === 'invalid' ? h('div', {style: {marginTop: 6, fontSize: 12, color: C.bad}}, genResult.message) : null,
        genResult.kind === 'generated' ? h('div', {style: {marginTop: 6, fontSize: 12, color: C.ok}}, t.generated) : null,
        hasAbilities ? h('details', {style: {...styles.details, marginTop: 8}},
          h('summary', {style: styles.summary}, t.generatedDetails),
          h('pre', {style: {...styles.scrollBox, marginTop: 8, marginBottom: 0}}, JSON.stringify(token.abilities, null, 2))) : null,
        clarify.question !== '' ? h('div', {
          style: {marginTop: 8, padding: '10px 12px', borderRadius: 9, border: `1px solid ${C.warn}`, background: 'rgba(217,160,59,.10)'},
        },
          h('div', {style: {fontSize: 11.5, fontWeight: 600, color: C.warn, marginBottom: 6}}, t.clarifyTitle),
          h('div', {style: {fontSize: 12, lineHeight: 1.65, whiteSpace: 'pre-wrap', color: C.text}}, clarify.question),
          h('textarea', {
            style: {...styles.textarea, marginTop: 8, minHeight: 56},
            value: clarify.answer,
            placeholder: t.clarifyPlaceholder,
            onChange: event => setClarify(current => ({...current, answer: event.target.value})),
          }),
          h('div', {style: {display: 'flex', gap: 8, marginTop: 8}},
            h('button', {type: 'button', style: styles.button(true), disabled: generating, onClick: () => generate(clarify.answer)},
              generating ? t.generating : t.clarifySend),
            h('button', {type: 'button', style: styles.ghost, onClick: () => setClarify(current => ({...current, question: '', answer: ''}))}, t.clarifyCancel))) : null,

        siblings.length > 0 ? h('div', {style: styles.groupLabel}, t.derivedLinks) : null,
        siblings.length > 0 ? h('div', {style: styles.hint}, t.derivedLinksHint) : null,
        siblings.length > 0 ? h('div', {style: {display: 'flex', flexDirection: 'column', gap: 6}},
          siblings.map(link => h('div', {
            key: link.token_id,
            style: {display: 'flex', alignItems: 'center', gap: 10, padding: '6px 8px', borderRadius: 8, background: C.surface2},
          },
            h('span', {style: styles.ellipsisText}, (link.name || '(未命名)') + ' · ' + link.token_id),
            h('button', {type: 'button', style: styles.ghost, onClick: () => graftLink(link, 'create')}, t.derivedObtain),
            isUnit ? h('button', {type: 'button', style: styles.ghost, onClick: () => graftLink(link, 'transform')}, t.derivedBecome) : null))) : null,

        h('label', {style: {display: 'flex', alignItems: 'center', gap: 8, fontSize: 12, cursor: 'pointer', flexWrap: 'wrap'}},
          h('input', {
            type: 'checkbox',
            checked: token.deck_building !== 'allowed',
            onChange: event => patch({deck_building: event.target.checked ? 'generated_only' : 'allowed'}),
          }),
          h('span', null, t.derivedNoDeck),
          h('span', {style: {color: C.faint, fontSize: 11}}, t.derivedNoDeckHint)),
        referenced ? null : h('div', {style: {fontSize: 11, color: C.warn}}, t.derivedUnreferenced))
    }

    // 衍生卡页面：在主卡里定义子卡（tokens）。能搜到现成卡就直接复制定义，否则手动填。
    function DerivedPage({form, set, onBack, t, keywords, qaDock, qaOpen, onToggleQa}) {
      const tokens = Array.isArray(form.tokens) ? form.tokens : []
      const [query, setQuery] = React.useState('')
      const [results, setResults] = React.useState([])
      const [busy, setBusy] = React.useState(false)
      const [error, setError] = React.useState('')

      const update = (index, patch) => set({tokens: tokens.map((token, position) => position === index ? {...token, ...patch} : token)})
      const remove = index => set({tokens: tokens.filter((token, position) => position !== index)})
      const referenced = tokenId => {
        try {
          return String(form.abilities ?? '').includes(`"${tokenId}"`)
        } catch {
          return false
        }
      }

      async function search() {
        const text = query.trim()
        if (text === '') return
        setBusy(true)
        setError('')
        try {
          const body = await (await fetch(`${API}/cards?query=${encodeURIComponent(text)}`)).json()
          if (!body.ok) throw new Error(body.error ?? t.derivedSearchEmpty)
          setResults(body.cards ?? [])
        } catch (failure) {
          setError(failure.message)
        } finally {
          setBusy(false)
        }
      }

      async function useCard(card) {
        setBusy(true)
        setError('')
        try {
          const body = await (await fetch(`${API}/card?id=${encodeURIComponent(card.card_id)}`)).json()
          if (!body.ok) throw new Error(body.error ?? t.derivedSearchEmpty)
          const definition = body.card ?? {}
          const kind = ['unit', 'order', 'counter', 'field'].includes(definition.kind) ? definition.kind : 'unit'
          const token = {
            token_id: `token_${Math.random().toString(36).slice(2, 8)}`,
            name: definition.name ?? card.name ?? '衍生卡',
            kind,
            cost: num(definition.cost ?? 1),
            operation_cost: num(definition.operation_cost ?? 0),
            unit_class: definition.unit_class ?? 'infantry',
            attack: num(definition.attack ?? 0),
            health: num(definition.health ?? 1),
            keywords: Array.isArray(definition.keywords)
              ? definition.keywords.map(entry => ({id: entry.id, version: entry.version ?? 1, params: entry.params ?? {}}))
              : [],
            abilities: Array.isArray(definition.abilities) ? definition.abilities : [],
            play_target: definition.play_target ?? null,
            counter_trigger: definition.counter_trigger ?? null,
            flavor_text: definition.flavor_text ?? '',
            display_text: definition.display_text ?? '',
            rarity: definition.rarity ?? 'standard',
            sin: definition.sin ?? '',
            abilityText: '',
            deck_building: 'generated_only',
            source: definition.name ?? card.name ?? '',
          }
          set({derivedEnabled: true, tokens: [...tokens, token]})
          setResults([])
          setQuery('')
        } catch (failure) {
          setError(failure.message)
        } finally {
          setBusy(false)
        }
      }

      function addBlank() {
        set({
          derivedEnabled: true,
          tokens: [...tokens, {
            token_id: `token_${Math.random().toString(36).slice(2, 8)}`,
            name: '', kind: 'unit', cost: 1, operation_cost: 1,
            unit_class: 'infantry', attack: 1, health: 1,
            keywords: [], abilities: [], play_target: null, counter_trigger: null,
            flavor_text: '', display_text: '', rarity: 'standard', sin: '', abilityText: '',
            deck_building: 'generated_only', source: '',
          }],
        })
      }

      return h('div', {style: styles.root},
        h('div', {style: {display: 'flex', gap: 12, width: '100%', height: '100%', minHeight: 0, justifyContent: 'center'}},
        h('div', {style: {...styles.card, flex: '1 1 auto', minWidth: 0, width: 'auto'}},
          h('div', {className: 'ccs-header', style: styles.header},
            h('button', {type: 'button', style: styles.ghost, onClick: onBack}, '← ' + t.derivedBack),
            h('div', {style: styles.titleBox},
              h('div', {style: styles.title}, t.derivedTitle),
              h('div', {className: 'ccs-ellipsis', style: styles.subtitle}, t.derivedHint)),
            h('button', {
              type: 'button',
              style: styles.ghost,
              onClick: onToggleQa,
            }, qaOpen ? t.qaTitle + ' ×' : t.qaTitle)),

          h('div', {className: 'ccs-body', style: styles.body},

            h('div', {style: {...styles.details, padding: '12px 14px'}},
              h('div', {style: {display: 'flex', gap: 8, flexWrap: 'wrap'}},
                h('input', {
                  style: {...styles.input, flex: '1 1 220px'},
                  value: query,
                  placeholder: t.derivedSearchPlaceholder,
                  onChange: event => setQuery(event.target.value),
                  onKeyDown: event => { if (event.key === 'Enter' && event.nativeEvent?.isComposing !== true) search() },
                }),
                h('button', {type: 'button', style: styles.button(false), disabled: busy, onClick: search},
                  busy ? t.derivedSearching : t.derivedSearch)),
              h('div', {style: {...styles.hint, marginTop: 8, marginBottom: 0}}, t.derivedSearchHint),
              results.length > 0 ? h('div', {style: {marginTop: 10, display: 'flex', flexDirection: 'column', gap: 6, maxHeight: 220, overflowY: 'auto'}},
                results.map(card => h('div', {
                  key: card.card_id,
                  style: {display: 'flex', alignItems: 'center', gap: 10, padding: '6px 8px', borderRadius: 8, background: C.surface2},
                },
                  h('span', {style: {...styles.ellipsisText}},
                    `${card.name} · ${(KINDS.find(([value]) => value === card.kind) ?? [null, card.kind])[1]} · ${card.cost} 费${card.author ? ' · ' + card.author : ''}`),
                  h('button', {type: 'button', style: styles.button(true), onClick: () => useCard(card)}, t.derivedUse)))) : null,
              results.length === 0 && !busy && query.trim() !== '' && error === ''
                ? h('div', {style: {...styles.hint, marginTop: 8, marginBottom: 0}}, t.derivedSearchEmpty) : null,
              error !== '' ? h('div', {style: {marginTop: 8, fontSize: 12, color: C.bad}}, error) : null),

            tokens.length === 0 ? h('div', {style: styles.hint}, t.derivedEmpty) : null,
            tokens.map((token, index) => h(TokenEditor, {
              key: token.token_id ?? index,
              token, index, keywords, t, tokens,
              referenced: referenced(token.token_id),
              onChange: patch => update(index, patch),
              onRemove: () => remove(index),
            })),

            h('div', {style: {display: 'flex', gap: 10}},
              h('button', {type: 'button', style: styles.button(false), onClick: addBlank}, '+ ' + t.derivedAdd)))),
          qaDock,
        ))
    }

    function Studio() {
      const [form, setForm] = React.useState(INITIAL)
      const [catalog, setCatalog] = React.useState({factions: [], keywords: [], loading: true, error: ''})
      const [busy, setBusy] = React.useState(false)
      const [generating, setGenerating] = React.useState(false)
      const [result, setResult] = React.useState({kind: 'idle'})
      const [update, setUpdate] = React.useState({phase: 'idle'})
      // 衍生卡是主卡表单之外的另一页。
      const [view, setView] = React.useState('card')
      // 维护者设置：提交 PR 后自动合并并发布给所有玩家。
      const [autoPublish, setAutoPublishState] = React.useState(false)
      // 用过的署名：最近的排最前，点一下就填入。
      const [authors, setAuthors] = React.useState([])
      // 两种模式：制作新卡（校验后攒进卡包，最后一起提交）/ 修改老卡（带 replaces 的单卡）。
      const [mode, setMode] = React.useState('new')
      const [pack, setPack] = React.useState({name: '', description: '', cards: []})
      const [packBusy, setPackBusy] = React.useState(false)
      // 正在修改卡包里的第几张（null 表示没在改卡包里的卡）。
      const [packEditIndex, setPackEditIndex] = React.useState(null)
      const [packNote, setPackNote] = React.useState('')
      const [replaces, setReplaces] = React.useState(null)
      const [loadQuery, setLoadQuery] = React.useState('')
      const [loadBusy, setLoadBusy] = React.useState(false)
      const [loadMatches, setLoadMatches] = React.useState([])
      const [loadError, setLoadError] = React.useState('')
      // 卡库更新按钮：手动拉一次线上卡库。
      const [catalogBusy, setCatalogBusy] = React.useState(false)
      const [catalogNote, setCatalogNote] = React.useState('')
      // 生成能力时模型可以反问：待回答的问题 + 追问历史，跟草稿一起存。
      const [clarify, setClarify] = React.useState({rounds: [], question: '', answer: ''})
      const [chat, setChat] = React.useState([])
      const [chatInput, setChatInput] = React.useState('')
      const [chatBusy, setChatBusy] = React.useState(false)
      const [qaOpen, setQaOpen] = React.useState(false)
      const clarifyStateRef = React.useRef(clarify)
      clarifyStateRef.current = clarify
      const chatRef = React.useRef(chat)
      chatRef.current = chat
      // 草稿：离开面板（组件卸载）后表单还能回来，存在本机 ~/.dsh/chao-card-studio/draft.json。
      const [draftReady, setDraftReady] = React.useState(false)
      const formRef = React.useRef(form)
      formRef.current = form

      React.useEffect(() => {
        let live = true
        fetch(API + '/catalog', {cache: 'no-store'})
          .then(res => res.json())
          .then(body => {
            if (!live) return
            if (body.ok) setCatalog({factions: body.factions ?? [], keywords: body.keywords ?? [], loading: false, error: ''})
            else setCatalog({factions: [], keywords: [], loading: false, error: body.error ?? ''})
          })
          .catch(error => live && setCatalog({factions: [], keywords: [], loading: false, error: error.message}))
        return () => { live = false }
      }, [])

      // 打开面板先读草稿；读回来之前不自动保存，免得用空表单把草稿盖掉。
      React.useEffect(() => {
        let live = true
        fetch(API + '/draft', {cache: 'no-store'})
          .then(res => res.json())
          .then(body => {
            if (!live) return
            if (body.ok && body.draft !== null && typeof body.draft === 'object') {
              const draft = body.draft
              const {chat: _legacyChat, clarify: savedClarify, ...formDraft} = draft
              if (savedClarify !== null && typeof savedClarify === 'object') {
                setClarify({
                  rounds: Array.isArray(savedClarify.rounds)
                    ? savedClarify.rounds.filter(entry => entry !== null && typeof entry === 'object').slice(-6)
                    : [],
                  question: typeof savedClarify.question === 'string' ? savedClarify.question : '',
                  answer: typeof savedClarify.answer === 'string' ? savedClarify.answer : '',
                })
              }
              // 老草稿里曾经默认填过「敌方部署单位」；没有手动选过的清掉，避免看起来没选却提交了它。
              if (!formDraft.counterManual
                && Array.isArray(formDraft.counterTriggers)
                && formDraft.counterTriggers.length === 1
                && formDraft.counterTriggers[0] === 'enemy_unit_deployed') {
                formDraft.counterTriggers = []
              }
              const migratedDraftCounter = migrateCounterTriggers(formDraft.counterTriggers, formDraft.counterFilterSide)
              formDraft.counterTriggers = migratedDraftCounter.triggers
              formDraft.counterFilterSide = migratedDraftCounter.side
              setChat(Array.isArray(draft.chat)
                ? draft.chat.filter(entry => entry !== null && typeof entry === 'object' && typeof entry.content === 'string').slice(-60)
                : [])
              setForm(current => ({
                ...INITIAL,
                ...formDraft,
                // 1.1.2 之前的草稿只有 counterTrigger，换成新的几段选择。
                ...migrateCounterDraft(formDraft),
                keywords: Array.isArray(formDraft.keywords)
                  ? formDraft.keywords.filter(entry => typeof entry === 'string')
                  : current.keywords,
              }))
            }
            setDraftReady(true)
          })
          .catch(() => { if (live) setDraftReady(true) })
        return () => { live = false }
      }, [])

      // 改动停 400ms 存一次。
      React.useEffect(() => {
        if (!draftReady) return undefined
        const timer = window.setTimeout(() => {
          fetch(API + '/draft', {
            method: 'POST', headers: {'content-type': 'application/json'},
            body: JSON.stringify({draft: {...form, clarify, chat}}),
          }).catch(() => {})
        }, 400)
        return () => window.clearTimeout(timer)
      }, [form, clarify, chat, draftReady])

      // 切走面板会卸载组件，卸载时用 sendBeacon 把最后一次改动补存。
      React.useEffect(() => {
        if (!draftReady) return undefined
        return () => {
          try {
            const blob = new Blob([JSON.stringify({draft: {...formRef.current, clarify: clarifyStateRef.current, chat: chatRef.current}})],
              {type: 'application/json'})
            if (typeof navigator !== 'undefined' && typeof navigator.sendBeacon === 'function') navigator.sendBeacon(API + '/draft', blob)
          } catch {
            // 卸载时保存失败就等下一次修改
          }
        }
      }, [draftReady])

      const keywordIndex = React.useMemo(() => {
        const map = new Map()
        for (const entry of catalog.keywords) map.set(entry.id, entry.version ?? 1)
        return map
      }, [catalog.keywords])

      const keywordNameById = React.useMemo(() => {
        const map = {}
        for (const entry of catalog.keywords) map[entry.id] = entry.name ?? entry.id
        return map
      }, [catalog.keywords])

      const set = patch => setForm(current => ({...current, ...patch}))

      // 版本检查：打开面板先静默查一次，点「更新」时再查。
      React.useEffect(() => {
        let live = true
        fetch(API + '/version', {cache: 'no-store'})
          .then(res => res.json())
          .then(body => { if (live && body.ok) setUpdate({phase: 'ready', data: body}) })
          .catch(() => {})
        return () => { live = false }
      }, [])

      React.useEffect(() => {
        let live = true
        fetch(API + '/settings', {cache: 'no-store'})
          .then(res => res.json())
          .then(body => {
            if (!live || !body.ok) return
            setAutoPublishState(body.settings?.autoPublish === true)
            setAuthors(Array.isArray(body.settings?.authors) ? body.settings.authors : [])
          })
          .catch(() => {})
        return () => { live = false }
      }, [])

      async function toggleAutoPublish(value) {
        setAutoPublishState(value)
        try {
          await fetch(API + '/settings', {
            method: 'POST', headers: {'content-type': 'application/json'},
            body: JSON.stringify({autoPublish: value}),
          })
        } catch {
          // 存不上就先用当前界面状态。
        }
      }

      // 记住用过的署名：失焦时把当前值并进设置，最近的排最前。
      async function rememberAuthorInput() {
        const value = form.author.trim()
        if (value === '') return
        const next = [value, ...authors.filter(name => name !== value)].slice(0, 8)
        if (next.join('\u0000') === authors.join('\u0000')) return
        setAuthors(next)
        try {
          await fetch(API + '/settings', {
            method: 'POST', headers: {'content-type': 'application/json'},
            body: JSON.stringify({authors: next}),
          })
        } catch {
          // 存不上就先用当前界面状态。
        }
      }
      // 手动更新卡库：调后端 gh 拉一次线上卡库，再刷新面板里的阵营与词条。
      async function onCatalogRefresh() {
        if (catalogBusy) return
        setCatalogBusy(true)
        setCatalogNote('')
        try {
          const body = await (await fetch(API + '/catalog/refresh', {method: 'POST'})).json()
          if (!body.ok) throw new Error(body.error ?? '更新失败')
          const view = await (await fetch(API + '/catalog', {cache: 'no-store'})).json()
          if (view.ok) setCatalog({factions: view.factions ?? [], keywords: view.keywords ?? [], loading: false, error: ''})
          const seconds = typeof body.took_ms === 'number' ? (body.took_ms / 1000).toFixed(1) + 's' : ''
          setCatalogNote(`卡库已更新：v${body.catalog_version ?? '?'} · ${body.cards} 张` + (seconds ? ` · ${seconds}` : ''))
        } catch (error) {
          setCatalogNote(`卡库更新失败：${error.message}`)
        } finally {
          setCatalogBusy(false)
        }
      }
      // 插件客户端文件变化时自动刷新：改完代码不用手动重开面板。
      React.useEffect(() => {
        let live = true
        let current = ''
        const tick = async () => {
          try {
            const body = await (await fetch(API + '/client-rev', {cache: 'no-store'})).json()
            if (!live || body === null || typeof body !== 'object' || body.ok !== true) return
            if (current === '') {
              current = body.rev
              const tried = window.sessionStorage ? window.sessionStorage.getItem('ccs-client-rev') : null
              if (tried !== null && tried !== body.rev) {
                if (window.sessionStorage) window.sessionStorage.setItem('ccs-client-rev', body.rev)
                window.location.reload()
              }
              return
            }
            if (body.rev !== current) {
              current = body.rev
              if (window.sessionStorage) window.sessionStorage.setItem('ccs-client-rev', body.rev)
              window.location.reload()
            }
          } catch {
            // 查不到就等下一次
          }
        }
        tick()
        const timer = window.setInterval(tick, 3000)
        return () => { live = false; window.clearInterval(timer) }
      }, [])

      // 卡包：本机 ~/.dsh/chao-card-studio/pack.json，面板重开也还在。
      React.useEffect(() => {
        let live = true
        fetch(API + '/pack', {cache: 'no-store'})
          .then(res => res.json())
          .then(body => { if (live && body.ok) setPack(body.pack) })
          .catch(() => {})
        return () => { live = false }
      }, [])

      async function persistPack(next) {
        setPack(next)
        try {
          await fetch(API + '/pack', {
            method: 'POST', headers: {'content-type': 'application/json'},
            body: JSON.stringify({pack: next}),
          })
        } catch {
          // 存不上就先用当前界面状态。
        }
      }

      function formFromDefinition(definition) {
        const filter = definition.kind === 'counter' ? (definition.counter_filter ?? {}) : {}
        const migratedCounter = migrateCounterTriggers(definition.kind === 'counter' ? definition.counter_trigger : [], definition.kind === 'counter' ? (definition.counter_filter?.side ?? null) : null)
        const rawTriggers = definition.kind === 'counter' ? definition.counter_trigger : null
        const triggers = migratedCounter.triggers
        return {
          ...INITIAL,
          name: definition.name ?? '',
          kind: definition.kind ?? 'unit',
          unitClass: definition.unit_class ?? 'infantry',
          cost: definition.cost ?? 1,
          operationCost: definition.operation_cost ?? 1,
          attack: definition.attack ?? 1,
          health: definition.health ?? 1,
          rarity: definition.rarity ?? 'standard',
          faction: definition.faction_id ?? '',
          sin: definition.sin ?? '',
          flavor: definition.flavor_text ?? '',
          displayText: definition.display_text ?? '',
          keywords: (definition.keywords ?? []).map(entry => entry.id),
          keywordParams: Object.fromEntries((definition.keywords ?? []).map(entry => [entry.id, entry.params ?? {}])),
          // 待解放词条：把触发方式、前提和解放后变成的衍生卡还原到表单。
          liberation: (() => {
            const ref = (definition.keywords ?? []).find(entry => entry.id === LIBERATE_KEYWORD_ID)
            const ability = ref && Array.isArray(ref.abilities) ? ref.abilities[0] : null
            const effect = ability && Array.isArray(ability.effects) ? ability.effects.find(item => item && item.op === 'liberate') : null
            const trigger = ability?.trigger
            return {
              mode: trigger === 'own_counter_triggered' ? 'own_counter'
                : trigger === 'any_counter_triggered' ? 'any_counter'
                  : 'condition',
              premise: ability && ability.premise ? JSON.stringify(ability.premise) : '',
              tokenId: effect && typeof effect.token_id === 'string' ? effect.token_id : '',
            }
          })(),
          // 改旧卡时把它的衍生卡一起带进来，否则这一版会把它们丢掉。
          derivedEnabled: Array.isArray(definition.tokens) && definition.tokens.length > 0,
          tokens: (definition.tokens ?? []).map(token => ({
            token_id: token.token_id, name: token.name ?? '', kind: token.kind ?? 'unit',
            cost: token.cost ?? 1, operation_cost: token.operation_cost ?? 0,
            unit_class: token.unit_class ?? 'infantry', attack: token.attack ?? 0, health: token.health ?? 1,
            keywords: token.keywords ?? [], abilities: token.abilities ?? [],
            play_target: token.play_target ?? null, counter_trigger: token.counter_trigger ?? null,
            flavor_text: token.flavor_text ?? '', display_text: token.display_text ?? '',
            rarity: token.rarity ?? 'standard', sin: token.sin ?? '',
            abilityText: '', deck_building: token.deck_building ?? 'generated_only', source: '',
          })),
          abilities: JSON.stringify(definition.abilities ?? []),
          playTarget: JSON.stringify(definition.play_target ?? null),
          abilityText: '',
          counterTriggers: triggers,
          counterFilterSide: migratedCounter.side,
          counterFilterRow: filter.row ?? 'any',
          counterTriggers: triggers,
          counterFilterSide: filter.side ?? 'any',
          counterFilterRow: filter.row ?? 'any',
          counterFilterDirection: filter.direction ?? 'any',
        }
      }
      async function searchCard() {
        const query = loadQuery.trim()
        if (query === '') return
        setLoadBusy(true)
        setLoadError('')
        setLoadMatches([])
        try {
          const body = await (await fetch(API + '/load?query=' + encodeURIComponent(query))).json()
          if (body.ok) {
            fillLoadedCard(body)
          } else if (body.needChoice && Array.isArray(body.matches)) {
            setLoadMatches(body.matches)
          } else {
            setLoadError(body.error ?? t.editNotFound)
          }
        } catch (failure) {
          setLoadError(failure.message)
        } finally {
          setLoadBusy(false)
        }
      }

      async function loadCard(id) {
        setLoadBusy(true)
        setLoadError('')
        try {
          const body = await (await fetch(API + '/load?id=' + encodeURIComponent(id))).json()
          if (!body.ok) throw new Error(body.error ?? t.editNotFound)
          fillLoadedCard(body)
        } catch (failure) {
          setLoadError(failure.message)
        } finally {
          setLoadBusy(false)
        }
      }

      function fillLoadedCard(body) {
        setForm(formFromDefinition(body.card ?? {}))
        setReplaces(body.replaces ?? null)
        setLoadMatches([])
        setLoadQuery('')
        setResult({kind: 'idle'})
      }

      function clearEdit() {
        setReplaces(null)
        setForm(INITIAL)
        setPackEditIndex(null)
        setResult({kind: 'idle'})
        setLoadMatches([])
      }

      async function addToPack() {
        if (form.name.trim() === '') return setResult({kind: 'invalid', errors: [{message: t.needName}]})
        const editing = packEditIndex !== null ? pack.cards[packEditIndex] : null
        if (!editing && pack.cards.length >= 20) return setResult({kind: 'invalid', errors: [{message: t.packFull}]})
        setPackBusy(true)
        setPackNote('')
        try {
          const card = buildCard(form, keywordIndex)
          const replaces = editing && editing.replaces ? editing.replaces : undefined
          const checked = await (await fetch(API + '/validate', {
            method: 'POST', headers: {'content-type': 'application/json'},
            body: JSON.stringify({card, ...(replaces ? {replaces} : {})}),
          })).json()
          if (!checked.ok) {
            setResult({kind: 'invalid', errors: checked.errors ?? [{message: checked.error ?? '校验失败'}]})
            return
          }
          const entry = {...(replaces ? {replaces} : {}), card}
          const cards = editing
            ? pack.cards.map((item, index) => (index === packEditIndex ? entry : item))
            : [...pack.cards, entry]
          await persistPack({...pack, cards})
          setPackNote(editing ? t.packUpdated(form.name.trim()) : t.packAdded(form.name.trim()))
          setPackEditIndex(null)
          // 改完清空表单，避免再点「加入卡包」时又加进去一张。
          if (editing) {
            setForm(INITIAL)
            setReplaces(null)
          }
          setResult({kind: 'valid', rules: checked.rules_text, hash: checked.definition_hash})
        } catch (error) {
          setResult({kind: 'invalid', errors: [{message: error.message}]})
        } finally {
          setPackBusy(false)
        }
      }

      /** 把卡包里的某张卡载入表单，改完用 addToPack 覆盖回去。 */
      function editPackCard(index) {
        const entry = pack.cards[index]
        if (!entry) return
        setForm(formFromDefinition(entry.card ?? {}))
        setReplaces(entry.replaces ?? null)
        setMode('new')
        setPackEditIndex(index)
        setPackNote(t.packEditing(entry.card?.name ?? ''))
        setResult({kind: 'idle'})
      }

      function cancelPackEdit() {
        setPackEditIndex(null)
        setForm(INITIAL)
        setPackEditIndex(null)
        setReplaces(null)
        setPackNote('')
      }

      async function submitPackPr() {
        if (pack.cards.length === 0) return
        if (form.author.trim() === '') return setPackNote(t.packNeedAuthor)
        if (pack.name.trim() === '') return setPackNote(t.packNeedName)
        setPackBusy(true)
        setPackNote('')
        try {
          const body = await (await fetch(API + '/pack/submit', {
            method: 'POST', headers: {'content-type': 'application/json'},
            body: JSON.stringify({
              pack: {name: pack.name.trim(), description: pack.description.trim(), cards: pack.cards.map(entry => ({card: entry.card, ...(entry.replaces ? {replaces: entry.replaces} : {})}))},
              name: pack.name.trim(),
              description: pack.description.trim(),
              author: form.author.trim(),
              autoPublish,
            }),
          })).json()
          if (!body.ok) throw new Error((body.errors ?? []).map(error => error.message).join('；') || body.error || '提交失败')
          setResult({kind: 'submitted', prUrl: body.pr_url, prNumber: body.pr_number, publish: body.publish ?? null, packCount: body.card_count})
          // 提交成功后自动清空卡包，避免误把同一包再提交一次。
          setPackEditIndex(null)
          await persistPack({name: '', description: '', cards: []})
          setPackNote(t.packCleared)
        } catch (error) {
          setPackNote(`${t.publishFailed}：${error.message}`)
        } finally {
          setPackBusy(false)
        }
      }

      const sleep = ms => new Promise(resolve => window.setTimeout(resolve, ms))

      async function readVersion() {
        const body = await (await fetch(API + '/version', {cache: 'no-store'})).json()
        if (!body.ok) throw new Error(body.error ?? t.updateFailed)
        return body
      }

      async function checkForUpdates() {
        setUpdate(current => ({phase: 'checking', data: current.data}))
        try {
          setUpdate({phase: 'ready', data: await readVersion()})
        } catch (error) {
          setUpdate(current => ({phase: 'failed', data: current.data, error: error.message}))
        }
      }

      async function applyUpdate() {
        const data = update.data
        if (data === undefined) return checkForUpdates()
        const pending = data.components.filter(entry => entry.newer && entry.updatable)
        if (pending.length === 0) return checkForUpdates()
        setUpdate({phase: 'applying', data})
        for (const entry of pending) {
          try {
            const body = await (await fetch(API + '/update', {
              method: 'POST', headers: {'content-type': 'application/json'},
              body: JSON.stringify({component: entry.component}),
            })).json()
            if (!body.ok) throw new Error(body.error ?? t.updateFailed)
          } catch (error) {
            // 替换工坊自己时这条连接会断，下面等它重新起来再核对版本。
          }
          // 安装完等插件重新上线：制卡插件立刻回来，工坊自己会触发一次热重载。
          for (let attempt = 0; attempt < 20; attempt += 1) {
            await sleep(1200)
            try { await readVersion(); break } catch { /* 还没起来 */ }
          }
        }
        try {
          setUpdate({phase: 'done', data: await readVersion()})
        } catch {
          setUpdate({phase: 'done'})
        }
        window.setTimeout(() => checkForUpdates(), 5000)
      }

      const toggleKeyword = id => setForm(current => {
        const selected = current.keywords.includes(id)
        const keywords = selected
          ? current.keywords.filter(entry => entry !== id)
          : [...current.keywords, id]
        let keywordParams = current.keywordParams ?? {}
        if (!selected) {
          // 带参数的词条（重甲 X / 充能 N / 复生 N）选中时给个最小层数。
          const entry = catalog.keywords.find(item => item.id === id)
          const defaults = {}
          for (const [key, schema] of Object.entries(entry?.parameters ?? {})) {
            defaults[key] = Number.isFinite(Number(schema?.minimum)) ? Number(schema.minimum) : 1
          }
          if (Object.keys(defaults).length > 0) keywordParams = {...keywordParams, [id]: defaults}
        }
        // 第一次选中「待解放」时给个默认前提，省得空配置直接报错。
        let liberation = current.liberation ?? {mode: 'condition', premise: '', tokenId: ''}
        if (!selected && id === LIBERATE_KEYWORD_ID && !liberation.premise) {
          liberation = {...liberation, premise: JSON.stringify(LIBERATE_PRESETS[0][1])}
        }
        return {...current, keywords, keywordParams, liberation}
      })

      async function generate(answer) {
        if (form.abilityText.trim() === '') {
          return setResult({kind: 'invalid', errors: [{message: t.needAbility}]})
        }
        if (form.kind === 'counter' && counterTriggerOf(form) === null) {
          return setResult({kind: 'invalid', errors: [{message: t.counterUnsupported}]})
        }
        // 回答上一轮追问：把这一问一答并进历史，再让模型继续。
        const replied = typeof answer === 'string' && answer.trim() !== '' && clarify.question !== ''
        const rounds = replied
          ? [...clarify.rounds, {question: clarify.question, answer: answer.trim()}].slice(-6)
          : clarify.rounds
        if (replied) setClarify({rounds, question: '', answer: ''})
        setGenerating(true)
        setResult({kind: 'working'})
        try {
          const card = buildCard({...form, abilities: '[]'}, keywordIndex)
          const body = await requestAbilities({
            description: form.abilityText.trim(),
            card,
            counter: form.kind === 'counter' ? counterPartsOf(form) : null,
            replaces: replaces ?? null,
            clarifications: rounds,
          })
          if (body.ok) {
            set({
              abilities: JSON.stringify(body.abilities),
              playTarget: JSON.stringify(body.playTarget ?? null),
            })
            if (Array.isArray(body.validation_errors) && body.validation_errors.length > 0) {
              setResult({kind: 'invalid', errors: body.validation_errors.map(message => ({message}))})
            } else {
              setResult({kind: 'generated', abilities: body.abilities, playTarget: body.playTarget ?? null})
            }
            setClarify({rounds: [], question: '', answer: ''})
            setChat(current => [...current, {role: 'assistant', content: t.qaApplied}].slice(-60))
          } else if (body.needAnswer) {
            setClarify({rounds, question: body.question ?? '', answer: ''})
            setChat(current => [...current, {role: 'assistant', content: String(body.question ?? '')}].slice(-60))
            setQaOpen(true)
            setResult({kind: 'idle'})
          } else {
            setResult({kind: 'invalid', errors: [{message: body.error ?? '生成失败'}]})
          }
        } catch (error) {
          setResult({kind: 'invalid', errors: [{message: error.message}]})
        } finally {
          setGenerating(false)
        }
      }


      // 右侧「机制问答」：普通对话；如果正等着回答生成追问，则把输入当成追问回答继续生成。
      async function sendChat() {
        const text = chatInput.trim()
        if (text === '' || chatBusy || generating) return
        const nextMessages = [...chat, {role: 'user', content: text}].slice(-60)
        setChat(nextMessages)
        setChatInput('')
        if (clarify.question !== '') {
          await generate(text)
          return
        }
        setChatBusy(true)
        try {
          const card = buildCard({...form, abilities: '[]'}, keywordIndex)
          const response = await fetch(API + '/chat', {
            method: 'POST', headers: {'content-type': 'application/json'},
            body: JSON.stringify({messages: nextMessages.slice(-16), card}),
          })
          const data = await response.json().catch(() => null)
          const reply = data !== null && data.ok === true
            ? String(data.reply ?? '')
            : `（出错：${data?.error ?? '请求失败'}）`
          setChat(current => [...current, {role: 'assistant', content: reply}].slice(-60))
          if (data !== null && data.ok === true && Array.isArray(data.abilities) && data.abilities.length > 0) {
            set({
              abilities: JSON.stringify(data.abilities),
              playTarget: JSON.stringify(data.playTarget ?? null),
            })
            setChat(current => [...current, {role: 'assistant', content: t.qaApplied}].slice(-60))
          }
        } catch (failure) {
          setChat(current => [...current, {role: 'assistant', content: `（请求失败：${failure?.message ?? ''}）`}].slice(-60))
        } finally {
          setChatBusy(false)
        }
      }
      async function run(mode) {
        if (form.name.trim() === '') return setResult({kind: 'invalid', errors: [{message: t.needName}]})
        if (form.author.trim() === '') return setResult({kind: 'invalid', errors: [{message: t.needAuthor}]})
        if (form.kind === 'counter' && counterTriggerOf(form) === null) {
          return setResult({kind: 'invalid', errors: [{message: t.counterUnsupported}]})
        }
        setBusy(true)
        setResult({kind: 'working'})
        try {
          const card = buildCard(form, keywordIndex)
          if (mode === 'validate') {
            const body = await (await fetch(API + '/validate', {
              method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify({card, ...(replaces ? {replaces} : {})}),
            })).json()
            setResult(body.ok
              ? {kind: 'valid', rules: body.rules_text, hash: body.definition_hash}
              : {kind: 'invalid', errors: body.errors ?? [{message: body.error ?? '校验失败'}]})
          } else {
            const body = await (await fetch(API + '/submit', {
              method: 'POST', headers: {'content-type': 'application/json'},
              body: JSON.stringify({card, author: form.author.trim(), autoPublish, ...(replaces ? {replaces} : {})}),
            })).json()
            if (body.ok) setResult({kind: 'submitted', prUrl: body.pr_url, prNumber: body.pr_number, publish: body.publish ?? null})
            else if (body.fallback) setResult({kind: 'failed', errors: [{message: body.reason ?? '提交失败'}], link: body.submit_url})
            else setResult({kind: 'invalid', errors: body.errors ?? [{message: body.error ?? '提交失败'}]})
          }
        } catch (error) {
          setResult({kind: 'invalid', errors: [{message: error.message}]})
        } finally {
          setBusy(false)
        }
      }

      // 同一词条在目录里可能出现多条（同 id 或多条同名自定义词条），
      // 这里按 id、再按显示名去重，避免界面上出现“守护 守护”这种重复按钮。
      const keywordList = React.useMemo(() => {
        const seenIds = new Set()
        const seenNames = new Set()
        const list = []
        for (const entry of catalog.keywords) {
          if (!entry || typeof entry.id !== 'string') continue
          if (seenIds.has(entry.id)) continue
          const name = entry.name ?? entry.id
          if (seenNames.has(name)) continue
          seenIds.add(entry.id)
          seenNames.add(name)
          list.push(entry)
        }
        return list
      }, [catalog.keywords])

      const builtinKeywords = keywordList.filter(entry => /^(core|standard)\./.test(entry.id))
      const customKeywords = keywordList.filter(entry => !/^(core|standard)\./.test(entry.id))
      // 已选中、且带参数的词条（重甲 X / 充能 N / 复生 N）需要额外填层数。
      const parametricKeywords = keywordList.filter(entry => form.keywords.includes(entry.id)
        && entry.parameters !== undefined && entry.parameters !== null
        && Object.keys(entry.parameters).length > 0)
      // 「待解放」需要额外填触发前提和解放后的衍生卡。
      const liberationSelected = form.keywords.includes(LIBERATE_KEYWORD_ID)

      const renderKeywordGroup = (title, list) => list.length === 0 ? null : h('div', {style: {marginBottom: 12}},
        h('div', {style: styles.groupLabel}, title),
        h('div', {style: styles.chipWrap},
          list.map(entry => h('button', {
            key: entry.id,
            type: 'button',
            title: `${entry.name ?? entry.id} · ${entry.id}`,
            style: styles.chip(form.keywords.includes(entry.id)),
            onClick: () => toggleKeyword(entry.id),
          }, entry.name ?? entry.id))))

      const hasAbilities = form.abilities !== '' && form.abilities !== '[]'
      const isUnit = form.kind === 'unit'
      const counterMapped = form.kind === 'counter' ? counterTriggerOf(form) : null
      const counterSelected = counterSelectedOf(form)
      const counterNeedsSide = counterSelected.some(value => COUNTER_SIDE_FREE.includes(value))
      const counterNeedsRow = counterSelected.some(value => value === 'unit_attack_changed' || COUNTER_ROW_FREE.includes(value))
      const counterNeedsDirection = counterSelected.includes('unit_attack_changed')
      function toggleCounterTrigger(value) {
        const next = counterSelected.includes(value)
          ? counterSelected.filter(entry => entry !== value)
          : [...counterSelected, value]
        set({counterTriggers: next.slice(0, 8), counterManual: true})
      }
      const counterMappedLabel = counterMapped === null
        ? ''
        : (Array.isArray(counterMapped) ? counterMapped : [counterMapped])
          .map(value => COUNTER_TRIGGER_LABEL.get(value) ?? value)
          .join(' / ')

      // 按词条计价手册估算这张单位卡的「应有攻防」。
      const estimate = estimateCard(form, keywordNameById)

      const updatePending = (update.data?.components ?? []).filter(entry => entry.newer)
      const updateActionable = updatePending.filter(entry => entry.updatable)
      const updateManual = updatePending.length > 0 && updateActionable.length === 0
      const updateBusy = update.phase === 'checking' || update.phase === 'applying'

      let updateLabel = t.updateCheck
      let updateTone = 'quiet'
      if (update.phase === 'checking') {
        updateLabel = t.updateChecking
      } else if (update.phase === 'applying') {
        updateLabel = t.updateApplying
        updateTone = 'accent'
      } else if (update.phase === 'done') {
        updateLabel = t.updateDone
      } else if (update.phase === 'failed') {
        updateLabel = t.updateFailed
      } else if (update.data !== undefined) {
        if (updatePending.length === 0) {
          updateLabel = t.updateCurrent
        } else if (updateManual) {
          updateLabel = t.updateManual(updatePending[0].latest)
          updateTone = 'warn'
        } else if (updateActionable.length === 1) {
          updateLabel = t.updateTo(updateActionable[0].latest)
          updateTone = 'accent'
        } else {
          updateLabel = t.updateMany(updateActionable.length)
          updateTone = 'accent'
        }
      }

      const updateTitle = update.phase === 'failed' && typeof update.error === 'string' && update.error !== ''
        ? update.error
        : update.data === undefined
          ? t.updateCheck
          : update.data.components.map(entry => {
            const state = entry.reason === 'dev-link' ? t.updateDevHint
              : entry.reason === 'external' ? t.updateExternal
              : entry.reason === 'no-asset' ? t.updateNoAsset
              : entry.newer ? t.updateReady
              : t.updateCurrent
            return `${entry.label} ${entry.installed}${entry.newer ? ` → ${entry.latest}` : ''} · ${state}`
          }).join('\n')

      function onUpdateClick() {
        if (updateBusy) return
        if (updatePending.length === 0) return checkForUpdates()
        if (updateManual) {
          window.open(updatePending[0].page, '_blank', 'noreferrer')
          return
        }
        applyUpdate()
      }

      const qaDock = qaOpen ? h('div', {
            className: 'ccs-qa-dock',
            style: {flex: '0 0 380px', minWidth: 320, height: '100%', minHeight: 0, display: 'flex', flexDirection: 'column',
              borderRadius: 16, border: '1px solid ' + C.line, background: C.surface, overflow: 'hidden',
              boxShadow: '0 18px 60px rgba(0,0,0,.34)'},
          },
            h('div', {style: {display: 'flex', alignItems: 'center', gap: 8, padding: '12px 14px', borderBottom: '1px solid ' + C.line}},
              h('div', {style: {flex: '1 1 auto', fontSize: 12, fontWeight: 600, color: C.text}}, t.qaTitle),
              clarify.question !== '' ? h('span', {style: {fontSize: 10, color: C.warn, whiteSpace: 'nowrap'}}, t.qaAsk) : null,
              h('button', {type: 'button', style: {...styles.ghost, padding: '2px 8px'}, onClick: () => setQaOpen(false)}, '×')),
            h('div', {
              style: {flex: '1 1 auto', minHeight: 0, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 8, padding: '12px 14px'},
            },
              chat.length === 0
                ? h('div', {style: {display: 'flex', justifyContent: 'flex-start'}},
                  h('div', {style: {maxWidth: '92%', padding: '8px 10px', borderRadius: '10px 10px 10px 3px', background: 'rgba(148,163,184,.14)', border: '1px solid ' + C.line, fontSize: 12, lineHeight: 1.65, whiteSpace: 'pre-wrap', color: C.text}}, t.qaHint))
                : null,
              chat.map((message, index) => h('div', {key: 'chat' + index, style: {display: 'flex', justifyContent: message.role === 'assistant' ? 'flex-start' : 'flex-end'}},
                h('div', {style: message.role === 'assistant'
                  ? {maxWidth: '92%', padding: '8px 10px', borderRadius: '10px 10px 10px 3px', background: 'rgba(148,163,184,.14)', border: '1px solid ' + C.line, fontSize: 12, lineHeight: 1.65, whiteSpace: 'pre-wrap', color: C.text}
                  : {maxWidth: '92%', padding: '8px 10px', borderRadius: '10px 10px 3px 10px', background: 'rgba(63,142,230,.18)', border: '1px solid rgba(63,142,230,.4)', fontSize: 12, lineHeight: 1.65, whiteSpace: 'pre-wrap', color: C.text}},
                message.content))),
              chatBusy || generating ? h('div', {style: {alignSelf: 'flex-start', fontSize: 11, color: C.dim}}, t.qaGenerating) : null,
              !generating && result.kind === 'invalid' && Array.isArray(result.errors) && result.errors.length > 0
                ? h('div', {style: {alignSelf: 'stretch', fontSize: 12, color: C.bad, whiteSpace: 'pre-wrap', lineHeight: 1.6, padding: '8px 10px', borderRadius: 9, background: 'rgba(224,90,90,.10)', border: '1px solid rgba(224,90,90,.35)'}},
                  result.errors.map(error => error.message).join('\n'))
                : null),
            h('div', {style: {padding: '12px 14px', borderTop: '1px solid ' + C.line, display: 'flex', flexDirection: 'column', gap: 8}},
              h('div', {style: {display: 'flex', gap: 8, alignItems: 'flex-end'}},
                h('textarea', {
                  style: {...styles.textarea, flex: '1 1 auto', minHeight: 44, maxHeight: 130},
                  value: chatInput,
                  placeholder: clarify.question !== '' ? t.clarifyPlaceholder : t.qaChatPlaceholder,
                  onChange: event => setChatInput(event.target.value),
                  onKeyDown: event => {
                    if (event.key === 'Enter' && !event.shiftKey) {
                      event.preventDefault()
                      sendChat()
                    }
                  },
                }),
                h('button', {
                  type: 'button',
                  style: styles.button(chatInput.trim() !== '' && !chatBusy && !generating),
                  disabled: chatBusy || generating || chatInput.trim() === '',
                  onClick: sendChat,
                }, t.qaSend)),
              h('div', {style: {display: 'flex', gap: 8}},
                chat.length > 0 ? h('button', {type: 'button', style: styles.ghost, onClick: () => setChat([])}, t.qaClear) : null,
                clarify.question !== '' ? h('button', {
                  type: 'button',
                  style: styles.ghost,
                  onClick: () => setClarify(current => ({...current, question: '', answer: ''})),
                }, t.clarifyCancel) : null))) : null

      if (view === 'derived') {
        return h(DerivedPage, {form, set, onBack: () => setView('card'), t, keywords: catalog.keywords, qaDock, qaOpen, onToggleQa: () => setQaOpen(open => !open)})
      }

      return h('div', {style: styles.root},
        h('style', null, STYLE),
        h('div', {style: {display: 'flex', gap: 12, width: '100%', height: '100%', minHeight: 0, justifyContent: 'center'}},
        h('div', {className: 'ccs-card', style: {...styles.card, flex: '1 1 auto', minWidth: 0, width: 'auto'}},

          h('div', {className: 'ccs-header', style: styles.header},
            h('div', {className: 'ccs-brand', style: styles.brand}, h(LauncherIcon, {size: 20})),
            h('div', {style: styles.titleBox},
              h('div', {style: styles.title}, t.title),
              h('div', {style: styles.subtitle}, t.subtitle)),
            h('button', {
              type: 'button',
              style: {...styles.updateBtn('quiet'), opacity: catalogBusy ? 0.6 : 1, cursor: catalogBusy ? 'default' : 'pointer'},
              title: catalogNote || t.catalogRefreshHint,
              disabled: catalogBusy,
              onClick: onCatalogRefresh,
            }, catalogBusy ? t.catalogRefreshing : t.catalogRefresh),
            h('button', {
              type: 'button',
              style: {...styles.updateBtn(updateTone), opacity: updateBusy ? 0.6 : 1, cursor: updateBusy ? 'default' : 'pointer'},
              title: updateTitle,
              disabled: updateBusy,
              onClick: onUpdateClick,
            }, updateLabel),
            h('button', {
              type: 'button',
              style: {...styles.updateBtn('quiet'), cursor: 'pointer', borderColor: clarify.question !== '' ? C.warn : undefined},
              title: clarify.question !== '' ? t.qaAsk : t.qaTitle,
              onClick: () => setQaOpen(open => !open),
            }, clarify.question !== '' ? t.qaTitle + ' ●' : t.qaTitle),
            h(StatusPill, {kind: result.kind})),

          h('div', {className: 'ccs-body', style: styles.body},

            h('div', {style: {display: 'flex', gap: 8, flexWrap: 'wrap'}},
              h('button', {
                type: 'button',
                style: {...styles.button(mode === 'new'), opacity: mode === 'new' ? 1 : 0.7},
                onClick: () => { setMode('new'); setReplaces(null); setPackEditIndex(null) },
              }, t.modeNew),
              h('button', {
                type: 'button',
                style: {...styles.button(mode === 'edit'), opacity: mode === 'edit' ? 1 : 0.7},
                onClick: () => { setMode('edit'); setPackEditIndex(null) },
              }, t.modeEdit)),

            catalogNote !== '' ? h('div', {style: {fontSize: 11, color: C.faint}}, catalogNote) : null,

            mode === 'edit' ? h('div', {style: {...styles.details, padding: '12px 14px'}},
              replaces
                ? h('div', {style: {display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap'}},
                  h('div', {style: {fontSize: 12, color: C.ok}}, t.editLoaded(replaces.name ?? form.name, replaces.revision)),
                  h('button', {type: 'button', style: {...styles.ghost, marginLeft: 'auto'}, onClick: clearEdit}, t.editClear))
                : h('div', null,
                  h('div', {style: {...styles.label, marginBottom: 8}}, t.editSearch),
                  h('div', {style: {display: 'flex', gap: 8, flexWrap: 'wrap'}},
                    h('input', {
                      style: {...styles.input, flex: '1 1 220px'},
                      value: loadQuery,
                      placeholder: t.editSearchPlaceholder,
                      onChange: event => setLoadQuery(event.target.value),
                      onKeyDown: event => { if (event.key === 'Enter' && event.nativeEvent?.isComposing !== true) searchCard() },
                    }),
                    h('button', {type: 'button', style: styles.button(false), disabled: loadBusy, onClick: searchCard}, loadBusy ? t.editSearching : t.editSearch)),
                  loadMatches.length > 0 ? h('div', {style: {marginTop: 10, display: 'flex', flexDirection: 'column', gap: 6}},
                    h('div', {style: {fontSize: 11, color: C.faint}}, t.editChoice),
                    loadMatches.map(card => h('div', {
                      key: card.card_id,
                      style: {display: 'flex', alignItems: 'center', gap: 10, padding: '6px 8px', borderRadius: 8, background: C.surface2},
                    },
                      h('span', {style: styles.ellipsisText}, card.name + ' · ' + (card.author || '') + ' · v' + (card.revision ?? '')),
                      h('button', {type: 'button', style: styles.button(false), onClick: () => loadCard(card.card_id)}, t.editLoad)))) : null,
                  loadError !== '' ? h('div', {style: {marginTop: 8, fontSize: 12, color: C.bad}}, loadError) : null)) : null,

            h(Section, {title: t.sectionBasic},
              h('div', {className: 'ccs-grid', style: styles.grid},
                h(Field, {label: t.name},
                  h('input', {
                    style: styles.input, value: form.name, placeholder: '例：风暴大师',
                    onChange: event => set({name: event.target.value}),
                  })),
                h(Field, {label: t.author},
                  h('input', {
                    style: styles.input, value: form.author, placeholder: 'Kuteng-os', list: 'ccs-authors',
                    onChange: event => set({author: event.target.value}),
                    onBlur: rememberAuthorInput,
                  }),
                  h('datalist', {id: 'ccs-authors'},
                    authors.map(name => h('option', {key: name, value: name}))),
                  authors.length > 0 ? h('div', {style: {display: 'flex', gap: 6, flexWrap: 'wrap', marginTop: 6}},
                    authors.map(name => h('button', {
                      key: name,
                      type: 'button',
                      style: {
                        fontSize: 11, padding: '2px 8px', borderRadius: 999, cursor: 'pointer',
                        border: '1px solid ' + (name === form.author ? C.accent : C.line),
                        background: 'transparent', color: name === form.author ? C.accent : C.dim,
                      },
                      onClick: () => set({author: name}),
                    }, name))) : null),
                h(Field, {label: t.kind}, h('select', {
                  style: styles.input, value: form.kind, onChange: event => set({kind: event.target.value}),
                }, KINDS.map(([value, label]) => h('option', {key: value, value}, label)))),
                form.kind === 'unit' ? h(Field, {label: t.unitClass}, h('select', {
                  style: styles.input, value: form.unitClass, onChange: event => set({unitClass: event.target.value}),
                }, CLASSES.map(([value, label]) => h('option', {key: value, value}, label)))) : null,
                h(Field, {label: t.rarity}, h('select', {
                  style: styles.input, value: form.rarity, onChange: event => set({rarity: event.target.value}),
                }, RARITIES.map(([value, label]) => h('option', {key: value, value}, label)))),
                h(Field, {label: t.faction}, h('select', {
                  style: styles.input, value: form.faction, onChange: event => set({faction: event.target.value}),
                }, [h('option', {key: '', value: ''}, catalog.loading ? t.loading : t.none)]
                  .concat(catalog.factions.map(entry => h('option', {key: entry.id, value: entry.id}, entry.name))))),
                h(Field, {label: t.sin}, h('select', {
                  style: styles.input, value: form.sin, onChange: event => set({sin: event.target.value}),
                }, SINS.map(([value, label]) => h('option', {key: value, value}, label)))),
                form.kind === 'counter' ? h('div', {style: {gridColumn: '1 / -1'}},
                  h('div', {style: {display: 'flex', gap: 10, flexWrap: 'wrap', alignItems: 'flex-end'}},
                    h(Field, {label: t.counterFilterSide}, h('select', {
                      style: styles.input, value: form.counterFilterSide,
                      onChange: event => set({counterFilterSide: event.target.value}),
                    }, COUNTER_FILTER_SIDES.map(([value, label]) => h('option', {key: value, value}, label)))),
                    h(Field, {label: t.counterCategory}, h('select', {
                      style: styles.input, value: form.counterGroup,
                      onChange: event => set({counterGroup: event.target.value, counterEvent: ''}),
                    }, COUNTER_CATEGORIES.map(group => h('option', {key: group.kind, value: group.kind}, group.label)))),
                    h(Field, {label: t.counterEvent}, h('select', {
                      style: styles.input, value: form.counterEvent,
                      onChange: event => {
                        const value = event.target.value
                        set({counterEvent: value})
                        if (value !== '') {
                          const next = counterSelected.includes(value)
                            ? counterSelected
                            : [...counterSelected, value].slice(0, 8)
                          set({counterTriggers: next, counterManual: true})
                        }
                      },
                    }, [h('option', {key: '', value: ''}, t.counterPick)]
                      .concat((COUNTER_CATEGORY_EVENTS[form.counterGroup] || []).map(value => h('option', {key: value, value},
                        t.counterShorts?.[value] ?? COUNTER_TRIGGER_LABEL.get(value)))))),
                    counterNeedsRow ? h(Field, {label: t.counterFilterRow}, h('select', {
                      style: styles.input, value: form.counterFilterRow,
                      onChange: event => set({counterFilterRow: event.target.value}),
                    }, COUNTER_FILTER_ROWS.map(([value, label]) => h('option', {key: value, value}, label)))) : null,
                    counterNeedsDirection ? h(Field, {label: t.counterFilterDirection}, h('select', {
                      style: styles.input, value: form.counterFilterDirection,
                      onChange: event => set({counterFilterDirection: event.target.value}),
                    }, COUNTER_FILTER_DIRECTIONS.map(([value, label]) => h('option', {key: value, value}, label)))) : null),
                  counterSelected.length > 0 ? h('div', {style: {display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 10}},
                    counterSelected.map(value => h('div', {
                      key: value,
                      style: {display: 'flex', alignItems: 'center', gap: 6, fontSize: 11, padding: '3px 6px 3px 9px', borderRadius: 999, border: '1px solid ' + C.accent, background: 'rgba(63,142,230,.16)', color: C.accent},
                    },
                      COUNTER_TRIGGER_LABEL.get(value),
                      h('button', {type: 'button', style: {...styles.ghost, padding: '0 4px', fontSize: 12, color: C.accent}, onClick: () => toggleCounterTrigger(value)}, '×')))) : null,
                  h('div', {style: {fontSize: 11, color: C.faint, marginTop: 8, lineHeight: 1.6}}, t.counterMultiHint)) : null)),
              form.kind === 'counter' ? h('div', {
                style: {marginTop: 10, fontSize: 11, lineHeight: 1.6, color: counterMapped === null ? C.warn : C.ok},
              },
                counterMapped === null
                  ? t.counterUnsupported
                  : t.counterMaps(counterMappedLabel),
                h('div', {style: {color: C.faint, marginTop: 2}}, t.counterFilterHint)) : null,

            h(Section, {title: t.sectionStats},
              h('div', {className: 'ccs-grid', style: styles.grid},
                h(Field, {label: t.cost}, h('input', {
                  style: styles.input, type: 'number', min: 0, max: 12, value: form.cost,
                  onChange: event => set({cost: event.target.value}),
                })),
                isUnit ? h(Field, {label: t.operationCost}, h('input', {
                  style: styles.input, type: 'number', min: 0, max: 4, value: form.operationCost,
                  onChange: event => set({operationCost: event.target.value}),
                })) : null,
                isUnit ? h(Field, {label: t.attack}, h('input', {
                  style: styles.input, type: 'number', min: 0, max: 20, value: form.attack,
                  onChange: event => set({attack: event.target.value}),
                })) : null,
                // 总部不是单位，但有血量，所以防御力对 hq 保留。
                form.kind === 'unit' || form.kind === 'hq' ? h(Field, {label: t.health}, h('input', {
                  style: styles.input, type: 'number', min: 0, max: 100, value: form.health,
                  onChange: event => set({health: event.target.value}),
                })) : null)),
              estimate === null ? null : h('div', {
                style: {
                  marginTop: 10, padding: '8px 10px', borderRadius: 9,
                  background: C.surface2, border: `1px solid ${Math.abs(estimate.over) >= 2 ? C.warn : C.line}`,
                },
              },
                h('div', {style: {fontSize: 12, fontWeight: 600, color: Math.abs(estimate.over) >= 2 ? C.warn : C.ok}},
                  `${t.valueLabel}：攻+防 ${estimate.body} · 基准 ${estimate.baseline} · 词条 +${estimate.keywordTotal.toFixed(1)}`
                  + ` · 能力/条件 ${estimate.modifiers >= 0 ? '+' : ''}${estimate.modifiers.toFixed(1)}`
                  + ` · 综合 ${estimate.value.toFixed(1)} · 超出 ${estimate.over >= 0 ? '+' : ''}${estimate.over.toFixed(1)}`),
                h('div', {style: {fontSize: 11, color: C.faint, marginTop: 3, lineHeight: 1.6}},
                  (estimate.parts.length > 0 ? `词条：${estimate.parts.join('、')}。` : t.valueNoKeywords)
                  + ' '
                  + (estimate.over >= 2 ? t.valueOver((estimate.over / 2).toFixed(1))
                    : estimate.over <= -2 ? t.valueUnder((-estimate.over / 2).toFixed(1))
                      : t.valueClose)
                  + ' ' + t.valueHint)),

            h(Section, {title: t.sectionText},
              h('div', {className: 'ccs-grid', style: styles.grid},
                h(Field, {label: t.flavor},
                  h('input', {
                    style: styles.input, value: form.flavor, maxLength: 120,
                    onChange: event => set({flavor: event.target.value}),
                  }))),
              h('div', {style: {marginTop: 12}},
                h(Field, {label: t.displayText},
                  h('textarea', {
                    style: styles.textarea, value: form.displayText, maxLength: 2000,
                    onChange: event => set({displayText: event.target.value}),
                  })))),

            h(Section, {title: t.derived},
              h('div', {style: {display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap'}},
                h('label', {style: {display: 'flex', alignItems: 'center', gap: 8, fontSize: 13, cursor: 'pointer'}},
                  h('input', {
                    type: 'checkbox',
                    checked: form.derivedEnabled === true,
                    onChange: event => {
                      const on = event.target.checked
                      set({derivedEnabled: on})
                      if (on) setView('derived')
                    },
                  }),
                  h('span', null, form.derivedEnabled === true
                    ? t.derivedOn((form.tokens ?? []).length)
                    : t.derivedOff)),
                form.derivedEnabled === true ? h('button', {
                  type: 'button', style: styles.button(false), onClick: () => setView('derived'),
                }, t.derivedOpen) : null),
              h('div', {style: {...styles.hint, marginTop: 6, marginBottom: 0}}, t.derivedHint)),

            h(Section, {title: t.keywords}, 
              h('div', {style: styles.hint},
                form.keywords.length > 0
                  ? `${t.keywordHint} · ${t.selectedCount(form.keywords.length)}`
                  : t.keywordHint),
              renderKeywordGroup(t.builtin, builtinKeywords),
              renderKeywordGroup(t.custom, customKeywords),
              parametricKeywords.length > 0 ? h('div', {style: {marginTop: 2}},
                h('div', {style: styles.groupLabel}, t.keywordStack),
                h('div', {style: {display: 'flex', flexWrap: 'wrap', gap: 14, alignItems: 'center'}},
                  parametricKeywords.map(entry => {
                    const [key, schema] = Object.entries(entry.parameters)[0]
                    const stored = form.keywordParams?.[entry.id]?.[key]
                    const value = Number.isFinite(Number(stored)) ? Number(stored) : (schema?.minimum ?? 1)
                    return h('label', {key: entry.id, style: {display: 'flex', alignItems: 'center', gap: 6, fontSize: 12}},
                      h('span', null, entry.name),
                      h('input', {
                        type: 'number',
                        min: schema?.minimum ?? 1,
                        max: schema?.maximum ?? 20,
                        value,
                        style: {...styles.input, width: 76},
                        onChange: event => {
                          const next = Number(event.target.value)
                          setForm(current => ({
                            ...current,
                            keywordParams: {
                              ...(current.keywordParams ?? {}),
                              [entry.id]: {
                                ...(current.keywordParams?.[entry.id] ?? {}),
                                [key]: Number.isFinite(next) ? next : (schema?.minimum ?? 1),
                              },
                            },
                          }))
                        },
                      }))
                  }))) : null),
              liberationSelected ? h('div', {style: {marginTop: 10, padding: '10px 12px', borderRadius: 9, border: `1px solid ${C.line}`, background: C.surface2, display: 'flex', flexDirection: 'column', gap: 8}},
                h('div', {style: styles.groupLabel}, t.liberationTitle),
                h('div', {style: styles.hint}, t.liberationHint),
                h(Field, {label: t.liberationMode}, h('select', {
                  style: styles.input, value: form.liberation?.mode ?? 'condition',
                  onChange: event => set({liberation: {...(form.liberation ?? {}), mode: event.target.value}}),
                }, [
                  h('option', {key: 'condition', value: 'condition'}, t.liberationModeCondition),
                  h('option', {key: 'own_counter', value: 'own_counter'}, t.liberationModeOwnCounter),
                  h('option', {key: 'any_counter', value: 'any_counter'}, t.liberationModeAnyCounter),
                ])),
                (form.liberation?.mode ?? 'condition') === 'condition' ? h('div', null,
                  h(Field, {label: t.liberationPremise}, h('textarea', {
                    style: styles.textarea, value: form.liberation?.premise ?? '',
                    placeholder: '{"test":"compare","left":{"count_units":{"side":"ally"}},"cmp":"gte","right":1}',
                    onChange: event => set({liberation: {...(form.liberation ?? {}), premise: event.target.value}}),
                  })),
                  h('div', {style: {display: 'flex', gap: 8, flexWrap: 'wrap'}},
                    LIBERATE_PRESETS.map(([label, premise]) => h('button', {
                      key: label, type: 'button', style: styles.ghost,
                      onClick: () => set({liberation: {...(form.liberation ?? {}), premise: JSON.stringify(premise)}}),
                    }, label)))) : null,
                form.derivedEnabled === true
                  ? h(Field, {label: t.liberationForm}, h('select', {
                    style: styles.input, value: form.liberation?.tokenId ?? '',
                    onChange: event => set({liberation: {...(form.liberation ?? {}), tokenId: event.target.value}}),
                  }, [h('option', {key: '', value: ''}, t.liberationNone)]
                    .concat((form.tokens ?? []).map(token => h('option', {key: token.token_id, value: token.token_id}, (token.name || '(未命名)') + ' · ' + token.token_id)))))
                  : h('div', {style: styles.hint}, t.liberationNeedDerived)) : null,

            h(Section, {title: t.sectionAbilities},
              h('div', {style: styles.hint}, t.abilitiesHint),
              h('textarea', {
                style: styles.textarea, value: form.abilityText, placeholder: '部署时对所选敌方单位造成 2 点伤害',
                onChange: event => set({abilityText: event.target.value}),
              }),
              h('div', {style: {display: 'flex', gap: 10, marginTop: 10, alignItems: 'center', flexWrap: 'wrap'}},
                h('button', {
                  type: 'button', style: styles.button(false), disabled: generating,
                  onClick: generate,
                }, generating ? t.generating : t.gen),
                hasAbilities ? h('button', {
                  type: 'button', style: styles.ghost,
                  onClick: () => set({abilities: '[]', playTarget: 'null'}),
                }, t.clearAbilities) : null),
              h('div', {style: {fontSize: 11, color: C.faint, marginTop: 6, lineHeight: 1.6}}, t.clarifyHint),
              hasAbilities ? h('details', {style: {...styles.details, marginTop: 10}},
                h('summary', {style: styles.summary}, t.generatedDetails),
                h('pre', {style: {...styles.scrollBox, marginTop: 8, marginBottom: 0}}, form.abilities),
                form.playTarget !== 'null' ? h('div', {style: {marginTop: 6, fontSize: 11, color: C.faint}}, '出牌目标：' + form.playTarget) : null) : null,
              catalog.error !== '' ? h('div', {style: {marginTop: 10, fontSize: 12, color: C.bad}}, catalog.error) : null),

            mode === 'new' ? h(Section, {title: t.packTitle},
              h('div', {style: styles.hint}, t.packHint),
              h('div', {className: 'ccs-grid', style: styles.grid},
                h(Field, {label: t.packName}, h('input', {
                  style: styles.input, maxLength: 32, value: pack.name,
                  onChange: event => persistPack({...pack, name: event.target.value}),
                })),
                h(Field, {label: t.packDescription}, h('input', {
                  style: styles.input, maxLength: 300, value: pack.description,
                  onChange: event => persistPack({...pack, description: event.target.value}),
                }))),
              pack.cards.length === 0
                ? h('div', {style: {...styles.hint, marginTop: 8}}, t.packEmpty)
                : h('div', {style: {marginTop: 8, display: 'flex', flexDirection: 'column', gap: 6}},
                  pack.cards.map((entry, index) => h('div', {
                    key: (entry.card && entry.card.name ? entry.card.name : 'card') + index,
                    style: {display: 'flex', alignItems: 'center', gap: 10, padding: '6px 8px', borderRadius: 8, background: C.surface2, border: packEditIndex === index ? '1px solid ' + C.accent : '1px solid transparent'},
                  },
                    h('span', {style: styles.ellipsisText}, (index + 1) + '. ' + ((entry.card && entry.card.name) || '') + ' · ' + ((entry.card && entry.card.cost) ?? '') + ' 费'),
                    h('button', {
                      type: 'button', style: styles.ghost,
                      onClick: () => editPackCard(index),
                    }, t.packEdit),
                    h('button', {
                      type: 'button', style: styles.ghost,
                      onClick: () => {
                        if (packEditIndex === index) setPackEditIndex(null)
                        else if (packEditIndex !== null && packEditIndex > index) setPackEditIndex(packEditIndex - 1)
                        persistPack({...pack, cards: pack.cards.filter((item, position) => position !== index)})
                      },
                    }, t.packRemove)))),
              packEditIndex !== null
                ? h('div', {style: {marginTop: 8, fontSize: 12, color: C.accent, display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap'}},
                  h('span', null, t.packEditing(pack.cards[packEditIndex]?.card?.name ?? '')),
                  h('button', {type: 'button', style: styles.ghost, onClick: cancelPackEdit}, t.packCancelEdit))
                : null,
              h('div', {style: {display: 'flex', alignItems: 'center', gap: 12, marginTop: 10, flexWrap: 'wrap'}},
                h('span', {style: {fontSize: 11, color: C.faint}}, t.packCount(pack.cards.length)),
                h('button', {
                  type: 'button', style: styles.button(true),
                  disabled: packBusy || pack.cards.length === 0,
                  onClick: submitPackPr,
                }, packBusy ? t.packSubmitting : t.packSubmit)),
              packNote !== '' ? h('div', {style: {marginTop: 6, fontSize: 12, color: C.warn}}, packNote) : null) : null),

          h('div', {className: 'ccs-footer', style: styles.footer},
            h(ResultBlock, {result, t}),
            h('label', {
              style: {display: 'flex', alignItems: 'center', gap: 8, fontSize: 12, color: C.dim, cursor: 'pointer', flexWrap: 'wrap'},
              title: t.autoPublishHint,
            },
              h('input', {
                type: 'checkbox',
                checked: autoPublish,
                disabled: busy,
                onChange: event => toggleAutoPublish(event.target.checked),
              }),
              h('span', null, t.autoPublish),
              h('span', {style: {color: C.faint, fontSize: 11}}, t.autoPublishHint)),
            h('div', {style: styles.actions},
              h('button', {type: 'button', style: styles.button(true), disabled: busy, onClick: () => run('validate')}, busy ? t.working : t.validate),
              packEditIndex !== null
                ? h('button', {type: 'button', style: styles.button(false), disabled: packBusy, onClick: addToPack}, packBusy ? t.packAdding : t.packSaveEdit)
                : mode === 'new'
                  ? h('button', {type: 'button', style: styles.button(false), disabled: packBusy, onClick: addToPack}, packBusy ? t.packAdding : t.packAdd)
                  : h('button', {type: 'button', style: styles.button(false), disabled: busy, onClick: () => run('submit')}, t.submit),
              h('button', {
                type: 'button',
                style: styles.ghost,
                disabled: busy,
                onClick: () => {
                  setForm(INITIAL)
                  setPackEditIndex(null)
                  setResult({kind: 'idle'})
                  // 重置也把本机草稿清掉，下次打开是空表单。
                  fetch(API + '/draft', {
                    method: 'POST', headers: {'content-type': 'application/json'},
                    body: JSON.stringify({draft: null}),
                  }).catch(() => {})
                },
              }, t.reset)))),

          qaDock,


        ))
    }

    function LauncherIcon(owner = {}) {
      const size = owner.size ?? 16
      return h('svg', {viewBox: '0 0 64 64', width: size, height: size, 'aria-hidden': true, style: {display: 'block'}},
        h('rect', {x: 6, y: 10, width: 34, height: 44, rx: 6, fill: '#247bbf'}),
        h('rect', {x: 24, y: 18, width: 34, height: 44, rx: 6, fill: '#f2b134', opacity: 0.92}),
        h('path', {d: 'M41 30v20M31 40h20', stroke: '#3a2a08', strokeWidth: 5, strokeLinecap: 'round'}))
    }

    return {
      inject: ['slots'],
      apply(ctx) {
        // 左侧栏的入口图标：这个 id 对应的就是下面的 main 面板，点击由侧栏自己处理。
        ctx.slots.inject('sidebar.panellist', () => ctx.slots.register({
          name: 'sidebar.panellist', id: PANEL_ID, order: 20, label: () => t.title,
        }, owner => h(LauncherIcon, {size: owner?.size ?? 16})))

        // 主面板：左侧栏图标点开后占满中间区域。
        ctx.slots.inject('main', () => ctx.slots.register({
          name: 'main', key: PANEL_ID, locale: 'chao-card-studio',
        }, Studio))
      },
    }
  },
})

