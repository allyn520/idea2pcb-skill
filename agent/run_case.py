#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Idea2PCB agent runner — 需求闸（case1）B-02。

用法（在仓库根目录执行）：
  # DeepSeek 官方 API（密钥从环境变量 DEEPSEEK_API_KEY 读取，禁止入库）
  python agent/run_case.py --case case1 --provider deepseek --model deepseek-chat \
      --input tests/case1_requirement/input.txt

  # 任意 OpenAI 兼容端点（--base-url 或环境变量 OPENAI_BASE_URL，密钥 OPENAI_API_KEY）
  python agent/run_case.py --case case1 --provider openai-compatible --base-url https://api.example.com/v1 \
      --model some-model --input tests/case1_requirement/input.txt

  # 匿名免费网关（无密钥，仅用于本机 smoke test）
  python agent/run_case.py --case case1 --provider pollinations --model openai \
      --input tests/case1_requirement/input.txt

产物：
  - 需求卡 JSON：默认 tests/case1_requirement/output_requirement_card.json
  - 运行日志：logs/model_run_<provider>_<yyyymmdd_HHmm>.json（字段对齐 logs/README.md）

仅使用 Python 标准库，无第三方依赖。密钥只从环境变量读取，不写入日志/输出。
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

PROVIDERS = {
    "deepseek": {
        "base_url": "https://api.deepseek.com",
        "endpoint_suffix": "/chat/completions",
        "default_model": "deepseek-chat",
        "key_env": "DEEPSEEK_API_KEY",
    },
    "openai-compatible": {
        "base_url": None,
        "endpoint_suffix": "/chat/completions",
        "default_model": "",
        "key_env": "OPENAI_API_KEY",
    },
    "pollinations": {
        "base_url": "https://text.pollinations.ai",
        "endpoint_suffix": "/openai",
        "default_model": "openai",
        "key_env": "",
    },
}

FORBIDDEN_PLAIN_TERMS = ("阻抗", "去耦", "上拉", "下拉", "封装", "ESR")


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def extract_json(text: str):
    """从模型输出中提取第一个 JSON 对象（兼容 ```json 代码块与前后废话）。"""
    s = text.strip()
    m = re.search(r"```(?:json)?\s*(.*?)```", s, re.S)
    if m:
        s = m.group(1).strip()
    try:
        return json.loads(s)
    except Exception:
        pass
    start, end = s.find("{"), s.rfind("}")
    if start >= 0 and end > start:
        return json.loads(s[start : end + 1])
    raise ValueError("响应文本不是合法 JSON")


def validate_requirement_card(obj) -> list[str]:
    """按 docs/acceptance.md R1~R3 与提示词 v1 的约束逐条断言；返回错误列表。"""
    errors: list[str] = []
    if not isinstance(obj, dict):
        return ["顶层不是 JSON 对象"]
    card = obj.get("requirement_card")
    if not isinstance(card, dict):
        return ["缺少 requirement_card 对象"]

    for key in ("goal", "items", "questions", "confirmed"):
        if key not in card:
            errors.append(f"requirement_card 缺少字段 {key}")
    if not str(card.get("goal", "")).strip():
        errors.append("goal 为空")

    items = card.get("items")
    if not isinstance(items, list) or len(items) < 4:
        errors.append("items 必须为数组且至少 4 条")
    else:
        for i, item in enumerate(items):
            if not isinstance(item, dict):
                errors.append(f"items[{i}] 不是对象")
                continue
            for key in ("id", "plain", "jargon", "verify_method", "priority", "result"):
                if not str(item.get(key, "")).strip():
                    errors.append(f"items[{i}] 缺少非空字段 {key}")
            if item.get("priority") not in ("must", "should", "nice"):
                errors.append(f"items[{i}].priority 非法：{item.get('priority')!r}")
            if item.get("result") != "pending":
                errors.append(f"items[{i}].result 应为 pending")
            plain = str(item.get("plain", ""))
            for term in FORBIDDEN_PLAIN_TERMS:
                if term.lower() in plain.lower():
                    errors.append(f"items[{i}].plain 出现了术语 {term!r}")

    questions = card.get("questions")
    if not isinstance(questions, list) or len(questions) < 1:
        errors.append("questions 必须是非空数组（输入含歧义时必须追问）")
    else:
        if len(questions) > 3:
            errors.append("questions 一次最多 3 条")
        for i, q in enumerate(questions):
            if not isinstance(q, dict) or not str(q.get("q", "")).strip() or not str(q.get("why", "")).strip():
                errors.append(f"questions[{i}] 需要非空 q 与 why")

    if card.get("confirmed") is not False:
        errors.append("questions 非空时 confirmed 必须为 false")
    if card.get("confirmed_at") is not None:
        errors.append("未确认时 confirmed_at 必须为 null")
    return errors


