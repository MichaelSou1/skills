#!/usr/bin/env bash
set -euo pipefail

DEFAULT_MODEL="${CODEX_SUBAGENT_MODEL:-gpt-6.3-astra}"
DEFAULT_EFFORT="${CODEX_SUBAGENT_EFFORT:-high}"

usage() {
  cat <<'EOF'
Usage:
  codex-subagent.sh dispatch --name <name> --workdir <dir> --prompt-file <file> --out-dir <dir> [options]
  codex-subagent.sh resume   --name <name> --out-dir <dir> --prompt-file <file> [options]
  codex-subagent.sh extract-session <events_jsonl>
  codex-subagent.sh doctor

Common options:
  --mode <full|read-only>   Sandbox mode (default: full -> danger-full-access)
  --model <slug>            Codex model slug (default: gpt-6.3-astra)
  --effort <level>          model_reasoning_effort (default: high)
  --isolate                 Pass --ignore-user-config for lightweight local runs
  --schema <file>           Pass --output-schema <file>
  --session-id <uuid>       Explicit session_id for resume (overrides <name>.session_id)
EOF
}

extract_session_from_jsonl() {
  local jsonl_file="$1"
  if [[ ! -f "$jsonl_file" ]]; then
    return 1
  fi
  python3 - "$jsonl_file" <<'PY'
import json, sys

path = sys.argv[1]
sid = None
with open(path, "r", encoding="utf-8", errors="replace") as f:
    for line in f:
        line = line.strip()
        if not line or not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except Exception:
            continue
        for key in ("thread_id", "session_id"):
            val = obj.get(key)
            if isinstance(val, str) and val:
                sid = val
                break
        if sid:
            break
if sid:
    print(sid)
    sys.exit(0)
sys.exit(1)
PY
}

cmd_doctor() {
  echo "=== codex-subagent doctor ==="
  if ! command -v codex >/dev/null 2>&1; then
    echo "[FAIL] codex CLI not found in PATH"
    exit 1
  fi
  echo "[OK] codex path: $(command -v codex)"
  echo "[OK] codex version: $(codex --version 2>&1 | head -n 1)"
  if command -v python3 >/dev/null 2>&1; then
    echo "[OK] python3: $(python3 --version 2>&1)"
  else
    echo "[WARN] python3 not found (session_id extraction requires python3)"
  fi
  local help_out
  help_out="$(codex exec --help 2>&1 || true)"
  for flag in "--json" "--output-last-message" "--ignore-user-config" "--output-schema" "resume"; do
    if printf '%s\n' "$help_out" | grep -q -- "$flag"; then
      echo "[OK] supports: $flag"
    else
      echo "[WARN] missing in codex exec --help: $flag"
    fi
  done
}

cmd_dispatch() {
  local name="" workdir="" prompt_file="" out_dir=""
  local mode="full" model="$DEFAULT_MODEL" effort="$DEFAULT_EFFORT"
  local isolate="0" schema=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name) name="$2"; shift 2 ;;
      --workdir) workdir="$2"; shift 2 ;;
      --prompt-file) prompt_file="$2"; shift 2 ;;
      --out-dir) out_dir="$2"; shift 2 ;;
      --mode) mode="$2"; shift 2 ;;
      --model) model="$2"; shift 2 ;;
      --effort) effort="$2"; shift 2 ;;
      --isolate) isolate="1"; shift ;;
      --schema) schema="$2"; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
  done

  if [[ -z "$name" || -z "$workdir" || -z "$prompt_file" || -z "$out_dir" ]]; then
    echo "ERROR: dispatch requires --name, --workdir, --prompt-file, and --out-dir" >&2
    exit 2
  fi
  if [[ ! -d "$workdir" ]]; then
    echo "ERROR: workdir does not exist: $workdir" >&2
    exit 2
  fi
  if [[ ! -f "$prompt_file" ]]; then
    echo "ERROR: prompt file does not exist: $prompt_file" >&2
    exit 2
  fi

  mkdir -p "$out_dir"
  local last_msg="${out_dir}/${name}.last.md"
  local events_jsonl="${out_dir}/${name}.events.jsonl"
  local sid_file="${out_dir}/${name}.session_id"

  local cmd=(codex exec -m "$model" -c "model_reasoning_effort=\"${effort}\"" -c 'approval_policy="never"')
  case "$mode" in
    full)
      cmd+=(-c 'sandbox_mode="danger-full-access"')
      ;;
    read-only)
      cmd+=(-s read-only)
      ;;
    *)
      echo "ERROR: invalid --mode '$mode' (expected: full | read-only)" >&2
      exit 2
      ;;
  esac
  if [[ "$isolate" == "1" ]]; then
    cmd+=(--ignore-user-config)
  fi
  if [[ -n "$schema" ]]; then
    cmd+=(--output-schema "$schema")
  fi
  cmd+=(-C "$workdir" --json -o "$last_msg" -)

  local start_ts end_ts rc=0
  start_ts="$(date +%s)"
  "${cmd[@]}" < "$prompt_file" > "$events_jsonl" 2>&1 || rc=$?
  end_ts="$(date +%s)"

  local sid=""
  if sid="$(extract_session_from_jsonl "$events_jsonl" 2>/dev/null || true)" && [[ -n "$sid" ]]; then
    printf '%s\n' "$sid" > "$sid_file"
  fi

  echo "status=$([[ $rc -eq 0 ]] && echo ok || echo failed) exit_code=${rc} elapsed_s=$((end_ts - start_ts))"
  echo "name=${name} mode=${mode} model=${model} effort=${effort}"
  echo "session_id=${sid:-unknown}"
  echo "last_msg=${last_msg}"
  echo "events_jsonl=${events_jsonl}"
  exit "$rc"
}

