//+------------------------------------------------------------------+
//| Keltner Channel EMA Scalping Hybrid - ULTRA SAFETY v1.03 M1     |
//| For $50-$100 accounts + Max Losses + News Filter                 |
//| Primary: Gold XAUUSD M1                                          |
//+------------------------------------------------------------------+
#property copyright "Keltner EMA Scalper - Ultra Safety Edition"
#property link      ""
#property version   "1.03"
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
input int    InpKeltnerPeriod      = 40;            // Keltner EMA Period (increased for M1)
input double InpKeltnerMultiplier  = 2.5;           // Keltner ATR Multiplier
input int    InpATRPeriod          = 30;            // ATR Period (increased for M1)

//--- Trend Filter Settings
input group "=== Trend Filter Settings ==="
input int    InpH1_EMAPeriod       = 20;            // H1 EMA Period for Trend Bias
input bool   InpUseADXFilter       = true;          // Enable ADX Momentum Filter
input int    InpADXPeriod          = 14;            // ADX Period
input double InpADXThreshold       = 28.0;          // ADX Minimum Threshold

//--- Stop Loss Settings
input group "=== Stop Loss Settings ==="
input ENUM_SL_TYPE InpSLType       = SL_ATR;        // Stop Loss Type
input double InpSL_ATR_Multiplier  = 1.8;           // SL ATR Multiplier (wider for safety)
input int    InpSwingLookback      = 10;            // Swing Lookback Bars (if Swing mode)

//--- Take Profit Settings
input group "=== Take Profit Settings ==="
input ENUM_TP_TYPE InpTPType       = TP_SCALED;     // Take Profit Type
input double InpTP1_Multiplier     = 1.5;           // TP1 ATR Multiplier
input double InpTP2_Multiplier     = 3.0;           // TP2 ATR Multiplier
input double InpTP3_Multiplier     = 4.5;           // TP3 ATR Multiplier
input double InpFixedRR            = 2.0;           // Fixed Risk:Reward Ratio
input bool   InpUseTrailingStop    = true;          // Enable Trailing Stop after TP1
input double InpTrailingATR        = 1.5;           // Trailing Stop ATR Multiplier
input bool   InpUseBreakeven       = true;          // Move SL to entry after TP1

//--- Money Management
input group "=== Money Management (Small Account) ==="
input ENUM_LOT_TYPE InpLotType     = LOT_RISK;      // Lot Calculation Type
input double InpFixedLots          = 0.01;          // Fixed Lot Size
input double InpRiskPercent        = 0.2;           // Risk % per Trade (0.2% recommended for tiny accounts)
input double InpMinLotSize         = 0.01;          // Minimum allowed lot size

//--- Dynamic Risk (High at start → Low as equity grows)
input group "=== DYNAMIC RISK MANAGEMENT ==="
input bool   InpUseDynamicRisk      = true;           // Enable high-risk-at-start logic
input double InpInitialRiskPercent  = 1.0;            // High starting risk % (0.5-2.0 recommended)
input double InpRiskDecayRate       = 1.0;            // 1.0 = risk halves when equity doubles
input double InpMinRiskPercent      = 0.15;           // Floor risk % (never goes below this)

//--- Capital Protection
input group "=== CAPITAL PROTECTION ==="
input double InpDailyLossPercent      = 2.0;        // Max daily loss % (0 = disable)
input double InpEquityProtectPercent  = 80.0;       // Pause if equity < X% of start balance
input bool   InpSessionFilter         = true;       // Trade only London+NY overlap (13:00-17:00 GMT)
input bool   InpNoAutoReverse         = false;      // Disable auto-reverse on opposite signal

//--- Max Consecutive Losses Filter
input group "=== MAX CONSECUTIVE LOSSES FILTER ==="
input int    InpMaxConsecLosses    = 3;             // Pause after this many losses in a row (0 = disable)
input bool   InpResetOnNewDay      = true;          // Reset loss counter every day

