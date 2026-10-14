#!/usr/bin/env python3
"""Deterministic, bounded YouTube search reranker for Collective.

The ranker never performs network I/O. It combines the source search order with
lexical query match and bounded account/local/session affinity. A candidate may
move upward by at most MAX_UPWARD_DISPLACEMENT positions from the source order.
"""
from __future__ import annotations

from collections import Counter
import math
import re
import time
from typing import Any

RANKING_VERSION = 2
SOURCE_RANK_STEP = 16.0
LEXICAL_CAP = 16.0
PERSONALIZATION_CAP = 22.0
MAX_UPWARD_DISPLACEMENT = 2
MAX_DOWNWARD_DISPLACEMENT = 2


def clean(value: Any, limit: int = 180) -> str:
    return " ".join(str(value or "").split())[:limit]


def normalized(value: Any) -> str:
    text = clean(value, 240).lower()
    text = re.sub(r"[^\w]+", " ", text, flags=re.UNICODE)
    return " ".join(text.split())


def tokens(value: Any) -> list[str]:
    return [part for part in normalized(value).split() if len(part) >= 2][:16]


def safe_int(value: Any, default: int = 0) -> int:
    try:
        return int(value)
    except (TypeError, ValueError):
        return default


def recency_factor(timestamp: Any, now: int) -> float:
    stamp = max(0, safe_int(timestamp))
    if stamp <= 0:
        return 0.35
    age = max(0, now - stamp)
    if age <= 86400:
        return 1.0
    if age <= 7 * 86400:
        return 0.85
    if age <= 30 * 86400:
        return 0.65
    if age <= 90 * 86400:
        return 0.45
    return 0.25


def lexical_layer(query: str, result: dict[str, Any]) -> tuple[float, list[str]]:
    qnorm = normalized(query)
    qtokens = tokens(query)
    if not qtokens:
        return 0.0, []
    title = normalized(result.get("title"))
    channel = normalized(result.get("channel"))
    title_tokens = set(tokens(title))
    channel_tokens = set(tokens(channel))
    title_hits = sum(1 for token in qtokens if token in title_tokens)
    channel_hits = sum(1 for token in qtokens if token in channel_tokens)
    coverage = max(1, len(qtokens))
    score = 0.0
    reasons: list[str] = []
    if qnorm and qnorm in title:
        score += 7.0
        reasons.append("title phrase")
    elif title_hits:
        reasons.append("title match")
    score += 6.0 * title_hits / coverage
    if channel_hits:
        score += 3.0 * channel_hits / coverage
        reasons.append("channel match")
    if qnorm and channel == qnorm:
        score += 4.0
        if "channel match" not in reasons:
            reasons.append("channel match")
    return min(LEXICAL_CAP, round(score, 3)), reasons[:2]


def account_layer(result: dict[str, Any], account: dict[str, Any]) -> tuple[float, list[str]]:
    channel = normalized(result.get("channel"))
    video_id = clean(result.get("id"), 64)
    subscriptions = {
        normalized(item.get("title"))
        for item in account.get("subscriptions", [])
        if isinstance(item, dict) and item.get("title")
    }
    liked_items = [item for item in account.get("liked_videos", []) if isinstance(item, dict)]
    liked_ids = {clean(item.get("video_id"), 64) for item in liked_items if item.get("video_id")}
    liked_channels = Counter(normalized(item.get("channel")) for item in liked_items if item.get("channel"))
    score = 0.0
    reasons: list[str] = []
    if channel and channel in subscriptions:
        score += 5.0
        reasons.append("subscribed")
    if video_id and video_id in liked_ids:
        score += 5.0
        reasons.append("liked video")
    liked_count = liked_channels.get(channel, 0) if channel else 0
    if liked_count:
        score += min(4.0, 1.0 + math.log2(liked_count + 1.0))
        reasons.append("liked channel")
    return min(14.0, round(score, 3)), reasons


def local_layer(result: dict[str, Any], local: dict[str, Any], now: int) -> tuple[float, list[str]]:
    channel_name = clean(result.get("channel"), 160)
    video_id = clean(result.get("id"), 64)
    channels = local.get("channels") if isinstance(local.get("channels"), dict) else {}
    videos = local.get("videos") if isinstance(local.get("videos"), dict) else {}
    score = 0.0
    reasons: list[str] = []

    video = videos.get(video_id) if video_id and isinstance(videos.get(video_id), dict) else None
    if video:
        raw = safe_int(video.get("plays")) * 2.2 + safe_int(video.get("queues")) * 0.8
        value = min(3.5, raw * recency_factor(video.get("last"), now))
        if value > 0:
            score += value
            plays = safe_int(video.get("plays"))
            queues = safe_int(video.get("queues"))
            if plays > 0:
                reasons.append("played video")
            elif queues > 0:
                reasons.append("queued video")

    channel_info = None
    if channel_name:
        direct = channels.get(channel_name)
        if isinstance(direct, dict):
            channel_info = direct
        else:
            target = normalized(channel_name)
            for name, info in channels.items():
                if normalized(name) == target and isinstance(info, dict):
                    channel_info = info
                    break
    if channel_info:
        raw = safe_int(channel_info.get("plays")) * 1.25 + safe_int(channel_info.get("queues")) * 0.5
        value = min(3.0, raw * recency_factor(channel_info.get("last"), now))
        if value > 0:
            score += value
            plays = safe_int(channel_info.get("plays"))
            queues = safe_int(channel_info.get("queues"))
            if plays > 0:
                reasons.append("played channel")
            elif queues > 0:
                reasons.append("queued channel")
    return min(6.0, round(score, 3)), reasons


