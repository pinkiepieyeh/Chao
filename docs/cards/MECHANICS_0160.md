# 0.16.0 新增机制

本页对应 GitHub issue #175 #184。旧版本客户端不认识这些写法，使用它们的卡需要 0.16.0 及以上版本。

## 清除获得的属性增益（#184）

新操作 `remove_extrinsic_stats`：只清除单位**获得的**攻击力、防御力增益（或减益），不碰词条、能力和光环。

```json
{"op":"remove_extrinsic_stats","target":"chosen","durations":["battle","end_of_turn"],"keep_capacity":true,"clear_stacks":false}
```

| 字段 | 取值 | 说明 |
| --- | --- | --- |
| `target` | 与 `remove_keyword` 相同（`self`、`chosen`、`all_enemy_units`、`selected_units` 等） | 作用对象 |
| `durations` | `battle`、`end_of_turn`、`match` 任意组合；省略或 `["all"]` 为全部 | 清除哪些期限的增益。`end_of_turn` 包括所有限时增益（本回合、到下个回合开始/结束） |
| `keep_capacity` | `true`（默认）/ `false` | `true`：防御上限保持清除前的数值；`false`：攻击力、防御力和上限都回到卡面值 |
| `clear_stacks` | `false`（默认）/ `true` | 是否同时清除获得的层数（重甲、充能、自定义层） |

**会清除的：** 属性修改、设定攻击力、交换攻防这类属性层，包括跨区域强化带来的本局永久层（清除后不会在下次部署时回来）。

**不会清除的：**

- 词条、能力、攻击次数、行动费、战斗伤害规则；
- 光环和场地效果（清除后照常重新计算）；
- 山地、动员等词条自带的加成；
- 卡面自带的层数（如重甲词条给的重甲），即使 `clear_stacks: true` 也保留。

**当前防御力：** 清除后的当前防御力取“清除前的当前防御力”与“清除后的满值”中较小的一个。这个效果不会回复防御，也不会单独把单位打死。

- 例 1：2/3 的单位获得 +0/+4，变成 7 防御。用默认写法清除后，上限仍为 7，当前为 3；之后的修复可以回满到 7。
- 例 2：同一单位受到 5 点伤害（剩 2）后，用 `keep_capacity: false` 清除，结果是上限 3、当前 2。

清除属性增益是一次性效果，不能作为持续光环（`while_active`）。

## 抽一张费用更高的牌（#175）

`transfer_card` 的 `filter` 新增 `"cost_above_discarded": true`：只取费用**高于**同一效果组刚弃掉的那张牌的卡。比较的是两张卡的卡面费用。

- 要求同一效果组里，在它之前有一次 `discard` 恰好弃 1 张。抉择分支里的弃牌也算。
- 没弃掉牌（手牌为空），或者没有更贵的牌时，这个效果不生效。

《好高骛远》的第二项抉择：

```json
{"label":"弃牌换更高费用","effects":[
  {"op":"discard","player":"owner","amount":1,"selection":"chosen"},
  {"op":"transfer_card","source":"deck","destination":"hand","mode":"move","selection":"random","amount":1,"filter":{"cost_above_discarded":true}}]}
```
