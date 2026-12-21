//+------------------------------------------------------------------+
//| KingOneClickTraderV2.mq5                                         |
//| V2: drawdown throttle + daily loss % + kill switch (Grok lesson). |
//| Original KingOneClickTrader.mq5 is untouched. AUTO default OFF.  |
//| One-click BUY / SELL panel for gold (XAUUSD) seconds trades.     |
//| Click BUY or SELL once -> market order opens with SL + TP        |
//| already attached in the same request. No auto-entry, ever.       |
//| Test on DEMO first. Desktop MT5 only (mobile cannot run EAs).    |
//+------------------------------------------------------------------+
#property copyright   "King"
#property version     "2.00"
#property description "One-click BUY/SELL with automatic SL and TP. V2 drawdown throttle. AUTO default OFF."
#property strict

//--- Inputs (safe defaults)
input double InpLot            = 0.01;   // Lot size
input double InpSLDollars      = 1.00;   // Stop Loss distance (price dollars, gold $1 move)
input double InpTPRatio        = 2.0;    // Take Profit ratio (TP distance = SL x ratio)
input double InpMaxSpread      = 0.50;   // Max spread allowed (price dollars) - wider = trade blocked
input bool   InpOneTradeOnly   = true;   // One trade only (block 2nd position, same symbol+magic)
input long   InpMagic          = 17122026; // Magic number
input int    InpAutoCloseSec   = 0;      // Auto-close after seconds (0 = OFF)
input bool   InpShowEMALines   = true;   // Show EMA 21 / 50 / 200 lines on chart
input double InpTrailDollars   = 0.0;    // Trailing stop distance in price dollars (0 = OFF)
input bool   InpAutoTrade      = false;  // AUTO trade ON/OFF (backtest ke liye true karo)
input int    InpAutoCooldownSec = 300;    // AUTO: do trades ke darmiyan kam se kam seconds
input bool   InpAutoBounceFilter = true; // AUTO Godzilla rules (King ke alfaaz)
input double InpAutoWMRZone     = 30.0;  // WMR zone long TF: buy <= 30, sell >= 70
input double InpAutoEMA200Dist  = 8.0;   // (purana filter, ab istemal nahi)
input double InpAutoStrengthRatio = 1.5; // Bulls/Bears: strong side kamzor se itna guna bara ho
input double InpAutoQuickTP     = 2.00;  // TP dollar me (munasib timeframe)
input int    InpAutoQuickCloseSec = 900; // 15 minute me trade band agar TP/SL na lage
input bool   InpAutoQuickNoSL   = false; // SL lagega (InpSLDollars wala)
input double InpDailyLossLimit  = 5.0;   // Roz ka loss stop dollar me (0 = band)
input bool   InpEMA200SideFilter = true; // Buy sirf EMA200 ke upar, sell sirf neeche
input bool   InpH4Filter        = false; // H4 direction bhi saath ho
input bool   InpDDThrottle      = true;  // V2: drawdown par AUTO lot chhota karo
input double InpDDMaxPercent    = 15.0;  // V2: itne % drawdown par multiplier zero
input double InpDailyLossPercent = 2.0;  // V2: roz balance ka itna % loss = AUTO band (0 = off)
input bool   InpKillSwitch      = false; // V2: true = AUTO bilkul band (kill switch)

//--- Panel object names
#define PFX        "KOCT_"
#define OBJ_BG     PFX "BG"
#define OBJ_TITLE  PFX "TITLE"
#define OBJ_SIGNAL PFX "SIGNAL"  // Big BUY SIDE / SELL SIDE / WAIT indication
#define OBJ_L1     PFX "L1"    // Bid / Ask
#define OBJ_L2     PFX "L2"    // Spread
#define OBJ_L3     PFX "L3"    // WMR converted
#define OBJ_L4     PFX "L4"    // Bulls / Bears
#define OBJ_L5     PFX "L5"    // EMA 21
#define OBJ_L6     PFX "L6"    // EMA 50
#define OBJ_L7     PFX "L7"    // EMA 200
#define OBJ_L8     PFX "L8"    // H4 bias
#define OBJ_L9     PFX "L9"    // Buy preview SL/TP
#define OBJ_L10    PFX "L10"   // Sell preview SL/TP
#define OBJ_L11    PFX "L11"   // Risk / reward $
#define OBJ_L12    PFX "L12"   // Note (widened / position)
#define OBJ_L13    PFX "L13"   // V2 risk: DD% / lot multiplier / kill
#define OBJ_BUY    PFX "BTN_BUY"
#define OBJ_SELL   PFX "BTN_SELL"
#define OBJ_CLOSE  PFX "BTN_CLOSE"
#define OBJ_AUTO   PFX "BTN_AUTO"
#define OBJ_STATUS PFX "STATUS"

//--- Indicator handles
int g_hWPR      = INVALID_HANDLE;
int g_hBulls    = INVALID_HANDLE;
int g_hBears    = INVALID_HANDLE;
int g_hEMA21    = INVALID_HANDLE;
int g_hEMA50    = INVALID_HANDLE;
int g_hEMA200   = INVALID_HANDLE;
int g_hEMAChart = INVALID_HANDLE;   // KingEMA companion indicator (coloured lines)
int g_hBullsH4  = INVALID_HANDLE;
int g_hBearsH4  = INVALID_HANDLE;

