<!-- 生成说明：替换全部 {{变量}}，按事实填写未知项，并按模式保留/删除条件块（然后删除本生成说明与条件标记注释）：
1) KML 共享开发机模式（如 kml-0901 + 动态 GPU 实例）：保留 SHARED_DEV、REMOTE、KML；删除 STANDALONE_REMOTE、LOCAL_ONLY。
2) 独立非共享远端模式：保留 STANDALONE_REMOTE、REMOTE（若为 KML 则保留 KML，否则删除 KML）；删除 SHARED_DEV、LOCAL_ONLY。
3) 纯单机非 KML 模式：保留 LOCAL_ONLY；删除 SHARED_DEV、STANDALONE_REMOTE、REMOTE、KML。
资源索引行必须来自本次核查或明确标为待接入/待补；kml_idle_job_status 只填目标 GPU 实例已查询状态或未部署/尚未绑定/待核实。 -->
# AGENTS.md — {{project_name}} 项目工作约定

本文件约束开发本项目的 agent 与协作者，不是被训练模型的 system prompt。用户最新明确指令优先；研究方案、阈值、模型与预算由项目计划确定。
工作区初始化仅准备目录、开发约定、Git、GitHub 与已指定计算环境的同步和凭据；不自动安装研究环境、下载数据、调用付费 API 或启动训练。

| 项目 | 已确定内容 |
|---|---|
| 项目目标与范围 | {{project_scope}} |
| 主控/开发工作区（`{{control_host}}`） | `{{primary_workspace}}`（{{workspace_topology_note}}） |
| 允许存储根 / 运行时根 | `{{storage_root}}` / `{{runtime_root}}` |
| GitHub 私有仓库 | {{repository_url}} |
| 主分支 | `{{default_branch}}` |
| 主计划与状态入口 | {{plan_status_entry}}；未建立时明确注明 |
| 约定维护时间 | {{checked_at_with_timezone}} |

## 1. 执行位置与接手

主控/开发机 `{{control_host}}` 负责主要代码、文档、配置与账本编辑、GitHub 管理、不依赖 GPU 的检查与分析，以及向动态 GPU/计算实例（若有）调度与监控计算作业。在用户授权的范围内自主完成可逆开发、检查与修复，不因修改行数增加人工门槛。
<!-- BEGIN SHARED_DEV -->
所有工作按“持久无 GPU 开发机（`{{control_host}}`）”与“动态 GPU 训练服务器”分工执行，不再把个人笔记本（如 MacBook）作为工作链路节点。
<!-- END SHARED_DEV -->
<!-- BEGIN STANDALONE_REMOTE -->
本机负责编辑与 GitHub 管理；远端服务器负责环境、数据、模型与 GPU 任务，并按下方分工执行。
<!-- END STANDALONE_REMOTE -->
<!-- BEGIN LOCAL_ONLY -->
无独立远端计算服务器，按用户要求与本机资源执行。
<!-- END LOCAL_ONLY -->
每次开工、接手、上下文恢复或重启代理，先读用户最新要求、主计划、状态、交接与最近失败记录，核对依赖、用户已明确的限制和停止条件；缺少用户提供的 GPU/API 上限不构成阻塞。
核对代码 commit 和未提交修改；接管作业时检查进程、日志、checkpoint、数据游标与累计成本，不能只凭聊天或旧记录推断状态。
分清已完成、仍运行、尚未开始与证据不足；涉及“当前、最近、最新”等判断时，核对会话日期并现场检查或联网核实，注明时间与时区。

### GPU 与 API 的默认自主使用授权

**用户已授权 Agent 为完成本项目任务，主动使用本项目可用的 GPU 和已配置的模型 API。不得向用户索要 GPU 时长、GPUh、API token 数、调用次数或支出上限，也不得在使用前反复请求授权。** 这项授权覆盖任务范围内的训练、推理、评测、CUDA smoke、profile、judge/teacher 调用和必要重试；接手、恢复上下文或切换执行代理不撤销授权。

用户未指定使用上限时，由 Agent 自行估算资源和成本，选择合适的并行度、批量、运行规模及停止条件，并记录实际 GPUh、API token、调用次数、重试和费用。**估算与记录是 Agent 的职责，不是等待用户给出预算数字的启动门槛。** 用户明确给出的限制、暂停或停止指令优先，平台实际配额与资源权限仍须遵守。

使用现有项目资源和已配置凭据，不泄露密钥，不干扰他人作业。没有可用资源、凭据或额度时，报告具体阻塞并继续其他可完成工作，不把阻塞转化为例行预算询问。此授权不包括新增购买、充值、租用机器，也不允许越过冻结评测、数据封存或任务范围另开实验。

### 长任务的后台等待与定时轮询

