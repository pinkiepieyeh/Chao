# homeserver：chao.xiangwu.cc

巢战在 homeserver 上运行三样东西，都在 Caddy 后面，只用 443 端口：

| 路径 | 内容 | 来源 |
| --- | --- | --- |
| `/` | 下载页（`site/index.html`，主站 xiangwu.cc 风格）和 `status.json` | `mirror_sync.mjs` 生成 |
| `/repo/…` | 仓库 `release/` 和 `data/` 的镜像（更新清单、卡库、卡图、音效、特效） | 每 5 分钟从 GitHub 拉取 |
| `/releases/download/<tag>/…` | 更新清单里列出的安装包、更新包和 Live2D 组件 | 从 GitHub Releases 下载并校验 SHA-256 |
| `/relay` | 联网对战中继（WebSocket） | `relay.mjs` |
| `/relay/health`、`/relay/stats` | 在线人数和对局统计（JSON，允许跨域读取） | `relay.mjs` |

镜像只会提供维护者签过名的版本：`mirror_sync.mjs` 先用固定在服务器上的公钥（`/srv/chao/update_public.pem`）校验 `release/client.json`，再下载其中列出的文件，并逐个核对 SHA-256。游戏也会再次校验签名和哈希，所以镜像本身不需要被信任。

卡库（`data/catalog.json`）没有签名，因此游戏读取卡库时仍以 GitHub 为准，镜像只在 GitHub 连不上时使用。卡图、音效、特效都按内容哈希命名，镜像优先。

下载页用主站的通用外壳：样式表直接引用 `https://xiangwu.cc/assets/style.css`，导航脚本 `site.js` 每次同步时从主站取一份，把里面的相对链接改成 `https://xiangwu.cc/…` 后存为 `site/bh-site.js`。主站暂时连不上时继续用上一份。

## 部署和更新

在本机把这个目录的文件和 `assets/update_public.pem` 复制到服务器，然后运行：

```bash
sudo bash deploy.sh
```

脚本会创建系统用户 `chao` 和 `/srv/chao`，安装 `chao-relay.service`、`chao-mirror.service`、`chao-mirror.timer`，在 `/etc/caddy/Caddyfile` 末尾追加 `chao.xiangwu.cc` 站点块（追加前自动备份），然后重新加载 Caddy。重复运行是安全的，不会改动其他服务。

## 查看状态

```bash
systemctl status chao-relay chao-mirror.timer
journalctl -u chao-mirror -n 50
curl https://chao.xiangwu.cc/status.json
curl https://chao.xiangwu.cc/relay/health
```

## 中继协议

见 `relay.mjs` 开头的注释。房主建房得到 6 位房间号，加入方凭房间号连接。对局仍由房主的游戏裁定，中继只转发数据包，按来源地址限制连接数和建房频率。来源地址只信任本机 Caddy 加的 `X-Forwarded-For`。

### BHworks 账户

玩家可以在游戏里登录 BHworks 账户（和地下城联机共用，在 https://xiangwu.cc/account/ 注册）。游戏用账号名和密码向 `https://xiangwu.cc/api/site/auth/token` 换一个 30 天的令牌，本机只存令牌。建房和加入时把令牌发给中继，中继在本机调用 `http://127.0.0.1:8090/api/site/auth/verify` 校验（结果缓存 1 分钟，权限改动最多 1 分钟后生效），再把账号名告诉房主，房主的游戏用它替换玩家自填的昵称。

服务以 `--require-account` 运行：建房、加入和观战都要登录，并且账户要有 BHworks 的「游戏获取」权限（verify 返回的 `game_access`；不带这个字段时视为有权限）。拒绝时中继发 `{op:"error", message, code}` 后断开，`code` 是 `login_required`（没登录）、`auth_invalid`（令牌失效，游戏会清掉令牌）或 `no_permission`（账户没有联机权限）。没有 game_access 的账户即使不加 `--require-account` 也会被拒绝。只有在主站校验服务连不上时（回复里带 `auth: "unavailable"`），中继才放玩家以游客身份进房，不记战绩。局域网对战不经过中继，不受影响。

错误消息发出 300 毫秒后中继才关闭连接，消息也会写进关闭原因（关闭码 4000）：Godot 的 WebSocket 如果在同一次读取里同时收到消息和关闭帧，会丢掉消息。

### 统计接口

`GET /relay/health`：

```json
{"ok": true, "version": 2, "online": 3, "accounts_online": 2, "rooms": 1, "matches_live": 1,
 "matches_today": 4, "finished_today": 3, "matches_total": 57, "peak_online": 9, "uptime_s": 86400}
```

- `online`：当前连到中继的连接数（玩家和观众）；`accounts_online`：其中已登录的不同账号数。
- `matches_today` 等按北京时间计日。

`GET /relay/stats`：包含 health 的全部字段，另有：