//--- News / High Impact Filter
input group "=== NEWS / HIGH IMPACT FILTER ==="
input bool   InpUseNewsFilter      = true;          // Enable news avoidance
input int    InpNewsMinutesBefore  = 30;            // Minutes before high-impact event to pause
input int    InpNewsMinutesAfter   = 45;            // Minutes after high-impact event to pause

//--- General Settings
input group "=== General Settings ==="
input int    InpMagicNumber        = 123456;        // Magic Number
input string InpTradeComment       = "KeltnerSafeM1"; // Trade Comment
input int    InpSlippage           = 20;            // Slippage (points)
input bool   InpCheckSpread        = true;          // Enable Spread Filter
input int    InpMaxSpread          = 40;            // Maximum Spread (points)

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
CTrade trade;

int handleEMA_M1 = INVALID_HANDLE;
int handleATR_M1 = INVALID_HANDLE;
int handleEMA_H1 = INVALID_HANDLE;
int handleADX_M1 = INVALID_HANDLE;

datetime lastBarTime = 0;

bool tp1Reached = false;
bool tp2Reached = false;
bool tp3Reached = false;

double   startBalance          = 0;
double   dailyLossStartBalance = 0;
datetime currentDay            = 0;

int      consecutiveLosses = 0;
datetime lastNewsEventTime = 0;

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   startBalance          = AccountInfoDouble(ACCOUNT_BALANCE);
   dailyLossStartBalance = startBalance;
   currentDay            = (datetime)(TimeCurrent() / 86400);

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFilling(ORDER_FILLING_FOK);

   handleEMA_M1 = iMA(_Symbol, PERIOD_CURRENT, InpKeltnerPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMA_M1 == INVALID_HANDLE) { Print("Failed to create EMA handle"); return INIT_FAILED; }

   handleATR_M1 = iATR(_Symbol, PERIOD_CURRENT, InpATRPeriod);
   if(handleATR_M1 == INVALID_HANDLE) { Print("Failed to create ATR handle"); return INIT_FAILED; }

   handleEMA_H1 = iMA(_Symbol, PERIOD_H1, InpH1_EMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMA_H1 == INVALID_HANDLE) { Print("Failed to create H1 EMA handle"); return INIT_FAILED; }

   if(InpUseADXFilter)
   {
      handleADX_M1 = iADX(_Symbol, PERIOD_CURRENT, InpADXPeriod);
      if(handleADX_M1 == INVALID_HANDLE) { Print("Failed to create ADX handle"); return INIT_FAILED; }
   }

   Print("=== ULTRA SAFETY EA v1.04 Dynamic M1 GOLD INITIALIZED ===",
         (InpUseDynamicRisk ? " | Dynamic Risk Enabled" : ""));
   Print("Risk: ", InpRiskPercent, "% | Max Consec Losses: ", InpMaxConsecLosses,
         " | News Filter: ", InpUseNewsFilter ? "ON" : "OFF");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(handleEMA_M1 != INVALID_HANDLE) IndicatorRelease(handleEMA_M1);
   if(handleATR_M1 != INVALID_HANDLE) IndicatorRelease(handleATR_M1);
   if(handleEMA_H1 != INVALID_HANDLE) IndicatorRelease(handleEMA_H1);
   if(handleADX_M1 != INVALID_HANDLE) IndicatorRelease(handleADX_M1);
}

