---
name: codex-subagent
description: >-
  Orchestrate OpenAI Codex CLI as an autonomous engineering subagent while the
  primary agent handles strategy, research framing, synthesis, writing, and
  final verification. Use whenever delegating code implementation, refactoring,
  tests, data/training/evaluation pipelines, remote SSH/GPU batch experiments,
  multi-worker parallel runs, plotting/statistics scripts, or read-only
  code/red-team audits to Codex CLI.
---

# Codex CLI Subagent Delegation (`codex-subagent`)

本技能规范「**主代理负责思考、设计与终审 + Codex CLI 子代理负责代码与工程执行**」的双层协作工作流，适用于任意可调用本地 shell 的主代理，支持单任务、多子代理并行（含远程集群/多卡 GPU 调度）以及按 `session_id` 精确续聊返修。

---

## 1. 分工边界

- **外包给 Codex CLI 子代理**：
  - 代码编写、重构、单元测试与脚本工程化；
  - 数据处理、模型推理、训练、评测与自动化实验管线；
  - 远程服务器作业编排、GPU 批处理运行、监控、排障与日志分析；
  - 结果汇总、统计检验（如 bootstrap / 显著性检验）与可视化绘图脚本；
  - 纯本地代码审查或红队对抗审计（使用 `read-only` 模式）。
- **主代理亲自完成**：
  - 课题构思、研究 framing、假设提出与技术选型；
  - 文献调研、相关工作定位与机制综合解读；
  - 研究计划书、论文正文、技术报告、项目文档与实验总账点评；
  - 派发前的需求拆解与验收门禁制定、并行资源划分、完成后的独立核查与 Git 同步把关。
- **轻量例外**：极小范围的只读检查、简单 Git 同步、几行内的配置或文档微调，直接由主代理就地完成。

---

## 2. 标准执行流程（5 步闭环）

### Step 1：先写完整 Prompt 文件（不口头裸派）

在临时草稿目录（例如 `/tmp/codex-subagent/<run_id>/` 或当前会话工作草稿目录）为每个子代理单独创建 Prompt 文件，按任务类型参考本技能附带的模板：

- 工程实现 / 远程 GPU 实验：[task-prompt-template.md](./resources/task-prompt-template.md)
- 纯本地代码审查 / 红队审计：[review-prompt-template.md](./resources/review-prompt-template.md)

每个 Prompt 必须写清 5 要素：
1. **目标与上下文**：需复用的既有模块/接口、项目约定（如 `AGENTS.md`、conda 环境、代理设置）。
2. **精确输入输出路径与参数**：避免硬编码猜测路径。
3. **严格隔离边界**（多子代理并行时尤为关键）：
   - 互不重叠的文件命名空间、远端运行时目录、GPU 节点/卡号；
   - 除非主代理明确授权，禁止执行全局 GPU 启停或 `git add/commit/push/pull/checkout/merge`。
4. **分级验收门禁**：静态语法/类型检查 → 最小 smoke 验证数值精度与边界 → 全量运行 → 资源/进程释放确认与回执。
5. **精简输出与交付清单**：明确落盘文件列表、日志位置与最终摘要字段；禁止向 stdout 倾倒整份大文件或大段原始日志。

### Step 2：按模式启动子代理（支持单路或多路后台并行）

可优先使用本技能自带的纯 POSIX/Bash 辅助脚本 [codex-subagent.sh](./scripts/codex-subagent.sh)（按当前技能所在目录 `<skill_dir>` 解析，不依赖特定宿主环境；统一管理 `--json` 事件落盘、`-o` 摘要、`session_id` 提取与参数校验）：

- **远程集群 / GPU 实验 / 跨目录工程（`full` 模式，`danger-full-access`）**：
  ```bash
  <skill_dir>/scripts/codex-subagent.sh dispatch \
    --name <task_name> \
    --mode full \
    --workdir <abs_workdir> \
    --prompt-file <prompt_file> \
    --out-dir <out_dir>
  ```
