//+------------------------------------------------------------------+
//|                                    Gold_MTF_Trend_Partial_EA.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "2.30"
#include <Trade/Trade.mqh>
CTrade trade;

enum ENUM_LOT_MODE
  {
   LOT_MODE_RISK_PCT = 0, // Dynamic (% of Equity)
   LOT_MODE_FIXED    = 1  // Fixed Lot Size
  };

enum CurrentPosition
  {
   C_None,
   C_Buy,
   C_Sell
  };

input group "=== CORE TIMEFRAMES (GOLD OPTIMIZED) ==="
input ENUM_TIMEFRAMES InpTrendTF         = PERIOD_H1;           // Trend Bias TF (200 EMA)
input ENUM_TIMEFRAMES InpEntryTF         = PERIOD_M15;          // Execution & Bar-Close TF

input group "=== STRATEGY INDICATOR (Trend) ==="
input int             emaTrendLength     = 200;                 // Trend EMA Length

input group "=== STRATEGY FILTER (EMA Cross) ==="
input bool            checkEMACross      = false;               // Check EMA Cross
input int             emaCrossFast       = 9;                   // Fast EMA
input int             emaCrossSlow       = 21;                  // Slow EMA
input ENUM_TIMEFRAMES EMACrossPeriod     = PERIOD_M15;          // EMA Cross TF

input group "=== STRATEGY FILTER (RSI) ==="
input bool            checkRSI           = false;               // Check RSI
input ENUM_TIMEFRAMES RSIPeriod          = PERIOD_M15;          // RSI TF
input int             RSI_Length         = 14;                  // RSI Period
input int             RSI_MA_Period      = 9;                   // RSI MA Period
input double          rsiOverBought      = 70.0;                // RSI OverBought
input double          rsiOverSold        = 30.0;                // RSI OverSold
input double          RSI_MA_Gap         = 10.0;                // RSI-MA Max Gap

input group "=== STRATEGY FILTER (ZLSMA w/ Chandelier) ==="
input bool            checkZLSMA         = true;                // Check ZLSMA + Chandelier
input ENUM_TIMEFRAMES zlsmaPeriod        = PERIOD_M15;          // ZLSMA / CE TF
input int             zlsma_Length       = 32;                  // ZLSMA Period
input int             atrPeriod          = 14;                  // CE ATR Period
input int             ceLookBack         = 22;                  // CE Lookback Bars
input double          atrMultiplier      = 2.5;                 // CE ATR Multiplier (Gold: 2.5)

input group "=== POSITION SIZING & EXECUTION ==="
input ENUM_LOT_MODE   InpLotMode         = LOT_MODE_RISK_PCT;   // Lot Sizing Mode
input double          InpRiskPercent     = 1.0;                 // Risk % per Trade (Normal)
input double          InpNewsRiskPct     = 0.5;                 // Risk % per Trade (News Day)
input double          initLotSize        = 0.02;                // Fixed Lot Size (Normal, >=0.02 for partial)
input double          newsLotSize        = 0.01;                // Fixed Lot Size (News Day)
input int             InpMaxSpreadPts    = 50;                  // Max Allowed Spread (Points, Gold: 50)
input ulong           magicNumber        = 2026;                // Magic Number

input group "=== ATR STOP, PARTIAL CLOSE & RUNNER LOCK ==="
input int             InpSL_ATR_Period   = 14;                  // Stop-Loss ATR Period (Entry TF)
input double          InpSL_ATR_Mult     = 2.0;                 // Hard Stop-Loss ATR Multiplier (Gold: 2.0)
input bool            InpUsePartial      = true;                // Enable Partial Close & Runner Lock
input double          InpPartialTriggerR = 1.5;                 // Partial Close Trigger (R-Multiple)
input double          InpPartialClosePct = 50.0;                // Partial Close Volume (%)
input double          InpRunnerLockPct   = 10.0;                // Runner SL Lock % of Partial Profit (0=BE, 50=Half)
input int             InpBE_Buffer_Pts   = 25;                  // Extra SL Lock Buffer (Points, Gold: 25)
input double          InpBE_Trigger_R    = 0.0;                 // Optional Pre-Partial BE Trigger R (0=Disabled)
input double          InpTrail_TriggerR  = 1.5;                 // Start ATR Trailing at R
input double          InpTrail_ATR_Mult  = 1.8;                 // Trailing Stop ATR Multiplier (Gold: 1.8)
input int             InpTrailStepPts    = 50;                  // Min SL Move to Modify (Points, Gold: 50)

