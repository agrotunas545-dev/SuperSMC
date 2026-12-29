// Based on concepts from Pine Script by LudoGH68 (MPL 2.0) and LazyBear.
// Licensed under Mozilla Public License 2.0: https://mozilla.org/MPL/2.0/
#property copyright "SuperSMC"
#property version "1.00"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots 2
#property indicator_label1 "Supertrend Bullish"
#property indicator_label2 "Supertrend Bearish"
#property indicator_type1 DRAW_LINE
#property indicator_type2 DRAW_LINE
#property indicator_color1 clrGreen
#property indicator_color2 clrRed
#property indicator_style1 STYLE_SOLID
#property indicator_style2 STYLE_SOLID
#property indicator_width1 2
#property indicator_width2 2

input group "Supertrend"
input int ATRPeriod = 10;
input double ATRMultiplier = 3.0;

input group "Squeeze Momentum"
input int BBLength = 20;
input double BBMult = 2.0;
input int KCLength = 20;
input double KCMult = 1.5;

input group "Fair Value Gap"
input bool ShowFVG = true;
input int FVGHistory = 5;
input color BullishFVGColor = clrGreen;
input color BearishFVGColor = clrRed;
input color MitigatedFVGColor = clrGray;

input group "Structures"
input bool BreakWithBody = true;
input bool ShowStructures = true;
input bool ShowCurrentStructure = true;
input int StructureHistory = 10;
input color BullishBOSColor = clrSilver;
input color BearishBOSColor = clrSilver;
input color BullishCHoCHColor = clrYellow;
input color BearishCHoCHColor = clrYellow;
input color CurrentStructureColor = clrDodgerBlue;
input ENUM_LINE_STYLE BOSStyle = STYLE_DASH;
input ENUM_LINE_STYLE CHoCHStyle = STYLE_DOT;
input ENUM_LINE_STYLE CurrentStructureStyle = STYLE_SOLID;
input int LineWidth = 1;

input group "Structure Fibonacci"
input bool ShowFibonacci = true;
input double Fibo1 = 0.786;
input double Fibo2 = 0.705;
input double Fibo3 = 0.618;
input double Fibo4 = 0.5;
input double Fibo5 = 0.382;
input color FiboColor1 = clrDodgerBlue;
input color FiboColor2 = clrTomato;
input color FiboColor3 = clrMediumSeaGreen;
input color FiboColor4 = clrLightGreen;
input color FiboColor5 = clrPaleGreen;

input group "Signals and Alerts"
input bool ShowSignals = true;
input int SignalHistory = 10;
input bool UseConfluenceFilter = true;
input bool EnableAlerts = true;
input bool SendPushNotification = false;

const string ObjectPrefix = "SuperSMC_";

datetime BarTime[];
double TR[];
double ATR[];
double STUp[];
double STDn[];
int STTrend[];
double PlotUp[];
double PlotDn[];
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
double EventPrice[];
int EventStartBar[];
int BuySignal[];
int SellSignal[];

struct FVGItem
{
   datetime left_time;
   datetime right_time;
   double top;
   double bottom;
   bool bullish;
   bool mitigated;
   bool active;
};

FVGItem FVGItems[];
datetime LastCalculationBar = 0;
datetime LastAlertBar = 0;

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

void CreateHLine(const string name, const double price, const color clr, const int style, const int width)
{
   if(!ObjectCreate(0, name, OBJ_HLINE, 0, 0, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
}

void CreateTrendLine(const string name, const datetime time1, const double price1, const datetime time2, const double price2, const color clr, const int style, const int width)
{
   if(!ObjectCreate(0, name, OBJ_TREND, 0, time1, price1, time2, price2))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
}

void CreateText(const string name, const datetime timeValue, const double price, const string text, const color clr)
{
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, timeValue, price))
      return;
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_CENTER);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
}

void CreateFvgRectangle(const string name, const datetime leftTime, const datetime rightTime, const double top, const double bottom, const color clr)
{
   if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, leftTime, top, rightTime, bottom))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, ColorToARGB(clr, 70));
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
}