def build_endpoint(provider: str, base_url: str | None) -> str:
    spec = PROVIDERS[provider]
    base = (base_url or spec["base_url"] or "").strip()
    if not base:
        raise ValueError("缺少 --base-url（或环境变量 OPENAI_BASE_URL）")
    if provider == "openai-compatible" and base.endswith("/chat/completions"):
        return base
    # pollinations 的 OpenAI 兼容入口就是 /openai；其余拼接 /chat/completions
    suffix = spec["endpoint_suffix"]
    return base.rstrip("/") + suffix


def parse_args(argv=None):
    p = argparse.ArgumentParser(description="Idea2PCB 需求闸运行器（case1）")
    p.add_argument("--case", default="case1", choices=["case1"], help="测试案例（本版只实现 case1）")
    p.add_argument("--provider", default="deepseek", choices=sorted(PROVIDERS), help="模型提供方")
    p.add_argument("--model", default=None, help="模型名（默认取该 provider 的默认值）")
    p.add_argument("--base-url", default=None, help="OpenAI 兼容端点基址（openai-compatible 必填）")
    p.add_argument("--input", default="tests/case1_requirement/input.txt", help="大白话需求输入文件")
    p.add_argument("--prompt", default="agent/prompts/requirement_gate.md", help="提示词模板路径")
    p.add_argument("--out", default=None, help="需求卡输出路径（默认 tests/case1_requirement/output_requirement_card.json）")
    p.add_argument("--log-dir", default="logs", help="运行日志目录")
    p.add_argument("--timeout", type=int, default=120, help="HTTP 超时秒数")
    p.add_argument("--temperature", type=float, default=0.2)
    p.add_argument("--max-tokens", type=int, default=6000, help="max_tokens（DeepSeek 为推理模型，过小会导致 content 为空）")
    p.add_argument("--max-retries", type=int, default=2, help="content 为空时的最大重试次数（总尝试次数 = 1 + max-retries，最多 3 次）")
    return p.parse_args(argv)