string g_lastAction = "Ready. DEMO par test karo pehle.";
ulong  g_lastRefresh = 0;
bool     g_autoTrade = false;      // runtime AUTO on/off (button ya input se)
int      g_signalSide = 0;         // 1 = BUY SIDE, -1 = SELL SIDE, 0 = WAIT
datetime g_lastAutoTime = 0;       // last AUTO entry time (cooldown)
double   g_wmrConv = 50.0;         // WMR 0-100 current
double   g_wmrPrev = 50.0;         // WMR 0-100 previous refresh
double   g_ema200Dist = 999.0;     // |price - EMA200| dollars
double   g_peakEquity = 0.0;       // V2: sab se unchi equity (drawdown ke liye)
double   g_ddPercent = 0.0;        // V2: peak se current drawdown %
double   g_lotMultiplier = 1.0;    // V2: AUTO lot multiplier m

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double NormalizePrice(double price)
  {
   return NormalizeDouble(price, _Digits);
  }

double NormalizeLot(double lot)
  {
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(minLot  <= 0.0) minLot  = stepLot;
   if(maxLot  <= 0.0) maxLot  = lot;
   lot = MathFloor(lot / stepLot) * stepLot;
   if(lot < minLot) lot = minLot;
   if(lot > maxLot) lot = maxLot;
   // volume digits from step
   int vdigits = 2;
   double s = stepLot;
   while(s < 1.0 && vdigits < 8) { s *= 10.0; if(s >= 1.0) break; vdigits++; }
   return NormalizeDouble(lot, vdigits);
  }

// V2 drawdown throttle (Grok Bot Trader lesson):
// m = max(0, 1 - DD / DDmax). Drawdown barhe to AUTO lot chhota,
// DDmax par m = 0. m < 0.2 ho to AUTO trade skip (CheckAutoTrade).
void UpdateDrawdown()
  {
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(equity > g_peakEquity) g_peakEquity = equity;
   g_ddPercent = 0.0;
   if(g_peakEquity > 0.0)
      g_ddPercent = MathMax(0.0, (g_peakEquity - equity) / g_peakEquity * 100.0);
   if(!InpDDThrottle || InpDDMaxPercent <= 0.0)
      g_lotMultiplier = 1.0;
   else
      g_lotMultiplier = MathMax(0.0, 1.0 - g_ddPercent / InpDDMaxPercent);
  }

// Minimum SL/TP distance the broker allows (stop level + freeze level)
double MinStopDistance()
  {
   long stopLevel   = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freezeLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   long lvl = MathMax(stopLevel, freezeLevel);
   double dist = (double)lvl * _Point;
   if(dist > 0.0) dist += _Point;   // small safety buffer
   return dist;
  }

// Effective SL / TP distances after broker minimum widening
void CalcDistances(double &slDist, double &tpDist, bool &widened)
  {
   double minDist = MinStopDistance();
   slDist = InpSLDollars;
   widened = false;
   if(slDist < minDist) { slDist = minDist; widened = true; }
   tpDist = slDist * InpTPRatio;
   if(tpDist < minDist) { tpDist = minDist; widened = true; }
  }

// Money value of a price distance for the chosen lot (account currency)
double MoneyForDistance(double dist, double lot)
  {
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickSize <= 0.0 || tickValue <= 0.0) return 0.0;
   return (dist / tickSize) * tickValue * lot;
  }

ENUM_ORDER_TYPE_FILLING DetectFilling()
  {
   long mode = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((mode & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) return ORDER_FILLING_IOC;
   if((mode & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK) return ORDER_FILLING_FOK;
   return ORDER_FILLING_RETURN;
  }

bool ReadIndicator(int handle, double &value)
  {
   if(handle == INVALID_HANDLE) return false;
   double buf[];
   if(CopyBuffer(handle, 0, 0, 1, buf) < 1) return false;
   value = buf[0];
   return (value != EMPTY_VALUE);
  }

int CountMyPositions()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
         count++;
     }
   return count;
  }

void SetStatus(string text)
  {
   g_lastAction = text;
   ObjectSetString(0, OBJ_STATUS, OBJPROP_TEXT, text);
   Print("KingOneClick: ", text);
  }

// Remove every chart copy of an indicator with this short name (no stacking)
void DeleteChartIndicatorByName(string name)
  {
   for(int i = 0; i < 10; i++)
     {
      if(ChartIndicatorGet(0, 0, name) == INVALID_HANDLE) break;
      if(!ChartIndicatorDelete(0, 0, name)) break;
     }
  }

