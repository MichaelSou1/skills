---
name: kml-ssh-proxy
description: 在 kml-0901 上配置或修复 KML 开发机、训练运行记录及指定 worker 的内网免密直连 SSH 别名、远程命令、文件传输与目标实例自动海外代理（不再给 MacBook 配置）。适用于“把这个配成 kml-xxxx”、kml-0901 到目标实例断连、launcher 到 worker 登录失败；已有别名优先快速复用；新建或重新配置 launcher 时同时配好该记录全部 worker。仅涉及 GPU 作业调度或吞吐优化时不使用。
---

# KML 免密 SSH 与代理（`kml-0901` 控制端直连版）

以后所有新 KML 开发机、训练记录或独立 worker 的免密 SSH **只在 `kml-0901` 上配置**，**不再为 MacBook 配置 SSH 别名、本地转发端口或常驻 WebSocket 守护**（MacBook 仅保留既有的 `kml-0901` 入口；只有用户明确要求修复 MacBook 连 `kml-0901` 本身时才触碰 MacBook SSH）。

完成标准是 **`kml-0901` 上**的 SSH 别名 `kml-<name>` 能通过内网直连指定机器、执行命令、取回输出与退出状态，并能与目标实例双向传输文件。自动化任务应能使用已有密钥直接运行，无需逐次手动输入密码。

文件传输可使用 `scp`、`rsync` 或 SSH 标准输入/输出，按任务选用一种可用方式。已有实际操作结果可直接作为对应能力的证据；日常复用只验证任务所需能力，新建或整体重配时确认命令执行与双向文件传输。

优先复用 `kml-0901` 上已有的 SSH 别名；只有连接失败、目标绑定不符、别名不存在或用户明确要求新建/重新配置时，才进入配置或排障流程。

## 独立配置、一次性引导与授权边界

用户要求为新实例或运行记录配置 `kml-xxxx`，即授权将 **`kml-0901` 的公钥**注入目标实例并确保其直连 `sshd` 与内网配置就绪；如果当前运行环境带浏览器 SSO（例如在 MacBook 上调用本技能），允许使用 `agent-browser` 完成企业 SSO 与一次性 KML WebShell 引导来获取目标 Pod 的内网 IP/端口并完成公钥注入。

- **严禁给 MacBook 落盘新配置**：禁止在 MacBook 上运行 `kml add` 向 MacBook `~/.ssh/config` 写入 `kml-<name>`、向 `~/dev/relay/kml-ws/<name>/` 创建隧道目录或启动 MacBook 本地 WebSocket 守护；一次性 WebShell 引导脚本仅可使用 `/tmp` 并在注入完成后立即清理。
- **内网直连免守护**：`kml-0901` 与 KML 实例处于同一集群内网，直接在 `kml-0901` 的 `/root/.ssh/config` 配置内网 `HostName <IP>` 与 `Port <PORT>` 直连，**不再在目标实例安装 `ws_ssh_server.py` 转发守护**，也不添加经其他 `kml-*` 机器的 `ProxyJump` / `ProxyCommand`。同一运行记录内的 launcher 到 worker 连接按下文配置。
- **在无头 `kml-0901` 本机运行且目标尚无可用 SSH 入口时**：不尝试无头绕过企业 SSO，也不回退成给 MacBook 配 SSH；优先复用已有的直连/控制路径，若无任何可用引导通道，直接给出待注入的 `kml-0901` 公钥与目标容器一次性初始化命令请用户执行，完成后继续从 `kml-0901` 完成配置与验收。

SSH 配置完成后，日常命令和文件传输统一从 `kml-0901` 走直连 SSH；已配置好的连接不再切换到 WebShell。

## 默认入口：已有连接快速复用

- 用户要求使用或切换到已配置的 `kml-xxxx` 时，在 `kml-0901` 上执行一次 `ssh -o BatchMode=yes -o ConnectTimeout=30 kml-xxxx hostname`（若当前终端在 MacBook，则通过 `ssh -o BatchMode=yes kml-0901 'ssh -o BatchMode=yes -o ConnectTimeout=30 kml-xxxx hostname'` 检查，不在 MacBook 直接连 `kml-xxxx`）。已有本次任务成功的直连 SSH 命令也可作为连接证据，不再单独探测。
- 连接成功即结束本技能的检查，继续用户的实际任务；不强制禁用连接复用，不追加独立或交互式验收。不要求为了确认成功而另查平台记录、Pod、端口、指纹或全部 worker。
- 用户明确给出的记录/实例若与 `kml-0901` 已有绑定冲突，按重新绑定处理；不要以别名可连接覆盖明确的目标要求。没有冲突证据时，不为寻找冲突展开核验。
- 只有任务需要代理时，才在同一次连接中顺带检查代理变量；需要实际网络访问时以该请求结果为准。SSH 成功而代理失败，只修复代理。
- 快速路径不读取 helper 源码或整份 SOP，不枚举和验收全部 worker，不重写 SSH 或代理配置。
- 不自行修改全局主机密钥策略。若连接确实报主机密钥冲突，再针对该错误排障，不能通过设置 `StrictHostKeyChecking=no` 绕过。
- 切换任务执行服务器不等于重新配置 SSH。GPU、存储、环境、checkpoint 等检查由实际任务决定，不由本技能自动扩展；同一任务中已成功的检查不重复执行。