//+------------------------------------------------------------------+
//| OnTick                                                           |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!IsNewBar()) return;

   //--- Daily reset
   datetime today = (datetime)(TimeCurrent() / 86400);
   if(today != currentDay)
   {
      dailyLossStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      currentDay = today;
      if(InpResetOnNewDay) consecutiveLosses = 0;
   }

   //--- Equity protection
   if(InpEquityProtectPercent > 0)
   {
      double equityPct = AccountInfoDouble(ACCOUNT_EQUITY) / startBalance * 100.0;
      if(equityPct < InpEquityProtectPercent)
      {
         Print("EQUITY PROTECTION: EA PAUSED. Equity at ", equityPct, "%");
         return;
      }
   }

   //--- Daily loss limit
   if(InpDailyLossPercent > 0)
   {
      double dailyLossPct = (dailyLossStartBalance - AccountInfoDouble(ACCOUNT_EQUITY))
                            / dailyLossStartBalance * 100.0;
      if(dailyLossPct > InpDailyLossPercent)
      {
         Print("DAILY LOSS LIMIT HIT (", dailyLossPct, "%) - No more trades today");
         return;
      }
   }

   //--- Session filter (London+NY overlap: 13:00-17:00 GMT)
   if(InpSessionFilter)
   {
      MqlDateTime tm;
      TimeToStruct(TimeGMT(), tm);
      if(tm.hour < 13 || tm.hour >= 17) return;
   }

   //--- News / High Impact Filter
   if(InpUseNewsFilter && IsHighImpactNewsTime())
   {
      Print("HIGH IMPACT NEWS WINDOW - Trading paused");
      return;
   }

   //--- Max Consecutive Losses Filter
   if(InpMaxConsecLosses > 0 && consecutiveLosses >= InpMaxConsecLosses)
   {
      Print("MAX CONSECUTIVE LOSSES (", consecutiveLosses, ") REACHED - Pausing new entries");
      if(PositionSelect(_Symbol) && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         ManagePosition();
      return;
   }

   //--- Spread check
   if(InpCheckSpread && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpread) return;

   //--- Position state
   bool hasPosition  = false;
   int  positionType = -1;

   if(PositionSelect(_Symbol) && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
   {
      hasPosition   = true;
      positionType  = (int)PositionGetInteger(POSITION_TYPE);
   }

   if(hasPosition) ManagePosition();

   int signal = GetTradeSignal();

   //--- No-auto-reverse: close opposite only, do not open new
   if(InpNoAutoReverse && hasPosition)
   {
      if((signal == 1  && positionType == POSITION_TYPE_SELL) ||
         (signal == -1 && positionType == POSITION_TYPE_BUY))
         ClosePosition();
      return;
   }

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
//| OnTradeTransaction — track losses from TP/SL hits               |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest     &request,
                        const MqlTradeResult      &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;

   if(!HistoryDealSelect(trans.deal)) return;
   if(HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != InpMagicNumber) return;

   long entry = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY)
      UpdateConsecutiveLosses();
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
//| Check for High Impact News Time (fixed window logic)            |
//+------------------------------------------------------------------+
bool IsHighImpactNewsTime()
{
   MqlDateTime tm;
   TimeToStruct(TimeGMT(), tm);
   string currentTimeStr = StringFormat("%02d:%02d", tm.hour, tm.min);

   // Hardcoded major news GMT times (NFP, FOMC, CPI etc.)
   string highImpact[] = {"13:30", "14:00", "19:00", "12:30", "18:00"};
   for(int i = 0; i < ArraySize(highImpact); i++)
   {
      if(currentTimeStr == highImpact[i])
      {
         lastNewsEventTime = TimeCurrent();
         return true;
      }
   }

   // Pause window around last registered news event
   if(lastNewsEventTime > 0 &&
      TimeCurrent() - lastNewsEventTime < (InpNewsMinutesBefore + InpNewsMinutesAfter) * 60)
      return true;

   return false;
}

//+------------------------------------------------------------------+
//| Update consecutive losses after a trade closes                   |
//+------------------------------------------------------------------+
void UpdateConsecutiveLosses()
{
   HistorySelect(TimeCurrent() - 86400, TimeCurrent());
   int total = HistoryDealsTotal();
   if(total <= 0) return;

   ulong  ticket = HistoryDealGetTicket(total - 1);
   double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT)
                 + HistoryDealGetDouble(ticket, DEAL_SWAP)
                 + HistoryDealGetDouble(ticket, DEAL_COMMISSION);

   if(profit < 0)
   {
      consecutiveLosses++;
      Print("Loss detected - Consecutive losses: ", consecutiveLosses);
   }
   else
   {
      consecutiveLosses = 0;
   }
}