input group "=== TRADING HOURS ==="
input bool            InpIS247           = false;               // Trade 24/7
input bool            InpCloseOppOutHrs  = true;                // Close Opposite Signal Outside Hours
input int             InpStartHourShift1 = 1;                   // Shift 1 - Start Hour
input int             InpEndHourShift1   = 5;                   // Shift 1 - End Hour
input int             InpStartHourShift2 = 8;                   // Shift 2 - Start Hour
input int             InpEndHourShift2   = 11;                  // Shift 2 - End Hour
input int             InpStartHourShift3 = 16;                  // Shift 3 - Start Hour
input int             InpEndHourShift3   = 21;                  // Shift 3 - End Hour
input int             InpTargetGMTOffset = 2;                   // Target Timezone GMT Offset
input int             InpBrokerGMTOffset = 3;                   // Broker Server GMT Offset
input int             hourBeforeClosing  = 22;                  // Friday Force-Close Hour (Server)
input bool            isForceCloseFriday = true;                // Force Close on Friday

input group "=== NEWS DAY SCHEDULE ==="
input int             InpStartHourShift1News = 1;               // News Shift 1 - Start
input int             InpEndHourShift1News   = 5;               // News Shift 1 - End
input int             InpStartHourShift2News = 8;               // News Shift 2 - Start
input int             InpEndHourShift2News   = 11;              // News Shift 2 - End
input int             InpStartHourShift3News = 1;               // News Shift 3 - Start
input int             InpEndHourShift3News   = 1;               // News Shift 3 - End

input group "=== NEWS DATES ==="
input int             InpNewsTradeYear   = 2026;                // Year A
input int             InpNewsTradeMonth  = 12;                  // Month A
input string          InpNewsTradeDays   = "5,10,15,25";        // Days Month A
input int             InpNewsTradeYearB  = 2027;                // Year B
input int             InpNewsTradeMonthB = 1;                   // Month B
input string          InpNewsTradeDaysB  = "1";                 // Days Month B

//--- Indicator Handles
int emaTrendHandle      = INVALID_HANDLE;
int emaCrossFastHandle  = INVALID_HANDLE;
int emaCrossSlowHandle  = INVALID_HANDLE;
int rsiHandle           = INVALID_HANDLE;
int ceAtrHandle         = INVALID_HANDLE;
int slAtrHandle         = INVALID_HANDLE;

//--- Global State
bool     g_isNewsDay          = false;
datetime g_lastDateTradeCheck = 0;
datetime lastBarTime          = 0;
double   g_initialRiskPrice   = 0.0;
ulong    g_partialDoneTicket  = 0;

int emaState      = 0;
int emaCrossState = 0;
int rsiState      = 0;
int zlsmaState    = 0;

double lowestRSI        = 100.0;
double highestRSI       = 0.0;
bool   wait_median_buy  = false;
bool   wait_median_sell = false;
double rsiMedian        = 50.0;

