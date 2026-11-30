# 战斗特效与音效

对局中的攻击、受击、部署、阵亡、增益、指令卡等时机都会播放特效和音效。卡牌可以为这些时机换成自己的音效和特效。特效纯属表现：不影响结算，也不拖慢操作（动画结束前就可以继续行动）。

玩家可以在“设置 → 音频”里把“战斗特效”设为高、低或关。“低”会减半粒子，并关闭折射和震屏；手机默认为低。关闭“界面动效”时，特效也会一起关闭。

## 音效：用预设或自己上传

卡牌的 `media.sounds` 按时机设置音效。可设置的时机有：`select`、`draw`、`play`、`attack`、`move`、`damage`、`heal`、`death`、`trigger`。每个时机可以写成下面两种之一：

- 上传音效的哈希（64 位十六进制）；
- 内置预设：`"builtin:<名称>"`。

```json
"media": {"sounds": {"attack": "builtin:cannon", "death": "builtin:explosion_large"}}
```

不设置时，游戏按兵种和时机选默认音效：

| 时机 | 默认 |
| --- | --- |
| 攻击 | 步兵：步枪；坦克：坦克炮；炮兵：火炮；战斗机：机枪；轰炸机：炸弹 |
| 受伤 | 1–2 点：原受击声；3–5 点：小爆炸；6 点及以上：爆炸；总部：大爆炸 |
| 阵亡 | 载具：大爆炸；其他：原阵亡声 |
| 部署 | 坦克、炮兵：机械；其他：原部署声；召唤和衍生：召唤 |
| 状态 | 增益：增益；减益、压制：减益；获得重甲：金属撞击；守护、总部加固：护盾；老兵：铜锣 |

### 预设列表

| 名称 | 说明 | 名称 | 说明 |
| --- | --- | --- | --- |
| `rifle` | 步枪 | `explosion_heavy` | 巨型爆炸 |
| `pistol` | 手枪 | `bomb` | 炸弹 |
| `machine_gun` | 机枪 | `shell_impact` | 炮弹命中 |
| `musket` | 火药枪 | `metal_hit` | 金属撞击 |
| `cannon` | 坦克炮 | `slam` | 重击 |
| `artillery` | 火炮 | `machine` | 机械 |
| `heavy_gun` | 重炮 | `shield` | 护盾 |
| `rocket` | 火箭 | `power_up` | 增益 |
| `laser` | 激光 | `power_down` | 减益 |
| `explosion_small` | 小爆炸 | `zap` | 电击 |
| `explosion` | 爆炸 | `teleport` | 传送 |
| `explosion_large` | 大爆炸 | `summon` | 召唤 |
| `gong` | 铜锣 | `firework` | 礼花 |

使用预设的卡需要游戏 0.17.0 及以上版本。

## 特效

不设置时，游戏按兵种、伤害大小和阵营自动选择内置特效。例如：

- 炮兵：炮弹走抛物线落地后爆炸；
- 轰炸机：从上方投下炸弹；
- 指令卡：显示旋转法阵；
- 受到 6 点以上伤害：爆炸会带冲击波和震屏。

### 卡牌自定义特效

卡牌和衍生卡的 `media.effects` 按时机指定特效，指定后替换这个时机的默认特效，其他时机不变。

| 时机 | 何时播放 | 播放在 |
| --- | --- | --- |
| `play` | 指令、场地或反制卡打出时 | 展示的卡牌 |
| `deploy` | 单位部署或被召唤时 | 这个单位 |
| `attack` | 这个单位发起攻击时 | 从它到目标（弹道层从它飞向目标） |
| `hit` | 这个单位受到伤害时 | 这个单位 |
| `heal` | 这个单位恢复防御时 | 这个单位 |
| `death` | 这个单位阵亡或被消灭时 | 这个单位 |
| `trigger` | 这个单位的能力触发时 | 这个单位 |

