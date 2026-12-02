# `kml-0901` 到 KML 实例直连免密 SSH 与代理 SOP

适用控制端：`kml-0901`（`/root/.ssh/`）。辅助引导（仅在需要通过浏览器 SSO + 一次性 WebShell 写入公钥时可选）：MacBook 上的 `/Users/suruihan/dev/kml-remote-helper`。

目标：在 **`kml-0901`** 上通过 `ssh kml-<name>` 内网直连指定 KML 实例、执行命令并取回输出与退出状态，支持 `kml-0901` 与目标实例双向文件传输，并按任务需要配置目标实例海外代理。**不再给 MacBook 配置新的 `kml-<name>` 别名、本地转发端口或常驻 WebSocket 隧道。**

## 独立配置、一次性引导与授权边界

新实例统一在 `kml-0901` 配置集群内网 TCP 直连，不建立 MacBook 隧道、不在目标实例常驻 `ws_ssh_server.py`。若需用 MacBook 上的 `agent-browser` 完成企业 SSO 与一次性 WebShell 来注入 `kml-0901` 公钥，只把其当作一次性引导通道，用完即清理临时目录，绝不在 MacBook `~/.ssh/config` 或 `~/dev/relay/kml-ws/` 留下任何配置。完整规则见 [SKILL.md](../SKILL.md#独立配置一次性引导与授权边界)。

## 0. 默认先在 `kml-0901` 复用已有连接

用户要求使用或切换到已有别名时，在 **`kml-0901`** 上只执行一次：

```bash
ssh -o BatchMode=yes -o ConnectTimeout=30 kml-<name> hostname
```

（若当前会话跑在 MacBook 上，则通过 `ssh -o BatchMode=yes kml-0901 'ssh -o BatchMode=yes -o ConnectTimeout=30 kml-<name> hostname'` 检查 `kml-0901` → `kml-<name>`，不在 MacBook 本地直接连 `kml-<name>`。）

连接成功即停止 SSH 检查，继续用户任务。若本次任务已从 `kml-0901` 通过该别名成功执行命令，直接复用结果，不再探测。无需读取后续配置章节，也不强制关闭 ControlMaster 或另做交互式验收。

仅任务需要代理时，将检查合并进同一次连接：

```bash
ssh -o BatchMode=yes -o ConnectTimeout=30 kml-<name> \
  'hostname; printenv http_proxy https_proxy no_proxy NO_PROXY'
```

需要访问网络时，以任务中的实际请求验证即可，不额外重复探测。代理变量缺失不等于 SSH 失败，只处理代理部分。

快速路径不查询平台记录、不枚举全部 worker、不核对端口或指纹，也不修改配置或另建隧道。没有目标冲突证据时，不为寻找冲突展开核验；用户明确指定的新记录与已有绑定冲突时，不能仅凭连接成功认定满足请求。

仅以下情况进入后续流程：

- `kml-0901` 上别名不存在，或用户明确要求新建、重新配置、变更绑定：按第 1–6 节中适用部分执行。
- 连接失败：先按第 7 节的对应错误处理，仅读取和执行需要的修复步骤；修复后验收受影响部分一次即停止。
- 已知绑定与用户指定目标不符：核对目标并在 `kml-0901` 重新绑定。

主机密钥冲突仅在实际报错时针对性处理，不自行设置 `StrictHostKeyChecking=no` 绕过。切换执行服务器不触发全量 SSH 重配，也不自动扩展到 GPU、共享存储、环境或 checkpoint 审计；这些由实际作业需求决定。

**第 1–6 节为新建或重新配置流程，不是每次调用的检查清单。局部修复只验收受影响部分；全部 worker 的配置与验收仅用于新建或重新配置整组 launcher 连接。**

## 1. 先确定目标实例

一个训练任务可以有多个运行记录，一个运行记录可以有 launcher 和多个 worker。SSH 配置必须绑定具体开发机或具体运行记录中的实例。

配置前记录以下信息：

| 字段 | 来源与用途 |
| --- | --- |
| SSH 别名 | 用户指定，例如 `kml-1200`（配置在 `kml-0901` `/root/.ssh/config`） |
| 项目 ID | 页面 URL 的 `/project/<id>`，优先用数字 ID |
| 开发机 ID | 开发机详情；用于开发机配置 |
| 任务 ID、运行记录 ID | 训练任务 URL 的 `unifiedTasks/<taskId>` 与 `selectedRecordId=<recordId>` |
| Pod、容器、集群、命名空间 | 目标实例的 WebShell 链接或详情 |
| 实际内网 IP、主机名 | 目标实例内网 IP 与 `hostname`（`kml-0901` 直连地址） |
| 直连 SSH 端口 | 目标容器已监听的直连端口（如 `$SSHD_PORT` / 默认容器 `sshd` 或独立 `sshd_direct` 端口） |

规则：

- 训练任务必须使用带 `selectedRecordId` 的 URL，或明确的运行记录 ID。URL 中的 `_t` 只是时间戳。
- 普通训练记录默认在 `kml-0901` 配置直连到该记录的 Running launcher。
- **配置含 worker 的训练记录时，默认同时在 launcher 上配置全部 worker 的免密 SSH 连接和快捷别名，并逐台验证；只有 launcher 可登录不算完成。**
- 单独配置 worker 时，必须明确完整 Pod 名，例如 `kml-task-<taskId>-record-<recordId>-prod-worker-0`。
- 只有机器名称或截图时，先在 KML 核对它所属的记录、Pod 与项目，再执行配置。不要把机器名称直接当作开发机 ID。
- `gpu1/gpu2/...` 可能指向镜像预置或其他集群地址。必须核对 `/etc/hosts`；SSH 端口也不能默认认为是 22。

## 2. `kml-0901` 客户端准备

在 `kml-0901` 上备份 `/root/.ssh/config` 并生成或复用客户端 Ed25519 密钥（例如每实例独立 `/root/.ssh/id_ed25519_kml_<name>`）：

```bash
mkdir -p /root/.ssh && chmod 700 /root/.ssh
if [ -f /root/.ssh/config ]; then
  cp -p /root/.ssh/config /root/.ssh/config.before-kml-<name>-$(date +%Y%m%d-%H%M%S)
fi
if [ ! -f /root/.ssh/id_ed25519_kml_<name> ]; then
  ssh-keygen -q -t ed25519 -N '' -f /root/.ssh/id_ed25519_kml_<name> -C 'kml-0901->kml-<name>'
fi
chmod 600 /root/.ssh/id_ed25519_kml_<name>
chmod 644 /root/.ssh/id_ed25519_kml_<name>.pub
cat /root/.ssh/id_ed25519_kml_<name>.pub
```

**只取 `.pub` 公钥内容用于注入目标实例；私钥必须留在 `kml-0901` 的 `/root/.ssh/`，不得复制到目标容器、共享 `/mmu_vlm_hdd` 或 MacBook。**

## 3. 目标实例引导、`kml-0901` 直连配置与 worker 联通

### 3.1 引导注入 `kml-0901` 公钥与确认直连 `sshd`

按当前已有通道选择最小引导方式（目标都是：**不触碰 MacBook `~/.ssh/config` 与 `~/dev/relay/kml-ws/`**）：

- **方式 A（已有可用路径或用户直接给出了可控通道）**：直接通过该路径在目标容器执行下文目标端脚本。
- **方式 B（新实例尚无 SSH 入口，且当前在带浏览器 SSO 的 MacBook 环境）**：利用 `/Users/suruihan/dev/kml-remote-helper/bin/kml` 的解析逻辑与 `/Users/suruihan/dev/kml-remote-helper/resources/scripts/kml-webshell-run.py`，在 `/tmp/kml-oneshot-<name>/` 下临时运行一次性 WebShell 脚本，取得目标内网 `IP / hostname / 监听端口` 并写入 `kml-0901` 公钥，完成后立刻 `rm -rf /tmp/kml-oneshot-<name>/`。**禁止执行 `kml add` 或在 MacBook 留下任何 Host 块和隧道守护。**
- **方式 C（当前直接在无头 `kml-0901` 上且无可用入口）**：输出 `kml-0901` 公钥与下方目标端脚本，请用户在 KML WebShell 粘贴运行并返回内网 IP 与端口。

目标端脚本逻辑（保留原有 `authorized_keys`；若容器无合适直连 `sshd` 则拉起独立 `sshd_direct`）：

```bash
set -eu
PUBKEY='<kml-0901-pubkey-line>'
PORT="${DIRECT_SSH_PORT:-21004}"
mkdir -p /root/.ssh && chmod 700 /root/.ssh

# 1) 若目标已有监听 0.0.0.0 且支持 PubkeyAuthentication 的 sshd，可直接写入 /root/.ssh/authorized_keys 并复用其端口；
#    或者按以下方式启用独立的 authorized_keys_direct + 独立 sshd 端口（互不干扰且不依赖容器默认 sshd 配置）：
touch /root/.ssh/authorized_keys_direct && chmod 600 /root/.ssh/authorized_keys_direct
grep -qxF "$PUBKEY" /root/.ssh/authorized_keys_direct || printf '%s\n' "$PUBKEY" >> /root/.ssh/authorized_keys_direct

# 确保主机密钥存在；若端口已被占用则换空闲端口（21004..21099 等）
ssh-keygen -A >/dev/null 2>&1 || true
if ! ss -lnt 2>/dev/null | grep -q ":${PORT} "; then
  /usr/sbin/sshd -f /dev/null -p "${PORT}" \
    -o ListenAddress=0.0.0.0 \
    -o HostKey=/etc/ssh/ssh_host_ed25519_key \
    -o HostKey=/etc/ssh/ssh_host_ecdsa_key \
    -o HostKey=/etc/ssh/ssh_host_rsa_key \
    -o PermitRootLogin=prohibit-password \
    -o PubkeyAuthentication=yes \
    -o PasswordAuthentication=no \
    -o AuthorizedKeysFile=/root/.ssh/authorized_keys_direct \
    -o PidFile="/root/.ssh/sshd_direct_${PORT}.pid" \
    -o UsePAM=yes \
    -o Subsystem="sftp /usr/lib/openssh/sftp-server" \
    -E "/var/log/sshd_direct_${PORT}.log"
fi

echo "HOST=$(hostname)"
echo "IPS=$(hostname -I)"
echo "PORT=${PORT}"
```

### 3.2 在 `kml-0901` 写入直连 SSH 配置块

拿到实测的 `IP`、`hostname` 和 `PORT` 后，在 `kml-0901` 的 `/root/.ssh/config` 移除旧的 `# >>> kml-<name>-direct ... # <<< kml-<name>-direct`（如有冲突旧块一并清理），写入：

```sshconfig
# >>> kml-<name>-direct
Host kml-<name> <IP> <hostname>
    HostName <IP>
    Port <PORT>
    User root
    IdentityFile /root/.ssh/id_ed25519_kml_<name>
    IdentitiesOnly yes
    BatchMode yes
    StrictHostKeyChecking accept-new
    ServerAliveInterval 30
    ServerAliveCountMax 3
# <<< kml-<name>-direct
```

首次连通后检查主机公钥已正确写入 `kml-0901` 的 `/root/.ssh/known_hosts`；若项目约定要求严格校验（如 `StrictHostKeyChecking=yes`），在首次核验指纹后将配置块改为 `StrictHostKeyChecking yes`。

### 3.3 同时配置 launcher 到全部 worker 的免密连接

从 `kml-0901` 登录 `kml-<name>`（`launcher`）后：
1. 从该运行记录的实例列表取得全部 worker 的 Pod、主机名和 IP；分别通过已有 SSH 查询 `$SSHD_PORT`，并核对监听端口。
2. 先复用 launcher 到目标 worker 的可用认证方式。需要配置公钥时，优先使用 launcher 已有的 `/root/.ssh/id_rsa`，通过实际专用端口测试。若密钥确实未获授权，通过已有 SSH 将 launcher 的公钥加入其 `authorized_keys`，保留已有内容。私钥留在 launcher。
3. 备份 launcher 的 `/root/.ssh/config`，为每个 worker 写入独立配置块：包含 `worker-<编号>`、`kml-w<编号>`、其真实 `gpuN` 别名、IP 和完整主机名；设置 `HostName`、实际 `Port` 与 `User root`。公钥方式按需设置 `IdentityFile`、`IdentitiesOnly yes` 与 `BatchMode yes`，已有可用认证配置直接沿用。
4. 按 `/etc/hosts` 核对 `gpuN` 与 worker 的对应关系。**gpu 编号不一定等于 worker 编号加一。** 对已有同名配置先核对并替换，避免 OpenSSH 优先使用旧块中的端口。不要直接追加互相冲突的 Host 块。
5. 在 launcher 上使用配置后的快捷名称逐台执行 `ssh worker-<编号> hostname` 和 `ssh gpuN hostname`，核对返回的主机名。不能仅验证带 `-p` 参数的命令后就交付。

例如，运行记录 **101314600** 的 worker-0 对应 gpu1，在 launcher 的 `/root/.ssh/config` 中配置为：

```sshconfig
# >>> kml-record-101314600-workers
Host worker-0 kml-w0 gpu1 10.48.50.140 aiplatform-wlf3-ge98-243.idchb2az3.hb2.kwaidc.com
    HostName 10.48.50.140
    Port 21015
    User root
    IdentityFile /root/.ssh/id_rsa
    IdentitiesOnly yes
    BatchMode yes
    StrictHostKeyChecking accept-new
    ServerAliveInterval 30
    ServerAliveCountMax 3
# 为同一记录的其他 worker 添加各自 Host 块
# <<< kml-record-101314600-workers
```

此示例的 IP、端口和 gpu 映射只适用于该记录，配置新记录时必须重新核对。launcher 上的 `kml-w0` 是远端 SSH 别名，与 `kml-0901` `/root/.ssh/config` 中的别名属于不同主机配置，不能混用。

## 4. launcher 故障时的 worker 连接

只使用 `kml-0901` 已有独立 worker SSH 别名或可用内网直连路径。没有可用路径时报告阻塞原因。

## 5. 在目标实例配置自动代理

新建配置使用以下默认值；已有实例仅修改直连规则时保留代理地址：

```bash
export http_proxy=http://oversea-squid1.jp.txyun:11080
export https_proxy=http://oversea-squid1.jp.txyun:11080
export no_proxy=localhost,127.0.0.1,localaddress,localdomain.com,internal,.internal,corp.kuaishou.com,test.gifshow.com,staging.kuaishou.com
export NO_PROXY="$no_proxy"
```

只配置本次指定的实例。先读取环境与两个配置文件，合并已有的 `no_proxy` / `NO_PROXY` 排除项。下方脚本从当前环境保留代理地址和排除项；若文件中还有未加载的自定义项，先加入 `values`。检查旧代理赋值的位置，清理已确认的重复赋值，避免后续覆盖。复杂条件或动态赋值应按原意手动合并。

以下脚本在目标实例以 root 执行，从 **`kml-0901`** 通过 `ssh kml-<name>` 执行（不要在无需海外代理的本地环境误覆盖）。它备份并更新 `/etc/environment`，在 `/root/.bashrc` 的提前返回语句之前加入代理设置：

```bash
python3 - <<'PY'
from pathlib import Path
import re
import os
import shlex

values = {
    'http_proxy': 'http://oversea-squid1.jp.txyun:11080',
    'https_proxy': 'http://oversea-squid1.jp.txyun:11080',
    'no_proxy': 'localhost,127.0.0.1,localaddress,localdomain.com,internal,.internal,corp.kuaishou.com,test.gifshow.com,staging.kuaishou.com',
}
for key in ('http_proxy', 'https_proxy'):
    values[key] = os.environ.get(key) or values[key]
items = []
for source in (os.environ.get('no_proxy', ''), os.environ.get('NO_PROXY', ''), values['no_proxy']):
    for item in source.split(','):
        item = item.strip()
        if item and item not in items:
            items.append(item)
values['no_proxy'] = values['NO_PROXY'] = ','.join(items)
def backup(path, original):
    dest = Path(str(path) + '.before-kml-proxy')
    if not dest.exists():
        dest.write_text(original)
        dest.chmod(path.stat().st_mode & 0o777)

path = Path('/etc/environment')
original = path.read_text()
backup(path, original)
lines = [x for x in original.splitlines()
         if not any(re.match(r'^\s*' + k + r'\s*=', x) for k in values)]
lines += [f'{k}="{v}"' for k, v in values.items()]
path.write_text('\n'.join(lines) + '\n')

path = Path('/root/.bashrc')
original = path.read_text()
backup(path, original)
start, end = '# >>> kml-proxy', '# <<< kml-proxy'
original = re.sub(r'(?ms)^' + re.escape(start) + r'\n.*?^' +
                  re.escape(end) + r'\n?', '', original)
# 仅移除独占一行的简单赋值；执行前已确认这些旧值已合并。
original = re.sub(r'(?m)^(?:export\s+)?(?:http_proxy|https_proxy|no_proxy|NO_PROXY)=[^\n]*\n?', '', original)
block = '\n'.join([start] + [f'export {k}={shlex.quote(v)}' for k, v in values.items()] + [end, ''])
path.write_text(block + original)
PY
```

已打开的 shell 不会自动刷新环境。从 `kml-0901` 通过别名执行新的远程命令，或按任务需要打开交互式 shell 验证，允许复用 SSH 连接。若仍缺变量，检查 sshd 的 PAM 环境加载和 shell 启动文件。

## 6. 新建或修改配置后的验收（均在 `kml-0901` 发起）

验收以 `kml-0901` 上别名的实际能力为准。允许连接复用与现有认证方式；仅在排查连接复用掩盖配置变更等具体故障时禁用复用。已有连接快速复用不执行本节，局部修复只验收受影响部分；通过后停止检查。

在 `kml-0901` 通过别名执行命令，核对返回主机名、输出与退出状态。示例：

```bash
ssh -o BatchMode=yes -o ConnectTimeout=30 kml-<name> hostname
```

自动化任务应能使用已有密钥直接运行，无需逐次手动输入密码，也无需为验收另建交互式会话。

新建或整体重配时，在 `kml-0901` 用任务文件或小型临时文件完成一次上传和下载，核对取回内容即可。已有实际双向传输结果可直接作为证据。可选择 `scp`、`rsync` 或 SSH 标准输入/输出，使用一种可用方式即可；不要求同时支持全部传输工具。在 `kml-0901` 上 `scp` 示例：

```bash
scp /tmp/ssh_check.txt kml-<name>:/tmp/ssh_check.txt
scp kml-<name>:/tmp/ssh_check.txt /tmp/ssh_check_back.txt
```

本次配置或修复代理时，从 `kml-0901` 通过别名执行 `printenv http_proxy https_proxy no_proxy NO_PROXY`。HTTP/HTTPS 代理地址应符合预期，`no_proxy` 与 `NO_PROXY` 一致，保留原有排除项与 `internal,.internal`。只在任务需要交互式 shell 时检查该 shell。

**新建或重新配置含 worker 的整组 launcher 连接时，还必须通过 launcher 到全部 worker 的验收。** 在 launcher 上执行以下命令，并将名称列表替换为该记录全部 worker：

```bash
set -e
for node in worker-0 worker-1 worker-2; do
  printf '%s -> ' "$node"
  ssh -n -o BatchMode=yes -o ConnectTimeout=10 "$node" hostname
done
```

再逐台验证配置的 `gpuN` 快捷名称，允许复用连接。每个 worker 还应具备上述双向文件传输能力，已有实际传输结果可复用。若某个 worker 已故障或没有可用 SSH 路径，应明确列出该实例和失败原因，不将整组连接标记为已完成。

若要确认代理网络可用，可在目标实例执行 `curl -I --connect-timeout 10 --max-time 20 https://huggingface.co`。环境变量存在只证明已配置，网络连通性以实际请求为准。

### 6.1 修改 `.internal` 直连规则后的对照验证

从 `kml-0901` 通过别名执行新的远程命令运行 curl 对照测试，允许复用 SSH 连接。用临时本地 HTTP 服务监听 `127.0.0.1` 的随机端口，以 `--resolve` 将一个 `.internal` 测试域名映射到该服务。命令显式指定不可用的本地代理，例如 `--proxy http://127.0.0.1:1`（先确认该端口未监听），保留会话中的 `no_proxy` / `NO_PROXY`，不传 `--noproxy`。

`.internal` 请求应直接返回本地服务响应。换成不在排除列表中的普通域名，使用同样的映射和代理，应出现代理连接失败。请求设置 `--max-time 5`，测试结束关闭临时服务。该对照证明 curl 按域名分流；内部 DNS、实际业务服务和其他客户端需以用户所用客户端的真实请求验证。

`.internal` 是域名后缀，不是 IP 网段。curl 支持该后缀匹配，不使用 `*.internal`；直接通过 IP 访问时需单独列出 IP 或客户端支持的 CIDR。参见 [curl 代理环境变量说明](https://github.com/curl/everything-curl/blob/master/usingcurl/proxies/env.md)。

## 7. 持久运行与故障处理

直连模式下，依赖目标容器内的直连 `sshd` 持续运行；容器销毁、重启或迁移 IP/端口变化时需重新探测新 IP/端口并更新 `kml-0901` 的 `/root/.ssh/config`（以及若使用独立 `sshd_direct` 且非随容器自启，需确认进程存活）。

| 现象 | 排查与处理 |
| --- | --- |
| 连接超时 / `No route to host` | 确认目标实例是否仍处于 Running 状态、IP 是否因重建变化（必要时通过一次性 WebShell 重查内网 IP） |
| `Connection refused` | 检查目标容器内的 `sshd` / `sshd_direct_<port>.pid` 是否存活及实际监听端口，必要时重新拉起 |
| `Permission denied (publickey)` | 核对 `kml-0901` 的 `IdentityFile`、目标端实际端口对应的 `AuthorizedKeysFile`（`authorized_keys` 或 `authorized_keys_direct`）及文件权限（`.ssh` `700`、密钥文件 `600`） |
| 主机指纹变化报错 | 先通过平台/WebShell 核对是否重建，确认合法后再更新 `kml-0901` `/root/.ssh/known_hosts` 旧记录；不设 `StrictHostKeyChecking=no` |
| 一次性 WebShell 401 / 登录过期 | 在带浏览器端刷新企业 SSO 后重跑引导，或请用户直接执行一次性注入命令 |
| `gpu1` 等别名登录失败 | 核对它的 IP、端口及密钥；使用已核对的实例地址与专用 SSH 端口 |
| 新会话无代理 | 检查目标实例 `/etc/environment` 与 `/root/.bashrc` |
| launcher 故障而 worker 存活 | 使用第 4 节已有独立 SSH 路径 |

## 8. 替换或移除旧别名

修改前备份 `kml-0901` 的 `/root/.ssh/config`。移除 SSH 配置时，删除该别名对应的完整标记块并保留其他 Host：

```text
# >>> kml-<name>-direct
Host kml-<name> ...
...
# <<< kml-<name>-direct
```

确认该配置未写入 MacBook `~/.ssh/config`（若用户明确要求顺手清理过去遗留在 MacBook 的旧 `kml-<name>` 块，才按用户要求清理，不要默认改动 MacBook 的 `kml-0901` 配置）。

新建或重新配置的交付说明：**`kml-0901` 上的 SSH 命令**、项目、运行记录、目标 Pod、实测主机名、内网 IP 与端口、代理验证结果、未改动 MacBook SSH 确认，以及含 worker 时每个 worker 的 launcher 侧别名、`gpu` 映射、IP、SSH 端口和逐台验证结果。