CurrentPosition activePosition = C_None;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpRunnerLockPct < 0.0 || InpRunnerLockPct >= 100.0)
     {
      LogMessage("Invalid InpRunnerLockPct: must be between 0.0 and 99.9.");
      return(INIT_PARAMETERS_INCORRECT);
     }

   emaTrendHandle     = iMA(_Symbol, InpTrendTF, emaTrendLength, 0, MODE_EMA, PRICE_CLOSE);
   emaCrossFastHandle = iMA(_Symbol, EMACrossPeriod, emaCrossFast, 0, MODE_EMA, PRICE_CLOSE);
   emaCrossSlowHandle = iMA(_Symbol, EMACrossPeriod, emaCrossSlow, 0, MODE_EMA, PRICE_CLOSE);
   rsiHandle          = iRSI(_Symbol, RSIPeriod, RSI_Length, PRICE_CLOSE);
   ceAtrHandle        = iATR(_Symbol, zlsmaPeriod, atrPeriod);
   slAtrHandle        = iATR(_Symbol, InpEntryTF, InpSL_ATR_Period);

   if(emaTrendHandle == INVALID_HANDLE || emaCrossFastHandle == INVALID_HANDLE ||
      emaCrossSlowHandle == INVALID_HANDLE || rsiHandle == INVALID_HANDLE ||
      ceAtrHandle == INVALID_HANDLE || slAtrHandle == INVALID_HANDLE)
     {
      LogMessage("Failed to create one or more indicator handles.");
      return(INIT_FAILED);
     }

   trade.SetExpertMagicNumber(magicNumber);
   trade.SetDeviationInPoints(30);

   Print("Local Time : ", TimeToString(TimeLocal(), TIME_DATE | TIME_SECONDS));
   Print("GMT Time   : ", TimeToString(TimeGMT(), TIME_DATE | TIME_SECONDS));
   Print("Server Time: ", TimeToString(TimeTradeServer(), TIME_DATE | TIME_SECONDS));

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(emaTrendHandle != INVALID_HANDLE)     IndicatorRelease(emaTrendHandle);
   if(emaCrossFastHandle != INVALID_HANDLE) IndicatorRelease(emaCrossFastHandle);
   if(emaCrossSlowHandle != INVALID_HANDLE) IndicatorRelease(emaCrossSlowHandle);
   if(rsiHandle != INVALID_HANDLE)          IndicatorRelease(rsiHandle);
   if(ceAtrHandle != INVALID_HANDLE)        IndicatorRelease(ceAtrHandle);
   if(slAtrHandle != INVALID_HANDLE)        IndicatorRelease(slAtrHandle);
  }

//+------------------------------------------------------------------+
//| Helper: Logging                                                  |
//+------------------------------------------------------------------+
void LogMessage(string message)
  {
   Print("BOT [", _Symbol, "]: ", message);
  }

//+------------------------------------------------------------------+
//| Helper: Position Ownership & Queries                             |
//+------------------------------------------------------------------+
bool IsMyPosition(ulong ticket)
  {
   if(!PositionSelectByTicket(ticket))
      return false;
   return (PositionGetInteger(POSITION_MAGIC) == (long)magicNumber &&
           PositionGetString(POSITION_SYMBOL) == _Symbol);
  }

int CountPositionsByMagic()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && IsMyPosition(ticket))
         count++;
     }
   return count;
  }

bool HasOpenPositionByMagic()
  {
   return (CountPositionsByMagic() > 0);
  }

long GetActivePositionType()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && IsMyPosition(ticket))
         return PositionGetInteger(POSITION_TYPE);
     }
   return -1;
  }

void CloseAllPositions()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && IsMyPosition(ticket))
         trade.PositionClose(ticket);
     }
   g_initialRiskPrice  = 0.0;
   g_partialDoneTicket = 0;
  }

