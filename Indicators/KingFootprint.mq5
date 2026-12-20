//+------------------------------------------------------------------+
//|                                                KingFootprint.mq5 |
//|  30-second TICK footprint for XAUUSD (gold CFD).                 |
//|                                                                  |
//|  HONEST LIMIT: MT5 gold is a CFD. There is NO real exchange      |
//|  volume and NO real long/short position data in the broker feed. |
//|  This tool only reads broker ticks: uptick = buy pressure,       |
//|  downtick = sell pressure. Buy% / Sell% here means tick pressure |
//|  percentage, NOT real long/short positions and NOT real volume.  |
//+------------------------------------------------------------------+
#property copyright   "King"
#property version     "1.10"
#property description "30s tick footprint: buy/sell tick pressure % per price level. Tick-based only, not real volume or long/short data."
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE

//--- inputs
input int    InpCandleSeconds  = 30;    // Candle seconds (10/15/30/60)
input double InpPriceStep      = 0.10;  // Price bucket size (dollars)
input int    InpHistoryCandles = 10;    // Completed candles in summary
input int    InpMaxRows        = 25;    // Max price levels shown
input int    InpPanelX         = 0;     // Panel X offset from right (0 = auto)
input int    InpPanelY         = 10;    // Panel Y offset from top
input int    InpFontSize       = 9;     // Font size

#define PREFIX       "KFP_"
#define MAX_BUCKETS  300
#define MAX_CANDLES  60
#define PANEL_WIDTH  360
#define TOGGLE_NAME  PREFIX "BTN_TOGGLE"
#define ROW_H        15

struct Bucket
  {
   double price;
   int    buy;
   int    sell;
  };

struct CandleFP
  {
   datetime start;
   double   open;
   double   close;
   double   high;
   double   low;
   int      buyTotal;
   int      sellTotal;
   Bucket   buckets[MAX_BUCKETS];
   int      bucketCount;
  };

CandleFP g_candles[MAX_CANDLES];
int      g_candleCount = 0;

int      g_candleSeconds;
double   g_priceStep;
bool     g_hidden = false;   // HIDE button: panel hidden, only SHOW button stays
double   g_prevBid = 0.0;
double   g_prevAsk = 0.0;
double   g_prevLast = 0.0;
int      g_prevDir = 0;          // +1 buy, -1 sell (tick rule memory)
long     g_lastTickMsc = 0;
double   g_lastSeenBid = 0.0;
double   g_lastSeenAsk = 0.0;
bool     g_backfilled = false;
double   g_dummy[];

color CLR_BG     = C'18,18,24';
color CLR_BORDER = C'90,90,110';
color CLR_TEXT   = clrWhite;
color CLR_DIM    = C'170,170,180';
color CLR_BUY    = C'0,200,90';
color CLR_SELL   = C'230,60,60';
color CLR_POC    = C'255,200,40';
color CLR_HEAD   = C'255,215,0';

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double BucketPrice(double price)
  {
   return MathFloor(price / g_priceStep + 0.0000001) * g_priceStep;
  }

datetime CandleStart(datetime t)
  {
   long s = (long)t;
   return (datetime)((s / g_candleSeconds) * g_candleSeconds);
  }

int FindOrCreateCandle(datetime start, double price)
  {
   if(g_candleCount > 0 && g_candles[g_candleCount - 1].start == start)
      return g_candleCount - 1;
   // older tick arriving late: search backwards a little
   for(int i = g_candleCount - 1; i >= 0 && i >= g_candleCount - 3; i--)
      if(g_candles[i].start == start)
         return i;
   if(g_candleCount >= MAX_CANDLES)
     {
      // prune oldest
      for(int i = 1; i < g_candleCount; i++)
         g_candles[i - 1] = g_candles[i];
      g_candleCount--;
     }
   int idx = g_candleCount++;
   g_candles[idx].start = start;
   g_candles[idx].open = price;
   g_candles[idx].close = price;
   g_candles[idx].high = price;
   g_candles[idx].low = price;
   g_candles[idx].buyTotal = 0;
   g_candles[idx].sellTotal = 0;
   g_candles[idx].bucketCount = 0;
   return idx;
  }

void AddToBucket(int cIdx, double price, int dir)
  {
   double bp = BucketPrice(price);
   int n = g_candles[cIdx].bucketCount;
   for(int i = 0; i < n; i++)
     {
      if(MathAbs(g_candles[cIdx].buckets[i].price - bp) < g_priceStep * 0.01)
        {
         if(dir > 0) g_candles[cIdx].buckets[i].buy++;
         else        g_candles[cIdx].buckets[i].sell++;
         return;
        }
     }
   if(n >= MAX_BUCKETS)
      return; // cap reached, totals still counted by caller
   g_candles[cIdx].buckets[n].price = bp;
   g_candles[cIdx].buckets[n].buy  = (dir > 0 ? 1 : 0);
   g_candles[cIdx].buckets[n].sell = (dir > 0 ? 0 : 1);
   g_candles[cIdx].bucketCount = n + 1;
  }

