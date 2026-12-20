//+------------------------------------------------------------------+
//| KingEMA.mq5                                                      |
//| EMA 21 (orange) + EMA 50 (blue) + EMA 200 (red) on one chart.   |
//| Companion indicator for KingOneClickTrader EA.                   |
//| Put this file in MQL5/Indicators and compile with F7.            |
//+------------------------------------------------------------------+
#property copyright   "King"
#property version     "1.00"
#property description "EMA 21 / 50 / 200 lines for King One-Click Trader."
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3
#property indicator_label1  "EMA21"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDarkOrange
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1
#property indicator_label2  "EMA50"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  1
#property indicator_label3  "EMA200"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrRed
#property indicator_style3  STYLE_SOLID
#property indicator_width3  2
#property strict

input int InpEMA21Period  = 21;    // EMA fast period
input int InpEMA50Period  = 50;    // EMA middle period
input int InpEMA200Period = 200;   // EMA slow period

double g_buf21[];
double g_buf50[];
double g_buf200[];

int g_h21  = INVALID_HANDLE;
int g_h50  = INVALID_HANDLE;
int g_h200 = INVALID_HANDLE;

int OnInit()
  {
   SetIndexBuffer(0, g_buf21,  INDICATOR_DATA);
   SetIndexBuffer(1, g_buf50,  INDICATOR_DATA);
   SetIndexBuffer(2, g_buf200, INDICATOR_DATA);

   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, InpEMA21Period);
   PlotIndexSetInteger(1, PLOT_DRAW_BEGIN, InpEMA50Period);
   PlotIndexSetInteger(2, PLOT_DRAW_BEGIN, InpEMA200Period);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   IndicatorSetString(INDICATOR_SHORTNAME,
      StringFormat("KingEMA(%d,%d,%d)", InpEMA21Period, InpEMA50Period, InpEMA200Period));

   g_h21  = iMA(_Symbol, PERIOD_CURRENT, InpEMA21Period,  0, MODE_EMA, PRICE_CLOSE);
   g_h50  = iMA(_Symbol, PERIOD_CURRENT, InpEMA50Period,  0, MODE_EMA, PRICE_CLOSE);
   g_h200 = iMA(_Symbol, PERIOD_CURRENT, InpEMA200Period, 0, MODE_EMA, PRICE_CLOSE);

   if(g_h21 == INVALID_HANDLE || g_h50 == INVALID_HANDLE || g_h200 == INVALID_HANDLE)
     {
      Print("KingEMA: iMA handle nahi bana. Error ", GetLastError());
      return INIT_FAILED;
     }
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(g_h21  != INVALID_HANDLE) IndicatorRelease(g_h21);
   if(g_h50  != INVALID_HANDLE) IndicatorRelease(g_h50);
   if(g_h200 != INVALID_HANDLE) IndicatorRelease(g_h200);
  }

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   if(rates_total < InpEMA200Period)
      return 0;

   int toCopy = rates_total;
   if(prev_calculated > 0)
      toCopy = rates_total - prev_calculated + 1;
   if(toCopy > rates_total)
      toCopy = rates_total;

   // Buffers are not series-indexed: element [rates_total-1] is the newest
   // bar. CopyBuffer into a non-series array fills oldest first, so
   // tmp[0] is the oldest copied bar and tmp[toCopy-1] the newest.
   double tmp21[], tmp50[], tmp200[];
   int copied21  = CopyBuffer(g_h21,  0, 0, toCopy, tmp21);
   int copied50  = CopyBuffer(g_h50,  0, 0, toCopy, tmp50);
   int copied200 = CopyBuffer(g_h200, 0, 0, toCopy, tmp200);
   if(copied21 < toCopy || copied50 < toCopy || copied200 < toCopy)
      return prev_calculated;   // data not ready yet, try next tick

   for(int i = 0; i < toCopy; i++)
     {
      int barIndex = rates_total - toCopy + i;   // i=0 -> oldest copied bar
      g_buf21[barIndex]  = tmp21[i];
      g_buf50[barIndex]  = tmp50[i];
      g_buf200[barIndex] = tmp200[i];
     }
   return rates_total;
  }
//+------------------------------------------------------------------+