// Draw EMA 21/50/200 lines. Preferred: KingEMA companion indicator
// (21=orange, 50=blue, 200=red). If it is not installed, fall back to
// adding the three built-in iMA handles (default MT5 colours).
void AddEMALinesToChart()
  {
   if(!InpShowEMALines) return;
   DeleteChartIndicatorByName("KingEMA(21,50,200)");
   DeleteChartIndicatorByName("King EMA21");
   DeleteChartIndicatorByName("King EMA50");
   DeleteChartIndicatorByName("King EMA200");

   g_hEMAChart = iCustom(_Symbol, PERIOD_CURRENT, "KingEMA", 21, 50, 200);
   if(g_hEMAChart != INVALID_HANDLE)
     {
      if(ChartIndicatorAdd(0, 0, g_hEMAChart))
        {
         Print("KingOneClick: EMA 21/50/200 lines added (KingEMA).");
         return;
        }
      Print("KingOneClick: KingEMA chart par add nahi hua, error ", GetLastError(),
            ". Built-in EMA lines laga raha hoon.");
      IndicatorRelease(g_hEMAChart);
      g_hEMAChart = INVALID_HANDLE;
     }
   else
     {
      Print("KingOneClick: KingEMA indicator nahi mila (Indicators folder me rakho). ",
            "Built-in EMA lines laga raha hoon.");
     }

   ChartIndicatorAdd(0, 0, g_hEMA21);
   ChartIndicatorAdd(0, 0, g_hEMA50);
   ChartIndicatorAdd(0, 0, g_hEMA200);
  }

void RemoveEMALinesFromChart()
  {
   DeleteChartIndicatorByName("KingEMA(21,50,200)");
   DeleteChartIndicatorByName("King EMA21");
   DeleteChartIndicatorByName("King EMA50");
   DeleteChartIndicatorByName("King EMA200");
  }

//+------------------------------------------------------------------+
//| Panel creation                                                   |
//+------------------------------------------------------------------+
void MakeLabel(string name, int x, int y, string text, color clr, int fontSize)
  {
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void MakeButton(string name, int x, int y, int w, int h, string text, color bg)
  {
   ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 14);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrBlack);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void CreatePanel()
  {
   int x = 10, y = 20, w = 340, h = 516;
   ObjectCreate(0, OBJ_BG, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_BGCOLOR, clrWhiteSmoke);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_BORDER_COLOR, clrGray);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, OBJ_BG, OBJPROP_HIDDEN, true);

   int lx = x + 12;
   MakeLabel(OBJ_TITLE, lx, y + 8,   "KING ONE-CLICK  (SL/TP auto)", clrBlack, 12);
   MakeLabel(OBJ_SIGNAL, lx, y + 32, "INDICATION: WAIT", clrGray, 14);
   ObjectSetString(0, OBJ_SIGNAL, OBJPROP_FONT, "Arial Bold");
   MakeLabel(OBJ_L1,    lx, y + 60,  "Bid/Ask: --",        clrBlack, 10);
   MakeLabel(OBJ_L2,    lx, y + 80,  "Spread: --",         clrBlack, 10);
   MakeLabel(OBJ_L3,    lx, y + 100,  "WMR(200) 0-100: --", clrBlack, 10);
   MakeLabel(OBJ_L4,    lx, y + 120,  "Bulls(13)/Bears(13): --", clrBlack, 10);
   MakeLabel(OBJ_L5,    lx, y + 140, "EMA21: --",          clrDarkOrange, 10);
   MakeLabel(OBJ_L6,    lx, y + 160, "EMA50: --",          clrBlue, 10);
   MakeLabel(OBJ_L7,    lx, y + 180, "EMA200: --",         clrRed, 10);
   MakeLabel(OBJ_L8,    lx, y + 200, "H4 bias: --",        clrBlack, 10);
   MakeLabel(OBJ_L9,    lx, y + 224, "BUY  SL/TP: --",     clrDarkGreen, 10);
   MakeLabel(OBJ_L10,   lx, y + 244, "SELL SL/TP: --",     clrDarkRed, 10);
   MakeLabel(OBJ_L11,   lx, y + 264, "Risk/Reward: --",    clrBlack, 10);
   MakeLabel(OBJ_L12,   lx, y + 284, "",                   clrDarkOrange, 9);
   MakeLabel(OBJ_L13,   lx, y + 302, "Risk V2: DD --  lot x--  Kill OFF", clrDarkRed, 9);

   MakeButton(OBJ_BUY,   lx,       y + 324, 154, 48, "BUY",   clrForestGreen);
   MakeButton(OBJ_SELL,  lx + 162, y + 324, 154, 48, "SELL",  clrFireBrick);
   MakeButton(OBJ_CLOSE, lx,       y + 380, 154, 38, "CLOSE", clrDarkOrange);
   MakeButton(OBJ_AUTO,  lx + 162, y + 380, 154, 38,
              g_autoTrade ? "AUTO: ON" : "AUTO: OFF",
              g_autoTrade ? clrForestGreen : clrGray);

   MakeLabel(OBJ_STATUS, lx, y + 426, g_lastAction, clrNavy, 9);
   MakeLabel(PFX "AUTONOTE", lx, y + 446,
             "AUTO ON = indication par khud trade (demo/backtest)",
             clrGray, 8);
   ChartRedraw();
  }

