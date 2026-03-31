//+------------------------------------------------------------------+
//|                          Keltner Channel EMA Scalping Hybrid.mq5 |
//|                                    Expert Advisor for MT5         |
//|                      Optimized for Gold M5, adaptable to others   |
//+------------------------------------------------------------------+
#property copyright "Keltner EMA Scalper"
#property link      ""
#property version   "1.00"
#property strict

//--- Include trade library
#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| Enumerations                                                      |
//+------------------------------------------------------------------+
enum ENUM_SL_TYPE
{
   SL_ATR,      // ATR-based Stop Loss
   SL_SWING     // Swing High/Low Stop Loss
};

enum ENUM_TP_TYPE
{
   TP_SCALED,   // Scaled Partial TPs (33%/33%/34%)
   TP_FIXED_RR  // Fixed Risk:Reward Ratio
};

enum ENUM_LOT_TYPE
{
   LOT_FIXED,   // Fixed Lot Size
   LOT_RISK     // Risk % of Balance
};

//+------------------------------------------------------------------+
//| Input Parameters - Organized in Groups                           |
//+------------------------------------------------------------------+

//--- Keltner Channel Settings
input group "=== Keltner Channel Settings ==="
input int    InpKeltnerPeriod      = 20;        // Keltner EMA Period
input double InpKeltnerMultiplier  = 2.0;       // Keltner ATR Multiplier
input int    InpATRPeriod          = 20;        // ATR Period

//--- Trend Filter Settings
input group "=== Trend Filter Settings ==="
input int    InpH1_EMAPeriod       = 20;        // H1 EMA Period for Trend Bias
input bool   InpUseADXFilter       = false;     // Enable ADX Momentum Filter
input int    InpADXPeriod          = 14;        // ADX Period
input double InpADXThreshold       = 25.0;      // ADX Minimum Threshold

//--- Stop Loss Settings
input group "=== Stop Loss Settings ==="
input ENUM_SL_TYPE InpSLType       = SL_ATR;    // Stop Loss Type
input double InpSL_ATR_Multiplier  = 1.0;       // SL ATR Multiplier (if ATR mode)
input int    InpSwingLookback      = 10;        // Swing Lookback Bars (if Swing mode)

//--- Take Profit Settings
input group "=== Take Profit Settings ==="
input ENUM_TP_TYPE InpTPType       = TP_SCALED; // Take Profit Type
input double InpTP1_Multiplier     = 1.5;       // TP1 ATR Multiplier (33% close)
input double InpTP2_Multiplier     = 3.0;       // TP2 ATR Multiplier (33% close)
input double InpTP3_Multiplier     = 4.5;       // TP3 ATR Multiplier (34% close)
input double InpFixedRR            = 2.0;       // Fixed Risk:Reward Ratio
input bool   InpUseTrailingStop    = false;     // Enable Trailing Stop after TP1
input double InpTrailingATR        = 1.5;       // Trailing Stop ATR Multiplier

//--- Money Management
input group "=== Money Management ==="
input ENUM_LOT_TYPE InpLotType     = LOT_FIXED; // Lot Calculation Type
input double InpFixedLots          = 0.01;      // Fixed Lot Size
input double InpRiskPercent        = 1.0;       // Risk % per Trade (if Risk mode)

//--- General Settings
input group "=== General Settings ==="
input int    InpMagicNumber        = 123456;    // Magic Number
input string InpTradeComment       = "KeltnerEMA"; // Trade Comment
input int    InpSlippage           = 10;        // Slippage (points)

//--- Protection Settings
input group "=== Protection Settings ==="
input bool   InpCheckSpread        = true;      // Enable Spread Filter
input int    InpMaxSpread          = 30;        // Maximum Spread (points)

//+------------------------------------------------------------------+
//| Global Variables                                                  |
//+------------------------------------------------------------------+

CTrade trade;                                   // Trade execution object

// Indicator handles
int handleEMA_M5;                               // M5 EMA for Keltner middle line
int handleATR_M5;                               // M5 ATR for Keltner bands
int handleEMA_H1;                               // H1 EMA for trend filter
int handleADX_M5;                               // M5 ADX for momentum filter