void CreateSignalArrow(const string name, const datetime timeValue, const double price, const bool isBuy)
{
   if(!ObjectCreate(0, name, OBJ_ARROW, 0, timeValue, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, isBuy ? 233 : 234);
   ObjectSetInteger(0, name, OBJPROP_COLOR, isBuy ? clrGreen : clrRed);
}

void CreateDashboard(const string text)
{
   string name = ObjectPrefix + "Dashboard";
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 10);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
}

void DrawFiboLevel(const int id, const double level, const color clr)
{
   if(!ShowFibonacci || Dir[1] == 0)
      return;
   double range = MathAbs(StructHigh[1] - StructLow[1]);
   if(range == 0.0)
      return;
   double price = Dir[1] == 1 ? StructHigh[1] - range * level : StructLow[1] + range * level;
   string name = ObjectPrefix + "Fibo" + IntegerToString(id);
   CreateHLine(name, price, clr, STYLE_DASH, 1);
   CreateText(name + "_Label", BarTime[1], price, DoubleToString(level, 3), clr);
}

void DrawObjects(const int oldest, const double &high[], const double &low[])
{
   ObjectsDeleteAll(0, ObjectPrefix, 0, false);

   if(ShowFVG)
   {
      int drawn = 0;
      for(int k = ArraySize(FVGItems) - 1; k >= 0 && drawn < FVGHistory; k--)
      {
         if(!FVGItems[k].active)
            continue;
         color clr = FVGItems[k].bullish ? BullishFVGColor : BearishFVGColor;
         if(FVGItems[k].mitigated)
            clr = MitigatedFVGColor;
         string name = ObjectPrefix + "FVG" + IntegerToString(k);
         CreateFvgRectangle(name, FVGItems[k].left_time, FVGItems[k].right_time, FVGItems[k].top, FVGItems[k].bottom, clr);
         drawn++;
      }
   }

   if(ShowStructures)
   {
      int drawn = 0;
      for(int i = 1; i <= oldest && drawn < StructureHistory; i++)
      {
         if(EventType[i] == 0)
            continue;
         color clr = BullishBOSColor;
         string label = "BOS";
         int style = BOSStyle;
         if(EventType[i] == 2)
         {
            clr = BearishBOSColor;
            label = "BOS";
            style = BOSStyle;
         }
         else if(EventType[i] == 3)
         {
            clr = BullishCHoCHColor;
            label = "CHoCH";
            style = CHoCHStyle;
         }
         else if(EventType[i] == 4)
         {
            clr = BearishCHoCHColor;
            label = "CHoCH";
            style = CHoCHStyle;
         }
         string name = ObjectPrefix + "Event" + IntegerToString(i);
         CreateTrendLine(name, BarTime[EventStartBar[i]], EventPrice[i], BarTime[i], EventPrice[i], clr, style, LineWidth);
         CreateText(name + "_Label", BarTime[i], EventPrice[i], label, clr);
         drawn++;
      }
   }

   if(ShowCurrentStructure)
   {
      if(StructHighStart[1] != 1)
         CreateTrendLine(ObjectPrefix + "CurrentHigh", BarTime[StructHighStart[1]], StructHigh[1], BarTime[1], StructHigh[1], CurrentStructureColor, CurrentStructureStyle, LineWidth);
      if(StructLowStart[1] != 1)
         CreateTrendLine(ObjectPrefix + "CurrentLow", BarTime[StructLowStart[1]], StructLow[1], BarTime[1], StructLow[1], CurrentStructureColor, CurrentStructureStyle, LineWidth);
   }

   DrawFiboLevel(1, Fibo1, FiboColor1);
   DrawFiboLevel(2, Fibo2, FiboColor2);
   DrawFiboLevel(3, Fibo3, FiboColor3);
   DrawFiboLevel(4, Fibo4, FiboColor4);
   DrawFiboLevel(5, Fibo5, FiboColor5);

   if(ShowSignals)
   {
      int drawn = 0;
      for(int i = 1; i <= oldest && drawn < SignalHistory; i++)
      {
         if(BuySignal[i] == 1)
         {
            string name = ObjectPrefix + "Buy" + IntegerToString(i);
            CreateSignalArrow(name, BarTime[i], low[i], true);
            drawn++;
         }
         else if(SellSignal[i] == 1)
         {
            string name = ObjectPrefix + "Sell" + IntegerToString(i);
            CreateSignalArrow(name, BarTime[i], high[i], false);
            drawn++;
         }
      }
   }

   string trendText = STTrend[1] == 1 ? "Bullish" : "Bearish";
   string structureText = Dir[1] == 1 ? "Bullish" : Dir[1] == -1 ? "Bearish" : "Neutral";
   string squeezeText = SqueezeOn[1] == 1 ? "ON" : SqueezeOff[1] == 1 ? "OFF" : "Neutral";
   string signalText = BuySignal[1] == 1 ? "BUY" : SellSignal[1] == 1 ? "SELL" : "None";
   string dashboard = "SuperSMC\nSupertrend: " + trendText + "\nStructure: " + structureText + "\nSqueeze: " + squeezeText + "\nMomentum: " + DoubleToString(Momentum[1], 4) + "\nSignal: " + signalText;
   CreateDashboard(dashboard);
}