void DeletePanel()
  {
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Panel refresh (live readings + SL/TP preview before clicking)    |
//+------------------------------------------------------------------+
void RefreshPanel()
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;
   double bid = tick.bid, ask = tick.ask;
   double spread = ask - bid;

   ObjectSetString(0, OBJ_L1, OBJPROP_TEXT,
      StringFormat("Bid %s   Ask %s", DoubleToString(bid, _Digits), DoubleToString(ask, _Digits)));

   string spreadNote = (spread > InpMaxSpread) ? "  TOO WIDE - trade blocked" : "  OK";
   ObjectSetString(0, OBJ_L2, OBJPROP_TEXT,
      StringFormat("Spread $%s (max $%s)%s",
                   DoubleToString(spread, 2), DoubleToString(InpMaxSpread, 2), spreadNote));
   ObjectSetInteger(0, OBJ_L2, OBJPROP_COLOR, (spread > InpMaxSpread) ? clrRed : clrBlack);

   // WMR(200) converted to 0-100
   double wpr;
   if(ReadIndicator(g_hWPR, wpr))
     {
      double conv = 100.0 - MathAbs(wpr);
      if(conv < 0.0) conv = 0.0;
      if(conv > 100.0) conv = 100.0;
      g_wmrPrev = g_wmrConv;
      g_wmrConv = conv;
      string zone = "middle";
      if(conv <= 20.0) zone = "fallen a lot (bounce zone)";
      else if(conv >= 80.0) zone = "risen a lot (bounce zone)";
      ObjectSetString(0, OBJ_L3, OBJPROP_TEXT,
         StringFormat("WMR(200) 0-100: %s  (%s)", DoubleToString(conv, 1), zone));
     }

   // Bulls / Bears, sign ignored - bigger absolute number wins
   double bulls = 0.0, bears = 0.0;
   bool haveBB = (ReadIndicator(g_hBulls, bulls) && ReadIndicator(g_hBears, bears));
   if(haveBB)
     {
      string bigger = "equal";
      if(MathAbs(bulls) > MathAbs(bears)) bigger = "BUYERS bigger";
      else if(MathAbs(bears) > MathAbs(bulls)) bigger = "SELLERS bigger";
      ObjectSetString(0, OBJ_L4, OBJPROP_TEXT,
         StringFormat("Bulls(13) %s  Bears(13) %s  -> %s",
                      DoubleToString(bulls, 2), DoubleToString(bears, 2), bigger));
     }

   // EMA 21 / 50 / 200 values + price distance from each
   double ema21, ema50, ema200;
   if(ReadIndicator(g_hEMA21, ema21))
      ObjectSetString(0, OBJ_L5, OBJPROP_TEXT,
         StringFormat("EMA21  %s   price $%s %s",
                      DoubleToString(ema21, _Digits),
                      DoubleToString(MathAbs(bid - ema21), 2),
                      (bid >= ema21) ? "above" : "below"));
   if(ReadIndicator(g_hEMA50, ema50))
      ObjectSetString(0, OBJ_L6, OBJPROP_TEXT,
         StringFormat("EMA50  %s   price $%s %s",
                      DoubleToString(ema50, _Digits),
                      DoubleToString(MathAbs(bid - ema50), 2),
                      (bid >= ema50) ? "above" : "below"));
   if(ReadIndicator(g_hEMA200, ema200))
     {
      g_ema200Dist = MathAbs(bid - ema200);
      ObjectSetString(0, OBJ_L7, OBJPROP_TEXT,
         StringFormat("EMA200 %s   price $%s %s",
                      DoubleToString(ema200, _Digits),
                      DoubleToString(MathAbs(bid - ema200), 2),
                      (bid >= ema200) ? "above" : "below"));
     }

   // H4 bias
   double hb = 0.0, hs = 0.0;
   bool haveH4 = (ReadIndicator(g_hBullsH4, hb) && ReadIndicator(g_hBearsH4, hs));
   if(haveH4)
     {
      string bias = "MIXED - wait";
      if(hb > 0.0 && MathAbs(hb) > MathAbs(hs)) bias = "BUY side";
      else if(hs < 0.0 && MathAbs(hs) > MathAbs(hb)) bias = "SELL side";
      ObjectSetString(0, OBJ_L8, OBJPROP_TEXT,
         StringFormat("H4 bias: %s  (Bulls %s / Bears %s)",
                      bias, DoubleToString(hb, 2), DoubleToString(hs, 2)));
     }

   // Big indication: H4 direction AND current Bulls/Bears must agree.
   // Indication only - it never opens a trade by itself.
   string signal = "INDICATION: WAIT";
   color signalClr = clrGray;
   g_signalSide = 0;
   if(haveBB && haveH4)
     {
      if(hb > 0.0 && MathAbs(hb) > MathAbs(hs) && MathAbs(bulls) > MathAbs(bears))
        { signal = "INDICATION: BUY SIDE ^"; signalClr = clrForestGreen; g_signalSide = 1; }
      else if(hs < 0.0 && MathAbs(hs) > MathAbs(hb) && MathAbs(bears) > MathAbs(bulls))
        { signal = "INDICATION: SELL SIDE v"; signalClr = clrFireBrick; g_signalSide = -1; }
     }
   ObjectSetString(0, OBJ_SIGNAL, OBJPROP_TEXT, signal);
   ObjectSetInteger(0, OBJ_SIGNAL, OBJPROP_COLOR, signalClr);

   // SL/TP preview for both sides, before clicking
   double slDist, tpDist;
   bool widened;
   CalcDistances(slDist, tpDist, widened);
   double lot = NormalizeLot(InpLot);

   ObjectSetString(0, OBJ_L9, OBJPROP_TEXT,
      StringFormat("BUY  @%s  SL %s  TP %s",
                   DoubleToString(ask, _Digits),
                   DoubleToString(NormalizePrice(ask - slDist), _Digits),
                   DoubleToString(NormalizePrice(ask + tpDist), _Digits)));
   ObjectSetString(0, OBJ_L10, OBJPROP_TEXT,
      StringFormat("SELL @%s  SL %s  TP %s",
                   DoubleToString(bid, _Digits),
                   DoubleToString(NormalizePrice(bid + slDist), _Digits),
                   DoubleToString(NormalizePrice(bid - tpDist), _Digits)));

   ObjectSetString(0, OBJ_L11, OBJPROP_TEXT,
      StringFormat("Lot %s   Risk ~$%s   Reward ~$%s",
                   DoubleToString(lot, 2),
                   DoubleToString(MoneyForDistance(slDist, lot), 2),
                   DoubleToString(MoneyForDistance(tpDist, lot), 2)));

   string note = "";
   if(widened)
      note = StringFormat("Note: broker minimum ki wajah se SL $%s tak barhaya gaya.",
                          DoubleToString(slDist, 2));
   int open = CountMyPositions();
   if(open > 0)
      note = note + StringFormat("  Open trade: %d", open);
   ObjectSetString(0, OBJ_L12, OBJPROP_TEXT, note);

   UpdateDrawdown();
   ObjectSetString(0, OBJ_L13, OBJPROP_TEXT,
      StringFormat("Risk V2: DD %s%%  AUTO lot x%s  Kill %s",
                   DoubleToString(g_ddPercent, 1),
                   DoubleToString(g_lotMultiplier, 2),
                   InpKillSwitch ? "ON - AUTO band" : "OFF"));
   ObjectSetInteger(0, OBJ_L13, OBJPROP_COLOR,
                    (InpKillSwitch || g_lotMultiplier < 0.2) ? clrRed : clrDarkRed);

   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Trading actions (user click only)                                |
//+------------------------------------------------------------------+
void OpenTrade(bool isBuy, bool quick = false, double lotOverride = 0.0)
  {
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
     {
      SetStatus("Algo Trading OFF hai. Upar wala Algo Trading button ON karo.");
      return;
     }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
     {
      SetStatus("Price nahi mila. Dobara try karo.");
      return;
     }
   double spread = tick.ask - tick.bid;
   if(spread > InpMaxSpread)
     {
      SetStatus(StringFormat("Trade blocked: spread $%s, max $%s se zyada hai.",
                             DoubleToString(spread, 2), DoubleToString(InpMaxSpread, 2)));
      return;
     }
   if(InpOneTradeOnly && CountMyPositions() > 0)
     {
      SetStatus("Trade blocked: ek trade pehle se open hai (OneTradeOnly ON).");
      return;
     }

   double slDist, tpDist;
   bool widened;
   CalcDistances(slDist, tpDist, widened);
   double lot = NormalizeLot(lotOverride > 0.0 ? lotOverride : InpLot);

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action    = TRADE_ACTION_DEAL;
   req.symbol    = _Symbol;
   req.volume    = lot;
   req.magic     = InpMagic;
   req.deviation = 20;                 // max slippage in points
   req.type_filling = DetectFilling();
   req.comment   = "KingOneClick";

   if(isBuy)
     {
      req.type  = ORDER_TYPE_BUY;
      req.price = NormalizePrice(tick.ask);
      req.sl    = NormalizePrice(tick.ask - slDist);
      req.tp    = NormalizePrice(tick.ask + tpDist);
      if(quick)
        {
         if(InpAutoQuickNoSL) req.sl = 0.0;
         req.tp = NormalizePrice(tick.ask + InpAutoQuickTP);
        }
     }
   else
     {
      req.type  = ORDER_TYPE_SELL;
      req.price = NormalizePrice(tick.bid);
      req.sl    = NormalizePrice(tick.bid + slDist);
      req.tp    = NormalizePrice(tick.bid - tpDist);
      if(quick)
        {
         if(InpAutoQuickNoSL) req.sl = 0.0;
         req.tp = NormalizePrice(tick.bid - InpAutoQuickTP);
        }
     }

   if(!OrderSend(req, res))
     {
      SetStatus(StringFormat("Order fail. Retcode %u: %s", res.retcode, res.comment));
      return;
     }
   if(res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL ||
      res.retcode == TRADE_RETCODE_PLACED)
     {
      SetStatus(StringFormat("%s open. Lot %s @%s  SL %s  TP %s%s",
                             isBuy ? "BUY" : "SELL",
                             DoubleToString(lot, 2),
                             DoubleToString(res.price, _Digits),
                             DoubleToString(req.sl, _Digits),
                             DoubleToString(req.tp, _Digits),
                             widened ? " (SL broker minimum tak barhaya)" : ""));
     }
   else
     {
      SetStatus(StringFormat("Order reject. Retcode %u: %s", res.retcode, res.comment));
     }
   RefreshPanel();
  }

void CloseMyPositions(string reason)
  {
   int closed = 0, failed = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long   posType = PositionGetInteger(POSITION_TYPE);
      double volume  = PositionGetDouble(POSITION_VOLUME);

      MqlTick tick;
      if(!SymbolInfoTick(_Symbol, tick)) { failed++; continue; }

      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);
      req.action       = TRADE_ACTION_DEAL;
      req.symbol       = _Symbol;
      req.position     = ticket;
      req.volume       = volume;
      req.magic        = InpMagic;
      req.deviation    = 20;
      req.type_filling = DetectFilling();
      req.comment      = "KingOneClick close";
      if(posType == POSITION_TYPE_BUY)
        {
         req.type  = ORDER_TYPE_SELL;
         req.price = NormalizePrice(tick.bid);
        }
      else
        {
         req.type  = ORDER_TYPE_BUY;
         req.price = NormalizePrice(tick.ask);
        }

      if(OrderSend(req, res) &&
         (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL))
         closed++;
      else
        {
         failed++;
         Print("KingOneClick close fail ticket ", ticket, " retcode ", res.retcode, " ", res.comment);
        }
     }

   if(closed == 0 && failed == 0)
      SetStatus("Close: koi open trade nahi hai is tool ki.");
   else
      SetStatus(StringFormat("Close (%s): %d band, %d fail.", reason, closed, failed));
   RefreshPanel();
  }

