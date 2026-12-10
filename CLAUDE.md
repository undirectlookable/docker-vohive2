# docker-vohive2

这是一个二进制程序容器化项目，目标是通过 Github Workflow 发布到 ghcr.io。

## 限制

1. 二进制文件不存在与仓库中，也不存在于可直接下载的 URL；
2. 二进制文件的使用无公开文档，不要在网络上搜索，看下面的描述。

## Workflow 工作流程

1. 我会在二进制目录中运行 `tailcat serve files` 分享二进制文件，目录中将包含如下名称的文件

```
-rw-r--r--     13499177 Dec 10 16:50 vohive2-linux-amd64-musl-2.1.0+gdf7d9ad0-upx
-rw-r--r--     11424398 Dec 10 16:50 vohive2-linux-arm64-musl-2.1.0+gdf7d9ad0-upx
```

2. Workflow 由手动触发，触发参数为我在第一步中获取到的 tailcat 地址
3. 在 Runner 中启动 tailcat，通过我提供的地址检查：

a. 可以正常连接并列出文件
b. 文件体积正常（大于 1MB，小于 200MB）
c. 文件名称：均为 Linux 系统，版本号一致，只有架构不一样
d. 下载所有文件

4. 从文件名中提取架构、版本号（x.y.z，不需要 commit id）
5. 构建各架构的 Docker Image，tag 为 `vohive2:2.1.0`（根据版本号变更）
6. 推送到 ghcr.io

## 二进制文件运行规则

帮助信息

```
Usage: vohive2-linux-arm64-musl-2.1.0+gdf7d9ad0-upx [OPTIONS]

Options:
  -c, --config <PATH>         [default: config/config.toml]
      --data-dir <PATH>
      --listen <ADDR>
      --backend-only
      --emit-ready-line       在管理端口绑定完成后向标准输出打印单行 VOHIVE_READY 状态信息。
      --desktop-secret-stdin  从标准输入第一行读取桌面 Sidecar 回环认证密钥。
  -h, --help                  Print help
  -V, --version               Print version
```

但这里的启动参数我们都不需要，使用默认的配置即可：

+ 程序启动后，在程序同目录会生成一个 `config/` 目录，其中包含默认配置和数据文件
+ 程序默认监听端口 `7575`

## compose 文件和运行说明

+ `config/` 目录应该被持久化，即使用外部卷
+ 程序是一个通信管理器，可能使用：内置 Modem、USB Modem、PC/SC 读卡器，需要处理相应挂载，如果太麻烦，直接给予 `/dev` 全部挂载
+ 限制容器日志体积，单文件 10MB，最多 3 个文件
+ 限制内存占用为 128MB
+ 网络使用 bridge 类型即可，映射 `7575` 端口
+ 限制不必要的权限