每个时机可以写成下面两种之一：

- 内置特效：`"builtin:<名称>"`，名称见下表；
- 自定义配方：配方文件的 SHA-256（64 位小写十六进制）。

```json
"media": {"effects": {"attack": "builtin:attack_tank", "death": "3f0c…（64 位哈希）"}}
```

增益、减益、老兵、获得词条等状态变化始终使用内置特效。

使用 `media.effects` 的卡需要游戏 0.18.0 及以上版本。

### 内置特效

| 名称 | 说明 | 名称 | 说明 |
| --- | --- | --- | --- |
| `attack_infantry` | 步兵射击 | `deploy_air` | 空中进场 |
| `attack_tank` | 坦克炮击 | `summon` | 召唤 |
| `attack_artillery` | 炮兵炮击 | `buff` | 增益 |
| `attack_fighter` | 战斗机扫射 | `debuff` | 减益 |
| `attack_bomber` | 轰炸机投弹 | `shield` | 守护 |
| `attack_generic` | 攻击 | `armor` | 装甲 |
| `hit_small` | 轻伤 | `poison` | 剧毒 |
| `hit_medium` | 中伤 | `suppress` | 压制 |
| `hit_large` | 重伤 | `keyword` | 获得词条 |
| `hit_hq` | 总部受击 | `veteran` | 老兵 |
| `heal` | 修复 | `trigger` | 能力触发 |
| `death_unit` | 阵亡 | `hq_fortify` | 总部加固 |
| `death_vehicle` | 载具击毁 | `order_friendly` | 友方指令 |
| `deploy_friendly` | 友军部署 | `order_enemy` | 敌方指令 |
| `deploy_enemy` | 敌军部署 | `counter` | 反制 |
| `deploy_heavy` | 重型落地 | `field` | 场地 |

### 自定义配方

配方格式为 `chao-vfx-v1`，是纯数据，不能包含着色器或脚本代码。一个配方由 1–12 层组成，每层在 `at` 秒时开始：

```json
{"format":"chao-vfx-v1","name":"紫焰","layers":[
  {"type":"shader","preset":"ring","life":0.4,"color":"#b060ff"},
  {"type":"particles","texture":"flame_02","amount":30,"lifetime":0.7,"speed":[60,220],"colors":["#ffffff","#b060ff","#40008000"]}
]}
```

**上限**：每层粒子 1–256 个，全部粒子合计不超过 1200 个（弹道的拖尾和命中层按弹数计），总时长不超过 2.5 秒（包括弹道飞行和命中层），命中层最多 8 层。手机默认“低”画质会减半粒子并关闭震屏和折射。

**所有层通用**

| 字段 | 取值 |
| --- | --- |
| `type` | `particles`（粒子）、`shader`（内置着色器）、`projectile`（弹道）、`shake`（震屏） |
| `at` | 开始时间，0–2 秒 |
| `anchor` | `target`（默认，时机所在的卡）、`source`（攻击方）、`board`（战场中心）；`impact` 只用于弹道的命中层 |
| `offset` | `[x, y]`，-400–400 像素 |

**粒子层**（`texture` 和 `amount` 必填）