// Auto-close timer check (only when InpAutoCloseSec > 0)
void CheckAutoClose()
  {
   int closeSec = InpAutoCloseSec;
   if(g_autoTrade && InpAutoQuickCloseSec > 0)
      closeSec = (closeSec > 0) ? MathMin(closeSec, InpAutoQuickCloseSec)
                                : InpAutoQuickCloseSec;
   if(closeSec <= 0) return;
   datetime now = TimeCurrent();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
      if(now - openTime >= closeSec)
        {
         CloseMyPositions(StringFormat("auto %d sec", closeSec));
         return;
        }
     }
  }

// Trailing stop (only when InpTrailDollars > 0). Starts only after
// price has moved in profit by more than the trailing distance, then
// keeps SL that distance behind price. TP is left unchanged.
void CheckTrailing()
  {
   if(InpTrailDollars <= 0.0) return;
   double minDist = MinStopDistance();
   if(InpTrailDollars < minDist) return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      long posType = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      double newSL = 0.0;
      if(posType == POSITION_TYPE_BUY && tick.bid - openPrice > InpTrailDollars)
         newSL = NormalizePrice(tick.bid - InpTrailDollars);
      else if(posType == POSITION_TYPE_SELL && openPrice - tick.ask > InpTrailDollars)
         newSL = NormalizePrice(tick.ask + InpTrailDollars);
      else
         continue;
      bool improves = (posType == POSITION_TYPE_BUY)
                      ? (curSL <= 0.0 || newSL > curSL + 0.05)
                      : (curSL <= 0.0 || newSL < curSL - 0.05);
      if(!improves) continue;
      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);
      req.action   = TRADE_ACTION_SLTP;
      req.symbol   = _Symbol;
      req.position = ticket;
      req.sl       = newSL;
      req.tp       = curTP;
      req.magic    = InpMagic;
      if(OrderSend(req, res))
         Print("KingOneClick trailing SL moved to ", DoubleToString(newSL, _Digits));
      else
         Print("KingOneClick trailing fail ticket ", ticket,
               " retcode ", res.retcode, " ", res.comment);
     }
  }

