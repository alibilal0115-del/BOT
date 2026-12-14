# XAU/USD January-to-April expected-net screen

The screen retained **zero** April trades.

| Historical cohort | Positions | Net after fees (USD) | Mean net per trade (USD) | Net winners |
|---|---:|---:|---:|---:|
| January 5–30 training | 324 | -203.85 | -0.6292 | 144 |
| April 6–24 session-guard baseline | 346 | -147.25 | -0.4256 | 162 |
| April retained at predicted net > $0 | 0 | +0.00 | n/a | 0 |

The model rejected 346 April positions. Dates are in 2026 and use broker time. Each label sums the two native cash amounts and deducts $0.30 for a completed 0.01-lot position. Native fills already incorporate the executable spread.

## Frozen model

Fit January only. Standardize each column with January’s population mean and standard deviation. Use ridge regression with penalty 25 on the sum-of-squares objective and an unpenalized intercept. Apply to April once with a strict positive predicted USD threshold. All openings matched a pre-order quote audit and consecutive closed M1 prices in the same M1 decision and fill minute. Candle moves use the most recent fully completed M1 close as their anchor. Prices and moves are in USD per ounce. No fill or exit price, stop, target, exit reason or realized outcome enters the features.

Intercept on standardized inputs **-0.62916667 USD**.

| Feature | January center | January scale | Weight per standard deviation (USD) |
|---|---:|---:|---:|
| Signed three-minute close move | 4.34533951 | 2.57478913 | +0.03134146 |
| Signed five-minute close move | 4.56641975 | 3.87160694 | -0.24653877 |
| Signed move from 15 to 5 minutes ago | -6.64095679 | 7.48555749 | -0.11477192 |
| Decision ask minus bid | 0.15836420 | 0.05248260 | +0.00047638 |
| Mean absolute one-minute close change over five intervals | 1.64749383 | 1.13403958 | +0.10851666 |

## Limits and reproduction

April outcomes did not enter the fit. Both date windows were already known and reused for this exploratory screen. The input population is the session-guard arm’s original filled trades. Skipping a position can free capital or create new entry opportunities, which this fixed-fill comparison cannot capture. It cannot measure marked equity drawdown or reproduce an MT5 strategy path. Keep results separate from the native strategy tests. No EA or demo settings changed.

Run `python3 screen_expected_net.py JAN_DEALS JAN_BOUNDED APR_DEALS APR_BOUNDED` using these artifacts.

| Input | SHA-256 |
|---|---|
| XAUSession-january-session-deals.csv | `f57a9654907257689af13798ef0b94bda3762076c77e8af8f9393ac8fec62b11` |
| XAUSession-january-session-bounded.csv | `45002089e18a4f233c542a58263b3a60649208bb8f4559ae04f602d12a57e3e1` |
| XAUSession-april-session-deals.csv | `1b7919bda9180232b01fdf2e2ab52ca40dbc7037df75cbbf7d6e8780af0c9cbf` |
| XAUSession-april-session-bounded.csv | `123fb5dd1b831757607b489d0c9d52d062f90bee8c3339ee4bdb22935b314fcb` |