| 字段 | 取值 |
| --- | --- |
| `texture` | 程序贴图 `dot` `glow` `spark` `ember` `smoke` `ring` `shard` `star` `plus` `bubble` `debris` `streak`，或 Kenney 粒子贴图（`circle_01`–`05`、`dirt_01`–`03`、`fire_01`–`02`、`flame_01`–`06`、`flare_01`、`light_01`–`03`、`magic_01`–`05`、`muzzle_01`–`05`、`scorch_01`–`03`、`scratch_01`、`slash_01`–`04`、`smoke_01`–`10`、`spark_01`–`07`、`star_01`–`09`、`symbol_02`、`trace_01`–`07`、`twirl_01`–`03`） |
| `amount` | 1–256 |
| `lifetime` | 每个粒子存在多久，0.05–2 秒，默认 0.5 |
| `emit` | 在多长时间内发完，0–1.5 秒，默认 0（一次喷出） |
| `explosiveness` | 0–1 |
| `shape` | 发射形状：`point`、`circle`、`ring`、`rect`、`card`（卡牌轮廓） |
| `radius` / `extents` | 圆和环的半径 0–400；矩形的 `[宽, 高]` 0–800 |
| `direction` / `spread` | 发射方向 `[x, y]`（-1–1）；散开角度 0–180 |
| `speed` / `damping` / `radial` | 速度、减速、径向速度，都是 `[最小, 最大]` |
| `gravity` | `[x, y]`，-3000–3000 |
| `scale` / `curve` | 大小 `[最小, 最大]`（0.02–32）；大小随寿命变化：`flat`、`shrink`、`grow`、`pulse`、`pop` |
| `colors` | 1–6 个 `#rrggbb` 或 `#rrggbbaa`，随寿命渐变 |
| `blend` | `add`（发光叠加）或 `mix` |
| `angle` / `spin` | 初始角度和旋转速度，`[最小, 最大]` |
| `align` / `aim` | 粒子朝运动方向；朝攻击方向发射 |

**着色器层**（`preset` 必填）：`preset` 为 `ring`（光环）、`flash`（闪光）、`shockwave`（冲击波）、`beam`（光束）、`aura`（光柱）、`sigil`（法阵）、`glow`（描边）；另有 `life`（0.05–2 秒）、`radius`（4–600）、`width`（0–1）、`color`、`color2`、`strength`（0–2）、`spin`（-8–8）。

**弹道层**：`path` 为 `line`、`arc`、`drop`（从上方落下）；`travel` 飞行时间 0.03–1.5 秒；`count` 1–8 发，`interval` 间隔 0–0.4 秒；`jitter`（0–80）、`arc`（-400–400）、`texture`、`size`（2–96）、`color`、`blend`；`trail` 是拖尾粒子（不能写 `type`、`at`、`anchor`、`offset`、`emit`、`shape`、`radius`、`extents`）；`impact` 是命中时播放的 1–8 层，不能再有弹道。

**震屏层**：`strength` 0–24，`life` 0.05–1 秒。

内置特效的配方都在 `data/vfx/builtin.json`（由 `tools/vfx/builtin.mjs` 生成），可以照着改。

### 提交和下载

- **制卡插件**：直接把配方对象写在 `media.effects.<时机>` 上。校验通过后，卡里只保存配方的哈希。打包时配方另存为 `effect-<哈希>.json`，和卡包放在同一个文件夹，一起提交。插件的 `chao_effects` 工具可以列出内置特效、取出配方、校验配方。
- **游戏导入卡包**：同一文件夹里的 `effect-*.json` 会一起导入，本地试玩就能看到。
- **校验**：PR 校验会检查每个特效文件：
  - 文件名里的哈希必须与内容一致；
  - 内容必须是紧凑 JSON，且是合法配方；
  - 每个文件都要被卡包里的卡用到；
  - 一个卡包最多 24 个特效。
- **入库和下载**：入库后配方保存为 `data/effects/<哈希>.json`。玩家第一次遇到这张卡时自动下载，进度显示在下载面板里（“卡牌特效”）。下载完成前，这个时机先播放默认特效，不会让对局等待。
- **卡牌网站**：编辑器可以为每个时机选内置特效。自定义配方请用制卡插件制作。

## 素材来源

- 粒子贴图：Kenney Particle Pack，CC0。文件在 `assets/vfx`，授权说明在同一目录。
- 预设音效：Kenney Sci-Fi Sounds 与 Digital Audio，以及 OpenGameArt 上的多个 CC0 音效包。逐条来源见 `assets/audio/CREDITS.txt`，生成脚本是 `tools/audio/build_presets.mjs`。
