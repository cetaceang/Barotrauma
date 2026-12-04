# Barotrauma Docker 专用服务器

使用 Docker Compose 部署原版 Barotrauma 专服。容器以非 root 用户运行，首次启动通过 SteamCMD 匿名下载专用服务器（App ID `1026340`），不需要提供 Steam 账号。

## 启动

需要 **x86_64（linux/amd64）** 主机、Docker Engine 和 Docker Compose 插件。首次下载需要联网，并为游戏、更新和存档预留数 GB 磁盘空间。

**ARM64 不支持原生部署。** 官方 Linux 专服是 x86_64，当前 SteamCMD 安装流程还用到了 i386 程序。`platform: linux/amd64` 只是指定镜像架构，不会启用仿真。本项目未验证 ARM64 仿真可完整启动，建议用 x86_64 主机部署。

```bash
docker compose up -d --build
docker compose logs -f barotrauma
```

看到 `Server started` 后，在游戏的服务器浏览器里用直连地址 `服务器 IP:27015` 加入。默认不在公开列表中显示（仍可通过 IP 连接）。

| 端口 | 用途 |
|---|---|
| `27015/udp` | 游戏连接 |
| `27016/udp` | Steam 服务器查询 |

跨网络连接时，放行宿主机防火墙与云安全组里的两个 **UDP** 端口；如果主机在路由器后面，还需做 UDP 端口转发。修改端口时，同时修改 Compose 端口映射和 `serversettings.xml` 中的 `port` / `queryport`，对外开放的端口与服务端配置保持一致。

## 数据持久化

项目默认使用 **Docker 命名卷** `barotrauma-data`，挂载到容器的 `/data`。默认项目名下实际卷名是 `barotrauma_barotrauma-data`。

| 容器路径 | 内容 |
|---|---|
| `/data/server/` | 游戏文件、`serversettings.xml`、管理员权限及封禁配置 |
| `/data/home/.local/share/Daedalic Entertainment GmbH/Barotrauma/Multiplayer/` | 默认多人战役存档 |
| `/data/steamcmd/` | SteamCMD 及其更新文件 |

`docker compose down`、重建容器或重建镜像都不会删除卷。**不要运行 `docker compose down -v`**，除非你有意清空上述数据。

## 修改服务器设置

第一次启动前，可以直接编辑模板 [`docker/serversettings.xml`](docker/serversettings.xml)。已有服务器使用卷里的配置，重新构建镜像不会覆盖它。常用属性：

| 属性 | 用途 |
|---|---|
| `servername` | 服务器名称 |
| `ispublic` | 是否在公开服务器列表中显示 |
| `password` | 加入密码；公网部署建议设置 |
| `maxplayers` | 最大玩家数 |

修改已经初始化的配置：

```bash
docker compose stop barotrauma
docker compose cp barotrauma:/data/server/serversettings.xml ./serversettings.local.xml
# 用本地编辑器修改 ./serversettings.local.xml，然后写回卷：
docker compose run --rm --no-deps -T --entrypoint sh barotrauma \
  -ec 'umask 077; cat > /data/server/serversettings.xml.new; test -s /data/server/serversettings.xml.new; mv /data/server/serversettings.xml.new /data/server/serversettings.xml' \
  < ./serversettings.local.xml
docker compose up -d
```

XML 属性里的特殊字符需要转义（例如 `&` 写成 `&amp;`、`"` 写成 `&quot;`）。配置含明文密码，请妥善保管导出的配置和备份。

## 更新、管理和备份

- 默认每次启动都会检查游戏更新，可用 `docker compose restart barotrauma` 手动触发。
- 若要关闭启动时的更新检查，复制 `.env.example` 为 `.env` 并设置 `AUTO_UPDATE=0`。首次启动仍会下载游戏。设置 `STEAM_VALIDATE=1` 会强制检查并校验游戏文件。修改 `.env` 后用 `docker compose up -d` 应用，不要只用 `restart`。
- 进入控制台：`docker attach --sig-proxy=false "$(docker compose ps -q barotrauma)"`。按 **Ctrl-P、Ctrl-Q** 脱离，不停止服务器。

停止服务后备份整个卷（包含游戏文件，备份可能较大）：

```bash
docker compose stop barotrauma
(umask 077; docker compose run --rm --no-deps -T --entrypoint tar barotrauma \
  -C /data -czf - . > ./barotrauma-backup.tar.gz)
docker compose start barotrauma
```

恢复到一个**新的空卷**（例如使用新的 Compose 项目名）：

```bash
docker compose -p barotrauma-restore build
docker compose -p barotrauma-restore run --rm --no-deps -T --entrypoint tar barotrauma \
  --no-same-owner -C /data -xzf - < ./barotrauma-backup.tar.gz
# 新实例使用相同端口；先停止旧实例再启动新实例。
docker compose -p barotrauma-restore up -d
```

## 本地检查

`docker compose config --quiet` 检查 Compose 文件；`bash tests/entrypoint.sh` 在不联网的情况下检查首次安装、配置保留和更新失败处理。