//+------------------------------------------------------------------+
//| Helper: New Bar on Entry Timeframe                               |
//+------------------------------------------------------------------+
bool IsNewBar()
  {
   datetime currentBar = iTime(_Symbol, InpEntryTF, 0);
   if(currentBar != lastBarTime)
     {
      lastBarTime = currentBar;
      return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Helper: Spread Filter                                            |
//+------------------------------------------------------------------+
bool IsSpreadAcceptable()
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double spreadPts = (ask - bid) / _Point;
   if(spreadPts > InpMaxSpreadPts)
     {
      LogMessage(StringFormat("Spread too high: %.1f pts (Max: %d)", spreadPts, InpMaxSpreadPts));
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Helper: Get Latest Closed ATR (Entry TF)                         |
//+------------------------------------------------------------------+
double GetEntryATR()
  {
   double buf[2];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(slAtrHandle, 0, 1, 2, buf) < 2)
      return 0.0;
   return buf[0];
  }

//+------------------------------------------------------------------+
//| Helper: Calculate Dynamic or Fixed Lot Size                      |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistancePrice)
  {
   double rawLot = g_isNewsDay ? newsLotSize : initLotSize;

   if(InpLotMode == LOT_MODE_RISK_PCT && slDistancePrice > 0.0)
     {
      double equity    = AccountInfoDouble(ACCOUNT_EQUITY);
      double riskPct   = g_isNewsDay ? InpNewsRiskPct : InpRiskPercent;
      double riskMoney = equity * (riskPct / 100.0);

      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);

      if(tickValue > 0.0 && tickSize > 0.0)
        {
         double lossPerLot = (slDistancePrice / tickSize) * tickValue;
         if(lossPerLot > 0.0)
            rawLot = riskMoney / lossPerLot;
        }
     }

   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   rawLot = MathFloor(rawLot / lotStep) * lotStep;
   rawLot = MathMax(minLot, MathMin(maxLot, rawLot));
   return NormalizeDouble(rawLot, 2);
  }

//+------------------------------------------------------------------+
//| Indicator Updates (Strictly Closed Bar [1])                      |
//+------------------------------------------------------------------+
void UpdateEMAState()
  {
   emaState = 0;

   double trendBuf[2];
   ArraySetAsSeries(trendBuf, true);
   if(CopyBuffer(emaTrendHandle, 0, 1, 2, trendBuf) < 2)
      return;

   double close1 = iClose(_Symbol, InpEntryTF, 1);
   if(close1 <= 0.0)
      return;

   if(close1 > trendBuf[0])
      emaState = 1;
   else if(close1 < trendBuf[0])
      emaState = -1;
  }

void UpdateEMACrossState()
  {
   emaCrossState = 0;
   if(!checkEMACross)
      return;

   double fastEMA[3], slowEMA[3];
   ArraySetAsSeries(fastEMA, true);
   ArraySetAsSeries(slowEMA, true);

   if(CopyBuffer(emaCrossFastHandle, 0, 0, 3, fastEMA) < 3) return;
   if(CopyBuffer(emaCrossSlowHandle, 0, 0, 3, slowEMA) < 3) return;

   if(fastEMA[1] > slowEMA[1])
      emaCrossState = 1;
   else if(fastEMA[1] < slowEMA[1])
      emaCrossState = -1;
  }

double GetRSI(int shift = 1)
  {
   double rsiBuffer[1];
   ArraySetAsSeries(rsiBuffer, true);
   if(CopyBuffer(rsiHandle, 0, shift, 1, rsiBuffer) <= 0)
      return EMPTY_VALUE;
   return rsiBuffer[0];
  }

double GetRSIMA(int maPeriod = 9, int shift = 1)
  {
   double rsiBuffer[];
   ArraySetAsSeries(rsiBuffer, true);
   if(CopyBuffer(rsiHandle, 0, shift, maPeriod, rsiBuffer) < maPeriod)
      return EMPTY_VALUE;

   double total = 0.0;
   for(int i = 0; i < maPeriod; i++)
      total += rsiBuffer[i];
   return total / maPeriod;
  }

void UpdateRSIState()
  {
   rsiState = 0;
   if(!checkRSI)
      return;

   double rsi     = GetRSI(1);
   double rsiMA   = GetRSIMA(RSI_MA_Period, 1);
   double rsiPrev = GetRSI(2);

   if(rsi == EMPTY_VALUE || rsiMA == EMPTY_VALUE || rsiPrev == EMPTY_VALUE)
      return;

   double gap = MathAbs(rsi - rsiMA);

   if(highestRSI < rsi) highestRSI = rsi;
   if(lowestRSI > rsi)  lowestRSI  = rsi;

   if(highestRSI > rsiOverBought)
     {
      wait_median_buy  = true;
      wait_median_sell = false;
      lowestRSI        = highestRSI;
     }

   if(lowestRSI < rsiOverSold)
     {
      wait_median_buy  = false;
      wait_median_sell = true;
      highestRSI       = lowestRSI;
     }

   if(rsi > rsiMA && rsi < rsiOverBought && rsi > rsiPrev && gap < RSI_MA_Gap)
     {
      if(wait_median_buy && rsi <= rsiMedian)
        {
         wait_median_buy = false;
         highestRSI      = rsi;
         rsiState        = 1;
        }
      else if(!wait_median_buy)
         rsiState = 1;
     }
   else if(rsi < rsiMA && rsi > rsiOverSold && rsi < rsiPrev && gap < RSI_MA_Gap)
     {
      if(wait_median_sell && rsi >= rsiMedian)
        {
         wait_median_sell = false;
         lowestRSI        = rsi;
         rsiState         = -1;
        }
      else if(!wait_median_sell)
         rsiState = -1;
     }
  }

//+------------------------------------------------------------------+
//| Chandelier Exit & ZLSMA                                          |
//+------------------------------------------------------------------+
bool GetChandelierExit(double &longExit, double &shortExit, int &direction, int &previousDirection)
  {
   int calculationBars = 300;
   int requiredBars    = calculationBars + ceLookBack + 5;

   MqlRates rates[];
   double atrValues[];
   ArraySetAsSeries(rates, true);
   ArraySetAsSeries(atrValues, true);

   if(CopyRates(_Symbol, zlsmaPeriod, 0, requiredBars, rates) < requiredBars) return false;
   if(CopyBuffer(ceAtrHandle, 0, 0, requiredBars, atrValues) < requiredBars)  return false;

   double previousLongStop = 0.0, previousShortStop = 0.0;
   int currentDirection = 1;
   bool initialized = false;

   for(int i = requiredBars - ceLookBack - 1; i >= 1; i--)
     {
      double highestHigh = -DBL_MAX;
      double lowestLow   = DBL_MAX;

      for(int j = i; j < i + ceLookBack; j++)
        {
         highestHigh = MathMax(highestHigh, rates[j].high);
         lowestLow   = MathMin(lowestLow, rates[j].low);
        }

      double rawLongStop  = highestHigh - atrValues[i] * atrMultiplier;
      double rawShortStop = lowestLow   + atrValues[i] * atrMultiplier;
      double currentLongStop, currentShortStop;

      if(!initialized)
        {
         currentLongStop  = rawLongStop;
         currentShortStop = rawShortStop;
         currentDirection = 1;
         initialized      = true;
        }
      else
        {
         currentLongStop  = (rates[i + 1].close > previousLongStop)  ? MathMax(rawLongStop, previousLongStop)   : rawLongStop;
         currentShortStop = (rates[i + 1].close < previousShortStop) ? MathMin(rawShortStop, previousShortStop) : rawShortStop;

         if(rates[i].close > previousShortStop)      currentDirection = 1;
         else if(rates[i].close < previousLongStop)  currentDirection = -1;
        }

      previousLongStop  = currentLongStop;
      previousShortStop = currentShortStop;

      if(i == 2) previousDirection = currentDirection;
      if(i == 1)
        {
         longExit  = currentLongStop;
         shortExit = currentShortStop;
         direction = currentDirection;
        }
     }
   return initialized;
  }

double CalculateLSMA(const MqlRates &rates[], int shift, int period)
  {
   double sumX = 0, sumY = 0, sumXY = 0, sumXX = 0;
   for(int x = 0; x < period; x++)
     {
      double y = rates[shift + period - 1 - x].close;
      sumX  += x;
      sumY  += y;
      sumXY += x * y;
      sumXX += x * x;
     }
   double denom = period * sumXX - sumX * sumX;
   if(denom == 0) return 0;
   double slope     = (period * sumXY - sumX * sumY) / denom;
   double intercept = (sumY - slope * sumX) / period;
   return intercept + slope * (period - 1);
  }

double CalculateZLSMA(const MqlRates &rates[], int shift, int period)
  {
   double firstLSMA = CalculateLSMA(rates, shift, period);
   double sumX = 0, sumY = 0, sumXY = 0, sumXX = 0;

   for(int x = 0; x < period; x++)
     {
      double value = CalculateLSMA(rates, shift + x, period);
      int regX     = period - 1 - x;
      sumX  += regX;
      sumY  += value;
      sumXY += regX * value;
      sumXX += regX * regX;
     }
   double denom = period * sumXX - sumX * sumX;
   if(denom == 0) return 0;
   double slope      = (period * sumXY - sumX * sumY) / denom;
   double intercept  = (sumY - slope * sumX) / period;
   double secondLSMA = intercept + slope * (period - 1);
   return (2.0 * firstLSMA) - secondLSMA;
  }

bool GetZLSMADirection(int &direction, double &zlsmaValue, double &closePrice)
  {
   int requiredBars = (zlsma_Length * 2) + 5;
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, zlsmaPeriod, 0, requiredBars, rates) < requiredBars)
      return false;

   double currentZLSMA  = CalculateZLSMA(rates, 1, zlsma_Length);
   double previousZLSMA = CalculateZLSMA(rates, 2, zlsma_Length);

   closePrice = rates[1].close;
   zlsmaValue = currentZLSMA;

   if(currentZLSMA > previousZLSMA)      direction = 1;
   else if(currentZLSMA < previousZLSMA) direction = -1;
   else                                  direction = 0;

   return true;
  }