void Calculate(const int rates_total, const datetime &time[], const double &high[], const double &low[], const double &close[], const bool allowAlert)
{
   ArrayResize(BarTime, rates_total);
   ArrayResize(TR, rates_total);
   ArrayResize(ATR, rates_total);
   ArrayResize(STUp, rates_total);
   ArrayResize(STDn, rates_total);
   ArrayResize(STTrend, rates_total);
   ArrayResize(PlotUp, rates_total);
   ArrayResize(PlotDn, rates_total);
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
   ArrayResize(EventPrice, rates_total);
   ArrayResize(EventStartBar, rates_total);
   ArrayResize(BuySignal, rates_total);
   ArrayResize(SellSignal, rates_total);
   ArrayInitialize(PlotUp, EMPTY_VALUE);
   ArrayInitialize(PlotDn, EMPTY_VALUE);
   ArrayInitialize(MomSource, 0.0);
   ArrayInitialize(Momentum, 0.0);
   ArrayInitialize(SqueezeOn, 0);
   ArrayInitialize(SqueezeOff, 0);
   ArrayInitialize(EventType, 0);
   ArrayInitialize(EventPrice, 0.0);
   ArrayInitialize(BuySignal, 0);
   ArrayInitialize(SellSignal, 0);
   ArrayResize(FVGItems, 0);

   int oldest = rates_total - 1;
   if(oldest < 100)
      return;

   BarTime[oldest] = time[oldest];
   double trueRange = high[oldest] - low[oldest];
   if(oldest + 1 < rates_total)
      trueRange = MathMax(trueRange, MathMax(MathAbs(high[oldest] - close[oldest + 1]), MathAbs(low[oldest] - close[oldest + 1])));
   TR[oldest] = trueRange;
   ATR[oldest] = trueRange;
   double hl2 = (high[oldest] + low[oldest]) / 2.0;
   STUp[oldest] = hl2 - ATRMultiplier * ATR[oldest];
   STDn[oldest] = hl2 + ATRMultiplier * ATR[oldest];
   STTrend[oldest] = 1;

   for(int i = oldest - 1; i >= 1; i--)
   {
      BarTime[i] = time[i];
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
      PlotUp[i] = trend == 1 ? up : EMPTY_VALUE;
      PlotDn[i] = trend == -1 ? dn : EMPTY_VALUE;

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

      for(int k = 0; k < ArraySize(FVGItems); k++)
      {
         if(!FVGItems[k].active)
            continue;
         if(FVGItems[k].bullish)
         {
            if(low[i] <= FVGItems[k].bottom)
               FVGItems[k].active = false;
            else if(low[i] < FVGItems[k].top)
               FVGItems[k].mitigated = true;
         }
         else
         {
            if(high[i] >= FVGItems[k].top)
               FVGItems[k].active = false;
            else if(high[i] > FVGItems[k].bottom)
               FVGItems[k].mitigated = true;
         }
      }
      if(i + 2 <= oldest)
      {
         if(low[i] > high[i + 2] || high[i] < low[i + 2])
         {
            int fvgIndex = ArraySize(FVGItems);
            ArrayResize(FVGItems, fvgIndex + 1);
            FVGItems[fvgIndex].left_time = BarTime[i + 2];
            FVGItems[fvgIndex].right_time = BarTime[i];
            FVGItems[fvgIndex].bullish = low[i] > high[i + 2];
            FVGItems[fvgIndex].top = FVGItems[fvgIndex].bullish ? low[i] : low[i + 2];
            FVGItems[fvgIndex].bottom = FVGItems[fvgIndex].bullish ? high[i + 2] : high[i];
            FVGItems[fvgIndex].mitigated = false;
            FVGItems[fvgIndex].active = true;
         }
      }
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
      double eventPrice = 0.0;
      int eventStart = 0;

      if(lowBroken)
      {
         eventType = Dir[i] == -1 ? 2 : 4;
         eventPrice = StructLow[i];
         eventStart = StructLowStart[i];
         Dir[i] = -1;
         StructHigh[i] = high[i];
         StructHighStart[i] = i;
         StructLow[i] = low[i];
         StructLowStart[i] = i;
      }
      else if(highBroken)
      {
         eventType = Dir[i] == 1 ? 1 : 3;
         eventPrice = StructHigh[i];
         eventStart = StructHighStart[i];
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
      EventPrice[i] = eventPrice;
      EventStartBar[i] = eventStart;

      bool bullishEvent = eventType == 1 || eventType == 3;
      bool bearishEvent = eventType == 2 || eventType == 4;
      bool bullishFlip = STTrend[i] == 1 && STTrend[i + 1] == -1;
      bool bearishFlip = STTrend[i] == -1 && STTrend[i + 1] == 1;
      if(UseConfluenceFilter)
      {
         BuySignal[i] = STTrend[i] == 1 && Momentum[i] > 0.0 && Dir[i] == 1 && (bullishEvent || bullishFlip) ? 1 : 0;
         SellSignal[i] = STTrend[i] == -1 && Momentum[i] < 0.0 && Dir[i] == -1 && (bearishEvent || bearishFlip) ? 1 : 0;
      }
      else
      {
         BuySignal[i] = bullishFlip && Momentum[i] > 0.0 ? 1 : 0;
         SellSignal[i] = bearishFlip && Momentum[i] < 0.0 ? 1 : 0;
      }
   }

   DrawObjects(oldest, high, low);

   if(allowAlert && EnableAlerts && LastAlertBar != BarTime[1])
   {
      if(BuySignal[1] == 1)
      {
         LastAlertBar = BarTime[1];
         string message = "SuperSMC BUY " + TimeToString(BarTime[1]) + " " + DoubleToString(close[1], _Digits);
         Alert(message);
         if(SendPushNotification)
            SendNotification(message);
      }
      else if(SellSignal[1] == 1)
      {
         LastAlertBar = BarTime[1];
         string message = "SuperSMC SELL " + TimeToString(BarTime[1]) + " " + DoubleToString(close[1], _Digits);
         Alert(message);
         if(SendPushNotification)
            SendNotification(message);
      }
   }
   ChartRedraw();
}

int OnInit()
{
   IndicatorSetString(INDICATOR_SHORTNAME, "SuperSMC");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   ArraySetAsSeries(BarTime, true);
   ArraySetAsSeries(TR, true);
   ArraySetAsSeries(ATR, true);
   ArraySetAsSeries(STUp, true);
   ArraySetAsSeries(STDn, true);
   ArraySetAsSeries(STTrend, true);
   ArraySetAsSeries(PlotUp, true);
   ArraySetAsSeries(PlotDn, true);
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
   ArraySetAsSeries(EventPrice, true);
   ArraySetAsSeries(EventStartBar, true);
   ArraySetAsSeries(BuySignal, true);
   ArraySetAsSeries(SellSignal, true);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, ObjectPrefix, 0, false);
   ChartRedraw();
}

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[], const double &open[], const double &high[], const double &low[], const double &close[], const long &tick_volume[], const long &volume[], const int &spread[])
{
   if(rates_total < 100)
      return 0;
   if(prev_calculated > 0 && time[0] == LastCalculationBar)
      return rates_total;
   LastCalculationBar = time[0];
   Calculate(rates_total, time, high, low, close, prev_calculated > 0);
   return rates_total;
}