执行耗时较长的任务（如 GPU 训练与评测、数据采集等）时，如果决定后台等待，必须安排定时轮询，确保长任务顺利执行。此要求适用于 `{{control_host}}` 开发机及当前绑定的计算服务器，不依赖 KML 占卡监测；仅启动后台作业或日志采集器不算完成轮询设置。

轮询方式按以下优先级选择：优先使用当前 harness（Claude Code、Codex 或正在使用的其他 harness）提供的循环定时任务（若在 Codex 中跟踪具体作业，在当前任务持续检查，不创建应用 Automations）；没有此类能力时，退回 CLI 中 `sleep` 后唤醒再检查的方式。长任务及其日志、PID/tmux 会话、进度游标和监控状态须持久化在持久开发机或目标计算节点上，不依赖个人笔记本保持开机或客户端 SSH 长连接不断开。根据作业预估持续时长选择间隔，定时、适时轮询：较短作业用较短间隔，较长作业适当延长，出现异常或临近预计结束时缩短间隔。记录预计耗时、间隔和调度任务标识，并随实际进度调整。

每轮检查作业进程或调度状态、日志与进度更新、错误和资源状态，同时核查监控或调度任务本身仍存活、输出在更新。监控失效时及时恢复，不把没有告警视为作业正常。作业结束或失败后核验结果、退出状态与资源释放，记录最终状态，再停止对应轮询；接手或恢复上下文时核对轮询仍有效，避免重复创建。工作区初始化阶段仅写入本约定，不为尚未启动的工作创建轮询。

### 评测与训练验证的阶段性汇报和异常处置

处于正式评测阶段，或训练过程中运行验证集验证时，必须结合定时轮询，主动向用户汇报截至当前的评测状态，不能只在全部结束后给出一次结果。汇报间隔按预计总时长、样本规模和风险确定并记录，可随推进速度与异常情况调整；避免逐样本刷屏，也不能长时间无实质状态。

每次阶段性汇报至少包含：已完成数/总数或完成比例、当前正确率及其分子分母（指标适用时）、失败/无效/跳过数量、吞吐或近期推进速度、已运行时间和 ETA。正确率或 ETA 暂时不可计算时，说明原因、当前可用的替代信号和预计可得时点；不得把缺失指标写成 0，也不得把未知、评分失败或基础设施错误混入正确率分母。

若正确率、测试进度或有效样本数出现异常，包括但不限于指标突降或明显偏离合理区间、进度或分母长期不增长、错误/无效/跳过样本激增、吞吐骤降、ETA 持续明显漂移，必须立即检查数据与 split、样本和评分语义、日志、进程/调度状态、资源与输出文件更新。先保存现场和异常样本，再判断是否继续；存在整次结果失效或污染风险时应暂停扩量，修复后做最小验证，并从最近有效状态恢复或明确重跑范围。异常、判断、处置和恢复点须及时汇报并写入实验记录，不能拖到评测结束才发现评测无效。

<!-- BEGIN REMOTE -->
### 开发机与 GPU 实例的分工与连接

| 角色 | 本次核对结果 |
|---|---|
| 主控/开发机 `{{control_host}}` | {{control_host_identity}}；工作区 `{{primary_workspace}}`，运行时根 `{{runtime_root}}`；{{control_host_gpu_policy}} |
| 动态 GPU / 计算服务器 | {{remote_server_summary}} |
| 存储与代码耦合 | {{storage_coupling_note}} |
| Git 凭据与权限位置 | `deploy key` 元数据：key_id={{deploy_key_id}}，公钥 fingerprint={{deploy_key_fingerprint}}，私有配置位于 `{{runtime_secret_dir}}`（仅记录路径，不记录文件内容）；`gh` 凭据说明：{{gh_auth_policy}} |

`{{control_host}}` 负责代码、文档、配置与账本编辑、GitHub 同步、不依赖 GPU 的检查与 CPU 侧分析/API 调用，以及通过 SSH 向计算节点派发、监控与轮询实验作业。
GPU / 计算服务器负责模型推理、训练、GPU 评测、CUDA/NCCL smoke、GPU profile，以及需在计算节点侧执行的大规模并行准备或环境安装；不得擅自到未经核验的实例或其他项目目录运行本项目实验。
连接计算实例及 `worker-N` 时保持 SSH 主机身份校验（核验指纹写入 `known_hosts` 后使用 `StrictHostKeyChecking=yes`，不设置 `StrictHostKeyChecking=no`）。计算实例切换、record、hostname、端口或主机指纹变化时先核对新实例，不跨实例沿用旧别名、端口或 worker 映射。
<!-- END REMOTE -->

## 2. 存储、环境与大产物