void UpdateZLSMAState()
  {
   zlsmaState = 0;
   if(!checkZLSMA)
      return;

   double longExit, shortExit, zlsmaValue = 0, closePrice = 0;
   int ceDir = 0, prevCeDir = 0, zlsmaDir = 0;

   if(!GetChandelierExit(longExit, shortExit, ceDir, prevCeDir)) return;
   if(!GetZLSMADirection(zlsmaDir, zlsmaValue, closePrice))      return;

   if(zlsmaDir == 1 && ceDir == 1 && closePrice > zlsmaValue)
      zlsmaState = 1;
   else if(zlsmaDir == -1 && ceDir == -1 && closePrice < zlsmaValue)
      zlsmaState = -1;
  }

//+------------------------------------------------------------------+
//| Schedule & News Day Logic (Supports Month A & Month B)           |
//+------------------------------------------------------------------+
bool IsFridayLastNHours()
  {
   MqlDateTime tm;
   TimeToStruct(TimeTradeServer(), tm);
   return (tm.day_of_week == 5 && tm.hour >= hourBeforeClosing);
  }

bool IsInTradeWindow(int iTradeStart, int iTradeEnd)
  {
   if(iTradeStart == iTradeEnd)
      return false;

   MqlDateTime dt;
   TimeToStruct(TimeTradeServer(), dt);
   int hour = dt.hour + (InpTargetGMTOffset - InpBrokerGMTOffset);
   hour = ((hour % 24) + 24) % 24;

   if(iTradeStart < iTradeEnd)
      return (hour >= iTradeStart && hour < iTradeEnd);
   else
      return (hour >= iTradeStart || hour < iTradeEnd);
  }