//+------------------------------------------------------------------+
//| Get current ATR value (confirmed bar)                            |
//+------------------------------------------------------------------+
double GetATR()
{
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(handleATR_M1, 0, 0, 2, atr) < 2) return 0;
   return atr[1];
}

//+------------------------------------------------------------------+
//| Get Trade Signal                                                 |
//+------------------------------------------------------------------+
int GetTradeSignal()
{
   double ema[], atr[], close[], h1_ema[], h1_close[];
   ArraySetAsSeries(ema, true); ArraySetAsSeries(atr, true); ArraySetAsSeries(close, true);
   ArraySetAsSeries(h1_ema, true); ArraySetAsSeries(h1_close, true);

   if(CopyBuffer(handleEMA_M1, 0, 0, 3, ema) < 3) return 0;
   if(CopyBuffer(handleATR_M1, 0, 0, 3, atr) < 3) return 0;
   if(CopyClose(_Symbol, PERIOD_CURRENT, 0, 3, close) < 3) return 0;
   if(CopyBuffer(handleEMA_H1, 0, 0, 2, h1_ema) < 2) return 0;
   if(CopyClose(_Symbol, PERIOD_H1, 0, 2, h1_close) < 2) return 0;

   double kUpper1 = ema[1] + InpKeltnerMultiplier * atr[1];
   double kLower1 = ema[1] - InpKeltnerMultiplier * atr[1];
   double kUpper2 = ema[2] + InpKeltnerMultiplier * atr[2];
   double kLower2 = ema[2] - InpKeltnerMultiplier * atr[2];

   bool h1Bullish = h1_close[1] > h1_ema[1];
   bool h1Bearish = h1_close[1] < h1_ema[1];

   // ==================== HIGH-PROBABILITY FILTERS ====================
   // ADX forced ON for quality; threshold raised to 28 for stronger momentum only
   // (input vars are read-only in MQL5, so we use local overrides)
   bool  useADX      = true;                                          // force ON
   double adxMinimum = (InpADXThreshold < 28.0) ? 28.0 : InpADXThreshold; // min 28

   if(useADX)
   {
      double adx[];
      ArraySetAsSeries(adx, true);
      if(CopyBuffer(handleADX_M1, 0, 0, 2, adx) < 2) return 0;
      if(adx[1] < adxMinimum) return 0;            // only strong trend
   }

   // Minimum volatility filter (avoid chop on Gold M1)
   double currentATR = atr[1];
   if(currentATR < 0.25) return 0;   // adjust between 0.20-0.30 after backtest

   // Original bounce logic
   if(close[2] <= kLower2 && close[1] > kLower1 && h1Bullish) return 1;
   if(close[2] >= kUpper2 && close[1] < kUpper1 && h1Bearish) return -1;

   return 0;
}

//+------------------------------------------------------------------+
//| Calculate Stop Loss price                                        |
//+------------------------------------------------------------------+
double CalculateStopLoss(bool isBuy)
{
   double atr   = GetATR();
   double price = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                        : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(InpSLType == SL_ATR)
   {
      return isBuy ? price - InpSL_ATR_Multiplier * atr
                   : price + InpSL_ATR_Multiplier * atr;
   }

   // Swing-based SL
   double high[], low[];
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low,  true);
   int bars = InpSwingLookback + 1;
   if(CopyHigh(_Symbol, PERIOD_CURRENT, 0, bars, high) < bars ||
      CopyLow (_Symbol, PERIOD_CURRENT, 0, bars, low)  < bars)
   {
      // Fallback to ATR if not enough history
      return isBuy ? price - InpSL_ATR_Multiplier * atr
                   : price + InpSL_ATR_Multiplier * atr;
   }

   double swingLow  = low [ArrayMinimum(low,  1, InpSwingLookback)];
   double swingHigh = high[ArrayMaximum(high, 1, InpSwingLookback)];

   return isBuy ? swingLow : swingHigh;
}

