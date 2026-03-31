# Keltner Channel EMA Scalping Hybrid EA

A professional MetaTrader 5 Expert Advisor implementing a mean-reversion/breakout hybrid scalping strategy using Keltner Channels with higher timeframe trend filtering.

## Strategy Overview

This EA combines Keltner Channel band crosses with H1 EMA trend bias to reduce false signals. It's optimized for **Gold (XAUUSD) M5 timeframe** but works well on other volatile instruments.

**Best Assets:**
- Gold (XAUUSD) M5 ⭐ Primary
- Silver (XAGUSD) M5
- Bitcoin (BTCUSD) M5
- US30 (Dow Jones) M5
- NAS100 (NASDAQ) M5

## How It Works

### Indicators
- **Keltner Channels**: 20-period EMA ± 2.0 × ATR(20)
- **Trend Filter**: 20-period EMA on H1 timeframe
- **Optional**: ADX(14) > 25 for momentum confirmation

### Entry Rules

**Buy Signal:**
1. M5 candle closes **above** lower Keltner band (crossing from below)
2. H1 close is **above** H1 20-EMA (bullish trend bias)
3. Optional: ADX > 25 (if enabled)

**Sell Signal:**
1. M5 candle closes **below** upper Keltner band (crossing from above)
2. H1 close is **below** H1 20-EMA (bearish trend bias)
3. Optional: ADX > 25 (if enabled)

### Trade Management

- **One position at a time** - opposite signal reverses position
- **Entry timing**: Signals trigger on bar close only (no intra-bar entries)

**Stop Loss Options:**
- ATR-based: 1.0 × ATR(20) from entry
- Swing-based: Below/above recent swing low/high

**Take Profit Options:**

*Scaled Partial TPs (Recommended):*
- TP1: Close 33% at +1.5 × ATR
- TP2: Close 33% at +3.0 × ATR
- TP3: Close 34% at +4.5 × ATR
- Optional: ATR-based trailing stop after TP1

*Fixed Risk:Reward:*
- Single TP at 1:2 or custom ratio

## Installation & Usage

### 1. Installation

1. Copy `KeltnerChannelEMAScalpingHybrid.mq5` to your MT5 folder:
   - `C:\Users\[YourName]\AppData\Roaming\MetaQuotes\Terminal\[BrokerID]\MQL5\Experts\`
   - Or use MetaEditor: File → Open Data Folder → MQL5 → Experts

2. Open the file in MetaEditor and compile (F7)

3. Restart MT5 or refresh Navigator panel

### 2. Backtesting

1. Open Strategy Tester (Ctrl+R in MT5)
2. Select the EA from dropdown
3. Configure:
   - **Symbol**: XAUUSD
   - **Period**: M5
   - **Dates**: Minimum 3 months (6-12 months recommended)
   - **Modeling**: Every tick based on real ticks
   - **Spread**: Set to your broker's average (20-30 for Gold)
   - **Initial deposit**: $1000+
4. Click "Start"

### 3. Live/Demo Trading

1. Open a Gold M5 chart
2. Drag the EA from Navigator panel onto the chart
3. Configure parameters (see Recommended Settings below)
4. Enable AutoTrading (Ctrl+E or toolbar button)
5. Click "OK"

## Recommended Settings for Gold M5

```
=== Keltner Channel Settings ===
Keltner EMA Period: 20
Keltner ATR Multiplier: 2.0
ATR Period: 20

=== Trend Filter Settings ===
H1 EMA Period: 20
Enable ADX Filter: false (or true with 25 threshold for ranging markets)

=== Stop Loss Settings ===
Stop Loss Type: ATR-based
SL ATR Multiplier: 1.0

=== Take Profit Settings ===
Take Profit Type: Scaled Partial TPs
TP1 ATR Multiplier: 1.5 (close 33%)
TP2 ATR Multiplier: 3.0 (close 33%)
TP3 ATR Multiplier: 4.5 (close 34%)
Enable Trailing Stop: true
Trailing ATR: 1.5

=== Money Management ===
Lot Type: Risk %
Risk Percent: 1.0% (conservative) to 2.0% (aggressive)

=== Protection Settings ===
Check Spread: Enabled
Max Spread: 30 points
```

## Trading Sessions

**Best Performance:**
- London Session: 08:00 - 17:00 GMT
- New York Session: 13:00 - 22:00 GMT
- **London/NY Overlap: 13:00 - 17:00 GMT** ⭐ Highest volatility

**Avoid:**
- Asian session (low volatility for Gold)
- Major news events (NFP, FOMC, etc.) - disable EA or use wider stops

## Risk Management

- **Maximum risk per trade**: 1-2% of account balance
- Use proper position sizing based on account size
- Monitor drawdown and reduce risk during losing streaks
- Start with demo account before live trading
- Begin with minimum lot sizes when going live

## Optimization Tips

- **Ranging markets**: Increase ADX threshold or disable ADX filter
- **Trending markets**: Enable ADX filter (threshold 25-30)
- **Lower volatility pairs**: Reduce ATR multipliers slightly
- **Higher volatility**: Consider increasing ATR multipliers
- Always backtest on 3-6 months of data before live trading

## Features

✅ Multi-timeframe analysis (M5 entry + H1 trend filter)
✅ Partial take profit scaling for optimal risk management
✅ ATR-based or swing-based stop losses
✅ Optional trailing stop after first TP
✅ Risk % or fixed lot sizing
✅ Spread filter to avoid poor execution
✅ ADX momentum filter (optional)
✅ One position at a time with automatic reversal
✅ Clean, well-commented code

## Important Notes

- This EA requires **M5 timeframe** to work correctly (uses M5 + H1 data)
- Magic number allows running multiple EAs on different pairs simultaneously
- Signals are generated only on bar close to prevent false entries
- Position reversal: opposite signals automatically close and reverse trades
- Spread filter helps avoid trading during high spread periods

## Troubleshooting

**EA not taking trades:**
- Check AutoTrading is enabled (green button in toolbar)
- Verify spread is below maximum allowed
- Ensure chart is M5 timeframe
- Check if trend bias allows entries (H1 EMA filter may be blocking)

**Compilation errors:**
- Ensure you're using MT5 (not MT4)
- Check MQL5 version is recent
- Verify Trade.mqh library exists in MT5 installation

**Unexpected behavior:**
- Verify input parameters are within valid ranges
- Check broker allows partial position closes
- Confirm broker supports FOK order filling (or change to IOC in code)

## License

This Expert Advisor is provided as-is for educational and trading purposes.

## Disclaimer

Trading foreign exchange, cryptocurrencies, and derivatives carries a high level of risk. Past performance is not indicative of future results. Always trade responsibly and never risk more than you can afford to lose.