cmd_resume() {
  local name="" out_dir="" prompt_file="" session_id=""
  local mode="full" model="$DEFAULT_MODEL" effort="$DEFAULT_EFFORT"
  local isolate="0" schema=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name) name="$2"; shift 2 ;;
      --out-dir) out_dir="$2"; shift 2 ;;
      --prompt-file) prompt_file="$2"; shift 2 ;;
      --session-id) session_id="$2"; shift 2 ;;
      --mode) mode="$2"; shift 2 ;;
      --model) model="$2"; shift 2 ;;
      --effort) effort="$2"; shift 2 ;;
      --isolate) isolate="1"; shift ;;
      --schema) schema="$2"; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
  done

  if [[ -z "$name" || -z "$out_dir" || -z "$prompt_file" ]]; then
    echo "ERROR: resume requires --name, --out-dir, and --prompt-file" >&2
    exit 2
  fi
  if [[ ! -f "$prompt_file" ]]; then
    echo "ERROR: prompt file does not exist: $prompt_file" >&2
    exit 2
  fi

  local sid_file="${out_dir}/${name}.session_id"
  if [[ -z "$session_id" ]]; then
    if [[ -f "$sid_file" ]]; then
      session_id="$(tr -d '[:space:]' < "$sid_file")"
    fi
  fi
  if [[ -z "$session_id" ]]; then
    echo "ERROR: missing session_id (not provided and not found in ${sid_file}); refusing to guess --last" >&2
    exit 2
  fi

  mkdir -p "$out_dir"
  local idx=1
  while [[ -e "${out_dir}/${name}.fix${idx}.last.md" || -e "${out_dir}/${name}.fix${idx}.events.jsonl" ]]; do
    idx=$((idx + 1))
  done
  local last_msg="${out_dir}/${name}.fix${idx}.last.md"
  local events_jsonl="${out_dir}/${name}.fix${idx}.events.jsonl"

  local cmd=(codex exec resume "$session_id" -m "$model" -c "model_reasoning_effort=\"${effort}\"" -c 'approval_policy="never"')
  case "$mode" in
    full)
      cmd+=(-c 'sandbox_mode="danger-full-access"')
      ;;
    read-only)
      cmd+=(-c 'sandbox_mode="read-only"')
      ;;
    *)
      echo "ERROR: invalid --mode '$mode' (expected: full | read-only)" >&2
      exit 2
      ;;
  esac
  if [[ "$isolate" == "1" ]]; then
    cmd+=(--ignore-user-config)
  fi
  if [[ -n "$schema" ]]; then
    cmd+=(--output-schema "$schema")
  fi
  cmd+=(--json -o "$last_msg" -)

  local start_ts end_ts rc=0
  start_ts="$(date +%s)"
  "${cmd[@]}" < "$prompt_file" > "$events_jsonl" 2>&1 || rc=$?
  end_ts="$(date +%s)"

  echo "status=$([[ $rc -eq 0 ]] && echo ok || echo failed) exit_code=${rc} elapsed_s=$((end_ts - start_ts))"
  echo "name=${name} fix_round=${idx} session_id=${session_id} mode=${mode} model=${model} effort=${effort}"
  echo "last_msg=${last_msg}"
  echo "events_jsonl=${events_jsonl}"
  exit "$rc"
}

subcmd="${1:-}"
if [[ -z "$subcmd" ]]; then
  usage >&2
  exit 2
fi
shift

case "$subcmd" in
  dispatch) cmd_dispatch "$@" ;;
  resume) cmd_resume "$@" ;;
  extract-session)
    if [[ $# -lt 1 ]]; then
      echo "ERROR: extract-session requires <events_jsonl>" >&2
      exit 2
    fi
    extract_session_from_jsonl "$1"
    ;;
  doctor) cmd_doctor ;;
  -h|--help) usage ;;
  *) echo "Unknown subcommand: $subcmd" >&2; usage >&2; exit 2 ;;
esac