项目运行时根为 `{{runtime_root}}`，集中存放 `envs/`、`cache/`、`datasets/`、`models/`、`runs/`、`logs/`、`tmp/` 与 `secrets/`。
所有项目安装、缓存、临时文件和下载分片写入允许目录；不写他人目录、系统 Python、系统驱动目录或未经允许的根盘位置。
约定 conda prefix 为 `{{runtime_root}}/envs/research`，对应 Python 为该 prefix 下 `bin/python`；当前尚不存在（待建立）。
环境入口建议为 `scripts/project_env.sh`；这是待实施约定，只有文件实际创建并验收后，才要求开发机（同架构环境时）及计算节点的每个项目进程先 source 它。
环境入口应明确项目 Python 与缓存目录，核查工具默认的 `/tmp`、用户缓存及注册文件；不修改 `HOME`，项目 Python 缺失时不能默默用系统 Python 运行实验。
**本项目必须使用 conda 管理环境依赖**，在项目运行时根的 `envs/` 下创建隔离 conda prefix；不得以 venv、uv 环境或系统 Python 替代。确有需要时可在该 conda 环境内使用 pip 补充依赖，但仍须由同一项目 conda Python 执行。
明确记录 conda prefix 与项目 Python 的绝对路径，成套锁定 Python、框架、wheel 和 kernel 依赖；环境尚未创建时注明待建立，不因写入本约定就自动安装环境。
将 `CONDARC`、`CONDA_PKGS_DIRS`、`CONDA_ENVS_PATH` 与安装缓存导向允许目录，核查用户环境注册；多进程及 worker 核对实际 conda Python，避免继承其他项目的 site-packages。
下载前核对空间、网络与版本，优先断点续传，记录 revision、清单、数量、字节数和必要校验；不把代理凭据或未经用户指定的代理地址写死进仓库；下方 KML 专节中用户指定的无凭据代理命令可保留在 AGENTS。
代码、配置、锁文件、manifest、小型指标、预测、失败分析与成本记录入 Git；模型、原始大数据、checkpoint、大日志和完整批量轨迹留在运行时根。
manifest 关联来源、精确版本、生成 commit、命令、产物位置与恢复方法，不能因产物被 ignore 就丢弃实验记录。
清理唯一大产物前先完成可恢复备份并核对数量、字节与必要校验，记录保留策略和 `BACKED_UP.md`；不复用其他项目的备份账号或目录。

<!-- BEGIN KML -->
### KML 网络代理设置

按访问目标选择国内代理或海外代理；需要直连时取消代理。以下命令仅影响执行命令的 shell 及其后续子进程，不表示实例已按目标要求自动切换代理（部分开发机交互 shell 预设海外代理，访问国内/内网服务时须显式切换或取消）。工作区初始化只写入配置，不自动切换代理或修改 shell 启动文件；实际使用前核验连通性，worker 进程按需显式设置，不假定开发机或 launcher 的环境会自动传递。

国内代理：

```bash
export http_proxy=http\://10.66.28.231:11080 https_proxy=http\://10.66.28.231:11080 no_proxy=localhost,127.0.0.1,localaddress,localdomain.com,internal,corp.kuaishou.com,test.gifshow\.com,staging.kuaishou.com
```

海外代理：

```bash
export http_proxy=http\://oversea-squid1.jp.txyun:11080 https_proxy=http\://oversea-squid1.jp.txyun:11080 no_proxy=localhost,127.0.0.1,localaddress,localdomain.com,internal,corp.kuaishou.com,test.gifshow\.com,staging.kuaishou.com
```

取消代理：

```bash
unset -v http_proxy https_proxy no_proxy
```

### KML 存储与 GPU 技能

KML 工作区放在 `/mmu_vlm_hdd/home/rhsu/playground/{{project_name}}`，运行时放在同一根下的 `{{project_name}}-data`；所有项目写入保持在该允许根内。
首次接入新 GPU 实例及实例重建后检查共享挂载和各 worker 可见性；共享目录只准备一份，不向各节点 `/root` 复制环境或权重。
负责 KML GPU 调度、作业启动、并行调整、吞吐优化或排障的代理，必须从可用技能列表定位并读取 `kml-gpu-usage`；主代理派发时写明此要求。
技能位置变化时重新定位；找不到时先记录缺失并补齐，不能静默跳过后启动 GPU 作业。仅在无 GPU 开发机编辑文档或跑纯 CPU 检查不因此启动 GPU 作业。

### KML 可随时停止的空闲占卡程序