//+------------------------------------------------------------------+
//| Classify and record one tick                                     |
//+------------------------------------------------------------------+
void ProcessTick(const MqlTick &tick)
  {
   double bid = tick.bid;
   double ask = tick.ask;
   double last = tick.last;
   double price = (last > 0.0 ? last : bid);
   if(price <= 0.0)
      return;

   // dedupe: same tick seen by both OnCalculate and timer
   if(tick.time_msc == g_lastTickMsc &&
      MathAbs(bid - g_lastSeenBid) < 0.0000001 &&
      MathAbs(ask - g_lastSeenAsk) < 0.0000001)
      return;
   g_lastTickMsc = tick.time_msc;
   g_lastSeenBid = bid;
   g_lastSeenAsk = ask;

   //--- direction: tick rule on bid, then ask, then last, then flags
   int dir = 0;
   if(g_prevBid > 0.0)
     {
      if(bid > g_prevBid)      dir = 1;
      else if(bid < g_prevBid) dir = -1;
      else if(ask > g_prevAsk) dir = 1;
      else if(ask < g_prevAsk) dir = -1;
      else if(last > 0.0 && g_prevLast > 0.0)
        {
         if(last > g_prevLast)      dir = 1;
         else if(last < g_prevLast) dir = -1;
        }
     }
   if(dir == 0)
     {
      if((tick.flags & TICK_FLAG_BUY) != 0)       dir = 1;
      else if((tick.flags & TICK_FLAG_SELL) != 0) dir = -1;
      else dir = (g_prevDir != 0 ? g_prevDir : 1); // neutral: keep last direction
     }
   g_prevDir = dir;
   g_prevBid = bid;
   g_prevAsk = ask;
   if(last > 0.0)
      g_prevLast = last;

   datetime start = CandleStart(tick.time);
   int cIdx = FindOrCreateCandle(start, price);
   g_candles[cIdx].close = price;
   if(price > g_candles[cIdx].high) g_candles[cIdx].high = price;
   if(price < g_candles[cIdx].low)  g_candles[cIdx].low = price;
   if(dir > 0) g_candles[cIdx].buyTotal++;
   else        g_candles[cIdx].sellTotal++;
   AddToBucket(cIdx, price, dir);
  }

//+------------------------------------------------------------------+
//| Panel drawing                                                    |
//+------------------------------------------------------------------+
void SetLabel(string name, int x, int y, string text, color clr,
              int size, bool bold)
  {
   string full = PREFIX + name;
   if(ObjectFind(0, full) < 0)
     {
      ObjectCreate(0, full, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, full, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, full, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, full, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, full, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, full, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, full, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, full, OBJPROP_TEXT, text);
   ObjectSetString(0, full, OBJPROP_FONT, bold ? "Consolas Bold" : "Consolas");
   ObjectSetInteger(0, full, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(0, full, OBJPROP_COLOR, clr);
  }

void SetRect(int x, int y, int w, int h)
  {
   string full = PREFIX + "BG";
   if(ObjectFind(0, full) < 0)
     {
      ObjectCreate(0, full, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, full, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, full, OBJPROP_BACK, false);
      ObjectSetInteger(0, full, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, full, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, full, OBJPROP_BGCOLOR, CLR_BG);
      ObjectSetInteger(0, full, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, full, OBJPROP_COLOR, CLR_BORDER);
      ObjectSetInteger(0, full, OBJPROP_WIDTH, 1);
     }
   ObjectSetInteger(0, full, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, full, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, full, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, full, OBJPROP_YSIZE, h);
  }

string Bar(double buyPct)
  {
   int filled = (int)MathRound(buyPct / 10.0);
   if(filled < 0) filled = 0;
   if(filled > 10) filled = 10;
   string s = "";
   for(int i = 0; i < 10; i++)
      s += (i < filled ? "#" : "-");
   return s;
  }

void DrawToggleButton(int x, int y)
  {
   if(ObjectFind(0, TOGGLE_NAME) < 0)
     {
      ObjectCreate(0, TOGGLE_NAME, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_XSIZE, 86);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_YSIZE, 22);
      ObjectSetString(0, TOGGLE_NAME, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_COLOR, clrBlack);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_BGCOLOR, clrGold);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_BORDER_COLOR, clrBlack);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, TOGGLE_NAME, OBJPROP_TEXT,
                   g_hidden ? "SHOW FP" : "HIDE FP");
  }

