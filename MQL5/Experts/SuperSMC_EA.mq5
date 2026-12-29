// Based on concepts from Pine Script by LudoGH68 (MPL 2.0) and LazyBear.
// Licensed under Mozilla Public License 2.0: https://mozilla.org/MPL/2.0/
#property copyright "SuperSMC"
#property version "1.00"
#property description "SuperSMC Expert Advisor for MetaTrader 5"

#include <Trade/Trade.mqh>

input group "EA"
input bool EnableTrading = true;
input ulong MagicNumber = 545068;
input bool UseFixedLot = false;
input double FixedLot = 0.01;
input double RiskPercent = 1.0;
input int StopLossPoints = 500;
input int TakeProfitPoints = 1000;
input int MaxSpreadPoints = 200;
input bool CloseOppositeOnSignal = true;

input group "Signals"
input ENUM_TIMEFRAMES SignalTimeframe = PERIOD_CURRENT;
input bool UseConfluenceFilter = true;
input bool UseFVGFilter = false;

input group "Supertrend"
input int ATRPeriod = 10;
input double ATRMultiplier = 3.0;

input group "Squeeze Momentum"
input int BBLength = 20;
input double BBMult = 2.0;
input int KCLength = 20;
input double KCMult = 1.5;

input group "Structures"
input bool BreakWithBody = true;

CTrade trade;
bool TradingAllowed = true;

double TR[];
double ATR[];
double STUp[];
double STDn[];
int STTrend[];
double MomSource[];
double Momentum[];
int SqueezeOn[];
int SqueezeOff[];
int Dir[];
double StructHigh[];
double StructLow[];
int StructHighStart[];
int StructLowStart[];
int EventType[];

double SMA(const double &values[], const int index, const int length, const int oldest)
{
   if(length <= 0 || index < 0 || index + length - 1 > oldest)
      return 0.0;
   double sum = 0.0;
   for(int k = 0; k < length; k++)
      sum += values[index + k];
   return sum / length;
}

double StdDev(const double &values[], const int index, const int length, const int oldest, const double mean)
{
   if(length <= 0 || index < 0 || index + length - 1 > oldest)
      return 0.0;
   double sum = 0.0;
   for(int k = 0; k < length; k++)
   {
      double diff = values[index + k] - mean;
      sum += diff * diff;
   }
   return MathSqrt(sum / length);
}

double Highest(const double &values[], const int index, const int length, const int oldest)
{
   if(length <= 0 || index < 0 || index + length - 1 > oldest)
      return 0.0;
   double result = values[index];
   for(int k = 1; k < length; k++)
      result = MathMax(result, values[index + k]);
   return result;
}

double Lowest(const double &values[], const int index, const int length, const int oldest)
{
   if(length <= 0 || index < 0 || index + length - 1 > oldest)
      return 0.0;
   double result = values[index];
   for(int k = 1; k < length; k++)
      result = MathMin(result, values[index + k]);
   return result;
}

double LinearReg(const double &values[], const int index, const int length, const int oldest)
{
   if(length <= 0 || index < 0 || index + length - 1 > oldest)
      return 0.0;
   if(length == 1)
      return values[index];
   double sumX = 0.0;
   double sumY = 0.0;
   double sumXY = 0.0;
   double sumXX = 0.0;
   for(int k = 0; k < length; k++)
   {
      double x = length - 1 - k;
      double y = values[index + k];
      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumXX += x * x;
   }
   double denominator = length * sumXX - sumX * sumX;
   if(denominator == 0.0)
      return values[index];
   double slope = (length * sumXY - sumX * sumY) / denominator;
   double intercept = (sumY - slope * sumX) / length;
   return intercept + slope * (length - 1);
}

int GetPositionType(const ulong magic)
{
   int result = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic)
         continue;
      long type = PositionGetInteger(POSITION_TYPE);
      if(type == POSITION_TYPE_BUY)
         result = 1;
      else if(type == POSITION_TYPE_SELL)
         result = -1;
   }
   return result;
}

bool ClosePositions(const ulong magic)
{
   bool allClosed = true;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic)
         continue;
      if(!trade.PositionClose(ticket))
      {
         allClosed = false;
         Print("SuperSMC EA close failed: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
      }
   }
   return allClosed;
}