## 进入配置或排障流程时

以下配置、worker 与验收要求仅适用于新建、重新配置或需要修复的范围。失败时先定位对应环节，修复后验收该环节一次即停止；不得因单点失败重跑整套流程。

若需用 MacBook 上的 SSO 浏览器做一次性 KML API/WebShell 引导，工具位置在 `/Users/suruihan/dev/kml-remote-helper`（只作一次性查询与公钥注入，不运行 `kml add` 留存 MacBook 配置）。

详细命令见 [references/sop.md](references/sop.md)：已有连接的简短示例见第 0 节；新建或重新配置开发机/launcher 读第 1–3、5–6 节；独立 worker 按需读第 4 节；排障只读第 7 节及对应失败环节；移除读第 8 节。旧实例信息均为示例，仅新配置或绑定变更需要重新核对目标。

## 目标与范围

- 从用户的 URL、截图或机器名称确定项目 ID、开发机 ID 或运行记录 ID、具体 Pod 与容器。训练记录用 `selectedRecordId`，不使用任务 ID 或 `_t` 时间戳作为实例标识。
- 单一任务可有多个并存运行记录。默认为选定记录的 Running launcher 在 `kml-0901` 创建直连别名；指定 worker 时绑定该 worker 的完整 Pod 与内网地址/端口。新建配置只有名称时先查 KML 实例详情。
- 沿用用户指定的别名和代理；没有新要求时使用下方约定。同一物理主机上不同记录可能有不同 SSH 端口，不能凭主机名沿用端口。
- 用户要求配置训练记录的 launcher 时，默认同时完成 launcher 到该记录全部 worker 的免密 SSH 与别名配置。仅明确要求单独 worker 或开发机时，按其范围处理。
- 移除旧别名仅在用户要求时执行（只清理 `kml-0901` `/root/.ssh/config` 对应标记块及按需清理不再使用的密钥）。

## `kml-0901` 直连约定与目标代理默认值

- 客户端 SSH 配置位于 `kml-0901` 的 `/root/.ssh/config`，修改前先备份。
- 客户端密钥位于 `kml-0901` 的 `/root/.ssh/`（例如每实例独立 `/root/.ssh/id_ed25519_kml_<name>` 或既有已核验直连密钥；私钥 `600`，公钥 `644`），只向目标实例注入 `.pub` 公钥，**绝不复制私钥到目标容器、共享 `/mmu_vlm_hdd` 或 MacBook**。
- 直连 Host 块使用 `# >>> kml-<name>-direct` / `# <<< kml-<name>-direct` 包裹，含 `kml-<name>`、内网 IP 与完整主机名，指定实际 `Port`、`User root`、`IdentityFile`、`IdentitiesOnly yes`、`BatchMode yes`（首次写入 `known_hosts` 后可按项目要求固定 `StrictHostKeyChecking yes`）。
- 目标容器 `sshd`：优先核实容器内已有允许公钥登录且监听 `0.0.0.0` 的 `sshd`（如 `$SSHD_PORT`）；若默认 `sshd` 未启动、限制端口或无公钥权限，则在目标实例启动独立直连 `sshd`（监听空闲端口、禁用密码认证、独立 `AuthorizedKeysFile=/root/.ssh/authorized_keys_direct` 与 `PidFile`）。

海外代理默认值（配置在目标实例）：

```text
http_proxy=http://oversea-squid1.jp.txyun:11080
https_proxy=http://oversea-squid1.jp.txyun:11080
no_proxy=localhost,127.0.0.1,localaddress,localdomain.com,internal,.internal,corp.kuaishou.com,test.gifshow.com,staging.kuaishou.com
NO_PROXY=localhost,127.0.0.1,localaddress,localdomain.com,internal,.internal,corp.kuaishou.com,test.gifshow.com,staging.kuaishou.com
```

`.internal` 是域名后缀，使用 `internal,.internal`，不写 `*.internal`。保留现有排除项，并让 `no_proxy` 与 `NO_PROXY` 一致。直接使用 IP 的请求需单独配置 IP 或客户端支持的 CIDR。仅修改直连规则时，保持现有 HTTP/HTTPS 代理地址，只处理指定实例；配置和对照验证见 SOP 第 5–6 节。

