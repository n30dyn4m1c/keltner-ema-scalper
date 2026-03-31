# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

MetaTrader 5 Expert Advisor implementing Keltner Channel scalping strategy with multi-timeframe trend filtering. Single-file implementation: `KeltnerChannelEMAScalpingHybrid.mq5`

## MQL5 Development Commands

**Compile:**
- Open in MetaEditor (F4 in MT5), press F7
- Or via command: `metaeditor.exe /compile:KeltnerChannelEMAScalpingHybrid.mq5`

**Test:**
- MT5 Strategy Tester (Ctrl+R): Select EA, set XAUUSD M5, run backtest

## EA Architecture

### Core Function Flow

1. **OnInit()** → Initialize indicators (EMA M5/H1, ATR, optional ADX), set trade parameters
2. **OnTick()** → Called on every price tick:
   - Check for new bar via `IsNewBar()` (trades only on bar close)
   - Apply spread filter if enabled
   - Manage existing position (`ManagePosition()` for partial TPs)
   - Get trade signal (`GetTradeSignal()`)
   - Execute trades (open/reverse positions)
3. **OnDeinit()** → Release indicator handles

### Critical Functions

**Signal Generation (`GetTradeSignal()`):**
- Calculates Keltner Bands: `EMA ± (ATR_Multiplier × ATR)`
- Checks for price cross of bands (close[1] vs close[2])
- Validates H1 trend bias (H1 close vs H1 EMA)
- Applies ADX filter if enabled
- Returns: `1` (buy), `-1` (sell), `0` (no signal)

**Position Management (`ManagePosition()`):**
- Handles partial TP scaling when `InpTPType == TP_SCALED`
- Closes 33% at TP1 (1.5× ATR), 33% at TP2 (3.0× ATR), leaves 34% for TP3 (4.5× ATR)
- Activates trailing stop after TP1 if enabled
- Uses flags (`tp1Reached`, `tp2Reached`) to prevent duplicate partial closes

**Trade Execution:**
- `OpenBuyPosition()` / `OpenSellPosition()`: Calculate SL/TP, normalize lots, execute via CTrade
- `CalculateStopLoss()`: ATR-based or swing-based (selectable)
- `CalculateLotSize()`: Fixed lots or risk % based on SL distance

### Multi-Timeframe Data

The EA uses **two timeframes simultaneously**:
- **M5 (current)**: Keltner Channels, ADX, entry signals
- **H1**: 20 EMA for trend bias filter

Accessed via `CopyBuffer()` with explicit `PERIOD_H1` parameter for H1 EMA.

### Position Reversal Logic

- EA maintains **one position at a time**
- Opposite signal triggers: close current position → open new position in reverse direction
- Example: Long position + sell signal → close long, open short

## Important Considerations When Modifying

### Trading Logic Safety

- **New bar detection is critical**: Signals trigger only on bar close (`IsNewBar()`). Removing this causes intra-bar re-entries and over-trading.
- **Partial TP flags must reset**: When opening new position, reset `tp1Reached`, `tp2Reached`, `tp3Reached` to prevent logic errors.
- **Array indexing**: MQL5 uses `ArraySetAsSeries(array, true)` to reverse indexing. `[0]` = current bar, `[1]` = previous bar.

### Multi-Timeframe Pitfalls

- Always use `PERIOD_H1` explicitly when copying H1 data
- Ensure sufficient bars copied (minimum 2-3 for calculations)
- H1 bar updates less frequently than M5 → trend bias changes slowly

### Partial Close Mechanism

- `trade.PositionClosePartial(ticket, volume)` reduces position size
- Volume calculations use percentages of **current remaining volume**, not original
- After TP1 (33% close), TP2 closes 50% of remaining (= 33% of original)
- MT5 brokers may have minimum volume requirements → use `NormalizeLotSize()`

### Input Parameter Groups

Parameters use `input group` for organization in MT5 dialog. When adding new parameters:
- Place in appropriate group for UI clarity
- Use descriptive comments (appears in dialog)
- Validate ranges in `OnInit()` if critical

### Broker Compatibility

- `trade.SetTypeFilling(ORDER_FILLING_FOK)`: Some brokers require `ORDER_FILLING_IOC` or `ORDER_FILLING_RETURN`
- Check broker's allowed filling types: `SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE)`
- Lot sizes must respect `SYMBOL_VOLUME_MIN`, `SYMBOL_VOLUME_MAX`, `SYMBOL_VOLUME_STEP`