def session_layer(result: dict[str, Any], session: dict[str, Any]) -> tuple[float, list[str]]:
    channel = normalized(result.get("channel"))
    current = session.get("current") if isinstance(session.get("current"), dict) else {}
    queued = session.get("queued") if isinstance(session.get("queued"), list) else []
    score = 0.0
    reasons: list[str] = []
    current_channel = normalized(current.get("channel"))
    if channel and current_channel and channel == current_channel:
        score += 2.5
        reasons.append("current channel")
    queued_channels = {
        normalized(item.get("channel"))
        for item in queued[:12]
        if isinstance(item, dict) and item.get("channel")
    }
    if channel and channel in queued_channels and channel != current_channel:
        score += 1.5
        reasons.append("queue channel")
    return min(4.0, round(score, 3)), reasons


def recent_search_layer(query: str, result: dict[str, Any], local: dict[str, Any]) -> tuple[float, list[str]]:
    current = normalized(query)
    result_tokens = set(tokens(result.get("title"))) | set(tokens(result.get("channel")))
    searches = local.get("searches") if isinstance(local.get("searches"), list) else []
    best = 0.0
    for index, item in enumerate(searches[:8]):
        if not isinstance(item, dict):
            continue
        previous = normalized(item.get("value"))
        if not previous or previous == current:
            continue
        previous_tokens = set(tokens(previous))
        if not previous_tokens:
            continue
        overlap = len(previous_tokens & result_tokens) / max(1, len(previous_tokens))
        if overlap <= 0:
            continue
        best = max(best, 2.0 * overlap * max(0.25, 1.0 - index * 0.1))
    if best <= 0:
        return 0.0, []
    return min(2.0, round(best, 3)), ["recent interest"]


def bounded_order(decorated: list[dict[str, Any]]) -> list[dict[str, Any]]:
    priority = sorted(decorated, key=lambda item: (-item["_collective"]["final_score"], item["_collective"]["source_rank"]))
    remaining = list(priority)
    output: list[dict[str, Any]] = []
    for rank in range(1, len(decorated) + 1):
        must_place = [
            item for item in remaining
            if item["_collective"]["source_rank"] + MAX_DOWNWARD_DISPLACEMENT <= rank
        ]
        if must_place:
            chosen = min(must_place, key=lambda item: item["_collective"]["source_rank"])
        else:
            eligible = [
                item for item in remaining
                if item["_collective"]["source_rank"] - MAX_UPWARD_DISPLACEMENT <= rank
                <= item["_collective"]["source_rank"] + MAX_DOWNWARD_DISPLACEMENT
            ]
            chosen = eligible[0] if eligible else remaining[0]
        output.append(chosen)
        remaining.remove(chosen)
    return output


def rank_results(query: str, results: list[dict[str, Any]], account: dict[str, Any] | None = None,
                 local: dict[str, Any] | None = None, session: dict[str, Any] | None = None,
                 now: int | None = None) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    account = account if isinstance(account, dict) else {}
    local = local if isinstance(local, dict) else {}
    session = session if isinstance(session, dict) else {}
    now_value = int(now if now is not None else time.time())
    decorated: list[dict[str, Any]] = []
    for index, raw in enumerate(results):
        if not isinstance(raw, dict):
            continue
        item = dict(raw)
        source_rank = index + 1
        source_score = max(0.0, 128.0 - index * SOURCE_RANK_STEP)
        lexical_score, lexical_reasons = lexical_layer(query, item)
        account_score, account_reasons = account_layer(item, account)
        local_score, local_reasons = local_layer(item, local, now_value)
        session_score, session_reasons = session_layer(item, session)
        recent_score, recent_reasons = recent_search_layer(query, item, local)
        personalization_score = min(
            PERSONALIZATION_CAP,
            account_score + local_score + session_score + recent_score,
        )
        final_score = round(source_score + lexical_score + personalization_score, 3)
        reasons = (lexical_reasons + account_reasons + local_reasons + session_reasons + recent_reasons)[:5]
        item["_collective"] = {
            "version": RANKING_VERSION,
            "source_rank": source_rank,
            "rank": source_rank,
            "rank_delta": 0,
            "source_score": round(source_score, 3),
            "lexical_score": round(lexical_score, 3),
            "account_score": round(account_score, 3),
            "local_score": round(local_score, 3),
            "session_score": round(session_score, 3),
            "recent_score": round(recent_score, 3),
            "personalization_score": round(personalization_score, 3),
            "final_score": final_score,
            "reasons": reasons,
        }
        decorated.append(item)

    ranked = bounded_order(decorated) if len(decorated) > 1 else decorated
    personalized = False
    reranked = False
    for index, item in enumerate(ranked):
        meta = item["_collective"]
        meta["rank"] = index + 1
        meta["rank_delta"] = meta["source_rank"] - meta["rank"]
        if meta["rank_delta"] != 0:
            reranked = True
        if meta["personalization_score"] > 0:
            personalized = True
    return ranked, {
        "version": RANKING_VERSION,
        "mode": "bounded-personalized",
        "source_rank_step": SOURCE_RANK_STEP,
        "lexical_cap": LEXICAL_CAP,
        "personalization_cap": PERSONALIZATION_CAP,
        "max_upward_displacement": MAX_UPWARD_DISPLACEMENT,
        "max_downward_displacement": MAX_DOWNWARD_DISPLACEMENT,
        "reranked": reranked,
        "personalized": personalized,
    }
