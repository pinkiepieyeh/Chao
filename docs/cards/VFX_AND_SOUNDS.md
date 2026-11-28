# 战斗特效与音效

对局中的攻击、受击、部署、阵亡、增益、指令卡等时机都会播放特效和音效。特效纯属表现：不影响结算，也不拖慢操作（动画结束前就可以继续行动）。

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

目前所有时机都使用内置特效，会按兵种、伤害大小和阵营自动选择。例如：

- 炮兵：炮弹走抛物线落地后爆炸；
- 轰炸机：从上方投下炸弹；
- 指令卡：显示旋转法阵；
- 受到 6 点以上伤害：爆炸会带冲击波和震屏。

卡牌自定义特效会在后续版本开放。

特效配方的格式是 `chao-vfx-v1`，内置特效都写在 `data/vfx/builtin.json`，由 `tools/vfx/builtin.mjs` 生成。

配方是纯数据，不能包含着色器或脚本代码。一个配方由若干层组成，每层是以下一种：

- 粒子；
- 内置着色器（光环、闪光、冲击波、光束、光柱、法阵、描边）；
- 弹道；
- 震屏。

数量、时长和粒子总数都有上限，避免拖慢手机。

## 素材来源

- 粒子贴图：Kenney Particle Pack，CC0。文件在 `assets/vfx`，授权说明在同一目录。
- 预设音效：Kenney Sci-Fi Sounds 与 Digital Audio，以及 OpenGameArt 上的多个 CC0 音效包。逐条来源见 `assets/audio/CREDITS.txt`，生成脚本是 `tools/audio/build_presets.mjs`。