void DrawPanel()
  {
   long chartW = ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int x0 = (InpPanelX > 0 ? (int)chartW - PANEL_WIDTH - InpPanelX
                           : (int)chartW - PANEL_WIDTH - 10);
   if(x0 < 0) x0 = 0;
   int y0 = InpPanelY;
   int fs = InpFontSize;
   int y = y0 + 6;

   if(g_hidden)
     {
      for(int i = ObjectsTotal(0) - 1; i >= 0; i--)
        {
         string nm = ObjectName(0, i);
         if(StringFind(nm, PREFIX) == 0 && nm != TOGGLE_NAME)
            ObjectDelete(0, nm);
        }
      DrawToggleButton((int)chartW - 96, y0);
      ChartRedraw(0);
      return;
     }

   // current candle = last one, if it matches current period
   datetime nowStart = CandleStart(TimeCurrent());
   int cur = -1;
   if(g_candleCount > 0 && g_candles[g_candleCount - 1].start == nowStart)
      cur = g_candleCount - 1;

   int rowsShown = 0;
   int histShown = 0;
   if(cur >= 0)
      rowsShown = MathMin(g_candles[cur].bucketCount, InpMaxRows);
   int histStart = (cur >= 0 ? cur - 1 : g_candleCount - 1);
   if(histStart >= 0)
      histShown = MathMin(InpHistoryCandles, histStart + 1);

   int totalH = 6 + ROW_H * (5 + MathMax(rowsShown, 1) + 2 + histShown + 1) + 8;
   SetRect(x0, y0, PANEL_WIDTH, totalH);

   SetLabel("TITLE", x0 + 8, y,
            StringFormat("FOOTPRINT %ds (tick pressure)", g_candleSeconds),
            CLR_HEAD, fs, true);
   y += ROW_H;

   if(cur < 0)
     {
      SetLabel("WAIT", x0 + 8, y, "Live collecting ticks... wait for next candle",
               CLR_DIM, fs, false);
      y += ROW_H;
      // hide stale row labels
      for(int i = 0; i < InpMaxRows; i++)
         SetLabel("R" + IntegerToString(i), x0 + 8, -100, "", CLR_TEXT, fs, false);
     }
   else
     {
      int buy = g_candles[cur].buyTotal;
      int sell = g_candles[cur].sellTotal;
      int total = buy + sell;
      double buyPct = (total > 0 ? 100.0 * buy / total : 50.0);
      double sellPct = 100.0 - buyPct;
      int delta = buy - sell;
      double deltaPct = (total > 0 ? 100.0 * delta / total : 0.0);
      int remain = g_candleSeconds - (int)(TimeCurrent() - nowStart);
      if(remain < 0) remain = 0;

      color bigClr = (buyPct >= 55.0 ? CLR_BUY : (buyPct <= 45.0 ? CLR_SELL : CLR_DIM));
      SetLabel("BIG", x0 + 8, y,
               StringFormat("BUY %.0f%%   SELL %.0f%%   (%ds left)", buyPct, sellPct, remain),
               bigClr, fs + 4, true);
      y += ROW_H + 4;
      SetLabel("DELTA", x0 + 8, y,
               StringFormat("Ticks %d   Delta %+d (%+.0f%%)   %s",
                            total, delta, deltaPct,
                            g_backfilled ? "" : "live collecting"),
               CLR_TEXT, fs, false);
      y += ROW_H;
      SetLabel("COLS", x0 + 8, y, "Price      Sell   Buy   Buy%  [buy bar]",
               CLR_DIM, fs, true);
      y += ROW_H;

      // sort bucket indices by price descending (simple bubble, small n)
      int n = g_candles[cur].bucketCount;
      int idx[];
      ArrayResize(idx, n);
      for(int i = 0; i < n; i++) idx[i] = i;
      for(int i = 0; i < n - 1; i++)
         for(int j = 0; j < n - 1 - i; j++)
            if(g_candles[cur].buckets[idx[j]].price <
               g_candles[cur].buckets[idx[j + 1]].price)
              {
               int t = idx[j]; idx[j] = idx[j + 1]; idx[j + 1] = t;
              }

      // POC = max total ticks
      int pocPos = 0, pocTotal = -1;
      for(int i = 0; i < n; i++)
        {
         int tt = g_candles[cur].buckets[idx[i]].buy +
                  g_candles[cur].buckets[idx[i]].sell;
         if(tt > pocTotal) { pocTotal = tt; pocPos = i; }
        }
      int startPos = 0;
      if(n > InpMaxRows)
        {
         startPos = pocPos - InpMaxRows / 2;
         if(startPos < 0) startPos = 0;
         if(startPos > n - InpMaxRows) startPos = n - InpMaxRows;
        }

      for(int r = 0; r < InpMaxRows; r++)
        {
         string nm = "R" + IntegerToString(r);
         int pos = startPos + r;
         if(pos >= n)
           {
            SetLabel(nm, x0 + 8, -100, "", CLR_TEXT, fs, false);
            continue;
           }
         Bucket b = g_candles[cur].buckets[idx[pos]];
         int bt = b.buy + b.sell;
         double bp = (bt > 0 ? 100.0 * b.buy / bt : 50.0);
         bool isPoc = (pos == pocPos);
         color clr = isPoc ? CLR_POC
                           : (bp >= 55.0 ? CLR_BUY : (bp <= 45.0 ? CLR_SELL : CLR_DIM));
         SetLabel(nm, x0 + 8, y,
                  StringFormat("%s%.2f   %5d %5d  %4.0f%%  %s",
                               isPoc ? "POC " : "    ", b.price,
                               b.sell, b.buy, bp, Bar(bp)),
                  clr, fs, isPoc);
         y += ROW_H;
        }
     }

   //--- history summary
   y += 4;
   SetLabel("HISTH", x0 + 8, y,
            StringFormat("Last %ds candles:  time  dir  Buy%% Sell%%  Delta", g_candleSeconds),
            CLR_HEAD, fs, true);
   y += ROW_H;
   for(int h = 0; h < InpHistoryCandles; h++)
     {
      string nm = "H" + IntegerToString(h);
      int ci = histStart - h;
      if(ci < 0)
        {
         SetLabel(nm, x0 + 8, -100, "", CLR_TEXT, fs, false);
         continue;
        }
      int buy = g_candles[ci].buyTotal;
      int sell = g_candles[ci].sellTotal;
      int total = buy + sell;
      double buyPct = (total > 0 ? 100.0 * buy / total : 50.0);
      bool up = g_candles[ci].close >= g_candles[ci].open;
      color clr = (buyPct >= 55.0 ? CLR_BUY : (buyPct <= 45.0 ? CLR_SELL : CLR_DIM));
      SetLabel(nm, x0 + 8, y,
               StringFormat("%s  %s  %4.0f%% %4.0f%%  %+d  (%.2f->%.2f)",
                            TimeToString(g_candles[ci].start, TIME_MINUTES | TIME_SECONDS),
                            up ? "UP  " : "DOWN",
                            buyPct, 100.0 - buyPct, buy - sell,
                            g_candles[ci].open, g_candles[ci].close),
               clr, fs, false);
      y += ROW_H;
     }

   DrawToggleButton(x0 + PANEL_WIDTH - 94, y0 + 4);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Init / deinit / events                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, g_dummy, INDICATOR_DATA);

   // snap candle seconds to allowed values
   int allowed[4] = {10, 15, 30, 60};
   g_candleSeconds = 30;
   int bestDiff = 1000000;
   for(int i = 0; i < 4; i++)
     {
      int d = MathAbs(InpCandleSeconds - allowed[i]);
      if(d < bestDiff) { bestDiff = d; g_candleSeconds = allowed[i]; }
     }
   g_priceStep = (InpPriceStep > 0.0 ? InpPriceStep : 0.10);

   //--- try to backfill recent ticks from broker history
   MqlTick ticks[];
   ulong fromMs = (ulong)(TimeCurrent() -
                  (InpHistoryCandles + 2) * g_candleSeconds) * 1000;
   int copied = CopyTicks(_Symbol, ticks, COPY_TICKS_ALL, fromMs, 100000);
   if(copied > 0)
     {
      for(int i = 0; i < copied; i++)
         ProcessTick(ticks[i]);
      g_backfilled = true;
      Print("KingFootprint: backfilled ", copied, " ticks");
     }
   else
      Print("KingFootprint: no tick history from broker, live collecting only");

   EventSetMillisecondTimer(250);
   DrawPanel();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, PREFIX);
   ChartRedraw(0);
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
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick))
      ProcessTick(tick);
   return rates_total;
  }

void OnTimer()
  {
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick))
      ProcessTick(tick);
   DrawPanel();
  }

void OnChartEvent(const int id, const long &lparam,
                  const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
      DrawPanel();
   else if(id == CHARTEVENT_OBJECT_CLICK && sparam == TOGGLE_NAME)
     {
      ObjectSetInteger(0, TOGGLE_NAME, OBJPROP_STATE, false);
      g_hidden = !g_hidden;
      DrawPanel();
     }
  }
//+------------------------------------------------------------------+