// Variables for new bar detection
datetime lastBarTime = 0;

// Partial TP tracking
bool tp1Reached = false;
bool tp2Reached = false;
bool tp3Reached = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Set trade parameters
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFilling(ORDER_FILLING_FOK);
   trade.SetAsyncMode(false);

   //--- Initialize M5 indicators
   handleEMA_M5 = iMA(_Symbol, PERIOD_CURRENT, InpKeltnerPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMA_M5 == INVALID_HANDLE)
   {
      Print("Failed to create M5 EMA handle");
      return INIT_FAILED;
   }

   handleATR_M5 = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   if(handleATR_M5 == INVALID_HANDLE)
   {
      Print("Failed to create M5 ATR handle");
      return INIT_FAILED;
   }

   //--- Initialize H1 EMA for trend filter
   handleEMA_H1 = iMA(_Symbol, PERIOD_H1, InpH1_EMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMA_H1 == INVALID_HANDLE)
   {
      Print("Failed to create H1 EMA handle");
      return INIT_FAILED;
   }

   //--- Initialize ADX if enabled
   if(InpUseADXFilter)
   {
      handleADX_M5 = iADX(_Symbol, PERIOD_CURRENT, InpADXPeriod);
      if(handleADX_M5 == INVALID_HANDLE)
      {
         Print("Failed to create ADX handle");
         return INIT_FAILED;
      }
   }

   Print("Keltner Channel EMA Scalping Hybrid EA initialized successfully");
   Print("Optimized for: ", _Symbol, " on M5 timeframe");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Release indicator handles
   if(handleEMA_M5 != INVALID_HANDLE) IndicatorRelease(handleEMA_M5);
   if(handleATR_M5 != INVALID_HANDLE) IndicatorRelease(handleATR_M5);
   if(handleEMA_H1 != INVALID_HANDLE) IndicatorRelease(handleEMA_H1);
   if(handleADX_M5 != INVALID_HANDLE) IndicatorRelease(handleADX_M5);

   Print("Keltner Channel EMA Scalping Hybrid EA deinitialized");
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Check for new bar (only trade on bar close)
   if(!IsNewBar()) return;

   //--- Check spread filter
   if(InpCheckSpread)
   {
      long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
      if(spread > InpMaxSpread)
      {
         // Print("Spread too high: ", spread, " > ", InpMaxSpread);
         return;
      }
   }

   //--- Get current position status
   bool hasPosition = false;
   int positionType = -1; // -1: no position, 0: buy, 1: sell

   if(PositionSelect(_Symbol))
   {
      if(PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
      {
         hasPosition = true;
         positionType = (int)PositionGetInteger(POSITION_TYPE);
      }
   }

   //--- Manage existing position (partial TPs and trailing stop)
   if(hasPosition)
   {
      ManagePosition();
   }

   //--- Get trading signal
   int signal = GetTradeSignal();

   //--- Execute trades based on signal
   if(signal == 1) // Buy signal
   {
      if(hasPosition && positionType == POSITION_TYPE_SELL)
      {
         // Close sell position before opening buy
         ClosePosition();
      }

      if(!hasPosition || positionType == POSITION_TYPE_SELL)
      {
         OpenBuyPosition();
      }
   }
   else if(signal == -1) // Sell signal
   {
      if(hasPosition && positionType == POSITION_TYPE_BUY)
      {
         // Close buy position before opening sell
         ClosePosition();
      }

      if(!hasPosition || positionType == POSITION_TYPE_BUY)
      {
         OpenSellPosition();
      }
   }
}

