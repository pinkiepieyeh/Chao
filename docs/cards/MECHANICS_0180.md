# 0.18.0 新增机制：前缀、等级、玩家计数器与收容失效

本页的机制最初为 L 公司阵营设计，但写法是通用的，任何阵营都可以用。旧版本客户端不认识这些写法，使用它们的卡需要 0.18.0 及以上版本。

## 前缀

卡牌和衍生卡可以写 `prefixes`：1–3 个前缀，每个 1–8 个字，例如 `["异想体"]`、`["E.G.O."]`、`["员工"]`。

```json
"prefixes": ["异想体", "黑森林"]
```

- 卡面在卡图左上方显示前缀；卡库详情、悬停说明里也会写出来。
- 前缀本身没有规则效果，只用来筛选：
  - 单位筛选 `unit_filter`：`prefix`（带有该前缀）、`without_prefix`（不带该前缀）；
  - 卡牌筛选（抽牌、检索、手牌费用、打出费用、开发等的 `filter`）：`prefix`；
  - 指定目标 `play_target` 和能力的 `target`：`prefix`；
  - 场上计数 `count_units`：`prefix`。

## 等级

卡牌和衍生卡可以写 `level`（1–5）和 `level_style`：

| level_style | 显示 |
| --- | --- |
| `roman`（默认） | I、II、III、IV、V |
| `risk` | ZAYIN、TETH、HE、WAW、ALEPH |

等级显示在卡面左上角的小方块里。等级和费用、稀有度分别填写，互不影响。

- 读取：`{"unit_stat":{"target":"chosen","stat":"level"}}`，没写等级的单位读 0。
- 筛选：`unit_filter` 和 `play_target` / 能力 `target` 可写 `min_level`、`max_level`（1–5）。例如 E.G.O. 指令只能选 III 级以上的员工：

```json
"play_target": {"side":"ally","row":"any","prefix":"员工","min_level":3}
```

## 光之种

前缀「光之种」是 L 公司机制的开关：

- **组牌前提**：牌组里有任何带「异想体」前缀的卡时，必须同时携带至少一张带「光之种」前缀的卡，否则牌组不能用于对战。组牌过程中不拦截，牌组凑满 40 张时检查。
- **开局激活**：携带「光之种」的玩家，对局一开始就有「逆卡巴拉」计数器，初始 3 点，战场上显示计数器面板。没带的玩家没有这个计数器（卡牌效果第一次改动它时才出现，按效果写的 initial 起算）。
- 《不完全的光之种》等变体只要也带「光之种」前缀，同样算数。

## 玩家计数器

计数器属于玩家，不属于单位。双方各有自己的一份，同名的计数器互不相通。数值 0–99，双方都能看到。战场上每位玩家的指挥点上方有单独的计数器面板：圆点表示剩余点数（以初始值为满），点数降到 1 变黄，归零或收容失效进行中变红；其他计数器（如「事故成果」）写在面板底部。

```json
{"op":"modify_player_counter","player":"owner","counter":"逆卡巴拉","amount":-1,"initial":3}
{"op":"set_player_counter","player":"owner","counter":"逆卡巴拉","amount":3}
```

- `counter`：计数器名称，1–16 个字。
- `amount`：`modify` 为 -9…9（不能为 0），也可以用数值来源；`set` 为 0–99。
- `initial`（0–99，默认 0）：这个计数器本局还没出现过时，先设为 `initial` 再增减。所以“初始 3 点，每次 −1”写一个效果即可。
- 减到 0 以下按 0 算；已经是 0 时再减不会变化，也不会再次归零。
- 读取：`{"player_counter":{"player":"owner","counter":"逆卡巴拉"}}`，可用于条件和数值。没出现过的计数器读 0。

### 归零时（at_zero）

`modify_player_counter` 可以带 `at_zero`：这次增减**把计数器从大于 0 变成 0** 时执行。

```json
{"op":"modify_player_counter","player":"owner","counter":"逆卡巴拉","amount":-1,"initial":3,
 "at_zero":[
   {"premise":{"test":"compare","left":{"stack_count":{"target":"self","stack":"赐福"}},"cmp":"gte","right":12},
    "effects":[{"op":"breach","token_id":"white_night"}]},
   {"effects":[{"op":"breach","pool":{"player":"owner","filter":{"prefix":"异想体"}}}]}
 ]}
```

- 1–3 个分支，从上到下取**第一个**满足 `premise` 的分支执行（不写 `premise` 就是总满足）。每个分支 1–4 个效果。
- 先把引发归零的这次行动结算完（包括这个能力剩下的效果和随后的阵亡），再执行分支。
- 分支里不能再写 `at_zero`。

## 收容失效（breach）

```json
{"op":"breach","token_id":"white_night"}
{"op":"breach","pool":{"player":"owner","filter":{"prefix":"异想体"}}}
```

- **召唤谁**：
  - `token_id`：定向召唤本卡的一个衍生单位。
  - `pool`：从起始牌组里随机一张符合 `filter` 的**单位**卡（同名只算一次）。`player: owner` 只看触发方的牌组，`both` 看双方的。
  - 两者必须且只能写一个。
- **触发方**：`player`，默认 `owner`（效果拥有者）。
- **找落点**：
  1. 先看前线：前线上没有对手的“异想体”单位，且留下的单位少于 5 个，就落到前线。
  2. 否则看触发方的后援线：留下的单位少于 4 个，就落到后援线。
  3. 都不行就取消这次召唤。
