#!/usr/bin/env python3
"""Baseline/post-upgrade benchmark for a running Basalt server.

Uses the exact `timings` block the server returns (prompt/predicted t/s,
draft acceptance, cache hits), so old-vs-new runs are apples-to-apples.
Read-only: it only sends inference requests. The model under test is read
from /health — never hardcoded.

Usage: python3 basalt_perf.py [--url http://localhost:8080]
                              [--decode-tokens 256] [--long-decode-tokens 512]
                              [--no-cache]
"""
import argparse
import json
import secrets
import urllib.request


def chat(url, model, prompt, max_tokens, timeout=600):
    body = json.dumps({"model": model,
                       "messages": [{"role": "user", "content": prompt}],
                       "max_tokens": max_tokens, "temperature": 0}).encode()
    req = urllib.request.Request(url + "/v1/chat/completions",
                                 data=body, headers={"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(req, timeout=timeout))


def decode_row(label, t, max_tokens):
    warn = ""
    if t["predicted_n"] < max_tokens:
        warn = f" ⚠ early-stop ({t['predicted_n']}/{max_tokens})"
    cache = f", cache={t['cache_n']}" if t.get("cache_n") else ""
    print(f"{label}: tok={t['predicted_n']} accepted={t['draft_n_accepted']}/{t['draft_n']} "
          f"ts={t['predicted_per_second']:.1f} t/s ({t['predicted_per_token_ms']:.2f} ms/tok) "
          f"pp={t['prompt_per_second']:.1f} t/s (prompt_n={t['prompt_n']}{cache}){warn}")


def prefill_row(label, t, no_cache):
    cache_n = t.get("cache_n", 0)
    warn = " ⚠ cached — number is not a cold read" if cache_n else ""
    if no_cache and cache_n:
        warn = " ⚠ unexpectedly cached even with --no-cache"
    print(f"{label}: n={t['prompt_n']} (cached={cache_n}) "
          f"pp={t['prompt_per_second']:.1f} t/s ({t['prompt_ms']:.0f} ms){warn}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="http://localhost:8080")
    ap.add_argument("--decode-tokens", type=int, default=256)
    ap.add_argument("--long-decode-tokens", type=int, default=512)
    ap.add_argument("--no-cache", action="store_true",
                    help="prepend a random nonce to every prompt so repeats are true cold reads")
    args = ap.parse_args()

    health = json.load(urllib.request.urlopen(args.url + "/health", timeout=10))
    if not health.get("loaded"):
        raise SystemExit(f"model not loaded: {health}")
    model = health["model"]
    print(f"# model: {model}\n# url: {args.url}"
          f"{'\n# --no-cache: every prompt nonce-randomized' if args.no_cache else ''}")

    def nonce():
        return f"[{secrets.token_hex(8)}] " if args.no_cache else ""

    def req(prompt, max_tokens):
        return chat(args.url, model, nonce() + prompt, max_tokens)

    # ~70 chars per token estimate for this filler text; generous base so the
    # 16k-token target really is 16k tokens (16k tok ≈ 1.1M chars would be slow
    # to send, so we measure instead: slice, send, and report the real n).
    base = ("The history of computational inference engines spans several decades. " * 16000)

    print(f"\n=== DECODE (short prompt, {args.decode_tokens} tokens) ===")
    for i in range(3):
        d = req("Explain the difference between prefill and decode in LLM inference, in detail.",
                args.decode_tokens)
        decode_row(f"run{i+1}", d["timings"], args.decode_tokens)

    print("\n=== PREFILL (long prompt, 1 token; targets ~1k/4k/16k) ===")
    for target in (1000, 4000, 16000):
        # ~7 chars per token for this text; slice generously, report real n.
        t = req(base[:target * 7], 1)["timings"]
        prefill_row(f"target~{target}", t, args.no_cache)

    print(f"\n=== DECODE longer ({args.long_decode_tokens} tokens) ===")
    d = req("Write a detailed essay about the evolution of mixture-of-experts neural network architectures.",
            args.long_decode_tokens)
    decode_row("essay", d["timings"], args.long_decode_tokens)


if __name__ == "__main__":
    main()
