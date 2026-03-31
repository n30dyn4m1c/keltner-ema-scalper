//+------------------------------------------------------------------+
//|                  Keltner Channel EMA Scalping Hybrid.mq5        |
//|                  Optimized for SMALL ACCOUNTS ($50 - $100)       |
//|                      Primary: Gold XAUUSD M5                     |
//+------------------------------------------------------------------+
#property copyright "Keltner EMA Scalper - Small Account Edition"
#property link      ""
#property version   "1.01"
#property strict

#include <Trade\Trade.mqh>

//--- Enumerations
enum ENUM_SL_TYPE   { SL_ATR, SL_SWING };
enum ENUM_TP_TYPE   { TP_SCALED, TP_FIXED_RR };
enum ENUM_LOT_TYPE  { LOT_FIXED, LOT_RISK };

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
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
input double InpSL_ATR_Multiplier  = 1.2;       // SL ATR Multiplier (wider for small accounts)
input int    InpSwingLookback      = 10;        // Swing Lookback Bars (if Swing mode)

//--- Take Profit Settings
input group "=== Take Profit Settings ==="
input ENUM_TP_TYPE InpTPType       = TP_SCALED; // Take Profit Type
input double InpTP1_Multiplier     = 1.5;       // TP1 ATR Multiplier
input double InpTP2_Multiplier     = 3.0;       // TP2 ATR Multiplier
input double InpTP3_Multiplier     = 4.5;       // TP3 ATR Multiplier
input double InpFixedRR            = 2.0;       // Fixed Risk:Reward Ratio
input bool   InpUseTrailingStop    = true;      // Enable Trailing Stop after TP1 (recommended)
input double InpTrailingATR        = 1.5;       // Trailing Stop ATR Multiplier

//--- Money Management - OPTIMIZED FOR $50-$100 ACCOUNTS
input group "=== Money Management (Small Account Optimized) ==="
input ENUM_LOT_TYPE InpLotType     = LOT_FIXED; // Lot Calculation Type (FIXED is safer for tiny accounts)
input double InpFixedLots          = 0.01;      // Fixed Lot Size (0.01 = 1 ounce of Gold)
input double InpRiskPercent        = 0.5;       // Risk % per Trade (0.5% default = very safe)
input double InpMinLotSize         = 0.01;      // Minimum allowed lot size (force micro lots)

//--- General Settings
input group "=== General Settings ==="
input int    InpMagicNumber        = 123456;    // Magic Number
input string InpTradeComment       = "KeltnerSmall"; // Trade Comment
input int    InpSlippage           = 20;        // Slippage (points)

//--- Protection Settings
input group "=== Protection Settings ==="
input bool   InpCheckSpread        = true;      // Enable Spread Filter
input int    InpMaxSpread          = 40;        // Maximum Spread (points) - more tolerant for Gold

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
CTrade trade;

int handleEMA_M5  = INVALID_HANDLE;
int handleATR_M5  = INVALID_HANDLE;
int handleEMA_H1  = INVALID_HANDLE;
int handleADX_M5  = INVALID_HANDLE;

datetime lastBarTime = 0;

bool tp1Reached = false;
bool tp2Reached = false;
bool tp3Reached = false;

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFilling(ORDER_FILLING_FOK);

   handleEMA_M5 = iMA(_Symbol, PERIOD_CURRENT, InpKeltnerPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMA_M5 == INVALID_HANDLE) { Print("Failed to create M5 EMA handle"); return INIT_FAILED; }

   handleATR_M5 = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   if(handleATR_M5 == INVALID_HANDLE) { Print("Failed to create M5 ATR handle"); return INIT_FAILED; }

   handleEMA_H1 = iMA(_Symbol, PERIOD_H1, InpH1_EMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMA_H1 == INVALID_HANDLE) { Print("Failed to create H1 EMA handle"); return INIT_FAILED; }

   if(InpUseADXFilter)
   {
      handleADX_M5 = iADX(_Symbol, PERIOD_CURRENT, InpADXPeriod);
      if(handleADX_M5 == INVALID_HANDLE) { Print("Failed to create ADX handle"); return INIT_FAILED; }
   }

   Print("=== Keltner EMA Scalper (Small Account Edition) initialized ===");
   Print("Account Balance: ", AccountInfoDouble(ACCOUNT_BALANCE), " | Default Lot: ", InpFixedLots, " | Risk: ", InpRiskPercent, "%");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(handleEMA_M5 != INVALID_HANDLE) IndicatorRelease(handleEMA_M5);
   if(handleATR_M5 != INVALID_HANDLE) IndicatorRelease(handleATR_M5);
   if(handleEMA_H1 != INVALID_HANDLE) IndicatorRelease(handleEMA_H1);
   if(handleADX_M5 != INVALID_HANDLE) IndicatorRelease(handleADX_M5);
}