还需在每台本次配置的目标实例更新 `/etc/environment` 与 `/root/.bashrc`，保留原有内容并备份；`.bashrc` 的代理块置于提前返回语句之前。更新后通过 `kml-0901` 发起的远程命令或交互式 shell 验证，可复用已有 SSH 连接。

## 配置与排障决策

1. 在 `kml-0901` 查看现有 `/root/.ssh/config` 别名和密钥，先备份将修改的配置，核对实际 KML 记录状态与目标内网 IP/端口。
2. 新建开发机或 launcher 时，在 `kml-0901` 备好密钥、通过一次性引导（现有通道或 WebShell，绝不落盘到 MacBook SSH）在目标注入公钥并确认直连 `sshd` 监听，然后在 `kml-0901` 写入直连块并验收。
3. launcher 故障而 worker 存活时，只使用 `kml-0901` 或已有路径可达的独立 worker SSH 别名；没有可用路径时报告连接受阻。
4. 一次性 WebShell 引导若遇 401 或登录过期，当运行端带有浏览器时自动刷新 SSO；仅需人工验证或无浏览器时，请用户完成具体操作或直接在 WebShell 执行给出的单行注入命令；不重复请求授权。
5. 连接超时、`Connection refused` 和 `Permission denied` 分别检查目标实例存活、内网 IP/直连 `sshd` 端口监听状态、`kml-0901` 客户端密钥与目标 `authorized_keys(_direct)`。不要把所有登录失败解释成缺少公钥。
6. 不输出 cookie、SSO token 或私钥。安装公钥保留目标现有 `authorized_keys`。

## launcher 到 worker：新建或重新配置时的必需项

- 从 `kml-0901` 登录已配好的 `kml-<name>`（`launcher`），枚举该记录全部 worker，从实例列表或服务信息核对 IP、主机名和 SSH 端口。
- 优先复用 launcher 到目标 worker 的可用认证方式。需要配置公钥时，使用 launcher 已有 `/root/.ssh/id_rsa`，先测试实际专用端口。确实缺授权时，只将 launcher 的公钥添加到对应 worker。
- 在 launcher 的 `/root/.ssh/config` 为每个 worker 配置 `worker-N`、`kml-wN`、实际 `gpuN` 别名、IP 与完整主机名，指定实际 `HostName`、`Port` 与 `User`。公钥方式按需设置 `IdentityFile`、`IdentitiesOnly yes` 与 `BatchMode yes`；已有可用认证配置直接沿用。使用带运行记录 ID 的标记块，保留其他 Host，处理冲突的旧块。
- `gpuN` 映射以该 launcher 的 `/etc/hosts` 与实例身份为准，不能假定 gpu 编号等于 worker 编号加一。SSH 默认 22 端口通常不是 KML 容器专用端口。
- 对每个 `worker-N` 和对应 `gpuN`，在 launcher 上通过别名执行 `hostname`，允许复用连接与已有认证。只测试带 `-p` 的命令不足以证明快捷别名配置完成。
- launcher 内的 `kml-wN` 与 `kml-0901` `/root/.ssh/config` 的别名属于不同主机上的 SSH 配置。交付时明确命令在哪台机器执行。

## 验收与交付

快速复用仅简要报告 `kml-0901` 到目标连接可用并继续任务，不补齐下述配置验收清单。以下要求用于本次新建或修改的配置；局部修复仅验收受影响的部分。

全部从 **`kml-0901`** 发起验收：
- 通过实际使用的 `ssh 别名 命令` 核对目标与命令结果，允许连接复用与现有认证方式。仅在排查连接复用掩盖配置变更等具体故障时，才禁用复用或要求新连接。
- 新建或整体重配时，用任务文件或小型临时文件在 `kml-0901` 与目标实例之间确认上传和下载，核对取回内容即可；已有成功的双向传输直接作为证据。传输失败只修复所需传输方式，不要求同时通过 `scp`、`rsync` 与 SFTP。
- 本次配置或修复代理时，检查 `http_proxy`、`https_proxy`、`no_proxy` 和 `NO_PROXY`。网络可用性以任务所需的实际请求为准；只在任务需要交互式 shell 时检查该 shell。
- 含 worker 的 launcher 配置需全部 worker 和快捷名称通过验收。失败实例明确报告原因，不能将整组标记为成功。
- 明确确认本次未在 MacBook 新增或修改 `~/.ssh/config` 与本地隧道目录。

最终简要给出：**`kml-0901` 上的 SSH 命令**、绑定运行记录与实例（含目标 IP 与直连端口）、代理验证结果、launcher 内各 worker 的命令和映射，以及已核验未触碰 MacBook SSH。报告当前实测结果，标明未验证的部分。