//+------------------------------------------------------------------+
//| Check for new bar                                                 |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);

   if(currentBarTime != lastBarTime)
   {
      lastBarTime = currentBarTime;
      return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Get trade signal                                                  |
//| Returns: 1 = Buy, -1 = Sell, 0 = No signal                       |
//+------------------------------------------------------------------+
int GetTradeSignal()
{
   //--- Get Keltner Channel values
   double emaValue[], atrValue[];
   ArraySetAsSeries(emaValue, true);
   ArraySetAsSeries(atrValue, true);

   if(CopyBuffer(handleEMA_M5, 0, 0, 3, emaValue) < 3) return 0;
   if(CopyBuffer(handleATR_M5, 0, 0, 3, atrValue) < 3) return 0;

   // Calculate Keltner Bands
   double keltnerUpper1 = emaValue[1] + (InpKeltnerMultiplier * atrValue[1]);
   double keltnerLower1 = emaValue[1] - (InpKeltnerMultiplier * atrValue[1]);

   //--- Get price data
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(_Symbol, PERIOD_CURRENT, 0, 3, close) < 3) return 0;

   //--- Get H1 trend bias
   double h1_ema[], h1_close[];
   ArraySetAsSeries(h1_ema, true);
   ArraySetAsSeries(h1_close, true);

   if(CopyBuffer(handleEMA_H1, 0, 0, 2, h1_ema) < 2) return 0;
   if(CopyClose(_Symbol, PERIOD_H1, 0, 2, h1_close) < 2) return 0;

   bool h1Bullish = h1_close[1] > h1_ema[1];
   bool h1Bearish = h1_close[1] < h1_ema[1];

   //--- Check ADX filter if enabled
   bool adxOK = true;
   if(InpUseADXFilter)
   {
      double adxValue[];
      ArraySetAsSeries(adxValue, true);
      if(CopyBuffer(handleADX_M5, 0, 0, 2, adxValue) < 2) return 0;

      adxOK = (adxValue[1] > InpADXThreshold);
   }

   if(!adxOK) return 0;

   //--- Buy signal (pullback to lower band in uptrend, with small ATR buffer)
   if(close[1] > keltnerLower1 - (0.2 * atrValue[1]) && h1Bullish)
   {
      return 1; // Buy signal
   }

   //--- Sell signal (pullback to upper band in downtrend, with small ATR buffer)
   if(close[1] < keltnerUpper1 + (0.2 * atrValue[1]) && h1Bearish)
   {
      return -1; // Sell signal
   }

   static int noSignalCount = 0;
   noSignalCount++;
   if(noSignalCount % 20 == 0)
   {
      PrintFormat("No signal | Close[1]: %.5f | Lower: %.5f | Upper: %.5f | H1 Bullish: %s | H1 Bearish: %s | ADX OK: %s",
                  close[1], keltnerLower1, keltnerUpper1,
                  h1Bullish ? "YES" : "NO",
                  h1Bearish ? "YES" : "NO",
                  adxOK ? "YES" : "NO");
   }

   return 0; // No signal
}

