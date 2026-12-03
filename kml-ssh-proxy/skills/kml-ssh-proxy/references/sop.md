# Mac 和 `kml-0901` 的 KML 免密 SSH 与代理 SOP

两端使用 `ssh kml-<name>` 登录同一个 KML 实例。`kml-0901` 的 `/root/.ssh/config` 走内网直连，Mac 的 `~/.ssh/config` 通过 `ProxyJump kml-0901` 到达目标。两端各用自己的密钥。

## 独立配置、一次性引导与授权边界

Mac 复用现有的 `kml-0901` 入口。若需浏览器 SSO 上的 WebShell 访问目标，使用 Mac 上的 `kml-remote-helper` 做一次性引导，用完后清理临时目录。两端客户端配置按第 3 节写入。完整规则见 [SKILL.md](../SKILL.md#独立配置一次性引导与授权边界)。

## 0. 在实际执行端复用已有连接

使用已有别名时，从 Mac 或 `kml-0901` 的实际执行端运行一次：

```bash
ssh -o BatchMode=yes -o ConnectTimeout=30 kml-<name> hostname
```

连接成功后继续用户任务。本次任务在该端已有成功的命令可直接作为连接证据。用户明确要求把两端配齐时，补齐缺少的一端。

仅任务需要代理时，将检查合并进同一次连接：

```bash
ssh -o BatchMode=yes -o ConnectTimeout=30 kml-<name> \
  'hostname; printenv http_proxy https_proxy no_proxy NO_PROXY'
```

需要访问网络时，以任务中的实际请求验证即可，不额外重复探测。代理变量缺失不等于 SSH 失败，只处理代理部分。

快速路径不查询平台记录、不枚举全部 worker、不核对端口或指纹，也不修改配置或另建隧道。没有目标冲突证据时，不为寻找冲突展开核验；用户明确指定的新记录与已有绑定冲突时，不能仅凭连接成功认定满足请求。

仅以下情况进入后续流程：

- 所需端的别名不存在，或用户明确要求新建、重新配置、变更绑定：按第 1–6 节中适用部分执行。
- 连接失败：先按第 7 节的对应错误处理，仅读取和执行需要的修复步骤；修复后验收受影响部分一次即停止。
- 已知绑定与用户指定目标不符：核对目标并按用户指定范围更新绑定。

主机密钥冲突仅在实际报错时针对性处理，不自行设置 `StrictHostKeyChecking=no` 绕过。切换执行服务器不触发全量 SSH 重配，也不自动扩展到 GPU、共享存储、环境或 checkpoint 审计；这些由实际作业需求决定。

**第 1–6 节为新建或重新配置流程，不是每次调用的检查清单。局部修复只验收受影响部分；全部 worker 的配置与验收仅用于新建或重新配置整组 launcher 连接。**

## 1. 先确定目标实例

一个训练任务可以有多个运行记录，一个运行记录可以有 launcher 和多个 worker。SSH 配置必须绑定具体开发机或具体运行记录中的实例。

配置前记录以下信息：

| 字段 | 来源与用途 |
| --- | --- |
| SSH 别名 | 用户指定，默认同时写入 Mac 的 `~/.ssh/config` 与 `kml-0901` 的 `/root/.ssh/config` |
| 项目 ID | 页面 URL 的 `/project/<id>`，优先用数字 ID |
| 开发机 ID | 开发机详情；用于开发机配置 |
| 任务 ID、运行记录 ID | 训练任务 URL 的 `unifiedTasks/<taskId>` 与 `selectedRecordId=<recordId>` |
| Pod、容器、集群、命名空间 | 目标实例的 WebShell 链接或详情 |
| 实际内网 IP、主机名 | 目标实例内网 IP 与 `hostname`（`kml-0901` 直连地址） |
| 直连 SSH 端口 | 目标容器已监听的直连端口（如 `$SSHD_PORT` / 默认容器 `sshd` 或独立 `sshd_direct` 端口） |

规则：

- 训练任务必须使用带 `selectedRecordId` 的 URL，或明确的运行记录 ID。URL 中的 `_t` 只是时间戳。
- 普通训练记录默认把两端的别名绑定到该记录的 Running launcher。
- **配置含 worker 的训练记录时，默认同时在 launcher 上配置全部 worker 的免密 SSH 连接和快捷别名，并逐台验证；只有 launcher 可登录不算完成。**
- 单独配置 worker 时，必须明确完整 Pod 名，例如 `kml-task-<taskId>-record-<recordId>-prod-worker-0`。
- 只有机器名称或截图时，先在 KML 核对它所属的记录、Pod 与项目，再执行配置。不要把机器名称直接当作开发机 ID。
- `gpu1/gpu2/...` 可能指向镜像预置或其他集群地址。必须核对 `/etc/hosts`；SSH 端口也不能默认认为是 22。

## 2. 两端客户端准备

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

在 Mac 上先确认现有入口能用 `ssh -o BatchMode=yes kml-0901 hostname` 执行命令。优先复用 `~/.ssh/id_ed25519_kml`，缺少可用密钥时在 Mac 生成一把客户端 Ed25519 密钥。备份 Mac 的 `~/.ssh/config`，记录所用密钥的路径。只取两端各自的 `.pub` 内容注入目标，私钥保留在各自客户端。

## 3. 目标实例引导和两端 SSH 配置

### 3.1 写入客户端公钥并确认目标 `sshd`

按当前已有通道选择引导方式：

- **方式 A（已有可用路径或用户直接给出了可控通道）**：直接通过该路径在目标容器执行下文目标端脚本。
- **方式 B（当前在带浏览器 SSO 的 Mac 上）**：利用 `/Users/suruihan/dev/kml-remote-helper/bin/kml` 的解析逻辑与 `resources/scripts/kml-webshell-run.py`，在 `/tmp` 临时运行 WebShell 脚本，核对目标地址和端口并写入所需公钥。用完清理临时目录。Mac 的持久别名使用第 3.4 节的 Host 块。
- **方式 C（当前只可操作无头 `kml-0901`，且目标无可用入口）**：提供已取得的公钥与目标端命令给用户在 KML WebShell 执行。若还未取得 Mac 公钥，等有 Mac 访问能力后通过已配置的 `kml-0901` 连接补写。

先核实已有 `sshd` 的监听端口及实际授权文件。若该端口可从 `kml-0901` 访问且授权文件可写，将两端的公钥追加到该文件并复用端口。若平台授权文件只读或没有合适的监听端口，选一个空闲端口启动独立 `sshd`。在下面的示例中填入实际 IP、端口和所需公钥。只配置一端时，公钥列表只填该端的公钥。

```bash
set -eu
ip='<instance-ip>'
port=21004
keys=/root/.ssh/authorized_keys_direct
install -d -m 700 /root/.ssh
install -d /run/sshd
touch "$keys"
chmod 600 "$keys"
while IFS= read -r key; do
  grep -qxF "$key" "$keys" || printf '%s\n' "$key" >> "$keys"
done <<'KEYS'
<kml-0901-public-key>
<mac-public-key>
KEYS

if ! test -s /etc/ssh/ssh_host_ed25519_key; then
  ssh-keygen -A
fi
/usr/sbin/sshd -f /dev/null -p "$port" \
    -o ListenAddress="$ip" \
    -o HostKey=/etc/ssh/ssh_host_ed25519_key \
    -o PermitRootLogin=prohibit-password \
    -o PubkeyAuthentication=yes \
    -o PasswordAuthentication=no \
    -o KbdInteractiveAuthentication=no \
    -o AuthorizedKeysFile="$keys" \
    -o PidFile="/root/.ssh/sshd_direct_${port}.pid" \
    -o UsePAM=yes \
    -o 'Subsystem=sftp internal-sftp' \
    -E "/var/log/sshd_direct_${port}.log"

printf 'HOST=%s\nIP=%s\nPORT=%s\n' "$(hostname)" "$ip" "$port"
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

### 3.4 在 Mac 写入同名 ProxyJump 别名

先确认 `kml-0901` 能访问目标 SSH 端口。备份 Mac 的 `~/.ssh/config`，把以下 Host 块写在宽泛规则之前，替换任何冲突的同名块，避免 OpenSSH 优先取到旧值。`HostName` 和 `Port` 使用第 3.2 节的相同值，`IdentityFile` 使用第 2 节选定的 Mac 密钥。

```sshconfig
# >>> kml-<name>
Host kml-<name>
    HostName <IP>
    Port <PORT>
    User root
    ProxyJump kml-0901
    IdentityFile ~/.ssh/id_ed25519_kml
    IdentitiesOnly yes
    IdentityAgent none
    BatchMode yes
    StrictHostKeyChecking accept-new
    ServerAliveInterval 30
    ServerAliveCountMax 3
# <<< kml-<name>
```

此示例将目标实例认证限定为 Mac 上的密钥文件。跳板沿用 Mac 上已有的 `Host kml-0901` 及其认证方式。目标 `sshd` 应已安装 Mac 的公钥。若 Mac 上没有文件形式的密钥且明确使用 SSH agent，按实际认证方式指定本机身份。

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

## 6. 新建或修改配置后的验收

在两端分别验证同名别名。允许连接复用与现有认证方式；仅在排查连接复用掩盖配置变更等具体故障时禁用复用。已有连接快速复用按第 0 节，局部修复只验收受影响的一端。

在 Mac 和 `kml-0901` 各运行一次以下命令，确认免密且返回同一个实际目标主机名。涉及远程执行时在 `kml-0901` 确认输出与退出状态。

```bash
ssh -o BatchMode=yes -o ConnectTimeout=30 kml-<name> hostname
```

自动化任务应能使用已有密钥直接运行，无需逐次手动输入密码，也无需为验收另建交互式会话。

新建或整体重配时，在 `kml-0901` 用任务文件或小型临时文件完成一次上传和下载，核对取回内容即可。已有实际双向传输结果可直接作为证据。可选择 `scp`、`rsync` 或 SSH 标准输入/输出，使用一种可用方式即可；不要求同时支持全部传输工具。在 `kml-0901` 上 `scp` 示例：

```bash
scp /tmp/ssh_check.txt kml-<name>:/tmp/ssh_check.txt
scp kml-<name>:/tmp/ssh_check.txt /tmp/ssh_check_back.txt
```

Mac 需要传文件时可以用同一别名执行 `scp`，沿用 `ProxyJump`。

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

两端依赖同一个目标 `sshd`。容器重建后确认授权文件和 `sshd` 是否还可用，必要时重新引导。IP 或端口变化时更新两端的 Host 块。

| 现象 | 排查与处理 |
| --- | --- |
| 连接超时 / `No route to host` | 确认目标实例是否仍处于 Running 状态、IP 是否因重建变化（必要时通过一次性 WebShell 重查内网 IP） |
| `Connection refused` | 检查目标容器内的 `sshd` / `sshd_direct_<port>.pid` 是否存活及实际监听端口，必要时重新拉起 |
| Mac 跳板失败 | 先确认 Mac 能通过现有入口登录 `kml-0901`，再核对 `kml-0901` 到目标端口可达。若报 `administratively prohibited`，检查现有入口是否允许 SSH TCP 转发 |
| `Permission denied (publickey)` | 区分失败的是跳板认证还是目标认证。核对相应客户端的 `IdentityFile` 与被连接端口的授权文件 |
| 主机指纹变化报错 | 先通过平台或 WebShell 确认是否重建，再更新报错客户端的 `known_hosts` 中对应的旧记录 |
| 一次性 WebShell 401 / 登录过期 | 在带浏览器端刷新企业 SSO 后重跑引导，或请用户直接执行一次性注入命令 |
| `gpu1` 等别名登录失败 | 核对它的 IP、端口及密钥；使用已核对的实例地址与专用 SSH 端口 |
| 新会话无代理 | 检查目标实例 `/etc/environment` 与 `/root/.bashrc` |
| launcher 故障而 worker 存活 | 使用第 4 节已有独立 SSH 路径 |

## 8. 替换或移除旧别名

修改前备份本次涉及的 SSH 配置。按用户指定的范围更新或移除对应 Host 块，保留其他 Host 和现有 `kml-0901` 入口。

`kml-0901` 的直连块使用 `# >>> kml-<name>-direct` / `# <<< kml-<name>-direct`，Mac 的跳板块使用 `# >>> kml-<name>` / `# <<< kml-<name>`。

交付时分别说明 Mac 和 `kml-0901` 的 SSH 命令及验证结果，列出运行记录、目标 Pod、内网 IP 和端口。含 worker 时说明 launcher 侧别名与 `gpu` 映射。报告本次代理验证结果和仍待完成的操作。

