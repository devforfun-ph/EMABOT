#property copyright "ZLSMA + Chandelier Exit EA"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>

CTrade trade;

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+

input group "=== General Settings ==="
input ENUM_TIMEFRAMES InpTimeframe = PERIOD_CURRENT;
input double InpLotSize = 0.10;
input ulong InpMagicNumber = 24234;
input int InpDeviation = 20;

input group "=== ZLSMA Settings ==="
input int InpZLSMAPeriod = 32;

input group "=== Chandelier Exit Settings ==="
input int InpATRPeriod = 1;
input int InpCELookback = 22;
input double InpATRMultiplier = 2.0;

input group "=== EMA Trend Filter ==="
input int InpEMAPeriod = 200;
int emaHandle = INVALID_HANDLE;

input group "=== Trading Settings ==="
input bool InpUseTrailingStop = true;
input bool AllowTradeLimit = false;    //Limit trade per day
input int MaxTradesPerDay = 5;         // Maximum trades per day
input int InitialCount = 5;            // Initial Count
//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+

int atrHandle = INVALID_HANDLE;
datetime lastBarTime = 0;
int      DailyTradeCount = 0;
datetime LastTradeDay = 0;
//+------------------------------------------------------------------+
//| INITIALIZATION                                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   if(InpZLSMAPeriod < 2 ||
      InpATRPeriod < 1 ||
      InpCELookback < 1 ||
      InpATRMultiplier <= 0 ||
      InpLotSize <= 0)
   {
      Print("Invalid input parameters.");
      return INIT_PARAMETERS_INCORRECT;
   }

   atrHandle = iATR(_Symbol, InpTimeframe, InpATRPeriod);

   if(atrHandle == INVALID_HANDLE)
   {
      Print("Failed to initialize ATR.");
      return INIT_FAILED;
   }

   emaHandle = iMA(
      _Symbol,
      InpTimeframe,
      InpEMAPeriod,
      0,
      MODE_EMA,
      PRICE_CLOSE
   );
   
   if(emaHandle == INVALID_HANDLE)
   {
      Print("Failed to initialize EMA 200.");
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpDeviation);
   trade.SetTypeFillingBySymbol(_Symbol);

   Print("ZLSMA + Chandelier Exit EA initialized.");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| DEINITIALIZATION                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(atrHandle != INVALID_HANDLE)
      IndicatorRelease(atrHandle);

   if(emaHandle != INVALID_HANDLE)
      IndicatorRelease(emaHandle);
}

bool GetEMA200(double &emaValue)
{
   double emaBuffer[];

   ArraySetAsSeries(emaBuffer, true);

   if(CopyBuffer(emaHandle, 0, 1, 1, emaBuffer) != 1)
      return false;

   emaValue = emaBuffer[0];

   return true;
}

//+------------------------------------------------------------------+
//| NEW BAR DETECTION                                                |
//+------------------------------------------------------------------+