- **纯本地只读代码审查 / 红队审计（`read-only` 模式，强制 `-s read-only`）**：
  ```bash
  <skill_dir>/scripts/codex-subagent.sh dispatch \
    --name <review_name> \
    --mode read-only \
    --workdir <abs_workdir> \
    --prompt-file <review_prompt_file> \
    --out-dir <out_dir>
  ```

常用可选参数（均可通过脚本透传，或直接用下方等价裸命令）：
- `--model <slug>`（默认 `gpt-6.3-astra`，按用户最新指定或本机可用模型调整）
- `--effort <level>`（默认 `high`）
- `--isolate`（附加 `--ignore-user-config`，纯本地且不依赖桌面端 MCP/自定义 provider 时可加速启动）
- `--schema <schema.json>`（附加 `--output-schema`，强制最终交付遵循 JSON Schema）

若无需辅助脚本，也可直接调用等价的原生 `codex exec` 命令：
```bash
# 工程 / 远程 GPU 任务
codex exec -m gpt-6.3-astra -c model_reasoning_effort="high" -c approval_policy="never" \
  -c sandbox_mode="danger-full-access" -C <workdir> --json \
  -o <out_dir>/<name>.last.md - < <prompt_file> > <out_dir>/<name>.events.jsonl 2>&1

# 只读审查任务
codex exec -m gpt-6.3-astra -c model_reasoning_effort="high" -c approval_policy="never" \
  -s read-only -C <workdir> --json \
  -o <out_dir>/<name>.last.md - < <prompt_file> > <out_dir>/<name>.events.jsonl 2>&1
```

**多子代理并行要点**：
- 以后台进程方式并行拉起多个互相隔离的 `dispatch` 任务，各自使用独立的 `--name`；
- 后台等待期间避免高频盲目轮询，结合宿主异步通知或适度定时巡检跟踪进度与 GPU/日志状态。

### Step 3：静默读取回执，不污染主上下文

子代理结束后，**优先只读 `<out_dir>/<name>.last.md`**（以及按需提取 `<out_dir>/<name>.session_id`）。仅当结果异常或报错时，再定向查看 `<out_dir>/<name>.events.jsonl` 末尾或对应运行日志。

### Step 4：主代理设计原意 Review 与精确 `session_id` 返修（一修不过即亲手接管）

涉及代码实现、训练/评测引擎或数据管线时，**在放行大规模 GPU 运行前，主代理必须亲自逐行 Review 代码是否忠实符合设计原意**（公式、奖励/损失语义、过滤与零重叠口径、掩码/截断/优势归一化、超参透传与无硬编码）。

- **第一次 Review 不通过**：将具体偏差、复现证据与期望行为写入 `<fix_prompt_file>`，使用原任务记录的 `<session_id>` 派 Codex 原位修改（严禁并行时猜 `--last`）：
  ```bash
  <skill_dir>/scripts/codex-subagent.sh resume \
    --name <task_name> \
    --out-dir <out_dir> \
    --prompt-file <fix_prompt_file>
  ```
  （也支持显式 `--session-id <uuid>`；脚本默认从 `<out_dir>/<name>.session_id` 读取，缺失时直接报错，绝不回退到 `--last`。等价裸命令为 `codex exec resume <session_id> ... --json -o <fix_last_md> - < <fix_prompt_file>`。）
- **若返修后 Review 仍不通过**：不再继续反复拉锯，**由主代理亲自下场修改代码并跑通验证**，确保彻底闭环后再放行后续大规模运行。

### Step 5：主代理独立终审与统一交付

无论子代理自报是否全绿，主代理必须独立完成以下核查后再向用户交付：
1. **产物与指标核查**：检查关键输出文件、图片、核心指标的分子/分母与置信区间是否自洽；
2. **代码与工作区核查**：运行 `git status` 与 `git diff --stat`，确认无越界改动或残留临时文件；
3. **资源与进程核查**：涉及远程服务器/GPU 时，确认作业进程已退出、显存已释放、占卡/调度预约已按项目规范处理；
4. **文档与同步**：由主代理统一更新实验账本/文档，并按项目规则执行 Git 提交与多端同步。

---

## 3. 环境自检

遇到 Codex CLI 异常、登录失效或参数不兼容时，运行：
```bash
<skill_dir>/scripts/codex-subagent.sh doctor
```