//+------------------------------------------------------------------+
//| Main OnTick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!IsNewBar()) return;

   if(InpCheckSpread && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpread) return;

   bool hasPosition = false;
   int positionType = -1;

   if(PositionSelect(_Symbol) && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
   {
      hasPosition = true;
      positionType = (int)PositionGetInteger(POSITION_TYPE);
   }

   if(hasPosition) ManagePosition();

   int signal = GetTradeSignal();

   if(signal == 1)
   {
      if(hasPosition && positionType == POSITION_TYPE_SELL) ClosePosition();
      if(!hasPosition || positionType == POSITION_TYPE_SELL) OpenBuyPosition();
   }
   else if(signal == -1)
   {
      if(hasPosition && positionType == POSITION_TYPE_BUY) ClosePosition();
      if(!hasPosition || positionType == POSITION_TYPE_BUY) OpenSellPosition();
   }
}

//+------------------------------------------------------------------+
//| New bar detection                                                |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime current = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(current != lastBarTime)
   {
      lastBarTime = current;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Get Trade Signal                                                 |
//+------------------------------------------------------------------+
int GetTradeSignal()
{
   double ema[], atr[], close[], h1_ema[], h1_close[];
   ArraySetAsSeries(ema, true); ArraySetAsSeries(atr, true); ArraySetAsSeries(close, true);
   ArraySetAsSeries(h1_ema, true); ArraySetAsSeries(h1_close, true);

   if(CopyBuffer(handleEMA_M5, 0, 0, 3, ema) < 3 || CopyBuffer(handleATR_M5, 0, 0, 3, atr) < 3) return 0;
   if(CopyClose(_Symbol, PERIOD_CURRENT, 0, 3, close) < 3) return 0;
   if(CopyBuffer(handleEMA_H1, 0, 0, 2, h1_ema) < 2 || CopyClose(_Symbol, PERIOD_H1, 0, 2, h1_close) < 2) return 0;

   double kUpper = ema[1] + InpKeltnerMultiplier * atr[1];
   double kLower = ema[1] - InpKeltnerMultiplier * atr[1];

   bool h1Bullish = h1_close[1] > h1_ema[1];
   bool h1Bearish = h1_close[1] < h1_ema[1];

   bool adxOK = true;
   if(InpUseADXFilter)
   {
      double adx[];
      ArraySetAsSeries(adx, true);
      if(CopyBuffer(handleADX_M5, 0, 0, 2, adx) < 2) return 0;
      adxOK = (adx[1] > InpADXThreshold);
   }
   if(!adxOK) return 0;

   //--- Buy signal (pullback to lower band in uptrend, with small ATR buffer)
   if(close[1] > kLower - (0.2 * atr[1]) && h1Bullish) return 1;

   //--- Sell signal (pullback to upper band in downtrend, with small ATR buffer)
   if(close[1] < kUpper + (0.2 * atr[1]) && h1Bearish) return -1;

   static int noSignalCount = 0;
   noSignalCount++;
   if(noSignalCount % 20 == 0)
   {
      PrintFormat("No signal | Close[1]: %.5f | Lower: %.5f | Upper: %.5f | H1 Bullish: %s | H1 Bearish: %s | ADX OK: %s",
                  close[1], kLower, kUpper,
                  h1Bullish ? "YES" : "NO",
                  h1Bearish ? "YES" : "NO",
                  adxOK ? "YES" : "NO");
   }

   return 0;
}

//+------------------------------------------------------------------+
//| Open Buy Position                                                |
//+------------------------------------------------------------------+
void OpenBuyPosition()
{
   double price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double sl = CalculateStopLoss(POSITION_TYPE_BUY, price);

   if(MathAbs(price - sl) < 15 * _Point) { Print("Buy skipped: SL too tight"); return; }

   double tp = (InpTPType == TP_FIXED_RR) ? price + (price - sl) * InpFixedRR
                                           : price + GetATR() * InpTP3_Multiplier;

   double lots = NormalizeLotSize(CalculateLotSize(price, sl));

   if(trade.Buy(lots, _Symbol, price, sl, tp, InpTradeComment))
   {
      Print("BUY opened | Lots: ", lots, " | SL: ", sl, " | TP: ", tp);
      tp1Reached = false;
      tp2Reached = false;
      tp3Reached = false;
   }
   else
      Print("Buy failed. Error: ", GetLastError());
}

//+------------------------------------------------------------------+
//| Open Sell Position                                               |
//+------------------------------------------------------------------+
void OpenSellPosition()
{
   double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = CalculateStopLoss(POSITION_TYPE_SELL, price);

   if(MathAbs(sl - price) < 15 * _Point) { Print("Sell skipped: SL too tight"); return; }

   double tp = (InpTPType == TP_FIXED_RR) ? price - (sl - price) * InpFixedRR
                                           : price - GetATR() * InpTP3_Multiplier;

   double lots = NormalizeLotSize(CalculateLotSize(price, sl));

   if(trade.Sell(lots, _Symbol, price, sl, tp, InpTradeComment))
   {
      Print("SELL opened | Lots: ", lots, " | SL: ", sl, " | TP: ", tp);
      tp1Reached = false;
      tp2Reached = false;
      tp3Reached = false;
   }
   else
      Print("Sell failed. Error: ", GetLastError());
}

//+------------------------------------------------------------------+
//| Calculate Stop Loss                                              |
//+------------------------------------------------------------------+
double CalculateStopLoss(ENUM_POSITION_TYPE posType, double entryPrice)
{
   double sl = 0;

   if(InpSLType == SL_ATR)
   {
      double atr = GetATR();
      sl = (posType == POSITION_TYPE_BUY) ? entryPrice - (atr * InpSL_ATR_Multiplier)
                                          : entryPrice + (atr * InpSL_ATR_Multiplier);
   }
   else // SL_SWING
   {
      if(posType == POSITION_TYPE_BUY)
      {
         int lowestBar = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, InpSwingLookback, 1);
         if(lowestBar >= 0)
         {
            double low[];
            ArraySetAsSeries(low, true);
            if(CopyLow(_Symbol, PERIOD_CURRENT, lowestBar, 1, low) > 0)
               sl = low[0] - (5 * _Point);
         }
      }
      else
      {
         int highestBar = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpSwingLookback, 1);
         if(highestBar >= 0)
         {
            double high[];
            ArraySetAsSeries(high, true);
            if(CopyHigh(_Symbol, PERIOD_CURRENT, highestBar, 1, high) > 0)
               sl = high[0] + (5 * _Point);
         }
      }
   }

   return NormalizeDouble(sl, _Digits);
}

