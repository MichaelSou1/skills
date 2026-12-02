# KML 开发机、动态 GPU 实例与 deploy key 部署流程

涉及 KML（持久开发机或 GPU 实例）或指定远端服务器时读取。本流程授权的是工作区部署和只读资源调查；不安装训练环境、不初始化 CUDA、不做 benchmark、不启动作业。复用当前项目范围内已验证的连接和传输通道，不复用其他仓库的 deploy key。

## A. 主机身份、共享目录与开发机定位

1. **KML 持久无 GPU 开发机模式（如 `kml-0901`）**：
   - 核实开发机 hostname、登录用户、架构与挂载。KML 默认使用 Ceph 根 `/mmu_vlm_hdd/home/rhsu/playground`，代码目录为 `/mmu_vlm_hdd/home/rhsu/playground/<project>`，运行时为同层 `<project>-data`。
   - 开发机明确按**无 GPU 开发机**登记（即便设备节点可见单张开发/MIG 卡，也严禁在开发机跑训练/推理/GPU 评测或 `idle-job`）。
   - 开发机与同 Ceph 的 GPU 实例共享同一份代码与运行时目录，**个人笔记本（如 MacBook）退出同步清单**。
2. **非共享独立远端或具体 GPU 实例接入**：
   - 以用户给出的 SSH alias/连接信息为起点，读取有效 SSH 配置而不打印私钥、代理凭据或完整环境。连接保持 `StrictHostKeyChecking=yes`；可复用已信任的 known_hosts。
   - 新主机或指纹变化时，用平台控制面、可信记录或用户给出的指纹核验。`ssh-keyscan` 只能采集候选公钥，不能独立证明身份。没有可信来源时询问指纹/实例身份，不用关闭校验绕过。
   - 只读核实 hostname、登录用户、实际实例/record、目录权限、挂载和空间；路径不可写或缺失时报告具体阻塞，不擅自改 `/root` 或其他人的目录。
3. 已有同名路径时先检查文件、Git root、branch、remotes、HEAD 和工作树。已有无关目录不能覆盖；已有未提交修改先保留并审阅，禁止 reset/clean。共用挂载只保存一份 checkout，worker 不复制到 `/root`。

### KML 代理配置写入新 AGENTS

确认使用 KML（开发机或 GPU 实例）后，完整保留 [AGENTS 模板](../assets/AGENTS.template.md) KML 块中的“KML 网络代理设置”专节。新 AGENTS 必须包含国内代理、海外代理和取消代理三组原样命令，包括用户指定的地址、端口与完整 `no_proxy` 清单；不能只写“使用代理”或仅保留海外代理。

这些无凭据配置是用户指定的项目约定，可写入 AGENTS。初始化只记录配置，不执行 `export` / `unset`、修改 shell 启动文件或声称代理已验证可用（若开发机交互 shell 已预设海外代理，只如实写明访问国内/内网服务时需显式切换或取消）。非 KML 时删除此专节。

## B. 共享目录并发规则 vs 独立远端首次复制

- **共享存储模式（`kml-0901` 与 GPU 实例共用 Ceph `/mmu_vlm_hdd/`）**：开发机与计算节点挂载同一目录，不需要也不得往计算节点复制另一份 checkout（不需要 git bundle / rsync 传代码）。必须将**共享目录并发保护**写入 `AGENTS.md`：只要 GPU 计算节点正在运行读取该目录代码的作业，禁止在开发机或任何节点并发 `git pull`、`git checkout` 或修改运行中脚本与配置。
- **非共享独立远端模式**：
  - 新私有仓库尚无远端读取凭据时，可通过已验证 SSH 将主控端已提交历史制作的 Git bundle 复制到远端项目根，再在空代码目录 clone；先核实不会覆盖已有路径。bundle 放允许根内，bootstrap 完成后记录并清理本次临时文件。
  - 或使用 `rsync` 明确复制代码和 `.git` 的必要内容到空目录，先审阅传输清单；排除 `.env`、私钥、私有配置、环境、模型、数据、缓存。不要无审核 `--delete`，不要上传整个家目录。
- 数据不随代码自动复制；需要的原始依赖和执行环境仍为未准备状态。不要因目录就绪而写“环境验收通过”。
- 完成 deploy key 配置后，remote `origin` 使用对应 GitHub SSH URL。已有正确 remote 不反复改写。

## C. 动态 GPU 实例调查与 `docs/resources/` 索引

