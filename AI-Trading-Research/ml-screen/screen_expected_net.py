#!/usr/bin/env python3
"""Screen original XAU/USD guarded trades with a January-only ridge fit."""

import argparse
import csv
import hashlib
import math
from dataclasses import dataclass
from datetime import datetime
from decimal import Decimal
from pathlib import Path
from statistics import fmean, pstdev


FEE = Decimal("0.30")
CENT = Decimal("0.01")
LOT = Decimal("0.01")
RIDGE = 25.0
CLOCK = "%Y.%m.%d %H:%M:%S"
WINDOWS = {
    "january": ("2026.01.05 00:00:00", "2026.01.31 00:00:00"),
    "april": ("2026.04.06 00:00:00", "2026.04.25 00:00:00"),
}
FEATURES = (
    "Signed three-minute close move",
    "Signed five-minute close move",
    "Signed move from 15 to 5 minutes ago",
    "Decision ask minus bid",
    "Mean absolute one-minute close change over five intervals",
)


@dataclass(frozen=True)
class Trade:
    values: tuple[float, ...]
    net: Decimal


@dataclass(frozen=True)
class Model:
    centers: tuple[float, ...]
    scales: tuple[float, ...]
    weights: tuple[float, ...]
    intercept: float

    def predict(self, values: tuple[float, ...]) -> float:
        return self.intercept + math.fsum(
            weight * (value - center) / scale
            for value, center, scale, weight in zip(values, self.centers, self.scales, self.weights)
        )


def require(condition: bool, description: str) -> None:
    if not condition:
        raise ValueError(description)


def read_rows(path: Path) -> list[dict[str, str]]:
    with path.open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def read_features(opened: dict[str, str], audit: dict[str, str]) -> tuple[float, ...]:
    # These fields record the chart and quote available before submission.
    # Opening/closing fill prices, brackets, deal reason and P&L are never used here.
    closes = tuple(Decimal(value) for value in opened["consecutive_m1_closes_newest_first"].split("|"))
    require(len(closes) == 17 and all(value.is_finite() and value > 0 for value in closes),
            f"Opening {opened['deal']} lacks 17 consecutive completed M1 closes")
    bid, ask = (Decimal(audit[name]) for name in ("decision_bid", "decision_ask"))
    require(bid.is_finite() and ask.is_finite() and 0 < bid <= ask,
            f"Opening {opened['deal']} has invalid decision bid/ask")
    spread = ask - bid
    require(abs(spread - Decimal(opened["decision_spread"])) <= Decimal("0.0000001"),
            f"Opening {opened['deal']} has inconsistent spread records")
    direction = 1 if opened["side"] == "buy" else -1
    values = (
        direction * (closes[0] - closes[3]),
        direction * (closes[0] - closes[5]),
        direction * (closes[5] - closes[15]),
        spread,
        sum(abs(closes[index] - closes[index + 1]) for index in range(5)) / 5,
    )
    return tuple(map(float, values))


def read_guarded_positions(month: str, deals_path: Path, audit_path: Path) -> list[Trade]:
    stem = f"XAUSession-{month}-session"
    require(deals_path.name == f"{stem}-deals.csv" and audit_path.name == f"{stem}-bounded.csv",
            f"{month}: expected the session-guard artifacts")
    opens = {}
    closes = {}
    seen_deals = set()
    from_date, to_date = (datetime.strptime(value, CLOCK) for value in WINDOWS[month])
    for deal in read_rows(deals_path):
        require(deal["deal"] not in seen_deals, f"{month}: duplicate deal {deal['deal']}")
        seen_deals.add(deal["deal"])
        require(deal["entry"] in ("in", "out"), f"{month}: unsupported deal entry {deal['entry']}")
        destination = opens if deal["entry"] == "in" else closes
        position = deal["position"]
        require(position not in destination, f"{month}: duplicate position leg {position}")
        timestamp = datetime.strptime(deal["time"], CLOCK)
        require(from_date <= timestamp < to_date and Decimal(deal["volume"]) == LOT,
                f"{month}: timestamp or lots outside the fixed protocol for position {position}")
        destination[position] = deal

    audit_rows = read_rows(audit_path)
    audits = {row["entry_deal"]: row for row in audit_rows}
    require(opens and opens.keys() == closes.keys(), f"{month}: opening and closing positions differ")
    require(len(audits) == len(audit_rows) and audits.keys() == {row["deal"] for row in opens.values()},
            f"{month}: opening-deal audit is incomplete or duplicated")

    trades = []
    for position, opened in opens.items():
        closed = closes[position]
        audit = audits[opened["deal"]]
        fill_at = datetime.strptime(opened["time"], CLOCK)
        exit_at = datetime.strptime(closed["time"], CLOCK)
        decision_at = datetime.strptime(audit["decision_time"], CLOCK)
        request_at = datetime.strptime(audit["request_time"], CLOCK)
        decision_ms, request_ms = (int(audit[name]) for name in ("decision_time_msc", "request_time_msc"))
        require(0 < decision_ms <= request_ms and
                decision_at <= request_at <= fill_at <= exit_at and
                decision_at.replace(second=0) == fill_at.replace(second=0),
                f"{month}: decision quote or completed bars could postdate opening {opened['deal']}")
        require((opened["side"], closed["side"]) in (("buy", "sell"), ("sell", "buy")) and
                Decimal(opened["sl"]) > 0 and Decimal(opened["tp"]) > 0,
                f"{month}: side or protective bracket invalid for position {position}")
        values = read_features(opened, audit)
        cash = Decimal(opened["native_cash_usd"]) + Decimal(closed["native_cash_usd"])
        require(cash.is_finite(), f"{month}: nonfinite cash for position {position}")
        trades.append(Trade(values, cash.quantize(CENT) - FEE))
    return trades


