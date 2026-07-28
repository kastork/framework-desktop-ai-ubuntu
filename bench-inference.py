#!/usr/bin/env python3
"""
bench-inference.py — Measure generation throughput and time-to-first-token
for any served model against the local inference stack (llama-swap or LiteLLM).

MEASURES AND REPORTS. Does not pass or fail. The documented "~40 tok/s" figure
is shown as an informational reference line only — NOT a threshold — because
throughput depends on prompt size, context fill, backend, --parallel, KV cache
type, and warm state. Build your own baseline by running this on a known-good
system.

Usage:
  ./bench-inference.py
  ./bench-inference.py --model qwen3.5:35b --max-tokens 512 --runs 5
  ./bench-inference.py --endpoint http://localhost:4000 --api-key <key>  # LiteLLM gateway

Requires: python3 stdlib only (urllib, json, time, statistics).
"""

import argparse
import json
import statistics
import sys
import time
import urllib.error
import urllib.request

DEFAULT_PROMPT = (
    "Write a Python function `quicksort` that sorts a list of integers. "
    "Include a docstring, handle edge cases (empty list, single element, "
    "duplicates), and add a short usage example at the end."
)

# Documented estimate from docs/inference.md — shown as a reference line only.
DOCUMENTED_REFERENCE = {
    "qwen3-coder-next": 40,
    "qwen3.5:35b": 42,
    "qwen3.6:27b": 25,
    "qwen3.5:9b": 30,
    "devstral-small-2": 25,
    "nemotron-3-nano:4b": 80,
}


def list_models(endpoint, api_key=None):
    """Return list of model ids served at endpoint, or None if unreachable."""
    try:
        headers = {}
        if api_key:
            headers["Authorization"] = f"Bearer {api_key}"
        req = urllib.request.Request(f"{endpoint}/v1/models", headers=headers)
        with urllib.request.urlopen(req, timeout=10) as r:
            data = json.load(r)
            return [m["id"] for m in data.get("data", [])]
    except Exception:
        return None


def stream_completion(endpoint, model, prompt, max_tokens, timeout, api_key=None):
    """
    Stream one chat completion via SSE. Return dict with:
      ttft_ms:           time-to-first-token (first content chunk), or total if none
      total_ms:          full request wall time
      completion_tokens: from usage.completion_tokens if reported, else chunk count
      prompt_tokens:     from usage if reported, else None
      source:            "usage" or "chunks" (fallback)
      error:             error string if the request failed
    """
    body = json.dumps({
        "model": model,
        "stream": True,
        "stream_options": {"include_usage": True},
        "max_tokens": max_tokens,
        "messages": [{"role": "user", "content": prompt}],
    }).encode()

    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    req = urllib.request.Request(
        f"{endpoint}/v1/chat/completions",
        data=body,
        headers=headers,
        method="POST",
    )

    ttft_ms = None
    completion_tokens = None
    prompt_tokens = None
    chunk_count = 0
    start = time.perf_counter()

    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            buffer = b""
            while True:
                chunk = resp.read(4096)
                if not chunk:
                    break
                buffer += chunk
                while b"\n" in buffer:
                    line, buffer = buffer.split(b"\n", 1)
                    line = line.strip()
                    if not line.startswith(b"data:"):
                        continue
                    payload = line[5:].strip()
                    if payload == b"[DONE]":
                        continue
                    try:
                        obj = json.loads(payload)
                    except json.JSONDecodeError:
                        continue

                    choices = obj.get("choices", [])
                    if choices and ttft_ms is None:
                        content = choices[0].get("delta", {}).get("content")
                        if content:
                            ttft_ms = (time.perf_counter() - start) * 1000

                    if choices and choices[0].get("delta", {}).get("content"):
                        chunk_count += 1

                    usage = obj.get("usage")
                    if usage:
                        if usage.get("completion_tokens") is not None:
                            completion_tokens = usage["completion_tokens"]
                        if usage.get("prompt_tokens") is not None:
                            prompt_tokens = usage["prompt_tokens"]
    except urllib.error.URLError as e:
        return {"error": f"request failed: {e.reason}"}
    except Exception as e:
        return {"error": f"unexpected: {e}"}

    total_ms = (time.perf_counter() - start) * 1000
    if ttft_ms is None:
        ttft_ms = total_ms

    if completion_tokens is not None:
        source = "usage"
    else:
        completion_tokens = chunk_count
        source = "chunks"

    return {
        "ttft_ms": ttft_ms,
        "total_ms": total_ms,
        "completion_tokens": completion_tokens,
        "prompt_tokens": prompt_tokens,
        "source": source,
        "error": None,
    }


