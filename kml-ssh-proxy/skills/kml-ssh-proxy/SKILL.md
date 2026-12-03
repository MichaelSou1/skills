---
name: kml-ssh-proxy
description: 为 KML 开发机、训练运行记录或指定 worker 配置免密 SSH。同名别名在 kml-0901 走内网直连，在 Mac 通过 ProxyJump kml-0901 登录；同时支持文件传输、目标实例海外代理和 launcher 到全部 worker 的免密连接。适用于“把这个配成 kml-xxxx”、Mac 或 kml-0901 到实例断连、launcher 到 worker 登录失败；已有别名优先快速复用。仅涉及 GPU 作业调度或吞吐优化时不使用。
---

# KML 免密 SSH 与代理

新建或重新绑定 KML 实例时，默认在 **Mac 和 `kml-0901`** 上配置同一个 `kml-<name>` 别名。用户明确指定只改一端时，按指定范围处理。

- **`kml-0901`** 在 `/root/.ssh/config` 写入目标实例的内网 IP、实际 SSH 端口和 `kml-0901` 自己的密钥。连接从 `kml-0901` 直接到实例。
- **Mac** 在 `~/.ssh/config` 写入同一内网 IP 和端口，设置 `ProxyJump kml-0901`，并指定 Mac 自己的密钥。跳板复用现有 `kml-0901` 入口，目标实例仍使用 Mac 的公钥认证。新增配置只需 SSH Host 块，无需额外 WebSocket 隧道或本地监听端口。

分别在两端执行 `ssh -o BatchMode=yes kml-<name> hostname`，确认都免密登录同一实例。`kml-0901` 还应能执行任务命令、取回退出状态并与实例双向传输文件。

文件传输可使用 `scp`、`rsync` 或 SSH 标准输入/输出，按任务选用一种可用方式。已有实际操作结果可直接作为对应能力的证据；日常复用只验证任务所需能力，新建或整体重配时确认命令执行与双向文件传输。

优先复用执行端已有的 SSH 别名。连接失败、目标绑定不符、别名不存在或用户明确要求新建/重新配置时，进入对应端的配置或排障流程。

## 独立配置、一次性引导与授权边界

为新实例或运行记录配置 `kml-xxxx` 时，将本次所需客户端的公钥写入目标 `sshd` 端口实际使用的授权文件。同一次引导可写入 `kml-0901` 和 Mac 各自的公钥，私钥保留在各自客户端。有浏览器 SSO 时，可用 `agent-browser` 和一次性 KML WebShell 核对 Pod 地址、端口并写入公钥。

- 用 `kml-remote-helper` 时，只调用一次性 WebShell 引导，临时脚本放在 `/tmp` 并在使用后清理。Mac 的 SSH 别名按 SOP 写入 `ProxyJump` 配置。现有 `kml-0901` 入口可直接复用。
- 优先复用目标已有的 `sshd`。平台授权文件只读或现有端口不适用时，启动独立内网 `sshd`，两端使用它的同一个端口与授权文件。
- 仅能操作无头 `kml-0901` 时，优先通过已有通道引导。若目标没有可用入口且需要浏览器 SSO，给出目标 WebShell 一次性初始化命令和已取得的客户端公钥。若无法访问 Mac，完成 `kml-0901` 端后给出 Mac 的 Host 块，标明哪些操作尚待完成。

SSH 配置完成后，日常命令和文件传输从当前端使用同名别名。

## 已有连接快速复用

- 用户要求使用或切换到已有的 `kml-xxxx` 时，在实际执行端运行一次 `ssh -o BatchMode=yes -o ConnectTimeout=30 kml-xxxx hostname`。`kml-0901` 上走内网，Mac 上走跳板。已有本次任务的成功命令可直接作为该端的连接证据。用户明确要求把两端配齐时，复用已通的一端，补齐缺少的一端。
- 连接成功即结束本技能的检查，继续用户的实际任务；不强制禁用连接复用，不追加独立或交互式验收。不要求为了确认成功而另查平台记录、Pod、端口、指纹或全部 worker。
- 用户明确给出的记录或实例若与已有绑定冲突，按重新绑定处理。没有冲突证据时，直接复用已有连接。
- 只有任务需要代理时，才在同一次连接中顺带检查代理变量；需要实际网络访问时以该请求结果为准。SSH 成功而代理失败，只修复代理。
- 快速路径不读取 helper 源码或整份 SOP，不枚举和验收全部 worker，不重写 SSH 或代理配置。
- 不自行修改全局主机密钥策略。若连接确实报主机密钥冲突，再针对该错误排障，不能通过设置 `StrictHostKeyChecking=no` 绕过。
- 切换任务执行服务器不等于重新配置 SSH。GPU、存储、环境、checkpoint 等检查由实际任务决定，不由本技能自动扩展；同一任务中已成功的检查不重复执行。

## 进入配置或排障流程时

以下配置、worker 与验收要求仅适用于新建、重新配置或需要修复的范围。失败时先定位对应环节，修复后验收该环节一次即停止；不得因单点失败重跑整套流程。

若需用 Mac 上的 SSO 浏览器做一次性 KML API/WebShell 引导，工具位置在 `/Users/suruihan/dev/kml-remote-helper`。使用其中的查询和 WebShell 脚本；`kml add` 创建的是独立隧道，双端流程使用现有 `kml-0901` 跳板。