def cholesky_solve(matrix: list[list[float]], rhs: list[float]) -> tuple[float, ...]:
    """Solve the small positive-definite ridge normal equations."""
    size = len(rhs)
    lower = [[0.0] * size for _ in range(size)]
    for row in range(size):
        for col in range(row + 1):
            residual = matrix[row][col] - math.fsum(lower[row][j] * lower[col][j] for j in range(col))
            lower[row][col] = math.sqrt(residual) if row == col else residual / lower[col][col]
    forward = [0.0] * size
    for row in range(size):
        forward[row] = (
            rhs[row] - math.fsum(lower[row][col] * forward[col] for col in range(row))
        ) / lower[row][row]
    result = [0.0] * size
    for row in reversed(range(size)):
        result[row] = (
            forward[row] - math.fsum(lower[col][row] * result[col] for col in range(row + 1, size))
        ) / lower[row][row]
    return tuple(result)


def fit_january(trades: list[Trade]) -> Model:
    columns = tuple(zip(*(trade.values for trade in trades)))
    centers = tuple(fmean(column) for column in columns)
    scales = tuple(pstdev(column) or 1.0 for column in columns)
    standardized = [
        tuple((value - center) / scale for value, center, scale in zip(trade.values, centers, scales))
        for trade in trades
    ]
    targets = [float(trade.net) for trade in trades]
    intercept = fmean(targets)
    width = len(centers)
    gram = [
        [math.fsum(row[i] * row[j] for row in standardized) + (RIDGE if i == j else 0.0)
         for j in range(width)]
        for i in range(width)
    ]
    rhs = [
        math.fsum(row[i] * (target - intercept) for row, target in zip(standardized, targets))
        for i in range(width)
    ]
    return Model(centers, scales, cholesky_solve(gram, rhs), intercept)


def metrics(trades: list[Trade]) -> str:
    net = sum((trade.net for trade in trades), Decimal("0"))
    mean = f"{net / len(trades):+.4f}" if trades else "n/a"
    return f"{len(trades)} | {net:+.2f} | {mean} | {sum(trade.net > 0 for trade in trades)}"


def render_report(january: list[Trade], april: list[Trade], model: Model, files: list[Path]) -> str:
    retained = [trade for trade in april if model.predict(trade.values) > 0.0]
    dropped_count = len(april) - len(retained)
    retained_net = sum((trade.net for trade in retained), Decimal("0"))
    if not retained:
        verdict = "The screen retained **zero** April trades."
    elif retained_net <= 0:
        verdict = f"The screen retained **{len(retained)} of {len(april)}** April trades and remained unprofitable."
    else:
        verdict = f"The screen retained **{len(retained)} of {len(april)}** April trades with positive fixed-fill net."
    output = [
        "# XAU/USD January-to-April expected-net screen",
        "",
        verdict,
        "",
        "| Historical cohort | Positions | Net after fees (USD) | Mean net per trade (USD) | Net winners |",
        "|---|---:|---:|---:|---:|",
        f"| January 5–30 training | {metrics(january)} |",
        f"| April 6–24 session-guard baseline | {metrics(april)} |",
        f"| April retained at predicted net > $0 | {metrics(retained)} |",
        "",
        f"The model rejected {dropped_count} April positions. Dates are in 2026 and use broker time. "
        "Each label sums the two native cash amounts and deducts $0.30 for a completed 0.01-lot position. "
        "Native fills already incorporate the executable spread.",
        "",
        "## Frozen model",
        "",
        "Fit January only. Standardize each column with January’s population mean and standard deviation. "
        "Use ridge regression with penalty 25 on the sum-of-squares objective and an unpenalized intercept. "
        "Apply to April once with a strict positive predicted USD threshold. All openings matched a pre-order "
        "quote audit and consecutive closed M1 prices in the same M1 decision and fill minute. Candle moves use "
        "the most recent fully completed M1 close as their anchor. Prices and moves are in USD per ounce. "
        "No fill or exit price, stop, target, exit reason or "
        "realized outcome enters the features.",
        "",
        f"Intercept on standardized inputs **{model.intercept:+.8f} USD**.",
        "",
        "| Feature | January center | January scale | Weight per standard deviation (USD) |",
        "|---|---:|---:|---:|",
    ]
    for name, center, scale, weight in zip(FEATURES, model.centers, model.scales, model.weights):
        output.append(f"| {name} | {center:.8f} | {scale:.8f} | {weight:+.8f} |")
    output.extend([
        "",
        "## Limits and reproduction",
        "",
        "April outcomes did not enter the fit. Both date windows were already known and reused for this "
        "exploratory screen. The input population is the session-guard arm’s original filled trades. "
        "Skipping a position can free capital or create new entry opportunities, which this fixed-fill "
        "comparison cannot capture. It cannot measure marked equity drawdown or reproduce an MT5 "
        "strategy path. Keep results separate from the native strategy tests. No EA or demo settings changed.",
        "",
        "Run `python3 screen_expected_net.py JAN_DEALS JAN_BOUNDED APR_DEALS APR_BOUNDED` using these artifacts.",
        "",
        "| Input | SHA-256 |",
        "|---|---|",
    ])
    for path in files:
        output.append(f"| {path.name} | `{hashlib.sha256(path.read_bytes()).hexdigest()}` |")
    return "\n".join(output) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("january_deals", "january_bounded", "april_deals", "april_bounded"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    january = read_guarded_positions("january", args.january_deals, args.january_bounded)
    model = fit_january(january)
    april = read_guarded_positions("april", args.april_deals, args.april_bounded)
    files = [args.january_deals, args.january_bounded, args.april_deals, args.april_bounded]
    print(render_report(january, april, model, files), end="")


if __name__ == "__main__":
    main()