bool IsNewBar()
{
   datetime currentBar = iTime(_Symbol, InpTimeframe, 0);

   if(currentBar == 0)
      return false;

   if(currentBar != lastBarTime)
   {
      lastBarTime = currentBar;
      return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//| LINEAR REGRESSION VALUE (LSMA)                                   |
//+------------------------------------------------------------------+

double CalculateLSMA(const MqlRates &rates[],
                     int shift,
                     int period)
{
   double sumX = 0;
   double sumY = 0;
   double sumXY = 0;
   double sumXX = 0;

   for(int x = 0; x < period; x++)
   {
      double y = rates[shift + period - 1 - x].close;

      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumXX += x * x;
   }

   double denominator =
      period * sumXX - sumX * sumX;

   if(denominator == 0)
      return 0;

   double slope =
      (period * sumXY - sumX * sumY) / denominator;

   double intercept =
      (sumY - slope * sumX) / period;

   return intercept + slope * (period - 1);
}

//+------------------------------------------------------------------+
//| ZLSMA CALCULATION                                                |
//+------------------------------------------------------------------+

double CalculateZLSMA(const MqlRates &rates[],
                      int shift,
                      int period)
{
   double firstLSMA =
      CalculateLSMA(rates, shift, period);

   double sumX = 0;
   double sumY = 0;
   double sumXY = 0;
   double sumXX = 0;

   for(int x = 0; x < period; x++)
   {
      double value =
         CalculateLSMA(rates, shift + x, period);

      int regressionX = period - 1 - x;

      sumX += regressionX;
      sumY += value;
      sumXY += regressionX * value;
      sumXX += regressionX * regressionX;
   }

   double denominator =
      period * sumXX - sumX * sumX;

   if(denominator == 0)
      return 0;

   double slope =
      (period * sumXY - sumX * sumY) / denominator;

   double intercept =
      (sumY - slope * sumX) / period;

   double secondLSMA =
      intercept + slope * (period - 1);

   return (2.0 * firstLSMA) - secondLSMA;
}

//+------------------------------------------------------------------+
//| GET CHANDELIER EXIT                                               |
//+------------------------------------------------------------------+

bool GetChandelierExit(
   double &longExit,
   double &shortExit,
   int &direction,
   int &previousDirection)
{
   int calculationBars = 300;

   int requiredBars =
      calculationBars + InpCELookback + 5;

   MqlRates rates[];
   double atrValues[];

   ArraySetAsSeries(rates, true);
   ArraySetAsSeries(atrValues, true);

   if(CopyRates(_Symbol, InpTimeframe,
                0, requiredBars, rates) < requiredBars)
      return false;

   if(CopyBuffer(atrHandle, 0,
                 0, requiredBars, atrValues) < requiredBars)
      return false;

   double previousLongStop = 0;
   double previousShortStop = 0;

   int currentDirection = 1;
   bool initialized = false;

   for(int i = requiredBars - InpCELookback - 1;
       i >= 1;
       i--)
   {
      double highestHigh = -DBL_MAX;
      double lowestLow = DBL_MAX;

      for(int j = i; j < i + InpCELookback; j++)
      {
         highestHigh =
            MathMax(highestHigh, rates[j].high);

         lowestLow =
            MathMin(lowestLow, rates[j].low);
      }

      double rawLongStop =
         highestHigh - atrValues[i] * InpATRMultiplier;

      double rawShortStop =
         lowestLow + atrValues[i] * InpATRMultiplier;

      double currentLongStop;
      double currentShortStop;

      if(!initialized)
      {
         currentLongStop = rawLongStop;
         currentShortStop = rawShortStop;
         currentDirection = 1;
         initialized = true;
      }
      else
      {
         currentLongStop =
            (rates[i + 1].close > previousLongStop)
            ? MathMax(rawLongStop, previousLongStop)
            : rawLongStop;

         currentShortStop =
            (rates[i + 1].close < previousShortStop)
            ? MathMin(rawShortStop, previousShortStop)
            : rawShortStop;

         if(rates[i].close > previousShortStop)
            currentDirection = 1;
         else if(rates[i].close < previousLongStop)
            currentDirection = -1;
      }

      previousLongStop = currentLongStop;
      previousShortStop = currentShortStop;

      if(i == 2)
         previousDirection = currentDirection;

      if(i == 1)
      {
         longExit = currentLongStop;
         shortExit = currentShortStop;
         direction = currentDirection;
      }
   }

   return initialized;
}

//+------------------------------------------------------------------+
//| GET ZLSMA DIRECTION                                              |
//+------------------------------------------------------------------+


bool GetZLSMADirection(int &direction,
                       double &zlsmaValue,
                       double &closePrice)
{
   int requiredBars = (InpZLSMAPeriod * 2) + 5;

   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   if(CopyRates(_Symbol, InpTimeframe,
                0, requiredBars, rates) < requiredBars)
      return false;

   double currentZLSMA =
      CalculateZLSMA(rates, 1, InpZLSMAPeriod);

   double previousZLSMA =
      CalculateZLSMA(rates, 2, InpZLSMAPeriod);

   closePrice = rates[1].close;
   zlsmaValue = currentZLSMA;

   if(currentZLSMA > previousZLSMA)
      direction = 1;
   else if(currentZLSMA < previousZLSMA)
      direction = -1;
   else
      direction = 0;

   return true;
}


//+------------------------------------------------------------------+
//| COUNT POSITIONS                                                  |
//+------------------------------------------------------------------+

int CountMyPositions()
{
   int count = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);

      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC)
         != InpMagicNumber)
         continue;

      count++;
   }

   return count;
}

//+------------------------------------------------------------------+
//| NORMALIZE PRICE                                                  |
//+------------------------------------------------------------------+

double NormalizeTradePrice(double price)
{
   int digits =
      (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   return NormalizeDouble(price, digits);
}

//+------------------------------------------------------------------+
//| VALIDATE STOP LOSS                                               |
//+------------------------------------------------------------------+

bool IsValidStopLoss(ENUM_POSITION_TYPE type,
                     double stopLoss)
{
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   long stopLevel =
      SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);

   long freezeLevel =
      SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);

   double minDistance =
      MathMax(stopLevel, freezeLevel) * point;

   MqlTick tick;

   if(!SymbolInfoTick(_Symbol, tick))
      return false;

   if(type == POSITION_TYPE_BUY)
      return stopLoss < tick.bid - minDistance;

   if(type == POSITION_TYPE_SELL)
      return stopLoss > tick.ask + minDistance;

   return false;
}

//+------------------------------------------------------------------+
//| MANAGE POSITIONS                                                 |
//+------------------------------------------------------------------+