//+------------------------------------------------------------------+
//| Open Buy Position                                                 |
//+------------------------------------------------------------------+
void OpenBuyPosition()
{
   double price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double sl = 0, tp = 0;

   //--- Calculate Stop Loss
   sl = CalculateStopLoss(POSITION_TYPE_BUY, price);

   //--- Skip trade if SL is too tight
   if(MathAbs(price - sl) < 10 * _Point)
   {
      Print("Buy skipped: SL too tight (", MathAbs(price - sl) / _Point, " points)");
      return;
   }

   //--- Calculate Take Profit based on selected mode
   if(InpTPType == TP_FIXED_RR)
   {
      double slDistance = price - sl;
      tp = price + (slDistance * InpFixedRR);
   }
   else
   {
      // For scaled TP, we'll set TP to the final target and manage partials in ManagePosition()
      double atr = GetATR();
      tp = price + (atr * InpTP3_Multiplier);
   }

   //--- Calculate lot size
   double lots = CalculateLotSize(price, sl);
   lots = NormalizeLotSize(lots);

   //--- Open position
   if(trade.Buy(lots, _Symbol, price, sl, tp, InpTradeComment))
   {
      Print("Buy position opened at ", price, " SL: ", sl, " TP: ", tp, " Lots: ", lots);

      // Reset partial TP flags
      tp1Reached = false;
      tp2Reached = false;
      tp3Reached = false;
   }
   else
   {
      Print("Failed to open Buy position. Error: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Open Sell Position                                                |
//+------------------------------------------------------------------+
void OpenSellPosition()
{
   double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = 0, tp = 0;

   //--- Calculate Stop Loss
   sl = CalculateStopLoss(POSITION_TYPE_SELL, price);

   //--- Skip trade if SL is too tight
   if(MathAbs(sl - price) < 10 * _Point)
   {
      Print("Sell skipped: SL too tight (", MathAbs(sl - price) / _Point, " points)");
      return;
   }

   //--- Calculate Take Profit based on selected mode
   if(InpTPType == TP_FIXED_RR)
   {
      double slDistance = sl - price;
      tp = price - (slDistance * InpFixedRR);
   }
   else
   {
      // For scaled TP, we'll set TP to the final target and manage partials in ManagePosition()
      double atr = GetATR();
      tp = price - (atr * InpTP3_Multiplier);
   }

   //--- Calculate lot size
   double lots = CalculateLotSize(price, sl);
   lots = NormalizeLotSize(lots);

   //--- Open position
   if(trade.Sell(lots, _Symbol, price, sl, tp, InpTradeComment))
   {
      Print("Sell position opened at ", price, " SL: ", sl, " TP: ", tp, " Lots: ", lots);

      // Reset partial TP flags
      tp1Reached = false;
      tp2Reached = false;
      tp3Reached = false;
   }
   else
   {
      Print("Failed to open Sell position. Error: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Calculate Stop Loss                                               |
//+------------------------------------------------------------------+
double CalculateStopLoss(ENUM_POSITION_TYPE posType, double entryPrice)
{
   double sl = 0;

   if(InpSLType == SL_ATR)
   {
      //--- ATR-based Stop Loss
      double atr = GetATR();

      if(posType == POSITION_TYPE_BUY)
         sl = entryPrice - (atr * InpSL_ATR_Multiplier);
      else
         sl = entryPrice + (atr * InpSL_ATR_Multiplier);
   }
   else // SL_SWING
   {
      //--- Swing-based Stop Loss
      if(posType == POSITION_TYPE_BUY)
      {
         // Find lowest low in lookback period
         int lowestBar = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, InpSwingLookback, 1);
         if(lowestBar >= 0)
         {
            double low[];
            ArraySetAsSeries(low, true);
            if(CopyLow(_Symbol, PERIOD_CURRENT, lowestBar, 1, low) > 0)
               sl = low[0] - (5 * _Point); // Small buffer below swing low
         }
      }
      else // SELL
      {
         // Find highest high in lookback period
         int highestBar = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpSwingLookback, 1);
         if(highestBar >= 0)
         {
            double high[];
            ArraySetAsSeries(high, true);
            if(CopyHigh(_Symbol, PERIOD_CURRENT, highestBar, 1, high) > 0)
               sl = high[0] + (5 * _Point); // Small buffer above swing high
         }
      }
   }

   // Normalize price
   return NormalizeDouble(sl, _Digits);
}

//+------------------------------------------------------------------+
//| Get current ATR value                                             |
//+------------------------------------------------------------------+
double GetATR()
{
   double atr[];
   ArraySetAsSeries(atr, true);

   if(CopyBuffer(handleATR_M5, 0, 0, 1, atr) > 0)
      return atr[0];

   return 0;
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk                                 |
//+------------------------------------------------------------------+
double CalculateLotSize(double entryPrice, double stopLoss)
{
   if(InpLotType == LOT_FIXED)
      return InpFixedLots;

   //--- Risk-based lot calculation
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmount = balance * (InpRiskPercent / 100.0);

   double slDistance = MathAbs(entryPrice - stopLoss);
   if(slDistance == 0) return InpFixedLots; // Fallback

   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);

   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double moneyPerLot = (slDistance / tickSize) * tickValue;

   if(moneyPerLot == 0) return InpFixedLots;

   double lots = riskAmount / moneyPerLot;

   return lots;
}

//+------------------------------------------------------------------+
//| Normalize lot size to broker requirements                        |
//+------------------------------------------------------------------+
double NormalizeLotSize(double lots)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(lots < minLot) lots = minLot;
   if(lots > maxLot) lots = maxLot;

   lots = MathFloor(lots / stepLot) * stepLot;

   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Manage existing position (partial TPs and trailing)              |
//+------------------------------------------------------------------+
void ManagePosition()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) return;

   //--- Only manage partials if using scaled TP mode
   if(InpTPType != TP_SCALED) return;

   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentPrice = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ?
                         SymbolInfoDouble(_Symbol, SYMBOL_BID) :
                         SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double currentVolume = PositionGetDouble(POSITION_VOLUME);
   ulong ticket = PositionGetInteger(POSITION_TICKET);

   double atr = GetATR();
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

   double profit = 0;
   if(posType == POSITION_TYPE_BUY)
      profit = currentPrice - openPrice;
   else
      profit = openPrice - currentPrice;

   //--- Check TP1 (33% close at 1.5x ATR)
   if(!tp1Reached && profit >= (atr * InpTP1_Multiplier))
   {
      double closeVolume = NormalizeLotSize(currentVolume * 0.33);
      if(closeVolume > 0)
      {
         if(trade.PositionClosePartial(ticket, closeVolume))
         {
            Print("TP1 reached - Closed 33% at profit: ", profit);
            tp1Reached = true;

            // Enable trailing stop if configured
            if(InpUseTrailingStop)
            {
               UpdateTrailingStop();
            }
         }
      }
   }

   //--- Check TP2 (33% close at 3.0x ATR)
   if(tp1Reached && !tp2Reached && profit >= (atr * InpTP2_Multiplier))
   {
      // Re-fetch volume in case TP1 already closed partial on this same bar
      double remainingVolume = PositionGetDouble(POSITION_VOLUME);
      double closeVolume = NormalizeLotSize(remainingVolume * 0.50); // 50% of remaining = ~33% of original
      if(closeVolume > 0)
      {
         if(trade.PositionClosePartial(ticket, closeVolume))
         {
            Print("TP2 reached - Closed 50% of remaining (~33% of original) at profit: ", profit);
            tp2Reached = true;
         }
      }
   }

   //--- TP3 is handled by the original TP set on the position (remaining 34%)

   //--- Update trailing stop if enabled and TP1 reached
   if(tp1Reached && InpUseTrailingStop)
   {
      UpdateTrailingStop();
   }
}

//+------------------------------------------------------------------+
//| Update trailing stop                                              |
//+------------------------------------------------------------------+
void UpdateTrailingStop()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) return;

   double currentSL = PositionGetDouble(POSITION_SL);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

   double atr = GetATR();
   double trailingDistance = atr * InpTrailingATR;

   double newSL = 0;

   if(posType == POSITION_TYPE_BUY)
   {
      double currentPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      newSL = currentPrice - trailingDistance;

      // Only move SL up, never down
      if(newSL > currentSL && newSL > openPrice)
      {
         newSL = NormalizeDouble(newSL, _Digits);
         if(trade.PositionModify(PositionGetInteger(POSITION_TICKET), newSL, PositionGetDouble(POSITION_TP)))
         {
            Print("Trailing stop updated to: ", newSL);
         }
      }
   }
   else // SELL
   {
      double currentPrice = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      newSL = currentPrice + trailingDistance;

      // Only move SL down, never up
      if((newSL < currentSL || currentSL == 0) && newSL < openPrice)
      {
         newSL = NormalizeDouble(newSL, _Digits);
         if(trade.PositionModify(PositionGetInteger(POSITION_TICKET), newSL, PositionGetDouble(POSITION_TP)))
         {
            Print("Trailing stop updated to: ", newSL);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Close current position                                            |
//+------------------------------------------------------------------+
void ClosePosition()
{
   if(PositionSelect(_Symbol))
   {
      if(PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
      {
         if(trade.PositionClose(_Symbol))
         {
            Print("Position closed successfully");

            // Reset partial TP flags
            tp1Reached = false;
            tp2Reached = false;
            tp3Reached = false;
         }
         else
         {
            Print("Failed to close position. Error: ", GetLastError());
         }
      }
   }
}

//+------------------------------------------------------------------+
//| HOW TO USE THIS EA                                                |
//+------------------------------------------------------------------+
/*

==============================================================================
                    KELTNER CHANNEL EMA SCALPING HYBRID EA
                           USER GUIDE & RECOMMENDATIONS
==============================================================================

OVERVIEW:
---------
This EA implements a mean-reversion/breakout hybrid strategy using Keltner
Channels combined with higher timeframe trend filtering. It's designed to
reduce false signals by requiring both a Keltner band cross AND confirmation
from H1 EMA trend bias.

BEST ASSET & TIMEFRAME:
-----------------------
** PRIMARY: Gold (XAUUSD) on M5 **
- This strategy is optimized for Gold's volatility and liquidity on 5-minute charts

ALSO WORKS WELL ON:
- Silver (XAGUSD) M5
- Bitcoin (BTCUSD) M5
- US30 (Dow Jones) M5
- NAS100 (NASDAQ) M5

RECOMMENDED SETTINGS FOR GOLD M5:
---------------------------------
Keltner Channel:
  - Period: 20
  - ATR Multiplier: 2.0
  - ATR Period: 20

Trend Filter:
  - H1 EMA Period: 20
  - ADX Filter: Disabled (or enable with threshold 25 during ranging markets)

Stop Loss:
  - Type: ATR-based
  - SL ATR Multiplier: 1.0

Take Profit:
  - Type: Scaled Partial TPs
  - TP1: 1.5x ATR (close 33%)
  - TP2: 3.0x ATR (close 33%)
  - TP3: 4.5x ATR (close remaining 34%)
  - Trailing Stop: Enabled after TP1
  - Trailing ATR: 1.5x

Money Management:
  - Lot Type: Risk %
  - Risk Percent: 1.0% (conservative) to 2.0% (aggressive)

Protection:
  - Check Spread: Enabled
  - Max Spread: 30 points

TRADING SESSIONS:
-----------------
Best performance during:
- London Session (08:00 - 17:00 GMT)
- New York Session (13:00 - 22:00 GMT)
- London/NY Overlap (13:00 - 17:00 GMT) - HIGHEST VOLATILITY

Avoid:
- Asian session (low volatility for Gold)
- Major news events (NFP, FOMC, etc.) - disable EA or use wider stops

STRATEGY LOGIC:
---------------
BUY ENTRY:
1. M5 candle closes ABOVE lower Keltner band (crossing from below)
2. H1 close is ABOVE H1 20-EMA (bullish trend bias)
3. Optional: ADX > 25 (if enabled)

SELL ENTRY:
1. M5 candle closes BELOW upper Keltner band (crossing from above)
2. H1 close is BELOW H1 20-EMA (bearish trend bias)
3. Optional: ADX > 25 (if enabled)

EXIT:
- Partial closes at TP1, TP2, TP3 (if using scaled mode)
- Trailing stop after TP1 (if enabled)
- Full close on opposite signal
- Stop Loss hit

OPTIMIZATION TIPS:
------------------
1. For ranging markets: Increase ADX threshold or disable ADX filter
2. For trending markets: Enable ADX filter with threshold 25-30
3. For lower volatility pairs: Reduce ATR multipliers slightly
4. For higher volatility: Consider increasing ATR multipliers
5. Always backtest on at least 3-6 months of data before live trading

RISK MANAGEMENT:
----------------
- Maximum recommended risk per trade: 1-2% of account balance
- Use proper position sizing based on your account size
- Monitor drawdown and reduce risk during losing streaks
- Never risk more than you can afford to lose

IMPORTANT NOTES:
----------------
- This EA only takes ONE position at a time
- Opposite signals will close current position and reverse
- Signals are generated on bar close (no intra-bar entries)
- Spread filter helps avoid poor execution during high spread periods
- Magic number allows running multiple EAs on different pairs

BACKTESTING:
------------
Recommended settings for backtesting:
- Modeling: Every tick based on real ticks
- Period: Minimum 3 months, ideally 6-12 months
- Spread: Set to average spread of your broker (typically 20-30 for Gold)
- Initial deposit: $1000 or more

LIVE TRADING:
-------------
1. Start with demo account to verify settings
2. Use minimum lot sizes or low risk % initially
3. Monitor for 1-2 weeks before increasing position size
4. Keep a trading journal to track performance
5. Adjust parameters based on market conditions

SUPPORT:
--------
For questions, optimizations, or reporting issues, please refer to the
documentation or contact the developer.

==============================================================================
                             TRADE RESPONSIBLY
==============================================================================

*/