bool IsInTradeSchedule()
  {
   if(InpIS247)
      return true;

   if(g_isNewsDay)
     {
      return (IsInTradeWindow(InpStartHourShift1News, InpEndHourShift1News) ||
              IsInTradeWindow(InpStartHourShift2News, InpEndHourShift2News) ||
              IsInTradeWindow(InpStartHourShift3News, InpEndHourShift3News));
     }
   else
     {
      return (IsInTradeWindow(InpStartHourShift1, InpEndHourShift1) ||
              IsInTradeWindow(InpStartHourShift2, InpEndHourShift2) ||
              IsInTradeWindow(InpStartHourShift3, InpEndHourShift3));
     }
  }

bool MatchesNewsList(const MqlDateTime &dt, int year, int month, string daysCsv)
  {
   if(dt.year != year || dt.mon != month)
      return false;

   string dayList[];
   int count = StringSplit(daysCsv, ',', dayList);
   for(int i = 0; i < count; i++)
     {
      StringTrimLeft(dayList[i]);
      StringTrimRight(dayList[i]);
      if(dt.day == (int)StringToInteger(dayList[i]))
         return true;
     }
   return false;
  }

void CheckNewsDay()
  {
   datetime currentTime   = TimeCurrent();
   datetime currentPeriod = currentTime - (currentTime % 900);
   if(currentPeriod == g_lastDateTradeCheck)
      return;

   g_lastDateTradeCheck = currentPeriod;

   MqlDateTime dt;
   TimeToStruct(currentTime, dt);

   g_isNewsDay = MatchesNewsList(dt, InpNewsTradeYear, InpNewsTradeMonth, InpNewsTradeDays) ||
                 MatchesNewsList(dt, InpNewsTradeYearB, InpNewsTradeMonthB, InpNewsTradeDaysB);
  }