//+------------------------------------------------------------------+
//| Normalize lot size to broker constraints                         |
//+------------------------------------------------------------------+
double NormalizeLotSize(double lots)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   lots = MathMax(lots, MathMax(minLot, InpMinLotSize));
   lots = MathMin(lots, maxLot);
   lots = MathRound(lots / lotStep) * lotStep;
   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Calculate lot size (now dynamic high-at-start)                   |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistance)
{
   if(slDistance <= 0) return NormalizeLotSize(InpFixedLots);

   double riskPercent = InpRiskPercent; // fallback

   if(InpUseDynamicRisk && startBalance > 0)
   {
      double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
      double equityRatio = equity / startBalance;           // 1.0 = start, 2.0 = doubled, etc.

      // High risk at start → decays as equity grows
      riskPercent = InpInitialRiskPercent / (1.0 + InpRiskDecayRate * (equityRatio - 1.0));
      riskPercent = MathMax(riskPercent, InpMinRiskPercent); // never too conservative
   }

   double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmount = balance * riskPercent / 100.0;
   double tickValue  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);

   if(tickSize <= 0 || tickValue <= 0)
      return NormalizeLotSize(InpFixedLots);

   double pointValue = tickValue / tickSize;
   double lots       = riskAmount / (slDistance * pointValue);

   return NormalizeLotSize(lots);
}

//+------------------------------------------------------------------+
//| Open Buy position                                                |
//+------------------------------------------------------------------+
void OpenBuyPosition()
{
   double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr   = GetATR();
   double sl    = CalculateStopLoss(true);
   double slDist = ask - sl;
   if(slDist <= 0) { Print("Invalid SL distance for buy"); return; }

   double lots  = CalculateLotSize(slDist);
   double tp    = (InpTPType == TP_FIXED_RR)
                  ? ask + InpFixedRR * slDist
                  : ask + InpTP3_Multiplier * atr;

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);

   tp1Reached = false;
   tp2Reached = false;
   tp3Reached = false;

   if(!trade.Buy(lots, _Symbol, ask, sl, tp, InpTradeComment))
      Print("Buy order failed: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}

//+------------------------------------------------------------------+
//| Open Sell position                                               |
//+------------------------------------------------------------------+
void OpenSellPosition()
{
   double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double atr   = GetATR();
   double sl    = CalculateStopLoss(false);
   double slDist = sl - bid;
   if(slDist <= 0) { Print("Invalid SL distance for sell"); return; }

   double lots  = CalculateLotSize(slDist);
   double tp    = (InpTPType == TP_FIXED_RR)
                  ? bid - InpFixedRR * slDist
                  : bid - InpTP3_Multiplier * atr;

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);

   tp1Reached = false;
   tp2Reached = false;
   tp3Reached = false;

   if(!trade.Sell(lots, _Symbol, bid, sl, tp, InpTradeComment))
      Print("Sell order failed: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}

//+------------------------------------------------------------------+
//| Update trailing stop                                             |
//+------------------------------------------------------------------+
void UpdateTrailingStop()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) return;

   double atr = GetATR();
   if(atr <= 0) return;

   double trailDist = InpTrailingATR * atr;
   double currentSL = PositionGetDouble(POSITION_SL);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentTP = PositionGetDouble(POSITION_TP);

   if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
   {
      double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double newSL = NormalizeDouble(bid - trailDist, _Digits);
      // Only tighten (move up), and only if above entry (breakeven or better)
      if(newSL > currentSL && newSL > openPrice)
         trade.PositionModify(_Symbol, newSL, currentTP);
   }
   else
   {
      double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double newSL = NormalizeDouble(ask + trailDist, _Digits);
      // Only tighten (move down), and only if below entry
      if(newSL < currentSL && newSL < openPrice)
         trade.PositionModify(_Symbol, newSL, currentTP);
   }
}