- **突破清场**：落点阵线上所有不带前缀“异想体”的单位被消灭，不分敌我。庇护照常能挡。清场后如果位置仍然不够，或前线上还有对手的单位，也取消召唤。
  - 想保留别的前缀，可以写 `spare_prefix`，默认是“异想体”。
- **召唤成功**：失控单位进场，同组后面的效果可以用 `summoned` 指它。
- **召唤取消**：同组后面的效果不再结算，计数器回到初始值。

一次收容失效只召唤一只。

### 失控单位

收容失效召唤的单位处于**失控**状态，算作触发方的单位，放在触发方一侧，但是：

- 触发方不能操作它：不能命令它攻击、移动，也不能发动它的主动能力。
- 双方都可以攻击它，触发方攻击它时不受守护限制、不触发对手的反制。
- 它在前线时，前线算作触发方占据：对手不能推进到前线，要用后援线的单位或炮兵、飞机镇压它。
- **每个回合结束时**（双方的回合都算），所有失控单位按当前攻击力从高到低依次行动，攻击力相同时随机。被召唤的那个回合结束时就会第一次行动。每只：
  1. **前进**：在后援线时，如果可以按常规规则推进到前线，就推进（不花费指挥点）。
  2. **选目标**：
     - 在前线时，前线和双方后援线上的单位都可以是目标；
     - 在后援线时，可以选前线和自己所在后援线上的单位；
     - 不选自己和其他失控单位，也不选总部。
  3. **行动**：照常交战，有反击。

  这些自动行动不算主动行动，不触发“主动行动完成后”。

卡牌（或衍生卡）可以写 `rampage` 改写失控时的行为，只对单位有效：

```json
"rampage": {"target":"lowest_health","action":"attack","reward_token":"ego_justitia"}
```

| 字段 | 取值 |
| --- | --- |
| `target` | `highest_attack`（默认）：攻击力最高；`lowest_health`：当前防御最低 |
| `action` | `attack`（默认）：交战；`halve_health`：把目标当前防御减半，向上取整，最低为 1，不交战；`strike_supports`：在前线时，伤害双方后援线上攻击力最高的单位各一个，伤害为 `amount`（1–10），不在前线时照常交战 |
| `amount` | 只用于 `strike_supports` |
| `reward_token` | 本卡的一个衍生卡。失控时被消灭，**击杀方**（造成致命伤害或消灭它的一方）获得这张卡 |

例如：

- 大鸟：`{"target":"lowest_health"}`；
- 白夜：`{"action":"halve_health"}`；
- 终末鸟：`{"action":"strike_supports","amount":2}`。

单位筛选 `unit_filter` 可写 `"rampant": true / false`；条件可写 `{"test":"unit_state","target":"self","state":"is_rampant"}`。

### 事故

每次成功的收容失效是一场事故，归触发方。

- **事故成果**：以下两种情况之一先发生时，触发方的计数器“事故成果”+1，并触发 `own_accident_resolved`（单位和总部可以监听）。每场事故最多记一次。
  - 这场事故的失控单位全部离场（被镇压）；
  - 触发方最后一个非失控单位被这场事故消灭（清场或失控单位造成）。
- **E.G.O. 奖励**和事故成果分开算：对手击杀了失控单位，E.G.O. 归对手，事故成果仍归触发方。
- **计数器恢复**：事故的失控单位全部离场后，引发这场事故的计数器回到它的初始值。事故进行期间计数器停在 0，再减也不会再次归零。

## 其他小扩展

| 写法 | 说明 |
| --- | --- |
| `transform` 加 `"keep_state": true` | 变形后保留已受伤害、本回合已用攻击次数和已移动状态 |
| 数值来源 `{"stat":"healed_units"}` | 本组效果到目前为止实际恢复了防御（回复量大于 0）的单位数 |
| `modify_hand_cost` 加 `min_cost`（0–20） | 这次减费不会把费用降到 `min_cost` 以下；本来就低于它的牌不受影响 |

## 示例：L 公司

- 受控异想体：`after_action` 时 `modify_player_counter` 逆卡巴拉 −1（`initial: 3`），`at_zero` 从起始牌组的“异想体”里随机失效。
- 《3月27日的避难所》：`on_damaged` 时同样 −1。
- 《1.76 兆赫》：`own_turn_start` 时 +1，加前提“自身未失控”。
- 《疫医》：先 `heal` 双方单位，再 `modify_stacks` 自身“赐福” + `{"stat":"healed_units"}`，再计数器 −1。`at_zero` 第一分支是“赐福 ≥ 12 → 定向召唤白夜”。
- 三鸟：`at_zero` 第一分支的前提为 `count_units`（`side: ally`，`prefix: 黑森林`，`distinct_by: name`）≥ 2，效果为召唤终末鸟，再 `remove` 己方“黑森林”单位。召唤取消时，后面的移除不会结算。
- 脑啡肽：指令，`modify_hand_cost`，`selection: chosen`，`filter.prefix: "E.G.O."`，`cost_delta: -1`，`min_cost: 1`。
- E.G.O. 指令：`play_target` 选“员工”，用 `transform` 加 `keep_state: true` 变成对应单位。