KML 必须读取并应用本环境可用的 `kml-gpu-usage` 技能，按需读其 deployment 参考。真实技能名不是 `kml-gpu-use`。技能不可用时查找其实际入口；仍缺失就记录阻塞并推进其他步骤，不伪称已应用。

- **若初始化时尚未绑定具体 GPU 实例**（例如仅在 `kml-0901` 建立 KML 项目的开发工作区）：不在 `AGENTS.md` 虚构或沿用旧集群节点，而在第 4 节保留**动态 GPU 实例登记模板**，将 `docs/resources/` 索引标为“尚未绑定活跃 GPU 实例，首次调度前按模板补采快照”，并明确禁止在无 GPU 开发机运行 GPU 作业或 `idle-job`。
- **若用户指定了当前拟用 GPU 实例**：
  1. 从开发机（或控制端）直连目标 `GPU launcher`（不要把 GPU launcher 称为“本机”，以与持久开发机区分），识别同实例允许的 `worker-N`。只调查本次允许的节点，不扫描网段；能 SSH 到某机器不自动等于有权调度其 GPU。
  2. 先保存 `GPU launcher` 的资源和挂载摘要，再按平台提供的方式核验 worker 连接与主机身份。不要沿用其他实例的 IP、端口、record、alias 或指纹，不用 GitHub deploy key 登录 worker。
  3. 每个节点查询 GPU UUID、型号、总/空闲显存和利用率，CPU/RAM、项目目录与共享挂载可见性。例如：

     ```bash
     hostname
     nvidia-smi --query-gpu=index,uuid,name,memory.total,memory.free,utilization.gpu --format=csv
     ```

     没有 `nvidia-smi` 不等于没有 GPU；结合设备/平台信息判断“未发现”或“检测失败”。只读 snapshot 不能证明 CUDA、Fabric、通信或训练正常，不导入 torch 做隐式健康测试。
  4. 将逐节点原始/脱敏快照保存为 `docs/resources/<alias>-<YYYYMMDD>.json`（必要时附 `.txt`），并在 `AGENTS.md` 第 4 节索引表登记摘要（含核查时间与时区、实测范围、未知或不可达节点）。不把 hostfile slots 当 GPU 实测数量。

AGENTS 的 KML 约定必须要求负责 GPU 工作的代理应用 `kml-gpu-usage`，按实测峰值加余量准入、记录 **GPU 实例别名及节点/卡号/端口**、保护其他作业和系统驱动、统计实际预留 GPUh。具体卡数、训练拓扑与资源成本由 Agent 根据新项目实测自主安排，遵守用户已明确的限制；不得要求用户先提供 GPU/API 使用上限或再次授权。

### KML 占卡程序写入新 AGENTS

确认使用 KML 时，在模板 KML 段中写入共享入口 `/mmu_vlm_hdd/home/rhsu/idle-job-can-kill-anytime/idle-job`，**明确禁止在持久无 GPU 开发机（如 `kml-0901`）执行 `idle-job start/stop/run`**，所有占卡检查与调用均在**当前目标 GPU 实例的 launcher** 上进行。保留用户已授权 Agent 在执行 GPU 任务前直接停止目标 GPU 实例占卡、无需再次确认的规则。**新 AGENTS 必须明确：同批次任务开始和结束时间可能不同；使用完且没有后续任务的 GPU 必须立即启动目标实例的占卡程序补位，不等待其他任务结束；用户已授权此补位，无需再次确认，也不以此前已启用为前提。** 生成的 AGENTS 必须包含 `GPU launcher` 执行位置、`status`、优先逐卡前台 `run --gpus NODE:0,1 -- ...`、每项独立任务各自预约/释放、命令绑定与等待、仅目标卡验收及未预约空闲卡自动补位。

初始化时若已绑定具体 GPU 实例，仅检查程序路径和该实例已有 status 的启用状态并填入 `kml_idle_job_status`（未绑定则填“尚未绑定活跃 GPU 实例，首次在目标 GPU launcher 核查”）；不为调查执行 `discover`、`start`、`stop` 或 `run`，也不安装占卡依赖。非 KML 时删除整个模板 KML 块及其状态占位符。

## D. 为单个仓库配置读写 deploy key（与 `gh` 隔离原则）