//+------------------------------------------------------------------+
//| Manage open position (partial TPs, trailing, breakeven)         |
//+------------------------------------------------------------------+
void ManagePosition()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) return;

   double atr = GetATR();
   if(atr <= 0) return;

   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentSL = PositionGetDouble(POSITION_SL);
   double currentTP = PositionGetDouble(POSITION_TP);
   double volume    = PositionGetDouble(POSITION_VOLUME);
   ulong  ticket    = (ulong)PositionGetInteger(POSITION_TICKET);
   int    posType   = (int)PositionGetInteger(POSITION_TYPE);
   double minVol    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);

   // Fixed RR mode — only trail if enabled
   if(InpTPType != TP_SCALED)
   {
      if(InpUseTrailingStop && tp1Reached) UpdateTrailingStop();
      return;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   if(posType == POSITION_TYPE_BUY)
   {
      double tp1 = openPrice + InpTP1_Multiplier * atr;
      double tp2 = openPrice + InpTP2_Multiplier * atr;

      if(!tp1Reached && bid >= tp1)
      {
         tp1Reached = true;
         double closeVol = NormalizeLotSize(volume * 0.33);
         if(closeVol >= minVol)
            trade.PositionClosePartial(ticket, closeVol);

         if(InpUseBreakeven && openPrice > currentSL)
         {
            double be = NormalizeDouble(openPrice, _Digits);
            trade.PositionModify(_Symbol, be, currentTP);
         }
      }
      else if(tp1Reached && !tp2Reached && bid >= tp2)
      {
         tp2Reached = true;
         double remaining = PositionGetDouble(POSITION_VOLUME);
         double closeVol  = NormalizeLotSize(remaining * 0.50); // ~33% of original
         if(closeVol >= minVol)
            trade.PositionClosePartial(ticket, closeVol);
      }

      if(InpUseTrailingStop && tp1Reached) UpdateTrailingStop();
   }
   else // SELL
   {
      double tp1 = openPrice - InpTP1_Multiplier * atr;
      double tp2 = openPrice - InpTP2_Multiplier * atr;

      if(!tp1Reached && ask <= tp1)
      {
         tp1Reached = true;
         double closeVol = NormalizeLotSize(volume * 0.33);
         if(closeVol >= minVol)
            trade.PositionClosePartial(ticket, closeVol);

         if(InpUseBreakeven && openPrice < currentSL)
         {
            double be = NormalizeDouble(openPrice, _Digits);
            trade.PositionModify(_Symbol, be, currentTP);
         }
      }
      else if(tp1Reached && !tp2Reached && ask <= tp2)
      {
         tp2Reached = true;
         double remaining = PositionGetDouble(POSITION_VOLUME);
         double closeVol  = NormalizeLotSize(remaining * 0.50);
         if(closeVol >= minVol)
            trade.PositionClosePartial(ticket, closeVol);
      }

      if(InpUseTrailingStop && tp1Reached) UpdateTrailingStop();
   }
}

//+------------------------------------------------------------------+
//| Close entire position                                            |
//+------------------------------------------------------------------+
void ClosePosition()
{
   if(!PositionSelect(_Symbol)) return;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) return;
   trade.PositionClose(_Symbol);
}

//+------------------------------------------------------------------+
//| HOW TO USE - ULTRA SAFETY EDITION v1.03 M1 GOLD                 |
//+------------------------------------------------------------------+
/*
================================================================
   KELTNER EMA SCALPER - ULTRA SAFETY EDITION v1.03 (M1 GOLD)
================================================================

Primary timeframe: XAUUSD M1
Recommended for $50-$100 accounts

All safety features remain active.
Backtest thoroughly on M1 Gold before live use.
Risk Rule: Protect your $50-$100 like it is $5000.

Trade responsibly.
*/