共享程序入口为 `/mmu_vlm_hdd/home/rhsu/idle-job-can-kill-anytime/idle-job`，说明见同目录 `AGENTS.md` 和 `README.md`。**持久无 GPU 开发机（如 `kml-0901`）不纳入占卡调度，严禁在开发机上执行 `idle-job start/stop/run`**。占卡状态随实际使用的 GPU 实例及作业变化，当前 GPU 实例占卡状态：{{kml_idle_job_status}}。每次使用 GPU 前必须在**当前目标 GPU 实例的 launcher** 上重新核查；不能从共享目录存在或历史测量推断目标实例已启用。

**用户已授权 Agent 在执行本项目训练、推理、评测、CUDA smoke、调试或 GPU profile 前，直接停止当前实例的此占卡程序，无需再次确认。** 它是可抢占的空闲负载；共享代码的多个实例分别保存 PID、暂停标记和训练预约，只操作本项目允许的目标实例，保留其他真实作业。

**同批次不同任务的开始和结束时间可能不同，部分 GPU 会更早空闲。使用 GPU 期间，某些卡使用完且没有安排后续任务时，必须立即启动当前实例的占卡程序为这些卡补位，不等待同批次其他任务结束；用户已授权此补位，无需再次确认，也不以此前已启用占卡为前提。** 按卡核对真实任务和预约，不能仅凭瞬时利用率为零判断空闲。

在目标实例的 launcher 上执行：

```bash
/mmu_vlm_hdd/home/rhsu/idle-job-can-kill-anytime/idle-job status
# 资源范围已知时使用逐卡预约；以下节点和卡号须按本实例清单替换。
/mmu_vlm_hdd/home/rhsu/idle-job-can-kill-anytime/idle-job run --gpus worker-0:0,1 -- bash /path/to/project-task.sh
```

占卡按单张 GPU 调度。正式任务优先用 `run --gpus NODE:0,1 -- <项目 conda 前台命令>`，多节点重复 `--gpus`；在 CPU 准备前预约选定卡，只停止和验收这些卡的占卡负载。不同卡、不同结束时间的独立任务分别包装，可并行且各自解除预约；GPU 作业期间保持监测启用，未预约的空闲卡继续自动补位。`--gpus` 只声明预约，项目脚本须用 CUDA_VISIBLE_DEVICES / 框架映射显式绑定所预约卡，且等待全部远端 GPU 作业结束。

每项独立任务结束或失败退出后，立即确认其 GPU 进程退出并释放自己的预约，再检查后续安排。监测已启用时由守护下一轮检测立即补位，无需重复启动；未启用或已暂停时，在核实其余运行中及 CPU 准备中的任务均受有效预约保护后，在目标 launcher 执行下列命令，并逐卡确认空闲卡已补位、真实作业未受影响。后续任务开始前仍须先预约并释放对应占卡负载。

```bash
/mmu_vlm_hdd/home/rhsu/idle-job-can-kill-anytime/idle-job start
/mmu_vlm_hdd/home/rhsu/idle-job-can-kill-anytime/idle-job status
```

整实例任务或范围不明时使用兼容入口 `run --`；仅提交后台任务、无法保持 wrapper 等待时先执行该入口的 `stop`，补齐真实任务的有效预约或确认其全部结束后及时 `start`。`stop` 仍是整实例停止，不能作为逐卡调度的默认步骤。停止后确认相应节点和卡的本程序子进程为零、相关显存释放，再按项目准入启动；不能停止真实任务或删除其他任务预约。

不要只杀单个 CUDA 子进程，守护可能重新拉起；不全局 pkill、不根据 nvidia-smi PID 直接 kill。程序未部署时记录事实和补位阻塞，不额外部署占卡；停止失败、身份不符或状态未知时先排查，不能虚称已释放或补位。只管理当前容器的 --local 模式必须在查询、停止和执行中保持一致。

逐卡 run 正常结束会释放自己的预约，无需停止或重启其他卡；SIGKILL 残留预约必须先核实对应真实任务全部结束。手动暂停后按上述逐卡补位流程及时恢复监测，不等待其他受预约保护的任务结束，也不启动其他实例。创建工作区和只读调查阶段只检查路径及已有状态，不切换占卡状态。占卡程序自身解释器不替代本项目 conda 环境，GPU 权限和预算仍按本项目约定。
<!-- END KML -->

## 3. Git、同步与凭据

**本项目只允许在主分支 `{{default_branch}}` 写入，不允许创建、切换到或推送任何新分支。** 开始修改前确认当前位于主分支并检查 working tree，然后 `git fetch origin`；若当前不在主分支，先安全处理已有修改并切回主分支，不能在其他分支继续写入。所有提交、推送和同步都必须以主分支为目标。