详细命令见 [references/sop.md](references/sop.md)：已有连接的简短示例见第 0 节；新建或重新配置开发机/launcher 读第 1–3、5–6 节；独立 worker 按需读第 4 节；排障只读第 7 节及对应失败环节；移除读第 8 节。旧实例信息均为示例，仅新配置或绑定变更需要重新核对目标。

## 目标与范围

- 从用户的 URL、截图或机器名称确定项目 ID、开发机 ID 或运行记录 ID、具体 Pod 与容器。训练记录用 `selectedRecordId`，不使用任务 ID 或 `_t` 时间戳作为实例标识。
- 单一任务可有多个并存运行记录。默认让两端别名绑定选定记录的 Running launcher；指定 worker 时绑定该 worker 的完整 Pod 与内网地址、端口。新建配置只有名称时先查 KML 实例详情。
- 沿用用户指定的别名和代理；没有新要求时使用下方约定。同一物理主机上不同记录可能有不同 SSH 端口，不能凭主机名沿用端口。
- 用户要求配置训练记录的 launcher 时，默认同时完成 launcher 到该记录全部 worker 的免密 SSH 与别名配置。仅明确要求单独 worker 或开发机时，按其范围处理。
- 仅在用户要求时移除别名。按指定范围清理对应的 Host 块，保留两端其他别名与现有 `kml-0901` 入口。

## `kml-0901` 直连约定

- 客户端 SSH 配置位于 `kml-0901` 的 `/root/.ssh/config`，修改前先备份。
- 客户端密钥位于 `kml-0901` 的 `/root/.ssh/`（例如每实例独立 `/root/.ssh/id_ed25519_kml_<name>` 或既有已核验直连密钥；私钥 `600`，公钥 `644`），只向目标实例注入 `.pub` 公钥，**绝不复制私钥到目标容器、共享 `/mmu_vlm_hdd` 或 MacBook**。
- 直连 Host 块使用 `# >>> kml-<name>-direct` / `# <<< kml-<name>-direct` 包裹，含 `kml-<name>`、内网 IP 与完整主机名，指定实际 `Port`、`User root`、`IdentityFile`、`IdentitiesOnly yes`、`BatchMode yes`（首次写入 `known_hosts` 后可按项目要求固定 `StrictHostKeyChecking yes`）。
- 目标容器 `sshd` 优先使用已有且可从内网访问的端口（如 `$SSHD_PORT`）。现有 `sshd` 不可用时，在目标实例启动独立直连 `sshd`，监听实测内网 IP 的空闲端口，禁用密码认证，使用独立 `AuthorizedKeysFile=/root/.ssh/authorized_keys_direct` 与 `PidFile`。

## Mac 跳板约定

- 在 Mac 的 `~/.ssh/config` 备份后新增或替换对应 Host 块，在更宽泛的 `Host *` 规则之前指定目标内网 `HostName`、`Port`、`User root`、`ProxyJump kml-0901`、本机 `IdentityFile`、`IdentitiesOnly yes` 和 `BatchMode yes`。完整模板见 [SOP 第 3.4 节](references/sop.md)。
- 优先复用 Mac 上的 `~/.ssh/id_ed25519_kml`，将它的 `.pub` 写入目标授权文件。Mac 和 `kml-0901` 的私钥各自留在本机。跳板连接按 Mac 上已有的 `Host kml-0901` 配置认证。

## 目标实例海外代理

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

1. 核对实际 KML 记录、目标内网 IP 和端口，检查两端已有别名与可用密钥，备份即将修改的配置。
2. 通过已有通道或 WebShell 向目标写入所需公钥，确认目标 `sshd` 监听。在 `kml-0901` 写入直连块，在 Mac 写入同名跳板块，然后分别验收。
3. launcher 故障而 worker 存活时，只使用 `kml-0901` 或已有路径可达的独立 worker SSH 别名；没有可用路径时报告连接受阻。
4. 一次性 WebShell 引导若遇 401 或登录过期，当运行端带有浏览器时自动刷新 SSO；仅需人工验证或无浏览器时，请用户完成具体操作或直接在 WebShell 执行给出的单行注入命令；不重复请求授权。
5. 连接超时或拒绝时核对实例状态和 `sshd` 监听。Mac 连接失败时，先区分能否登录 `kml-0901`、跳板能否转发到目标，以及目标是否接受 Mac 密钥。公钥认证失败时检查发起端的 `IdentityFile` 与目标端口对应的授权文件。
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

双端验收：
- 分别从 Mac 和 `kml-0901` 以 `BatchMode=yes` 通过别名执行命令，核对目标和结果。允许连接复用与现有认证方式。仅在排查连接复用掩盖配置变更等具体故障时，才禁用复用。
- 新建或整体重配时，用任务文件或小型临时文件在 `kml-0901` 与目标实例之间确认上传和下载，核对取回内容即可；已有成功的双向传输直接作为证据。传输失败只修复所需传输方式，不要求同时通过 `scp`、`rsync` 与 SFTP。
- 本次配置或修复代理时，检查 `http_proxy`、`https_proxy`、`no_proxy` 和 `NO_PROXY`。网络可用性以任务所需的实际请求为准；只在任务需要交互式 shell 时检查该 shell。
- 含 worker 的 launcher 配置需全部 worker 和快捷名称通过验收。失败实例明确报告原因，不能将整组标记为成功。

交付时写明两端的 SSH 命令和实测结果、运行记录与目标实例的 IP 和端口、目标代理及 launcher 内各 worker 的映射。标明尚未完成或验证的部分。