def write_log(log_dir: Path, provider: str, started: dt.datetime, log: dict) -> Path:
    log_dir.mkdir(parents=True, exist_ok=True)
    stamp = started.strftime("%Y%m%d_%H%M")
    path = log_dir / f"model_run_{provider}_{stamp}.json"
    if path.exists():
        path = log_dir / f"model_run_{provider}_{started.strftime('%Y%m%d_%H%M%S')}.json"
    path.write_text(json.dumps(log, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return path


def main(argv=None) -> int:
    args = parse_args(argv)
    started_dt = dt.datetime.now().astimezone()
    started_at = started_dt.isoformat(timespec="seconds")
    t0 = time.perf_counter()

    input_path = Path(args.input)
    prompt_path = Path(args.prompt)
    out_path = Path(args.out) if args.out else Path("tests/case1_requirement/output_requirement_card.json")

    command = "python agent/run_case.py " + " ".join(sys.argv[1:])

    base_log = {
        "provider": args.provider,
        "model_name": args.model or PROVIDERS[args.provider]["default_model"],
        "model_version": "",
        "started_at": started_at,
        "duration_ms": 0,
        "command": command,
        "input_case": args.case,
        "input_digest": "",
        "output_digest": "",
        "output_path": "",
        "result": "fail",
        "fail_reason": "",
        "input_excerpt": "",
        "output_excerpt": "",
        "response_id": "",
        "usage": None,
        "api_endpoint": "",
        "raw_response": "",
        "max_tokens": args.max_tokens,
        "attempts": 0,
    }

    # 1) 读取输入/提示词
    if not input_path.exists():
        base_log["fail_reason"] = f"输入文件不存在：{input_path}"
        lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
        print(f"[fail] {base_log['fail_reason']} | log={lp}")
        return 2
    if not prompt_path.exists():
        base_log["fail_reason"] = f"提示词模板不存在：{prompt_path}"
        lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
        print(f"[fail] {base_log['fail_reason']} | log={lp}")
        return 2

    input_text = input_path.read_text(encoding="utf-8")
    prompt_text = prompt_path.read_text(encoding="utf-8")
    base_log["input_digest"] = sha256_text(input_text)
    base_log["input_excerpt"] = input_text[:200]

    # 2) 端点与密钥（密钥仅从环境变量读；不落盘）
    spec = PROVIDERS[args.provider]
    model = args.model or spec["default_model"]
    base_log["model_name"] = model
    try:
        endpoint = build_endpoint(args.provider, args.base_url or os.environ.get("OPENAI_BASE_URL"))
    except ValueError as exc:
        base_log["fail_reason"] = str(exc)
        lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
        print(f"[fail] {base_log['fail_reason']} | log={lp}")
        return 2
    base_log["api_endpoint"] = endpoint

    key_env = spec["key_env"]
    api_key = os.environ.get(key_env, "").strip() if key_env else ""
    if key_env and not api_key:
        base_log["fail_reason"] = f"缺少环境变量 {key_env}，未发起请求（密钥禁止写入仓库）"
        lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
        print(f"[fail] {base_log['fail_reason']} | log={lp}")
        return 2

    # 3) 发起 chat completion 请求（content 为空时最多重试 max_retries 次）
    payload = {
        "model": model,
        "messages": [
            {"role": "system", "content": prompt_text},
            {"role": "user", "content": input_text},
        ],
        "temperature": args.temperature,
        "max_tokens": args.max_tokens,
        "stream": False,
    }
    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    max_attempts = 1 + max(0, args.max_retries)
    raw_body = ""
    content = ""
    http_status = None
    for attempt in range(1, max_attempts + 1):
        base_log["attempts"] = attempt
        try:
            req = urllib.request.Request(
                endpoint,
                data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
                headers=headers,
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=args.timeout) as resp:
                http_status = resp.status
                raw_body = resp.read().decode("utf-8", errors="replace")
            data = json.loads(raw_body)
            base_log["response_id"] = str(data.get("id", ""))
            base_log["model_version"] = str(data.get("model") or "")
            base_log["usage"] = data.get("usage")
            try:
                content = data["choices"][0]["message"]["content"] or ""
            except Exception:
                raise ValueError("响应缺少 choices[0].message.content")
            if content.strip():
                break
            if attempt < max_attempts:
                continue
            base_log["raw_response"] = raw_body[:2000]
            base_log["duration_ms"] = int((time.perf_counter() - t0) * 1000)
            base_log["fail_reason"] = "content 为空（推理 token 占用）"
            lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
            print(f"[fail] {base_log['fail_reason']} | log={lp}")
            return 1
        except urllib.error.HTTPError as exc:
            detail = ""
            try:
                detail = exc.read().decode("utf-8", errors="replace")[:500]
            except Exception:
                pass
            base_log["raw_response"] = detail
            base_log["duration_ms"] = int((time.perf_counter() - t0) * 1000)
            base_log["fail_reason"] = f"HTTP {exc.code}：{detail or exc.reason}"
            lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
            print(f"[fail] {base_log['fail_reason']} | log={lp}")
            return 1
        except Exception as exc:  # 网络错误、超时、JSON 解析失败等
            base_log["raw_response"] = raw_body[:2000]
            base_log["duration_ms"] = int((time.perf_counter() - t0) * 1000)
            base_log["fail_reason"] = f"请求/解析失败：{type(exc).__name__}: {exc}"
            lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
            print(f"[fail] {base_log['fail_reason']} | log={lp}")
            return 1

    duration_ms = int((time.perf_counter() - t0) * 1000)
    base_log["duration_ms"] = duration_ms
    base_log["raw_response"] = content
    base_log["output_excerpt"] = content[:300]

    # 4) 解析 + 断言
    try:
        card_obj = extract_json(content)
        errors = validate_requirement_card(card_obj)
    except Exception as exc:
        errors = [f"输出不是合法需求卡 JSON：{exc}"]
        card_obj = None

    if errors:
        base_log["fail_reason"] = "输出不合规：" + "；".join(errors)[:800]
        lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
        print(f"[fail] {base_log['fail_reason']} | log={lp}")
        return 1

    # 5) 写出需求卡与日志
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_text = json.dumps(card_obj, ensure_ascii=False, indent=2) + "\n"
    out_path.write_text(out_text, encoding="utf-8")
    base_log["output_path"] = out_path.as_posix()
    base_log["output_digest"] = sha256_file(out_path)
    base_log["result"] = "pass"
    base_log["fail_reason"] = ""
    lp = write_log(Path(args.log_dir), args.provider, started_dt, base_log)
    print(
        f"[pass] provider={args.provider} model_name={model} model_version={base_log['model_version']} "
        f"duration_ms={duration_ms} out={out_path.as_posix()} log={lp.as_posix()}"
    )
    return 0


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())