本项目要求及时、自主地提交并推送 GitHub。每个可验收工作包完成并通过必要检查后，审阅 diff，用明确路径在主分支提交本次改动，随后推送主分支；不等待用户再次要求“提交”或“推送”，不把仅本地提交作为交付终点。
用户明确要求“暂不提交”“不推送”“仅本地”或只更新某一端时，按该范围执行，但不得因此另开分支。同步遵守本节快进和活动作业保护规则；遇到分叉、未审阅修改、活动作业占用共享 checkout 或连接失败时，保留现场并报告阻塞，不覆盖修改或打断作业。自主 Git 同步不扩大数据下载、API 调用、训练或评测的授权。

提交、推送前再次核对主分支远端变化，只做可确认的快进同步。
出现分叉或未审阅修改时保存 diff 并消解，不强推，不用 `reset --hard`、`clean -fd` 丢弃未审阅修改，也不通过新建分支绕过分叉。
<!-- BEGIN SHARED_DEV -->
`{{control_host}}` 与 GPU 训练机共享同一个存储 checkout（`{{primary_workspace}}`），不存在需要二次同步的独立服务器代码副本；个人笔记本本地副本不纳入同步清单。正因目录共享，**只要 GPU 计算节点正在运行读取该目录代码的作业，禁止在 `{{control_host}}` 或任何节点并发 `git pull`、`git checkout` 或修改运行中作业读取的脚本与配置**。每次实验固定主分支 commit；需要保留多个版本或并行开发时，使用 commit/tag 或只读隔离 checkout（不创建新分支），不得边跑训练边改共享运行脚本。
如需执行未提交代码，先保存可重建补丁与配置快照；不得声称实际执行代码已由 commit 完全固定。
新增 GitHub 仓库默认私有；复用已有仓库时核对 owner、URL 与权限，不擅自改变已有仓库可见性或 origin。
共享工作区 Git 传输（`git fetch` / `pull` / `push`）统一使用仓库级 `core.sshCommand` 指向运行时 `secrets/github/ssh_config`（专用读写 deploy key）；`deploy key` 不授予 GitHub API 或账号权限，只记录 `key_id`、公钥 fingerprint 与配置路径，不记录私钥内容。
若 `{{control_host}}` 为用户独享的持久开发机，用户可按需直接在该机本机用户目录（如 `/root/.config/gh/`）安装并登录 `gh` 用于 GitHub API 与仓库管理；**严禁把 `gh` token 或账号凭据复制到仓库、共享运行时目录或临时 GPU 训练实例**。
私钥、`.env`、API key、代理凭据和私有 SSH 配置不入 Git、不进日志；不以 `set -x`、`env` 或请求 headers 输出秘密。
共享工作区本地提交身份统一为 `user.name = {{git_user_name}}`、`user.email = {{git_user_email}}`；SSH 传输使用项目局部配置及经验证的 `known_hosts`，不覆盖全局 SSH/Git，不设置 `StrictHostKeyChecking=no`。
推远端与同步完成时，核对共享工作区（`{{control_host}}`）`HEAD` 与 GitHub 主分支 `origin/{{default_branch}}` ref 一致，并报告工作区 working tree 状态及未提交内容；受阻时保留现场并报告已完成项、阻塞原因和恢复动作，不宣布完成。
<!-- END SHARED_DEV -->
<!-- BEGIN STANDALONE_REMOTE -->
worker 使用代码期间不并发 pull、checkout 或 commit。每次实验固定主分支 commit；需要保留多个版本时使用 commit/tag 或只读隔离 checkout，不创建新分支。
如需执行未提交代码，先保存可重建补丁与配置快照；不得声称实际执行代码已由 commit 完全固定。
新增 GitHub 仓库默认私有；复用已有仓库时核对 owner、URL 与权限，不擅自改变已有仓库可见性或 origin。
本机使用 `gh` 管理 GitHub，账号认证与仓库凭据均不得入 Git。
私钥、`.env`、API key、代理凭据和私有 SSH 配置不入 Git、不进日志；不以 `set -x`、`env` 或请求 headers 输出秘密。
**本项目要求在提交并推送 GitHub 时，同时自主同步已指定远端服务器的项目 checkout，不等待用户另行要求。推远端 = 同步远端服务器 + 推送 GitHub。** 用户要求“推远端”时同样更新两端；仅完成 GitHub push 不算完成。按本节同步规则执行，验收本机 HEAD、远端 HEAD 与 GitHub 主分支 ref 一致，并分别检查两端 working tree。用户明确限定只同步其中一端时按该范围执行；某端受阻时分别报告已完成项、未同步项、阻塞原因和恢复动作，不宣布整体完成。
远端服务器仅使用本仓库独立的读写 deploy key 进行 Git 传输，不能复制本机 `gh` token 或复用其他仓库私钥；deploy key 不授予 GitHub API 或账号权限，只记录 key_id、公钥 fingerprint 与配置路径，不记录私钥内容。
远端 Git 传输使用项目局部 SSH 配置及经验证的 known_hosts；不覆盖全局 SSH/Git，不设置 `StrictHostKeyChecking=no`。
远端提交使用可识别的项目 Git identity；本次授权和凭据连通性通过核验后才能 push，历史测试不能代替本次检查。
无法直连时可用已核验的 Git 通道或经 SSH 传输 git bundle，在允许目录落盘并校验快进关系；不能强制重置掩盖分叉。
同步完成核对本机 HEAD、GitHub 主分支 ref 与远端 HEAD，分别报告 working tree 状态和未同步内容。
<!-- END STANDALONE_REMOTE -->
<!-- BEGIN LOCAL_ONLY -->
如需执行未提交代码，先保存可重建补丁与配置快照；不得声称实际执行代码已由 commit 完全固定。
新增 GitHub 仓库默认私有；复用已有仓库时核对 owner、URL 与权限，不擅自改变已有仓库可见性或 origin。
主控工作区使用 `gh` 管理 GitHub，账号认证与仓库凭据均不得入 Git；只有用户明确排除 GitHub 建库或推送时才跳过建库与推送验收。
私钥、`.env`、API key、代理凭据和私有 SSH 配置不入 Git、不进日志；不以 `set -x`、`env` 或请求 headers 输出秘密。
同步完成时核对主控工作区 `HEAD` 与 GitHub 主分支 `origin/{{default_branch}}` 一致，并报告 working tree 状态与未提交内容。
<!-- END LOCAL_ONLY -->