// AUTO mode: indication BUY/SELL SIDE ho to khud trade kholo.
// Guards: ek waqt me ek trade, cooldown, spread check OpenTrade me hai.
// Exit SL/TP se hoga (ya auto-close/trailing agar on hon).
int ComputeSignalSide()
  {
   double bulls, bears, hb, hs;
   if(!ReadIndicator(g_hBulls, bulls)) return 0;
   if(!ReadIndicator(g_hBears, bears)) return 0;
   if(!ReadIndicator(g_hBullsH4, hb)) return 0;
   if(!ReadIndicator(g_hBearsH4, hs)) return 0;
   if(hb > 0.0 && MathAbs(hb) > MathAbs(hs) && MathAbs(bulls) > MathAbs(bears))
      return 1;
   if(hs < 0.0 && MathAbs(hs) > MathAbs(hb) && MathAbs(bears) > MathAbs(bulls))
      return -1;
   return 0;
  }

// AUTO Godzilla side: sirf current timeframe ke Bulls/Bears.
// H4 wali shart AUTO me NAHI hai (King ne Godzilla rules me H4 nahi kaha tha;
// bounce aksar H4 ke khilaf hota hai, H4 shart use rok deti thi).
// Panel ki indication pehle jaisi hi hai, us me H4 ab bhi dikhta hai.
int ComputeAutoSide()
  {
   double bulls, bears;
   if(!ReadIndicator(g_hBulls, bulls)) return 0;
   if(!ReadIndicator(g_hBears, bears)) return 0;
   if(MathAbs(bulls) > MathAbs(bears)) return 1;
   if(MathAbs(bears) > MathAbs(bulls)) return -1;
   return 0;
  }