double NormalizeLot(const double lot)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0)
      step = 0.01;
   double result = MathMax(minLot, MathMin(maxLot, lot));
   result = MathFloor(result / step) * step;
   if(result < minLot)
      result = minLot;
   if(result > maxLot)
      result = maxLot;
   return NormalizeDouble(result, 8);
}

double CalculateLot(const double entry, const double stopLoss)
{
   if(UseFixedLot)
   {
      if(FixedLot <= 0.0)
         return 0.0;
      return NormalizeLot(FixedLot);
   }
   if(RiskPercent <= 0.0)
      return 0.0;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickValue <= 0.0)
      return 0.0;
   double lossPerLot = MathAbs(entry - stopLoss) / tickSize * tickValue;
   if(lossPerLot <= 0.0)
      return 0.0;
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * RiskPercent / 100.0;
   double lot = riskMoney / lossPerLot;
   if(lot < minLot)
      return 0.0;
   return NormalizeLot(lot);
}

bool SpreadAllowed()
{
   if(MaxSpreadPoints <= 0)
      return true;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return false;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0)
      return false;
   double spread = (tick.ask - tick.bid) / point;
   return spread <= MaxSpreadPoints;
}

void OpenBuy()
{
   if(StopLossPoints <= 0 || TakeProfitPoints <= 0 || !SpreadAllowed())
      return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0)
      return;
   double stopLoss = tick.ask - StopLossPoints * point;
   double takeProfit = tick.ask + TakeProfitPoints * point;
   double lot = CalculateLot(tick.ask, stopLoss);
   if(lot <= 0.0)
   {
      Print("SuperSMC EA buy skipped: invalid lot size");
      return;
   }
   if(!trade.Buy(lot, _Symbol, tick.ask, stopLoss, takeProfit, "SuperSMC BUY"))
      Print("SuperSMC EA buy failed: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}

void OpenSell()
{
   if(StopLossPoints <= 0 || TakeProfitPoints <= 0 || !SpreadAllowed())
      return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(point <= 0.0)
      return;
   double stopLoss = tick.bid + StopLossPoints * point;
   double takeProfit = tick.bid - TakeProfitPoints * point;
   double lot = CalculateLot(tick.bid, stopLoss);
   if(lot <= 0.0)
   {
      Print("SuperSMC EA sell skipped: invalid lot size");
      return;
   }
   if(!trade.Sell(lot, _Symbol, tick.bid, stopLoss, takeProfit, "SuperSMC SELL"))
      Print("SuperSMC EA sell failed: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}

bool CalculateSignals(int &buySignal, int &sellSignal)
{
   buySignal = 0;
   sellSignal = 0;
   int rates_total = Bars(_Symbol, SignalTimeframe);
   if(rates_total < 100)
      return false;

   double high[];
   double low[];
   double close[];
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   ArrayResize(high, rates_total);
   ArrayResize(low, rates_total);
   ArrayResize(close, rates_total);
   for(int i = 0; i < rates_total; i++)
   {
      high[i] = iHigh(_Symbol, SignalTimeframe, i);
      low[i] = iLow(_Symbol, SignalTimeframe, i);
      close[i] = iClose(_Symbol, SignalTimeframe, i);
   }

   ArrayResize(TR, rates_total);
   ArrayResize(ATR, rates_total);
   ArrayResize(STUp, rates_total);
   ArrayResize(STDn, rates_total);
   ArrayResize(STTrend, rates_total);
   ArrayResize(MomSource, rates_total);
   ArrayResize(Momentum, rates_total);
   ArrayResize(SqueezeOn, rates_total);
   ArrayResize(SqueezeOff, rates_total);
   ArrayResize(Dir, rates_total);
   ArrayResize(StructHigh, rates_total);
   ArrayResize(StructLow, rates_total);
   ArrayResize(StructHighStart, rates_total);
   ArrayResize(StructLowStart, rates_total);
   ArrayResize(EventType, rates_total);
   ArrayInitialize(MomSource, 0.0);
   ArrayInitialize(Momentum, 0.0);
   ArrayInitialize(SqueezeOn, 0);
   ArrayInitialize(SqueezeOff, 0);
   ArrayInitialize(EventType, 0);

   int oldest = rates_total - 1;
   double trueRange = high[oldest] - low[oldest];
   TR[oldest] = trueRange;
   ATR[oldest] = trueRange;
   double hl2 = (high[oldest] + low[oldest]) / 2.0;
   STUp[oldest] = hl2 - ATRMultiplier * ATR[oldest];
   STDn[oldest] = hl2 + ATRMultiplier * ATR[oldest];
   STTrend[oldest] = 1;

   for(int i = oldest - 1; i >= 1; i--)
   {
      trueRange = MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - close[i + 1]), MathAbs(low[i] - close[i + 1])));
      TR[i] = trueRange;
      ATR[i] = ATRPeriod <= 1 ? trueRange : (ATR[i + 1] * (ATRPeriod - 1) + trueRange) / ATRPeriod;
      hl2 = (high[i] + low[i]) / 2.0;
      double basicUp = hl2 - ATRMultiplier * ATR[i];
      double basicDn = hl2 + ATRMultiplier * ATR[i];
      double up1 = STUp[i + 1];
      double dn1 = STDn[i + 1];
      double up = close[i + 1] > up1 ? MathMax(basicUp, up1) : basicUp;
      double dn = close[i + 1] < dn1 ? MathMin(basicDn, dn1) : basicDn;
      int trend = STTrend[i + 1];
      if(trend == -1 && close[i] > dn1)
         trend = 1;
      else if(trend == 1 && close[i] < up1)
         trend = -1;
      STUp[i] = up;
      STDn[i] = dn;
      STTrend[i] = trend;

      int maxLength = BBLength > KCLength ? BBLength : KCLength;
      if(i + maxLength - 1 <= oldest)
      {
         double basis = SMA(close, i, BBLength, oldest);
         double deviation = BBMult * StdDev(close, i, BBLength, oldest, basis);
         double upperBB = basis + deviation;
         double lowerBB = basis - deviation;
         double ma = SMA(close, i, KCLength, oldest);
         double rangeMA = SMA(TR, i, KCLength, oldest);
         double upperKC = ma + rangeMA * KCMult;
         double lowerKC = ma - rangeMA * KCMult;
         SqueezeOn[i] = lowerBB > lowerKC && upperBB < upperKC ? 1 : 0;
         SqueezeOff[i] = lowerBB < lowerKC && upperBB > upperKC ? 1 : 0;
      }
      if(i + KCLength - 1 <= oldest)
      {
         double highestHigh = Highest(high, i, KCLength, oldest);
         double lowestLow = Lowest(low, i, KCLength, oldest);
         double smaClose = SMA(close, i, KCLength, oldest);
         MomSource[i] = close[i] - (((highestHigh + lowestLow) / 2.0 + smaClose) / 2.0);
      }
      if(i + 2 * KCLength - 2 <= oldest)
         Momentum[i] = LinearReg(MomSource, i, KCLength, oldest);
   }

   Dir[oldest] = 0;
   StructHigh[oldest] = high[oldest];
   StructLow[oldest] = low[oldest];
   StructHighStart[oldest] = oldest;
   StructLowStart[oldest] = oldest;

   for(int i = oldest - 1; i >= 1; i--)
   {
      Dir[i] = Dir[i + 1];
      StructHigh[i] = StructHigh[i + 1];
      StructLow[i] = StructLow[i + 1];
      StructHighStart[i] = StructHighStart[i + 1];
      StructLowStart[i] = StructLowStart[i + 1];

      double highBreakPrice = BreakWithBody ? close[i] : high[i];
      double lowBreakPrice = BreakWithBody ? close[i] : low[i];
      bool highBroken = highBreakPrice > StructHigh[i] && i < StructHighStart[i];
      bool lowBroken = lowBreakPrice < StructLow[i] && i < StructLowStart[i];
      int eventType = 0;

      if(lowBroken)
      {
         eventType = Dir[i] == -1 ? 2 : 4;
         Dir[i] = -1;
         StructHigh[i] = high[i];
         StructHighStart[i] = i;
         StructLow[i] = low[i];
         StructLowStart[i] = i;
      }
      else if(highBroken)
      {
         eventType = Dir[i] == 1 ? 1 : 3;
         Dir[i] = 1;
         StructHigh[i] = high[i];
         StructHighStart[i] = i;
         StructLow[i] = low[i];
         StructLowStart[i] = i;
      }
      else
      {
         if(Dir[i] >= 0 && high[i] > StructHigh[i])
         {
            StructHigh[i] = high[i];
            StructHighStart[i] = i;
         }
         if(Dir[i] <= 0 && low[i] < StructLow[i])
         {
            StructLow[i] = low[i];
            StructLowStart[i] = i;
         }
      }
      EventType[i] = eventType;
   }

   bool bullishEvent = EventType[1] == 1 || EventType[1] == 3;
   bool bearishEvent = EventType[1] == 2 || EventType[1] == 4;
   bool bullishFlip = STTrend[1] == 1 && STTrend[2] == -1;
   bool bearishFlip = STTrend[1] == -1 && STTrend[2] == 1;
   bool bullishFVG = low[1] > high[3];
   bool bearishFVG = high[1] < low[3];

   if(UseConfluenceFilter)
   {
      buySignal = STTrend[1] == 1 && Momentum[1] > 0.0 && Dir[1] == 1 && (bullishEvent || bullishFlip) && (!UseFVGFilter || bullishFVG) ? 1 : 0;
      sellSignal = STTrend[1] == -1 && Momentum[1] < 0.0 && Dir[1] == -1 && (bearishEvent || bearishFlip) && (!UseFVGFilter || bearishFVG) ? 1 : 0;
   }
   else
   {
      buySignal = bullishFlip && Momentum[1] > 0.0 && (!UseFVGFilter || bullishFVG) ? 1 : 0;
      sellSignal = bearishFlip && Momentum[1] < 0.0 && (!UseFVGFilter || bearishFVG) ? 1 : 0;
   }
   return true;
}