<!-- BEGIN REMOTE -->
## 4. GPU 清单与调度

由于训练用 GPU 实例会随任务动态变更，本节不再把单个历史实例写死为唯一机器，而是提供动态实例登记模板、调度核对流程及 `docs/resources/` 索引；本项目任务的 GPU 使用已按默认自主授权允许，无需另索训练额度或时长上限。

### 动态 GPU 实例登记模板（接入或切换实例时填写并入库）

每次接入新 GPU 实例、实例重建或切换活跃实例前，从 `{{control_host}}` 先核查目标实例并保存带时间戳的快照到 `docs/resources/<alias>-<YYYYMMDD>.json`（必要时附文本原始输出），按下列字段核对：

| 字段 | 登记要求与核对项 |
|---|---|
| 实例标识与别名 | KML/集群别名（如 `kml-1200`）、`task_id`、`record_id`、`launcher pod` 名称、集群标识 |
| 开发机直连配置 | `/root/.ssh/config`（或对应 SSH 配置）别名、`IP:Port`、专用私钥路径、已核验的 `known_hosts` 主机指纹（执行 `StrictHostKeyChecking=yes`） |
| 节点与映射 | `GPU launcher`（不要称“本机”，以与 `{{control_host}}` 区分）及全部 `worker-N` 的 IP、SSH 端口、hostname、`gpuN` 别名 |
| 逐卡硬件与健康 | 逐节点实测 GPU 型号、数量、索引、UUID、总/空闲显存、计算进程、逻辑 CPU、内存与共享挂载读写验证 |
| 占卡程序状态 | 在目标 `GPU launcher` 上实测 `idle-job status`（如适用：实例 ID、守护状态、pause 状态、已有预约、逐节点占卡进程） |
| 核对时间与快照 | Asia/Shanghai（UTC+08:00）核查时间及 `docs/resources/` 快照文件路径 |

### `docs/resources/` 核验快照与当前实例状态索引

| 实例 / 状态 | 节点与 GPU 概要 | 核对时间与说明 | 证据入口 |
|---|---|---|---|
{{gpu_resource_rows}}

从 `{{control_host}}` 连接活跃 GPU 实例 launcher 时使用已核验的直连配置与 `known_hosts`；GPU launcher 连接其同实例 `worker-N` 时显式使用 `ssh -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/root/.ssh/known_hosts worker-N`，读取已核验的可信主机记录。