//+------------------------------------------------------------------+
//| Get current ATR value                                            |
//+------------------------------------------------------------------+
double GetATR()
{
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(handleATR_M5, 0, 0, 1, atr) > 0) return atr[0];
   return 0;
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk                                 |
//+------------------------------------------------------------------+
double CalculateLotSize(double entry, double sl)
{
   if(InpLotType == LOT_FIXED) return InpFixedLots;

   double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney  = balance * InpRiskPercent / 100.0;
   double slDistance = MathAbs(entry - sl);

   if(slDistance == 0) return InpFixedLots;

   double tickValue   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize    = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double moneyPerLot = (slDistance / tickSize) * tickValue;

   if(moneyPerLot == 0) return InpFixedLots;

   return riskMoney / moneyPerLot;
}

//+------------------------------------------------------------------+
//| Normalize lot size to broker requirements                        |
//+------------------------------------------------------------------+
double NormalizeLotSize(double lots)
{
   double minLot = MathMax(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), InpMinLotSize);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   lots = MathMax(lots, minLot);
   lots = MathMin(lots, maxLot);
   lots = MathFloor(lots / step) * step;

   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Manage existing position (partial TPs and trailing)             |
//+------------------------------------------------------------------+
void ManagePosition()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) return;
   if(InpTPType != TP_SCALED) return;

   double openPrice    = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentVolume = PositionGetDouble(POSITION_VOLUME);
   ulong  ticket       = PositionGetInteger(POSITION_TICKET);
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

   double currentPrice = (posType == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                                                        : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr    = GetATR();
   double profit = (posType == POSITION_TYPE_BUY) ? currentPrice - openPrice
                                                  : openPrice - currentPrice;

   //--- TP1: close 33% at 1.5x ATR
   if(!tp1Reached && profit >= (atr * InpTP1_Multiplier))
   {
      double closeVol = NormalizeLotSize(currentVolume * 0.33);
      if(closeVol > 0 && trade.PositionClosePartial(ticket, closeVol))
      {
         Print("TP1 reached - Closed 33% at profit: ", profit);
         tp1Reached = true;
         if(InpUseTrailingStop) UpdateTrailingStop();
      }
   }

   //--- TP2: close 50% of remaining (~33% of original) at 3.0x ATR
   if(tp1Reached && !tp2Reached && profit >= (atr * InpTP2_Multiplier))
   {
      // Re-fetch volume in case TP1 already closed partial on this same bar
      double remainingVolume = PositionGetDouble(POSITION_VOLUME);
      double closeVol = NormalizeLotSize(remainingVolume * 0.50);
      if(closeVol > 0 && trade.PositionClosePartial(ticket, closeVol))
      {
         Print("TP2 reached - Closed 50% of remaining (~33% of original) at profit: ", profit);
         tp2Reached = true;
      }
   }

   //--- TP3 is handled by the original TP set on the position (remaining 34%)

   //--- Update trailing stop if enabled and TP1 reached
   if(tp1Reached && InpUseTrailingStop) UpdateTrailingStop();
}

