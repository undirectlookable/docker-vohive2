# vohive2

vohive2 的 Docker 镜像。

## 快速开始

需要 Docker Engine 和 Docker Compose v2。

1. 如果宿主机启用了 `ModemManager`，先停用它，避免占用 Modem 的串口：

   ```sh
   sudo systemctl stop ModemManager
   sudo systemctl disable ModemManager
   sudo systemctl mask ModemManager
   ```

2. 启动容器：

   ```sh
   docker compose up -d
   ```

3. 打开管理界面：

   ```
   https://<主机IP>:7575
   ```

   首次访问会出现自签名证书警告，确认继续即可。首次启动会自动创建配置、数据库和证书。

## 镜像

默认镜像：

- `ghcr.io/undirectlookable/vohive2:2.1.0`
- `ghcr.io/undirectlookable/vohive2:latest`

支持 `linux/amd64` 和 `linux/arm64`。

## 数据持久化

配置、数据库、日志和证书保存在 Docker 卷 `vohive2-config` 中（容器内 `/app/config`）。

备份：

```sh
docker run --rm \
  -v vohive2-config:/data:ro \
  -v "$PWD":/backup \
  debian:stable-slim tar czf /backup/vohive2-config.tgz -C /data .
```

如需直接使用宿主机目录，把 `compose.yml` 中的卷替换为：

```yaml
volumes:
  - /opt/vohive/config:/app/config
```

建议使用仓库目录之外的路径，避免配置、数据库和证书被误提交。

> 普通停止或升级请使用 `docker compose down`，不要加 `-v`，否则会删除配置卷。

## 设备

容器需要访问宿主机的 Modem 和读卡器设备，例如 `/dev/ttyUSB*`、`/dev/ttyACM*`、`/dev/cdc-wdm*` 和 `/dev/bus/usb`。

`compose.yml` 已包含 `/dev` 挂载和相应的设备访问权限，不需要 `privileged`。请确认：

- 宿主机能够识别 Modem 和读卡器；
- `ModemManager` 已停用；
- 宿主机的 AppArmor、SELinux 或其他安全策略没有阻止容器访问设备。

## 端口

| 端口 | 用途 |
|---|---|
| `7575/tcp` | Web 管理界面（HTTPS） |
| `10000/udp` | WebRTC 通话媒体，默认未映射 |

如需使用 WebRTC 通话媒体，取消 `compose.yml` 中 `10000:10000/udp` 的注释后重启：

```sh
docker compose up -d
```

## 常见问题

**找不到 Modem 或读卡器**

先确认宿主机识别到了设备，并再次检查 `ModemManager` 是否已停止。USB 设备可以尝试重新插拔。

**通话没有声音或媒体不通**

取消 `compose.yml` 中 `10000:10000/udp` 的注释并重启容器，同时确认宿主机防火墙允许该 UDP 端口。

**配置丢失**

确认没有执行 `docker compose down -v`，并检查 `vohive2-config` 卷是否仍然存在。