//+------------------------------------------------------------------+
//| Helper: Execute Partial Close Safely                             |
//+------------------------------------------------------------------+
void TryPartialClose(ulong ticket, double currentVolume)
  {
   if(!InpUsePartial || g_partialDoneTicket == ticket)
      return;

   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   double closeVol = MathCeil((currentVolume * (InpPartialClosePct / 100.0)) / lotStep) * lotStep;
   closeVol = NormalizeDouble(closeVol, 2);
   double remVol = NormalizeDouble(currentVolume - closeVol, 2);

   if(closeVol < minLot || remVol < minLot)
     {
      g_partialDoneTicket = ticket;
      LogMessage(StringFormat("Partial close skipped on ticket %I64u (vol %.2f too small to split).", ticket, currentVolume));
      return;
     }

   if(trade.PositionClosePartial(ticket, closeVol))
     {
      g_partialDoneTicket = ticket;
      LogMessage(StringFormat("Partial close executed on ticket %I64u: closed %.2f lots, runner %.2f lots.", ticket, closeVol, remVol));
     }
   else
     {
      LogMessage("Partial close failed. Retcode: " + IntegerToString(trade.ResultRetcode()));
     }
  }

//+------------------------------------------------------------------+
//| Partial Close, Runner Profit-Lock & Throttled ATR Trailing       |
//+------------------------------------------------------------------+
void ManagePositions()
  {
   if(CountPositionsByMagic() == 0)
      return;

   double atr = GetEntryATR();
   if(atr <= 0.0)
      return;

   double bid        = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stopsLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double minStep    = InpTrailStepPts * _Point;

   for(int j = PositionsTotal() - 1; j >= 0; j--)
     {
      ulong ticket = PositionGetTicket(j);
      if(ticket == 0 || !IsMyPosition(ticket))
         continue;

      long   type      = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      double tp        = PositionGetDouble(POSITION_TP);
      double volume    = PositionGetDouble(POSITION_VOLUME);

      double riskDist = (g_initialRiskPrice > 0.0) ? g_initialRiskPrice : (atr * InpSL_ATR_Mult);
      if(riskDist <= 0.0)
         continue;

      double profitDist = (type == POSITION_TYPE_BUY) ? (bid - openPrice) : (openPrice - ask);
      double currentR   = profitDist / riskDist;

      //--- 1. Partial Close & Runner % Profit Lock at Target R
      bool partialJustTriggered = false;
      if(InpUsePartial && g_partialDoneTicket != ticket && currentR >= InpPartialTriggerR)
        {
         TryPartialClose(ticket, volume);
         partialJustTriggered = true;

         if(!IsMyPosition(ticket))
            continue;
         currentSL = PositionGetDouble(POSITION_SL);
         tp        = PositionGetDouble(POSITION_TP);
        }

      double newSL    = currentSL;
      double lockDist = (riskDist * InpPartialTriggerR) * (InpRunnerLockPct / 100.0);

      if(type == POSITION_TYPE_BUY)
        {
         // Optional Pre-Partial Breakeven
         if(InpBE_Trigger_R > 0.0 && currentR >= InpBE_Trigger_R)
           {
            double beSL = openPrice + InpBE_Buffer_Pts * _Point;
            if(beSL > newSL)
               newSL = beSL;
           }

         // Runner Profit-Lock on Partial Trigger
         if(partialJustTriggered)
           {
            double lockSL = openPrice + lockDist + InpBE_Buffer_Pts * _Point;
            if(bid - lockSL < stopsLevel)
               lockSL = bid - stopsLevel - (5 * _Point);
            if(lockSL > newSL)
               newSL = lockSL;
           }

         // ATR Trailing Stop
         if(currentR >= InpTrail_TriggerR)
           {
            double trailSL = bid - (atr * InpTrail_ATR_Mult);
            if(trailSL > newSL)
               newSL = trailSL;
           }

         newSL = NormalizeDouble(newSL, _Digits);

         bool passesStep = partialJustTriggered || ((newSL - currentSL) >= minStep);
         if(newSL > currentSL && passesStep && (bid - newSL) >= stopsLevel)
            trade.PositionModify(ticket, newSL, tp);
        }
      else if(type == POSITION_TYPE_SELL)
        {
         // Optional Pre-Partial Breakeven
         if(InpBE_Trigger_R > 0.0 && currentR >= InpBE_Trigger_R)
           {
            double beSL = openPrice - InpBE_Buffer_Pts * _Point;
            if(currentSL == 0.0 || beSL < newSL)
               newSL = beSL;
           }

         // Runner Profit-Lock on Partial Trigger
         if(partialJustTriggered)
           {
            double lockSL = openPrice - lockDist - InpBE_Buffer_Pts * _Point;
            if(lockSL - ask < stopsLevel)
               lockSL = ask + stopsLevel + (5 * _Point);
            if(currentSL == 0.0 || lockSL < newSL)
               newSL = lockSL;
           }

         // ATR Trailing Stop
         if(currentR >= InpTrail_TriggerR)
           {
            double trailSL = ask + (atr * InpTrail_ATR_Mult);
            if(currentSL == 0.0 || trailSL < newSL)
               newSL = trailSL;
           }

         newSL = NormalizeDouble(newSL, _Digits);

         bool passesStep = partialJustTriggered || (currentSL == 0.0) || ((currentSL - newSL) >= minStep);
         if((currentSL == 0.0 || newSL < currentSL) && passesStep && (newSL - ask) >= stopsLevel)
            trade.PositionModify(ticket, newSL, tp);
        }
     }
  }