double TodayPnL()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime dayStart = StructToTime(dt);
   if(!HistorySelect(dayStart, TimeCurrent())) return 0.0;
   double pnl = 0.0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;
      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetInteger(ticket, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
      pnl += HistoryDealGetDouble(ticket, DEAL_PROFIT)
           + HistoryDealGetDouble(ticket, DEAL_SWAP)
           + HistoryDealGetDouble(ticket, DEAL_COMMISSION);
     }
   return pnl;
  }

void CheckAutoTrade()
  {
   if(!g_autoTrade) return;
   if(InpKillSwitch) return;   // V2 kill switch: AUTO bilkul band
   UpdateDrawdown();
   if(InpDDThrottle && g_lotMultiplier < 0.2)
      return;   // V2: drawdown zyada, AUTO skip jab tak equity sambhle
   double todayPnl = TodayPnL();
   if(InpDailyLossLimit > 0.0 && todayPnl <= -InpDailyLossLimit)
      return;   // aaj ka loss limit pura, kal phir shuru
   if(InpDailyLossPercent > 0.0)
     {
      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      if(balance > 0.0 && todayPnl <= -balance * InpDailyLossPercent / 100.0)
         return;   // V2: roz ka % loss pura, aaj AUTO band
     }
   // Tester me panel refresh real-time throttle se ruk jata hai,
   // is liye signal seedha indicators se parho, har tick.
   g_signalSide = ComputeAutoSide();
   double wpr, ema200;
   if(ReadIndicator(g_hWPR, wpr))
     {
      double conv = 100.0 - MathAbs(wpr);
      if(conv < 0.0) conv = 0.0;
      if(conv > 100.0) conv = 100.0;
      g_wmrPrev = g_wmrConv;
      g_wmrConv = conv;
     }
   MqlTick tickNow;
   if(SymbolInfoTick(_Symbol, tickNow) && ReadIndicator(g_hEMA200, ema200))
      g_ema200Dist = MathAbs(tickNow.bid - ema200);
   if(g_signalSide == 0) return;
   if(CountMyPositions() > 0) return;
   if(InpEMA200SideFilter)
     {
      double ema200f;
      MqlTick tickF;
      if(!SymbolInfoTick(_Symbol, tickF)) return;
      if(!ReadIndicator(g_hEMA200, ema200f)) return;
      if(g_signalSide > 0 && tickF.bid < ema200f) return;
      if(g_signalSide < 0 && tickF.bid > ema200f) return;
     }
   if(InpH4Filter)
     {
      double hb, hs;
      if(!ReadIndicator(g_hBullsH4, hb)) return;
      if(!ReadIndicator(g_hBearsH4, hs)) return;
      if(g_signalSide > 0 && !(hb > 0.0 && MathAbs(hb) > MathAbs(hs))) return;
      if(g_signalSide < 0 && !(hs < 0.0 && MathAbs(hs) > MathAbs(hb))) return;
     }
   if(InpAutoBounceFilter)
     {
      // King ke Godzilla rules:
      // 1) Bulls/Bears me ek side wazeh strong ho (ratio se).
      // 2) WMR extreme (0 ya 99 ke qareeb) se reverse ho raha ho.
      double bulls, bears;
      if(!ReadIndicator(g_hBulls, bulls)) return;
      if(!ReadIndicator(g_hBears, bears)) return;
      if(g_signalSide > 0)
        {
         if(MathAbs(bulls) < MathAbs(bears) * InpAutoStrengthRatio) return;
         if(g_wmrConv > InpAutoWMRZone) return;
         if(g_wmrConv < g_wmrPrev) return;   // abhi gir raha hai
        }
      else
        {
         if(MathAbs(bears) < MathAbs(bulls) * InpAutoStrengthRatio) return;
         if(g_wmrConv < 100.0 - InpAutoWMRZone) return;
         if(g_wmrConv > g_wmrPrev) return;   // abhi charh raha hai
        }
     }
   datetime now = TimeCurrent();
   if(g_lastAutoTime > 0 && now - g_lastAutoTime < InpAutoCooldownSec) return;
   g_lastAutoTime = now;
   double autoLot = NormalizeLot(InpLot * g_lotMultiplier);  // min lot se neeche nahi
   Print("KingOneClick AUTO entry: ", g_signalSide > 0 ? "BUY" : "SELL",
         " indication par. DD ", DoubleToString(g_ddPercent, 1),
         "% lot x", DoubleToString(g_lotMultiplier, 2),
         " lot ", DoubleToString(autoLot, 2));
   OpenTrade(g_signalSide > 0, true, autoLot);   // Godzilla quick trade
  }