int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(100);
   trade.SetTypeFillingBySymbol(_Symbol);

   ArraySetAsSeries(TR, true);
   ArraySetAsSeries(ATR, true);
   ArraySetAsSeries(STUp, true);
   ArraySetAsSeries(STDn, true);
   ArraySetAsSeries(STTrend, true);
   ArraySetAsSeries(MomSource, true);
   ArraySetAsSeries(Momentum, true);
   ArraySetAsSeries(SqueezeOn, true);
   ArraySetAsSeries(SqueezeOff, true);
   ArraySetAsSeries(Dir, true);
   ArraySetAsSeries(StructHigh, true);
   ArraySetAsSeries(StructLow, true);
   ArraySetAsSeries(StructHighStart, true);
   ArraySetAsSeries(StructLowStart, true);
   ArraySetAsSeries(EventType, true);

   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
   {
      TradingAllowed = false;
      Print("SuperSMC EA: algorithmic trading is disabled");
   }
   return INIT_SUCCEEDED;
}

void OnTick()
{
   if(!EnableTrading || !TradingAllowed)
      return;
   datetime currentBar = iTime(_Symbol, SignalTimeframe, 0);
   if(currentBar <= 0)
      return;
   static datetime lastBarTime = 0;
   if(lastBarTime == 0)
   {
      lastBarTime = currentBar;
      return;
   }
   if(currentBar == lastBarTime)
      return;
   lastBarTime = currentBar;

   int buySignal = 0;
   int sellSignal = 0;
   if(!CalculateSignals(buySignal, sellSignal))
      return;

   int positionType = GetPositionType(MagicNumber);
   if(buySignal == 1)
   {
      if(positionType == -1)
      {
         if(!CloseOppositeOnSignal || !ClosePositions(MagicNumber))
            return;
         positionType = 0;
      }
      if(positionType == 0)
         OpenBuy();
   }
   else if(sellSignal == 1)
   {
      if(positionType == 1)
      {
         if(!CloseOppositeOnSignal || !ClosePositions(MagicNumber))
            return;
         positionType = 0;
      }
      if(positionType == 0)
         OpenSell();
   }
}