def main():
    p = argparse.ArgumentParser(
        description="Measure generation throughput and TTFT for any served model.",
        epilog=(
            "Reports min/median/max. No pass/fail — the documented ~40 tok/s is\n"
            "an informational reference only, not a threshold."
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    p.add_argument("--model", default="qwen3-coder-next",
                   help="model id to test (default: %(default)s)")
    p.add_argument("--endpoint", default="http://localhost:8080",
                   help="inference endpoint (default: %(default)s — llama-swap; "
                        "use http://localhost:4000 for LiteLLM)")
    p.add_argument("--api-key", default=None,
                   help="API key for LiteLLM (required when using --endpoint http://localhost:4000)")
    p.add_argument("--prompt", default=DEFAULT_PROMPT,
                   help="prompt text (default: built-in coding prompt)")
    p.add_argument("--max-tokens", type=int, default=256,
                   help="max tokens to generate (default: %(default)s)")
    p.add_argument("--runs", type=int, default=5,
                   help="measured runs (default: %(default)s)")
    p.add_argument("--warmup", type=int, default=1,
                   help="warm-up runs to discard — triggers model load (default: %(default)s)")
    p.add_argument("--timeout", type=int, default=180,
                   help="per-request timeout in seconds (default: %(default)s)")
    args = p.parse_args()

    # ANSI colors (disabled when not a tty)
    if sys.stdout.isatty():
        G, Y, R, C, N = "\033[32m", "\033[33m", "\033[31m", "\033[36m", "\033[0m"
    else:
        G = Y = R = C = N = ""

    print(f"{C}=== model benchmark ==={N}")
    print(f"Model:     {args.model}")
    print(f"Endpoint:  {args.endpoint}")
    print(f"Prompt:    {len(args.prompt)} chars  Max tokens: {args.max_tokens}")
    print(f"Runs:      {args.runs} measured, {args.warmup} warm-up")
    print()

    # Sanity: endpoint up + model present
    models = list_models(args.endpoint, args.api_key)
    if models is None:
        print(f"{R}Endpoint {args.endpoint} not responding.{N} "
              f"Is llama-swap (or LiteLLM) running?", file=sys.stderr)
        if ":4000" in args.endpoint and not args.api_key:
            print("Hint: LiteLLM requires --api-key for authentication.", file=sys.stderr)
        return 1
    if args.model not in models:
        print(f"{R}Model '{args.model}' not served at {args.endpoint}.{N}",
              file=sys.stderr)
        print("Available models:", file=sys.stderr)
        for m in models:
            print(f"  {m}", file=sys.stderr)
        return 1

    # Warm-up (triggers model load in llama-swap; results discarded)
    for i in range(args.warmup):
        print(f"{Y}warm-up {i + 1}/{args.warmup}{N} ...", end=" ", flush=True)
        r = stream_completion(args.endpoint, args.model, args.prompt,
                              args.max_tokens, args.timeout, args.api_key)
        if r["error"]:
            print(f"{R}{r['error']}{N}")
            return 1
        print(f"done ({r['total_ms'] / 1000:.1f}s)")

    print()
    header = f"{'run':<5} {'tok/s':>8} {'ttft_ms':>9} {'total_ms':>10} {'completion_tok':>15} {'source':>8}"
    print(header)
    print("-" * len(header))

    results = []
    for i in range(args.runs):
        r = stream_completion(args.endpoint, args.model, args.prompt,
                              args.max_tokens, args.timeout, args.api_key)
        if r["error"]:
            print(f"{i + 1:<5} {R}error: {r['error']}{N}")
            return 1

        gen_secs = (r["total_ms"] - r["ttft_ms"]) / 1000
        toks = r["completion_tokens"]
        tok_s = toks / gen_secs if gen_secs > 0 else 0.0

        print(f"{i + 1:<5} {tok_s:>8.1f} {r['ttft_ms']:>9.1f} "
              f"{r['total_ms']:>10.1f} {toks:>15} {r['source']:>8}")

        results.append({
            "tok_s": tok_s,
            "ttft_ms": r["ttft_ms"],
            "total_ms": r["total_ms"],
            "completion_tokens": toks,
            "source": r["source"],
        })

    # Summary
    tok_s_vals = [r["tok_s"] for r in results]
    ttft_vals = [r["ttft_ms"] for r in results]
    toks_vals = [r["completion_tokens"] for r in results]

    def median(vals):
        return statistics.median(vals) if vals else 0

    def mn(vals):
        return min(vals) if vals else 0

    def mx(vals):
        return max(vals) if vals else 0

    print()
    print(f"{C}Summary ({len(results)} runs):{N}")
    print(f"  Throughput (tok/s):   min {mn(tok_s_vals):6.1f}  "
          f"median {median(tok_s_vals):6.1f}  max {mx(tok_s_vals):6.1f}")
    print(f"  Time-to-first (ms):   min {mn(ttft_vals):7.1f}  "
          f"median {median(ttft_vals):7.1f}  max {mx(ttft_vals):7.1f}")
    print(f"  Completion tokens:    min {mn(toks_vals):6}  "
          f"median {median(toks_vals):6}  max {mx(toks_vals):6}")

    ref = DOCUMENTED_REFERENCE.get(args.model)
    if ref is not None:
        print()
        print(f"{Y}Reference (documented estimate, NOT a threshold): ~{ref} tok/s{N}")
        print(f"  See docs/inference.md. Throughput varies with prompt size,")
        print(f"  context fill, --parallel, KV cache, and warm state.")

    return 0


if __name__ == "__main__":
    sys.exit(main())
