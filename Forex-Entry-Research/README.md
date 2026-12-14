# Forex trend, chart analysis and entry timing

13 December 2026

- [50 forex and chart-analysis websites](50-Forex-Websites.md). Each link goes to an individual lesson, charting reference, or original FX study, with a specific setup detail.
- [Free MetaTrader bot source](Free-Source-Bots.md). Five licensed Expert Advisors, platform and dependency notes, and two unmodified MIT source snapshots with licenses.
- [Source checksums and revisions](source/Source-Manifest.tsv).

## What translated to the strategy

| Decision | What the sources describe | How it applies to the gold scalper |
| --- | --- | --- |
| Establish direction | Use rising or falling swing structure to distinguish a trend from a range. An upper timeframe gives context for a lower-timeframe setup. [IG range lesson](https://www.ig.com/uk/learn-to-trade/ig-academy/range-trading/identifying-ranges) · [FXStreet price-action course](https://cdn.fxstreet.com/images/learning_center/pdf/lc_unit_1_chapter_4.pdf) | Keep the M5 trend check and M15 context. Read completed bars. |
| Define a trigger | A wick can test a level. A candle close through the level tests follow-through. A break followed by a retest is a separate entry and can miss moves that keep going. [BabyPips entry tactics](https://www.babypips.com/learn/forex/trading-the-lines) · [FOREX.com entry lesson](https://www.forex.com/en-sg/trading-academy/courses/successful-trading-techniques/optimizing-trade-entries/) | Keep the completed five-candle continuation setup and the existing quick order window. |
| Check the next obstacle | For a buy, identify the next resistance ahead. For a sell, look for the next support. Intraday FX evidence suggests that price can stall around published levels, with results varying by market. [Markets.com worked setup](https://secure.markets.com/education-centre/support-and-resistance) · [NY Fed intraday FX study](https://www.newyorkfed.org/medialibrary/media/research/epr/00v06n2/0007osle.pdf) | Test admitting a qualifying scalp only when its existing take-profit is reachable before a confirmed swing level. |
| Make the rules executable | The licensed examples show one way to code a completed-bar reclaim and another way to fix a breakout boundary from past data. The reviewed examples have different costs and order-handling assumptions. [EMA Pullback source](https://github.com/MT5-Automation-Labs/mt5-ema-pullback-ea/blob/4df84b545828df4785c1d16051a98cd249e7254c/Include/EmaPullback/Signal.mqh) · [Breakout EA source](https://github.com/quantwrench/mt5-breakout-ea/blob/3a275445fcec33800efc9ed4ff388c41fad02677/BreakoutEA.mq5) | Implement the level check in our EA and keep its existing broker, spread, stop, calendar and position protections. |

## Gold EA change

[GoldDemoEA v1.61](../GoldDemoEA.mq5) has a new optional input, `RequireGoldSwingTargetRoom`. A candidate swing high must be higher than both neighbouring completed M15 candles. A swing low must be lower than both. It checks the previous eight completed M15 candles and discards incomplete or non-consecutive confirmation patterns. It skips an order if the planned target would cross a still-ahead swing level. For sells it converts a bid-chart support level to an indicative ask level using the current spread. Subsequent spread can vary.

The check runs after the final order bracket is set. Both native test arms use the five-candle entry, 0.01 lots, protective stops, the same two-position cap and news times, a five-minute position timeout, a two-minute session exit buffer and 15 ms modeled execution delay. The strategy tester uses real MetaQuotes-Demo bid/ask ticks with $0.30 modeled commission per completed 0.01-lot trade. I reviewed the downloaded bots as source. The new rule is an original implementation.

## MT5 replay on previously unused June ticks

The paired test ran 2–30 June 2025 on 1,840,991 real ticks per arm, with the same historical news calendar. Every recorded entry had a positive protective stop, 0.01-lot volume, and at most two simultaneous open positions.

| June 2025 XAU/USD | Closed trades | P&L before modeled commission | Net after fees | Worst equity drawdown | Average net per trade |
| --- | ---: | ---: | ---: | ---: | ---: |
| Five-candle trend entry | 322 | −$79.67 | −$176.27 | $178.92 | −$0.547 |
| Five-candle entry plus M15 swing check | 278 | −$77.13 | −$160.53 | $163.18 | −$0.577 |

The swing check vetoed 38 otherwise eligible requests. The tested account spent $13.20 less on modeled commissions and improved before-commission P&L by $2.54. Most of the $15.74 reduction in loss came from fewer trades. The average trade lost slightly more, and both variants remained negative even before the commission adjustment. The swing check remains opt-in in the workspace EA, and the trials ran only in Strategy Tester. Both source builds compiled with zero errors and zero warnings.

- [All closed trades and P&L](MT5-Gold-Swing-Room-June-2025-Trades.csv)
- [Native reports, both presets, news provenance, and swing-veto audit](MT5-Gold-Swing-Room-June-2025.zip)