//+------------------------------------------------------------------+
//| Signal Evaluation & Order Execution                              |
//+------------------------------------------------------------------+
void CheckForSignal()
  {
   bool hasPosition = HasOpenPositionByMagic();

   bool isBuy  = (emaState == 1);
   bool isSell = (emaState == -1);

   if(checkEMACross)
     {
      if(emaCrossState != 1)  isBuy  = false;
      if(emaCrossState != -1) isSell = false;
     }
   if(checkRSI)
     {
      if(rsiState != 1)  isBuy  = false;
      if(rsiState != -1) isSell = false;
     }
   if(checkZLSMA)
     {
      if(zlsmaState != 1)  isBuy  = false;
      if(zlsmaState != -1) isSell = false;
     }

   if(hasPosition)
     {
      long activeType = GetActivePositionType();
      activePosition  = (activeType == POSITION_TYPE_BUY) ? C_Buy : C_Sell;
     }
   else
     {
      activePosition = C_None;
     }

   bool inSchedule = IsInTradeSchedule();

   //--- BUY SIGNAL
   if(isBuy && activePosition != C_Buy)
     {
      if(hasPosition && (inSchedule || InpCloseOppOutHrs))
         CloseAllPositions();

      if(!inSchedule || !IsSpreadAcceptable())
         return;

      double atr = GetEntryATR();
      if(atr <= 0.0) return;

      double ask        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double stopsLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
      double slDist     = MathMax(atr * InpSL_ATR_Mult, stopsLevel + 10 * _Point);
      double slPrice    = NormalizeDouble(ask - slDist, _Digits);
      double vol        = CalculateLotSize(slDist);

      if(trade.Buy(vol, _Symbol, ask, slPrice, 0.0))
        {
         activePosition      = C_Buy;
         g_initialRiskPrice  = slDist;
         g_partialDoneTicket = 0;
        }
      else
         LogMessage("Buy order failed. Retcode: " + IntegerToString(trade.ResultRetcode()));
     }
   //--- SELL SIGNAL
   else if(isSell && activePosition != C_Sell)
     {
      if(hasPosition && (inSchedule || InpCloseOppOutHrs))
         CloseAllPositions();

      if(!inSchedule || !IsSpreadAcceptable())
         return;

      double atr = GetEntryATR();
      if(atr <= 0.0) return;

      double bid        = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double stopsLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
      double slDist     = MathMax(atr * InpSL_ATR_Mult, stopsLevel + 10 * _Point);
      double slPrice    = NormalizeDouble(bid + slDist, _Digits);
      double vol        = CalculateLotSize(slDist);

      if(trade.Sell(vol, _Symbol, bid, slPrice, 0.0))
        {
         activePosition      = C_Sell;
         g_initialRiskPrice  = slDist;
         g_partialDoneTicket = 0;
        }
      else
         LogMessage("Sell order failed. Retcode: " + IntegerToString(trade.ResultRetcode()));
     }
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   CheckNewsDay();
   ManagePositions();

   if(IsNewBar())
     {
      if(isForceCloseFriday && IsFridayLastNHours())
        {
         CloseAllPositions();
         return;
        }

      UpdateEMAState();
      UpdateEMACrossState();
      UpdateRSIState();
      UpdateZLSMAState();
      CheckForSignal();
     }
  }
//+------------------------------------------------------------------+