void ManagePositions(
   int ceDirection,
   double longExit,
   double shortExit)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);

      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC)
         != InpMagicNumber)
         continue;

      ENUM_POSITION_TYPE type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      if(type == POSITION_TYPE_BUY)
      {
         if(ceDirection == -1)
         {
            if(!trade.PositionClose(ticket))
               Print("BUY close failed: ",
                     trade.ResultRetcodeDescription());
            else
               Print("BUY closed - CE bearish.");

            continue;
         }

         if(InpUseTrailingStop)
         {
            double currentSL =
               PositionGetDouble(POSITION_SL);

            double currentTP =
               PositionGetDouble(POSITION_TP);

            double newSL =
               NormalizeTradePrice(longExit);

            if((currentSL == 0 || newSL > currentSL) &&
               IsValidStopLoss(POSITION_TYPE_BUY, newSL))
            {
               if(!trade.PositionModify(ticket, newSL, currentTP))
                  Print("BUY SL modification failed: ",
                        trade.ResultRetcodeDescription());
            }
         }
      }
      else if(type == POSITION_TYPE_SELL)
      {
         if(ceDirection == 1)
         {
            if(!trade.PositionClose(ticket))
               Print("SELL close failed: ",
                     trade.ResultRetcodeDescription());
            else
               Print("SELL closed - CE bullish.");

            continue;
         }

         if(InpUseTrailingStop)
         {
            double currentSL =
               PositionGetDouble(POSITION_SL);

            double currentTP =
               PositionGetDouble(POSITION_TP);

            double newSL =
               NormalizeTradePrice(shortExit);

            if((currentSL == 0 || newSL < currentSL) &&
               IsValidStopLoss(POSITION_TYPE_SELL, newSL))
            {
               if(!trade.PositionModify(ticket, newSL, currentTP))
                  Print("SELL SL modification failed: ",
                        trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| OPEN BUY                                                         |
//+------------------------------------------------------------------+

void OpenBuy(double longExit)
{
   double sl = NormalizeTradePrice(longExit);

   if(!IsValidStopLoss(POSITION_TYPE_BUY, sl))
      sl = 0;

   if(trade.Buy(InpLotSize, _Symbol, 0, sl, 0,
                "ZLSMA + CE BUY"))
      {
         Print("BUY opened. SL: ", sl);
         DailyTradeCount++;
       }

}

//+------------------------------------------------------------------+
//| OPEN SELL                                                        |
//+------------------------------------------------------------------+

void OpenSell(double shortExit)
{
   double sl = NormalizeTradePrice(shortExit);

   if(!IsValidStopLoss(POSITION_TYPE_SELL, sl))
      sl = 0;

   if(trade.Sell(InpLotSize, _Symbol, 0, sl, 0,
                 "ZLSMA + CE SELL"))
      {
         Print("SELL opened. SL: ", sl);
         DailyTradeCount++;
      }
}

//+------------------------------------------------------------------+
//| MAIN TICK                                                        |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!IsNewBar())
      return;
   
   if (AllowTradeLimit)  
      if(!CanOpenTrade())
         return;
      
   double longExit;
   double shortExit;

   int ceDirection = 0;
   int previousCEDirection = 0;
   int zlsmaDirection = 0;

   double zlsmaValue = 0;
   double closePrice = 0;
   double emaValue = 0;

   // Get Chandelier Exit
   if(!GetChandelierExit(
      longExit,
      shortExit,
      ceDirection,
      previousCEDirection))
   {
      Print("Unable to calculate Chandelier Exit.");
      return;
   }

   // Get ZLSMA
   if(!GetZLSMADirection(
      zlsmaDirection,
      zlsmaValue,
      closePrice))
   {
      Print("Unable to calculate ZLSMA.");
      return;
   }

   // Get EMA 200
   if(!GetEMA200(emaValue))
   {
      Print("Unable to calculate EMA 200.");
      return;
   }

   PrintFormat(
      "ZLSMA: %d | CE: %d | Close: %.*f | ZLSMA Value: %.*f | EMA 200: %.*f",
      zlsmaDirection,
      ceDirection,
      _Digits, closePrice,
      _Digits, zlsmaValue,
      _Digits, emaValue
   );

   // Manage existing positions
   if(CountMyPositions() > 0)
   {
      ManagePositions(
         ceDirection,
         longExit,
         shortExit
      );

      return;
   }

   // BUY ENTRY
   if(zlsmaDirection == 1 &&
      ceDirection == 1 &&
      closePrice > zlsmaValue && closePrice > emaValue)
   {
      OpenBuy(longExit);
      return;
   }

   // SELL ENTRY
   if(zlsmaDirection == -1 &&
      ceDirection == -1 &&
      closePrice < zlsmaValue && closePrice < emaValue)
   {
      OpenSell(shortExit);
      return;
   }
}

void ResetDailyTradeCount()
{
   datetime currentDay = iTime(_Symbol, PERIOD_D1, 0);

   if(LastTradeDay != currentDay)
   {
      LastTradeDay = currentDay;
      DailyTradeCount = 0;

      Print("New trading day. Daily trade counter reset.");
   }
}

bool CanOpenTrade()
{
   ResetDailyTradeCount();

   if(DailyTradeCount >= MaxTradesPerDay)
   {
      Print("Daily trade limit reached: ",
            DailyTradeCount, "/", MaxTradesPerDay);

      return false;
   }

   return true;
}