deploy key 提供本仓库 Git 传输权限，不提供 GitHub API 登录。
- **共享工作区模式（如 `kml-0901`）**：共享目录的日常 `git fetch/pull/push` 统一走仓库级 deploy key（`secrets/github/ssh_config`），使不具备 `gh` 登录的 GPU worker 也可拉取固定版本（如只读 checkout）。若用户独享的持久开发机（如 `kml-0901`）本机已安装并登录 `gh` 用于 GitHub API 管理，**`gh` 凭据必须仅留在开发机本机容器目录（如 `/root/.config/gh/`），严禁复制到仓库、共享 Ceph 运行时目录或临时 GPU 实例**。
- **独立非共享远端模式**：所有 GitHub API 操作使用控制端 `gh`；不得将 `gh` token、keychain 或账号配置复制到远端服务器。

配置步骤：
1. 先检查此项目是否已有经核验的专属 deploy key：公钥指纹、仓库 key 列表中的指纹/ID、`read_only=false`、目标 `secrets/github/` 中的对应私钥及 transport 配置。完整且有效时复用，不每次生成重复 key。已有不明或其他仓库的 key 不覆盖、不借用。
2. 尚无专属 key 时，在私有路径生成唯一 Ed25519 key（切勿放进共享工作区代码目录或入 Git），并通过已登录 `gh` 注册公钥：

   ```bash
   ssh-keygen -t ed25519 -f '<private-key-path>' -N '' -C '<owner>/<project> deploy'
   gh repo deploy-key add '<private-key-path>.pub' --repo '<owner>/<project>' --allow-write --title '<alias>-<project>'
   ```

   目录权限 700、私钥 600、公钥 644。
3. 将私钥、公钥落盘到 `<runtime-root>/secrets/github/`（非共享模式从本地私有目录安全传至远端 `<runtime-root>/secrets/github/`，权限同上），不经过代码仓库、不放临时公共目录、不输出 key 内容。
4. 在 `<runtime-root>/secrets/github/` 写仓库专用 `ssh_config` 和 `github_known_hosts`（从 GitHub 官方公开指纹核实 host key）。关键设置：`IdentityFile` 指向专属私钥、`IdentityAgent none`、`IdentitiesOnly yes`、`BatchMode yes`、`StrictHostKeyChecking yes`、`UserKnownHostsFile` 指向项目私有文件。常规端口不可达时可在项目私有 config 使用 `ssh.github.com:443` 经已核验代理连接，不能通过关闭主机校验排障。
5. 仓库级 `git config core.sshCommand` 指向该 `ssh_config`；remote `origin` 使用 `git@github.com:<owner>/<project>.git`。
6. 在共享工作区或无 `gh` 登录的计算节点用 Git 执行 `ls-remote`/`fetch` 验证读取，再提交真实文档改动并用该通道正常 `push`、读取 GitHub ref 验证，作为实际写入证据（不制造空提交，不创建临时分支，不 force push）。

记录 key ID、公开指纹、仓库、私钥存放路径和读写验证时间，不记录私钥内容。交接时提示 key 生命周期：撤销创建它的 token/App 后，该 key 可能被删除，按 [gh 官方说明](https://cli.github.com/manual/gh_repo_deploy-key_add) 重新核查。

## E. 收尾同步

新 AGENTS 必须写明及时、自主提交、推送 GitHub，并在各自模式下完成对应同步验收：

1. 将工作区路径、开发机信息、动态 GPU 登记模板（及已核查实例快照或待绑定说明）、credential 入口写入 AGENTS；私有 SSH/key 文件留运行时 `secrets/`。
2. 所有写入、提交和推送只允许发生在仓库主分支，不创建、切换到或推送新分支。
3. **KML 共享开发机模式**：提交身份设好（如 `suruihan` / `suruihan@kml`），确认共享工作区（`kml-0901`）当前在主分支且通过 deploy key 正常推送后，核对共享工作区 `git rev-parse HEAD` 与 GitHub 主分支 `refs/heads/<default_branch>` 一致，并核对 `git status --short`（个人笔记本副本不纳入同步清单）。
4. **独立非共享远端模式**：本机与远端串行同步，核对本机 HEAD、GitHub 主分支 `refs/heads/<default_branch>` 与远端 HEAD 一致，并核对两端 `git status --short`。
5. 交付中说明实际代码版本、private 可见性、开发机与（如有）GPU 实例快照状态、deploy key 验证结果、working tree 状态及未验证的执行环境。完成 bootstrap 后不自动启动后续研究作业。
