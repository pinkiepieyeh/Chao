# homeserver：chao.xiangwu.cc

巢战在 homeserver 上运行三样东西，都在 Caddy 后面，只用 443 端口：

| 路径 | 内容 | 来源 |
| --- | --- | --- |
| `/` | 下载页（`site/index.html`）和 `status.json` | `mirror_sync.mjs` 生成 |
| `/repo/…` | 仓库 `release/` 和 `data/` 的镜像（更新清单、卡库、卡图、音效、特效） | 每 5 分钟从 GitHub 拉取 |
| `/releases/download/<tag>/…` | 更新清单里列出的安装包、更新包和 Live2D 组件 | 从 GitHub Releases 下载并校验 SHA-256 |
| `/relay` | 联网对战中继（WebSocket） | `relay.mjs` |

镜像只会提供维护者签过名的版本：`mirror_sync.mjs` 先用固定在服务器上的公钥（`/srv/chao/update_public.pem`）校验 `release/client.json`，再下载其中列出的文件，并逐个核对 SHA-256。游戏也会再次校验签名和哈希，所以镜像本身不需要被信任。

卡库（`data/catalog.json`）没有签名，因此游戏读取卡库时仍以 GitHub 为准，镜像只在 GitHub 连不上时使用。卡图、音效、特效都按内容哈希命名，镜像优先。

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

测试：`node --test homeserver/relay.test.mjs`。完整对局：先 `node homeserver/relay.mjs --port 24691`，再按 `tests/test_network.gd` 开头的说明，用 `--relay` 参数运行两个 Godot 进程。