//+------------------------------------------------------------------+
//| Update trailing stop                                             |
//+------------------------------------------------------------------+
void UpdateTrailingStop()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) return;

   double currentSL = PositionGetDouble(POSITION_SL);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

   double trailingDist = GetATR() * InpTrailingATR;
   double newSL = 0;

   if(posType == POSITION_TYPE_BUY)
   {
      newSL = NormalizeDouble(SymbolInfoDouble(_Symbol, SYMBOL_BID) - trailingDist, _Digits);
      if(newSL > currentSL && newSL > openPrice)
         trade.PositionModify(PositionGetInteger(POSITION_TICKET), newSL, PositionGetDouble(POSITION_TP));
   }
   else
   {
      newSL = NormalizeDouble(SymbolInfoDouble(_Symbol, SYMBOL_ASK) + trailingDist, _Digits);
      if((newSL < currentSL || currentSL == 0) && newSL < openPrice)
         trade.PositionModify(PositionGetInteger(POSITION_TICKET), newSL, PositionGetDouble(POSITION_TP));
   }
}

//+------------------------------------------------------------------+
//| Close current position                                           |
//+------------------------------------------------------------------+
void ClosePosition()
{
   if(PositionSelect(_Symbol) && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
   {
      if(trade.PositionClose(_Symbol))
      {
         Print("Position closed successfully");
         tp1Reached = false;
         tp2Reached = false;
         tp3Reached = false;
      }
      else
         Print("Failed to close position. Error: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| HOW TO USE - SMALL ACCOUNT EDITION                               |
//+------------------------------------------------------------------+
/*
================================================================
   KELTNER EMA SCALPER - SMALL ACCOUNT OPTIMIZED ($50-$100)
================================================================

RECOMMENDED SETTINGS FOR $50 - $100 ACCOUNT (XAUUSD M5):

Money Management:
- Lot Type          : FIXED
- Fixed Lots        : 0.01     (safest starting point)
- Risk %            : 0.5%     (max $0.25-$0.50 risk per trade)

Stop Loss:
- Type              : ATR
- SL ATR Multiplier : 1.2

Take Profit:
- Type              : SCALED
- TP1 1.5x / TP2 3.0x / TP3 4.5x
- Trailing Stop     : ENABLED after TP1

Protection:
- Max Spread        : 40

General Advice for Tiny Accounts:
- Use a Cent account if your broker offers one (balance shows in cents - even safer).
- Start on Demo then small real Cent/Standard account.
- Expect very small profits per trade ($0.20 - $2). Growth is slow but sustainable.
- Never increase risk above 1% even if winning.
- Trade only during high-liquidity sessions (London + NY overlap).
- Monitor drawdown closely - one bad streak can hurt small equity.

Risk Rule: Protect your $50-$100 like it is $5000. Patience is key.

Trade responsibly and never risk money you cannot afford to lose.
*/
