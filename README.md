# SuperSMC

MetaTrader 5 indicator combining market structure and fair value gaps, squeeze momentum, and Supertrend signals.

## Indicator

`MQL5/Indicators/SuperSMC.mq5`

Features:

- Supertrend lines based on Wilder ATR.
- SMC structure tracking with BOS and CHoCH lines.
- Current structure lines and optional Fibonacci levels.
- Three-candle fair value gaps with mitigation coloring.
- Squeeze state and momentum value in an on-chart dashboard.
- Confluence buy/sell arrows and optional alerts.

## Installation

1. Copy `SuperSMC.mq5` to the MT5 data folder at `MQL5/Indicators/`.
2. Restart MT5 or refresh the Navigator panel.
3. Attach **SuperSMC** to a chart.

## Calculation and signals

The indicator recalculates only when a new bar starts. Bar 0 is excluded from signals and plots, so signals are generated from closed candles and do not move intra-bar.

With the confluence filter enabled, a buy signal requires bullish Supertrend, positive momentum, bullish structure alignment, and either a bullish BOS/CHoCH or a bullish Supertrend flip. Sell signals use the inverse conditions. Disable the filter to use Supertrend flips aligned with momentum only.

## Risk notice

No indicator or trading strategy guarantees profit. Test signals on historical data and a demo account before using them live.

## Attribution

Concepts are based on the user-supplied Pine Script **SMC Structures and FVG** by LudoGH68, licensed under MPL 2.0, and LazyBear's Squeeze Momentum and Supertrend scripts. This implementation includes MPL 2.0 notices where applicable: https://mozilla.org/MPL/2.0/