//+------------------------------------------------------------------+
//| Expert lifecycle                                                 |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpDDMaxPercent < 0.0 || InpDailyLossPercent < 0.0)
     {
      Print("KingOneClick V2: DD max % aur daily loss % negative nahi ho sakte.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpLot <= 0.0 || InpSLDollars <= 0.0 || InpTPRatio <= 0.0)
     {
      Print("KingOneClick: Lot, SL aur TP ratio zero se baray honay chahiye.");
      return INIT_PARAMETERS_INCORRECT;
     }

   g_hWPR     = iWPR(_Symbol, PERIOD_CURRENT, 200);
   g_hBulls   = iBullsPower(_Symbol, PERIOD_CURRENT, 13);
   g_hBears   = iBearsPower(_Symbol, PERIOD_CURRENT, 13);
   g_hEMA21   = iMA(_Symbol, PERIOD_CURRENT, 21,  0, MODE_EMA, PRICE_CLOSE);
   g_hEMA50   = iMA(_Symbol, PERIOD_CURRENT, 50,  0, MODE_EMA, PRICE_CLOSE);
   g_hEMA200  = iMA(_Symbol, PERIOD_CURRENT, 200, 0, MODE_EMA, PRICE_CLOSE);
   g_hBullsH4 = iBullsPower(_Symbol, PERIOD_H4, 13);
   g_hBearsH4 = iBearsPower(_Symbol, PERIOD_H4, 13);

   if(g_hWPR == INVALID_HANDLE || g_hBulls == INVALID_HANDLE || g_hBears == INVALID_HANDLE ||
      g_hEMA21 == INVALID_HANDLE || g_hEMA50 == INVALID_HANDLE || g_hEMA200 == INVALID_HANDLE ||
      g_hBullsH4 == INVALID_HANDLE || g_hBearsH4 == INVALID_HANDLE)
     {
      Print("KingOneClick: indicator handle nahi bana. Error ", GetLastError());
      return INIT_FAILED;
     }

   g_autoTrade = InpAutoTrade;
   g_peakEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   UpdateDrawdown();
   AddEMALinesToChart();
   CreatePanel();
   RefreshPanel();
   EventSetMillisecondTimer(250);
   Print("KingOneClick ready on ", _Symbol, ". Lot ", NormalizeLot(InpLot),
         ", SL $", InpSLDollars, ", TP ratio ", InpTPRatio,
         ", auto-close ", InpAutoCloseSec, " sec (0 = off).");
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   RemoveEMALinesFromChart();
   DeletePanel();
   if(g_hWPR     != INVALID_HANDLE) IndicatorRelease(g_hWPR);
   if(g_hBulls   != INVALID_HANDLE) IndicatorRelease(g_hBulls);
   if(g_hBears   != INVALID_HANDLE) IndicatorRelease(g_hBears);
   if(g_hEMA21   != INVALID_HANDLE) IndicatorRelease(g_hEMA21);
   if(g_hEMA50   != INVALID_HANDLE) IndicatorRelease(g_hEMA50);
   if(g_hEMA200  != INVALID_HANDLE) IndicatorRelease(g_hEMA200);
   if(g_hEMAChart != INVALID_HANDLE) IndicatorRelease(g_hEMAChart);
   if(g_hBullsH4 != INVALID_HANDLE) IndicatorRelease(g_hBullsH4);
   if(g_hBearsH4 != INVALID_HANDLE) IndicatorRelease(g_hBearsH4);
  }

void OnTick()
  {
   CheckTrailing();
   CheckAutoClose();
   ulong now = GetTickCount64();
   if(now - g_lastRefresh >= 200)
     {
      g_lastRefresh = now;
      RefreshPanel();
     }
   CheckAutoTrade();
  }

void OnTimer()
  {
   CheckTrailing();
   CheckAutoClose();
   ulong now = GetTickCount64();
   if(now - g_lastRefresh >= 500)
     {
      g_lastRefresh = now;
      RefreshPanel();
     }
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(sparam == OBJ_BUY)
     {
      ObjectSetInteger(0, OBJ_BUY, OBJPROP_STATE, false);
      OpenTrade(true);
     }
   else if(sparam == OBJ_SELL)
     {
      ObjectSetInteger(0, OBJ_SELL, OBJPROP_STATE, false);
      OpenTrade(false);
     }
   else if(sparam == OBJ_CLOSE)
     {
      ObjectSetInteger(0, OBJ_CLOSE, OBJPROP_STATE, false);
      CloseMyPositions("button");
     }
   else if(sparam == OBJ_AUTO)
     {
      ObjectSetInteger(0, OBJ_AUTO, OBJPROP_STATE, false);
      g_autoTrade = !g_autoTrade;
      ObjectSetString(0, OBJ_AUTO, OBJPROP_TEXT,
                      g_autoTrade ? "AUTO: ON" : "AUTO: OFF");
      ObjectSetInteger(0, OBJ_AUTO, OBJPROP_BGCOLOR,
                       g_autoTrade ? clrForestGreen : clrGray);
      SetStatus(g_autoTrade
                ? "AUTO ON: indication par khud trade lagegi (demo/backtest)."
                : "AUTO OFF: sirf button se trade lagegi.");
      ChartRedraw();
     }
  }
//+------------------------------------------------------------------+
