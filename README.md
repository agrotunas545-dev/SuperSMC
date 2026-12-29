# SuperSMC EA

MetaTrader 5 Expert Advisor combining SMC market structure, optional fair value gap filtering, squeeze momentum, and Supertrend signals.

## Expert Advisor

`MQL5/Experts/SuperSMC_EA.mq5`

Features:

- Entries only after a new bar starts, using the previously closed candle.
- Confluence signals from Supertrend, SMC structure, and squeeze momentum.
- Optional three-candle FVG entry filter.
- Automatic BUY/SELL orders with stop loss and take profit.
- Risk-based lot sizing or a fixed lot size.
- Optional position reversal on an opposite signal and a maximum-spread filter.

## Installation

1. Copy `SuperSMC_EA.mq5` to the MT5 data folder at `MQL5/Experts/`.
2. Open it in MetaEditor and compile it with **F7**.
3. Attach **SuperSMC EA** to a chart and enable **Algo Trading** in MT5.
4. Test it in Strategy Tester and on a demo account before live use.

## Trading inputs

- `StopLossPoints` and `TakeProfitPoints` are expressed in points. On a 5-digit symbol, 10 points equal 1 pip.
- `UseFixedLot=true` uses `FixedLot`; otherwise position size is calculated from `RiskPercent` and the stop-loss distance.
- `CloseOppositeOnSignal=true` closes an opposite position before opening a new one.
- `UseFVGFilter=true` additionally requires a bullish or bearish FVG on the signal candle.
- `MaxSpreadPoints=0` disables the spread filter.

## Calculation and signals

The EA recalculates only when a new signal-timeframe bar starts. Bar 0 is excluded from entries, so signals are generated from closed candles and do not change intra-bar.

With the confluence filter enabled, a buy signal requires bullish Supertrend, positive momentum, bullish structure alignment, and either a bullish BOS/CHoCH or a bullish Supertrend flip. Sell signals use the inverse conditions. Disable the filter to use Supertrend flips aligned with momentum only.

## Risk notice

No Expert Advisor or trading strategy guarantees profit. Test entries, stops, position sizing, spreads, and broker execution before using this EA live.

## Attribution

Concepts are based on the user-supplied Pine Script **SMC Structures and FVG** by LudoGH68, licensed under MPL 2.0, and LazyBear's Squeeze Momentum and Supertrend scripts. This implementation includes MPL 2.0 notices where applicable: https://mozilla.org/MPL/2.0/
