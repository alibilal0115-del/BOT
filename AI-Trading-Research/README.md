# AI trading bot research and the MT5 gold strategy

13 December 2026

The library contains 50 primary-source websites on 50 domains and 50 verified YouTube videos. It covers how to build an automated strategy, train a model, test fills and costs, and check AI trading claims. The video catalog records verified publisher metadata and topics. It does not represent a full viewing of every video.

- [50 websites](50-Websites.md)
- [50 YouTube videos](50-YouTube-Videos.md)
- [Publisher links, code examples, and three MIT lectures](downloads/README.md)
- [MT5 replay evidence, order files, reports, and every completed trade](XAUUSD-Broker-Session-Regression.zip)
- [Expected-return model experiment](ml-screen/Result.md)

## What the research found

**AI can do different jobs in a trading system.** A chat model can help write and inspect strategy code. A supervised model can estimate the return of a setup. A reinforcement-learning policy learns from actions and rewards in a simulator. In the gold bot, keeping the candle setup as the baseline means the value of a learned trade filter can be measured independently. The ML filter should use only information available at the entry, and the outcome should include the cost of getting in and out. [QuantConnect ML model lifecycle](https://www.quantconnect.com/docs/v2/writing-algorithms/machine-learning/key-concepts) · [FinRL](https://arxiv.org/abs/2111.09395) · [MQL5 ONNX support](https://www.mql5.com/en/docs/onnx)

**Execution has to be tested at scalp speed.** A mid-price forecast becomes a trade only if the broker is open and the order can fill at an executable bid or ask. For this project, preserve time-stamped bid/ask quotes, spreads, delay, trade-session times, initial stops and actual exit prices. Use the original scheduled-news timestamps in broker time. For example, MT5 distinguishes hours when quotes can arrive from hours when the symbol is actually tradeable. [MetaQuotes on quoting and trading sessions](https://www.mql5.com/en/book/automation/symbols/symbols_sessions) · [CME liquidity measurement](https://www.cmegroup.com/education/articles-and-reports/understanding-the-cme-liquidity-tool-methodology) · [NautilusTrader backtesting](https://nautilustrader.io/docs/latest/concepts/backtesting/)

**Test in time order and measure the price of searching.** Fit scaling and model parameters on earlier data. Keep any training labels that overlap the evaluation window out of the training set. Compare against the exact same rule set with the model off and keep a record of all variants tested. Review total and average return after fees, drawdown on marked equity, size and number of trades retained, and performance under higher costs. This matters here because we have already inspected many months and tried several gold entries. [scikit-learn chronological splits](https://scikit-learn.org/stable/modules/generated/sklearn.model_selection.TimeSeriesSplit.html) · [Probability of Backtest Overfitting](https://escholarship.org/uc/item/4w1110bb) · [Deflated Sharpe Ratio](https://www.davidhbailey.com/dhbpapers/deflated-sharpe.pdf)

**Evaluate a bot from evidence you can reproduce.** Useful evidence includes timestamped trades, starting capital and sizing, symbol and broker, drawdown, realistic costs, and a later test that the seller did not tune against. A model name, a screenshot, or a high win rate alone leaves important information out. CFTC and FCA guidance covers AI marketing claims and independent verification. [CFTC trading bot advisory](https://www.cftc.gov/PressRoom/PressReleases/8854-24) · [FCA AI and investment research](https://www.fca.org.uk/investsmart/using-ai-investment-research)

## Change applied to the gold EA

Added an opt-in broker trading-session check in [GoldDemoEA.mq5](../GoldDemoEA.mq5). When enabled, the EA checks the broker’s trade session using the time of the fresh quote immediately before entering. The current session must cover the planned hold, any configured trend extension, and the exit buffer. If it cannot confirm that window, it skips the order. The default buffer is 120 seconds, so a 15-minute scalp needs at least 17 minutes in the current session. Existing positions continue through their usual stop, target and exit logic. This rule uses the scheduled session and cannot predict emergency halts, late or missing ticks, or every historical holiday schedule. [MQL5 trade-session API](https://www.mql5.com/en/docs/marketinformation/symbolinfosessiontrade)

## Native MT5 replay

The same bounded Byrium candidate was replayed with the guard off and on over two previously examined periods, 5–30 January and 6–24 April 2026. MT5 reported 100% real XAUUSD ticks in each paired run. Each used 0.01 lots, a requested $4/oz protective stop and $8/oz target, news on with the original ±30 minute blackout, 15 ms modeled execution delay, and a two-position cap. The bounded candidate itself only opens when flat. It held one at most in these replays. The controls reproduced the archived trade fills.

The table reports USD. Net P&L uses executable bid/ask prices from the tester and subtracts a modeled $0.30 per completed 0.01-lot trade. The demo tester charged zero broker commission. Drawdown is peak-to-trough marked equity after modeled fees within each run.

| Period | Session rule | Closed trades | Net after fees | Worst drawdown | Longest hold | Holds over 2 hours |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| January 2026 | Off | 326 | −$190.06 | $204.47 | 2h 11m 49s | 2 |
| January 2026 | On | 324 | −$203.85 | $218.08 | 15m 01s | 0 |
| April 2026 | Off | 353 | −$156.58 | $176.16 | 2h 02m 48s | 1 |
| April 2026 | On | 346 | −$147.25 | $166.83 | 15m 02s | 0 |

The guard blocked 13 otherwise eligible requests in January and three in April. The January control submitted 10 orders that failed to fill, compared with zero in the guarded run. The guard eliminated the three long holds and kept 670 of 679 trades by aggregate count. Across these two replay windows, total loss rose by $4.46, from $346.64 to $351.10. The original three delayed exits were each profitable. The test supports using the guard for exit reliability. It did not establish a trading edge. The change is opt-in in the workspace source. Compilation finished with zero errors and zero warnings, and no build was deployed to the running demo.

## Learnt entry filter

The offline model used closed M1 features and the decision spread to estimate return per trade after fees. It fitted a single regularized regression on January’s 324 completed, guarded trades and scored the 346 April guarded trades once. It required strictly positive predicted net return and admitted **0 of 346** April trades. A zero-dollar result with zero trades supplies no evidence of profitability.

The input trades came from previously examined dates. This screen could not show which new orders a full strategy replay would free up or how marked equity would have moved. I kept the model in the research folder. [Reproducible screen and results](ml-screen/Result.md)