- `since`：开始统计的时间；`totals`：`{matches, finished, abandoned, draws}`；`peak`：`{online, at}`。
- `live`：进行中的对局，`[{started, players: [{name}, {name}]}]`，不含房间号。
- `days`：最近 30 天，`[{date: "2026-12-01", matches, finished, abandoned, peak_online}]`。
- `leaderboard`：按胜场排序的前 50 个账号，`[{name, played, wins, losses, draws, last}]`。
- `recent`：最近 50 局，`[{id, started, ended, duration_s, players: [{name}, {name}], result: "finished"|"abandoned", winner: 0|1|null, draw, turns}]`。`players[0]` 是房主，`name` 为 `null` 表示游客。

`GET /relay/stats/player/<账号名>`（账号名不区分大小写，格式不对返回 400）：

- `name`、`online`（是否在线）。
- `ranked`：`{played, wins, losses, draws, last, rank}`，只计排位对局；`rank` 是按胜场的名次，没打过排位为 `null`。
- `recent`：这个账号最近 30 局（包括对游客和没打完的），`[{id, started, ended, duration_s, seat, opponent, result: "win"|"loss"|"draw"|"abandoned", turns, ranked}]`。

游戏的“档案”页读的就是这两个接口。

对局开始和结束由房主的游戏报告（`start`、`end`），没有防作弊，只作展示。排行榜只统计两个不同的已登录账号之间打完的对局；房间关闭时没有结果的对局记为 `abandoned`。统计保存在 `/var/lib/chao-relay/stats.json`，重启不丢失。

测试：`node --test homeserver/relay.test.mjs`；带账户的完整对局：`GODOT=<Godot 控制台程序> node tests/run_relay_accounts.mjs`。完整对局：先 `node homeserver/relay.mjs --port 24691`，再按 `tests/test_network.gd` 开头的说明，用 `--relay` 参数运行两个 Godot 进程。

## 主界面场景包（`/scenes/…`）

主界面可选的场景图和 BGM 不进 git 仓库、不进安装包，玩家选中某个场景时才下载，缓存在本机档案目录的 `home-scenes/` 里。仓库里只有清单 `assets/home_scenes/catalog.json`（场景名、简介、曲目署名、每个文件的 SHA-256 和大小），游戏下载后逐个核对哈希，所以托管的地方不需要被信任。

生成（需要 ffmpeg）：

```bash
node tools/build_scene_pack.mjs "C:/Users/ASUS/Desktop/song"   # 输出到 build/scene-pack，并重写 catalog.json
```

图片转为 WebP（原尺寸 + 384×216 预览），曲子转为 Ogg Vorbis 并去掉封面；154 MB 原素材压到约 41 MB，每个场景 2–3.5 MB。文件名是 `<sha256>.webp` / `<sha256>.ogg`。

上传（两处，游戏按顺序尝试）：

1. homeserver：把 `build/scene-pack/` 里的文件复制到 `/srv/chao/scenes/`（`chao.Caddyfile` 里已有 `/scenes/*` 站点块，部署后重新加载 Caddy）：
   ```bash
   rsync -av build/scene-pack/ <服务器>:/srv/chao/scenes/
   ```
2. GitHub Releases 备用：建一个只放素材的发布 `scene-pack-1`（不是客户端版本，不进更新清单）：
   ```bash
   gh release create scene-pack-1 build/scene-pack/* --title "主界面场景包" --notes "场景图与音乐来自《明日方舟》（鹰角网络），仅用于非盈利同人创作。"
   ```

换素材后重新运行生成脚本：新文件有新的哈希，旧文件可以留着（老版本游戏还在用）。本机测试不用上传：`node tools/serve_scene_pack.mjs --rate 400`，再用 `CHAO_SCENE_PACK_URL=http://127.0.0.1:8765/` 启动游戏；测试：`tests/test_home_scene_pack.gd`（文件开头写了运行方法）。

## 联机大厅与随机匹配（0.20.1 起）

- 建房时带上 `public: true`（和不超过 24 字的 `title`），房间就会列在 `GET /relay/lobby` 里：`{generated, waiting, rooms: [{code, host, title, protocol, playing, players, age_s}]}`，最多 100 个，新的在前。`waiting` 是正在随机匹配的人数。不公开的房间不会列出。
- 随机匹配用单独的连接：发 `{op:"queue", protocol, token}`，中继回 `{op:"waiting", paired}`。两人配上后，中继让先到的一方 `{op:"matched", role:"host"}`，它照常建一个房间，再在匹配连接上发 `{op:"room", code}`；中继把 `{op:"matched", role:"join", code}` 转给另一方，然后关闭两条匹配连接。配对后、房间建好前有一方断开，另一方会收到错误，需要重新匹配。
- 匹配和建房一样需要登录 BHworks 账户并有 game_access。
