# MT5 Breakout EA — with real risk management

A clean, readable MetaTrader 5 Expert Advisor that trades previous-day high/low
breakouts. Built as a **reference for how an EA should be structured** — the point
isn't the strategy, it's the engineering: correct position sizing, ATR stops,
trailing, session filter, one-position guard.

> No profit guarantee. This is a demonstration of clean MQL5 and proper risk handling.

## What it does

- **Entry:** close beyond the previous day's high (long) or low (short).
- **Position sizing:** fixed **%-of-balance risk**, computed from the stop distance and
  the symbol's tick value — *not* fixed lots. This is what most cheap EAs get wrong.
- **Exits:** ATR-based stop loss and take profit; optional ATR trailing stop.
- **Filters:** trading-hours window, one position per symbol/magic, once-per-bar logic.
- **Safety:** volume clamped to symbol min/max/step; ATR handle checked; slippage capped.

## Key code to look at

- `LotsForRisk()` — converts %-risk + stop distance into normalized lots using
  `SYMBOL_TRADE_TICK_VALUE` / `SYMBOL_TRADE_TICK_SIZE`. Correct across FX, metals, indices.
- `ManageTrailing()` — only moves the stop in profit, never loosens it.
- `IsNewBar()` — acts once per bar, not on every tick.

## How to use

1. Copy `BreakoutEA.mq5` to `MQL5/Experts/`, compile in MetaEditor.
2. Attach to a chart, set risk % and session hours.
3. **Validate in the Strategy Tester** before anything live.

## Inputs

| Input | Default | Meaning |
|---|---|---|
| RiskPercent | 1.0 | % of balance risked per trade |
| ATRPeriod | 14 | ATR basis for stops |
| SLatr / TPatr | 1.5 / 3.0 | stop / target in ATR multiples |
| UseTrailing / TrailATR | true / 1.0 | trailing stop |
| StartHour / EndHour | 8 / 20 | session filter (server time) |

MIT License.