每个发现的 worker 单列；无法连接或无权使用的节点注明原因，不计入可用总量。没有 GPU 时明确写未发现，命令缺失时写未知。
GPU launcher 的 `nvidia-smi` 只表示该节点可见卡；hostfile slots 或平台分配数不等于逐节点 GPU 实测数，更不等于健康、空闲或授权使用数量。
每次调度前核对实例、节点、GPU UUID、显存、利用率、CUDA/通信健康、CPU/RAM、磁盘和挂载，保存带时间的资源快照。
根据实测峰值和余量安排任务，不要求整卡完全空闲；共驻须验证显存、计算、IO 与通信波动，不能挤占、修改或终止其他人的任务。
先最小 smoke，再代表性 profile，再扩健康可用资源；卡数、模型并行和 batch 由任务规模、有效吞吐、实际资源余量和用户已明确的限制决定，不继承其他项目的固定拓扑。
显式登记节点、卡号、rank、端口、输出目录与服务资源；hostfile 不会自动启动多节点作业，框架 launcher/resource pool 必须实际验收。
长作业保存启动命令、PID/进程组、会话、checkpoint 与恢复位置。代理退出不等于作业退出，恢复前先查进程，防止重复启动。
吞吐按有效任务或 token 衡量，排查环境等待与 IO；成本按实际分配或预留卡数随时间积分，包含等待、失败、短测和重跑，不按利用率折扣 GPUh。
OOM 先检查峰值、最长样本和并发；预算或共同配置变化须保持对照可比并重做必要基线，不靠删难样本提高成绩。
不全局 `pkill`、强制停止共享集群或修改系统驱动；只清理确认属于本作业或本文件明确授权可停止的进程，PID 映射不明时不能 kill。
<!-- END REMOTE -->

## 5. 实验协议与证据

### 脚本参数配置

所有脚本的参数配置都不得写死在脚本中，必须在使用脚本时通过命令行参数传入。路径、模型、数据集、运行规模、超参数和资源配置等均遵守此要求。调整配置时修改调用参数，不修改脚本源码。

按用户目标和原论文制定计划，明确复现与适配的差别；冻结模型、数据、方法、指标、评测协议、验收及停止条件后再运行。资源和成本由 Agent 自行估算，用户未给预算数字时照常推进。
仅创建工作区或编写计划时不自动开始实验或另开聊天。执行本项目任务所需的 GPU 和已配置 API（包括付费 API、teacher/judge）按默认自主授权直接使用，不另索教师额度、训练时间或 token/支出上限。后续动作保持在用户任务范围内。
先验证数据和评分语义、接口、最小连续执行及恢复，再扩量；需要训练时检查更新、checkpoint、重载与评测切换，而非只看程序退出码。
模型、数据和工具锁定精确 revision；训练、验证、测试划分及污染控制按任务制定，测试集不能用于调参、筛选、合成或教师生成。
同一研究对照保持模型起点、有效数据/token、生成和计算预算可比；多项同时变化时说明无法单独归因的范围。
保留任务/样本 ID、split、seed、代码/数据/模型/评分版本、逐样本结果及排除原因；私有标签、隐藏测试和评测真值隔离于模型可见输入。
使用模型 API 时记录版本、prompt、缓存、重试与用量，不记录密钥；缺失或 UNKNOWN 单列，不能伪造或填 0 代替未测结果。
区分论文报告、社区描述、现场测量与推测；loss 下降、权重变化、单次涨分或工程跑通不能证明方法有效，结论依据匹配对照和适当的不确定性。

### 每次训练与评测的持久化保留

**如果 GPU 所在服务器存储空间足够，每次模型训练与评测必须持久化保留所有能够保留的信息，不能只保留汇总指标或挑选的成功案例。** 启动前核对产物所在挂载的实际可用空间、项目配额与预计增量，并记录带时间的容量判断；运行中关注增长，不能把文件系统总容量当作本项目可用容量。

- 模型过程：保存全部样本的完整输入、prompt、输出和 rollout，多轮对话、动作、工具调用/返回与可取得的环境状态；保存实际可取得的 token IDs、logprobs、训练/attention mask、奖励及中间评分。成功、失败、截断、取消和重试样本均保留，不事后只筛选高分轨迹。
- judge model（若有）：保存每次评分的实际可见输入、原始返回、逐项评分、返回的理由、解析结果或错误，以及模型/prompt/评分协议版本、调用 ID、缓存/重试和实际用量；只保存 API 实际返回的信息，不要求未返回的隐含推理。
- 运行与恢复：保存配置、代码/环境/数据/模型版本、样本及运行 ID、完整日志、逐步指标、错误和已产生的 checkpoint，以及可取得的优化器/调度器状态、随机数状态、数据游标与其他恢复材料。过程产物应随运行持续落盘，避免只在正常结束时保存。

这些大产物放在允许的运行时根 `runs/<run_id>/`，用 manifest 关联文件清单、字节数、格式、版本、样本/动作/评分 ID 与恢复方式；manifest、小摘要与可控体积结果入 Git，不把全量大轨迹或 checkpoint 提交 Git。记录不包含认证密钥、认证 token、带凭据 headers 或其他认证秘密。
空间不足时先记录可用容量/配额、估计需求和受影响内容，再明确调整策略（如无损压缩、分片或经授权的备份），不能默默关闭记录或丢弃产物；若仍无法完整保留，逐项注明实际保留、缺失、原因及对复现的影响。框架未提供或实际无法保存的字段同样注明缺失，不能虚称已完整留存。清理仍遵守第 2 节的备份与保留规则。

## 6. 子代理协作

使用子代理时，主代理负责调度、验收、综合与汇报，原子任务负责人不为形式递归拆分。
派发写清目标、输入、依赖、可编辑文件、执行位置、预算、验收与返回内容；无文件/资源争用可并行，不能为并行越过依赖。
同一文件只指定一个编辑负责人；主代理维护卡号、端口、运行目录、checkout 和 API 配额。工作包 ID 与实验 run_id 分开并关联。
返回做了什么、产物、证据、限制、活动作业、成本与下一步；不能直接把子代理返回等同实验成功。
失联先查进程和产物，再交接目标、diff、日志、checkpoint、错误、剩余预算及恢复方法；正常作业接管观察，不重复提交。
不能虚称已委派或已完成。

## 7. 实验账本与恢复

首次开展实验时建立 `docs/experiments/index.md`、`status.md` 与 `records/<run_id>.md`；它们是约定入口，未创建前不能声称已有账本。
机器可读版本、资源与配置放 `manifests/experiments/`，小型结果放 `results/experiments/`，大产物放运行时根的 `runs/<run_id>/`；既有证据用链接关联，不移动活动作业。
每次运行记录 run_id、parent_run_id、attempt_id、状态与带时区时间；以下八项必填，未知或不适用明确说明：

1. 目的、假设、阶段、协议与预先定义的继续/停止判据。
2. 对照 run_id、唯一改动和保持项；多项变化的归因限制。
3. 数据、模型、参数、工具、奖励/评分、split 与精确版本。
4. seed、commit/补丁、环境锁、Python、GPU 实例别名及节点/GPU、资源快照、命令、PID、日志、游标与恢复 checkpoint。
5. 核心指标、分母、差值、不确定性、逐样本证据，以及 GPUh、墙钟、CPU 与 API 成本；失败也记成本。
6. 是否符合启动前预期，区分符合、不符合与证据不足。
7. 证据支持的结论、混杂、负结果与 pass / revise / stop / inconclusive 决定。
8. 下一动作、负责人、依赖、验收、剩余预算与停止理由。

启动前写计划不填结果；运行中及时记录关键事件；结束或失败后同步索引、状态与主计划，未通过验收不能勾完成。
修订/重试保留旧记录并建立 parent_run_id；同协议续跑可沿用 run_id，但另记 attempt_id、恢复位置与累计成本，重启不能清零预算。
异常先保存命令、规模、版本、完整错误与现场，隐藏凭据；查官方源码、文档、发布说明、论文与 issue，记录链接、日期和版本差异。
根据最可能原因做最小可逆验证再修复，检查研究语义和必要基线；不擅自换用户指定的框架、模型或协议。
基础设施重试最多 2 次，同因重复失败须改诊断，不以换 run_id 绕过次数或预算；合理排障耗尽后说明所缺外部条件，继续不依赖它的工作。
方法无提升或假设被否定是研究结果，不是必须修到成功的工程异常；到停止条件保留证据并交付决定，不无限加跑。

## 8. 汇报与完成标准

阶段汇报使用可用的 `unpack` 技能组织表达；技能不可用时直接按“做了什么 → 观察到了什么 → 意味着什么 → 下一步”清楚说明，不因此阻塞交付。
先解释指标回答的问题，再给数字和分母；解释缩写、比较条件与限制，区分已完成、仍运行、未验证，不能以抽象措辞代替验收。
交付前核对可追溯版本、八项账本、失败和成本、剩余预算、checkpoint/恢复、产物备份、凭据与大文件隔离及活动作业身份。
<!-- BEGIN SHARED_DEV -->
工作区同步与交付任务完成时，核对共享工作区（`{{control_host}}`）与 GitHub 主分支 `origin/{{default_branch}}` 的同一 commit 及工作区 working tree 状态（个人笔记本本地副本不纳入同步清单）；资源检查和环境尚未验收的项单列。
<!-- END SHARED_DEV -->
<!-- BEGIN STANDALONE_REMOTE -->
工作区同步任务完成时，核对本机/GitHub/远端服务器的同一 commit 与各端 working tree；资源检查和环境尚未验收的项单列。
<!-- END STANDALONE_REMOTE -->
<!-- BEGIN LOCAL_ONLY -->
工作区同步任务完成时，核对本机与 GitHub 主分支 `origin/{{default_branch}}` 的同一 commit 及 working tree 状态；资源检查和环境尚未验收的项单列。
<!-- END LOCAL_ONLY -->
交接落盘，注明下一读取位置、动作依赖、负责人、开发机及计算实例是否仍有活动作业和剩余预算；不能预写成功或省略负结果。
