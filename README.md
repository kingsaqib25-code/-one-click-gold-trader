# 👑 King Open Trade — Binance Futures Terminal by King Saqib

**🌐 Live: [king-footprint-live.vercel.app/opentick.html](https://king-footprint-live.vercel.app/opentick.html)** · X: [@CryptoGambler0](https://x.com/CryptoGambler0)

Paper **$100** balance, real Binance USD-M Futures live data (mark price, funding, bid/ask) — kuch fake nahi. Maker 0.02% / taker 0.05% fees, initial + maintenance margin, liquidation price, break-even, funding settlement, Cross/Isolated, 1–20x leverage, Market/Limit/Stop orders, Post Only / Reduce Only, live Binance filters (step/min notional). Sath me footprint BUY/SPOOF/SELL, CVD, Bulls/Bears + WMR probability bar, order block, FVG, VPVR. Real account abhi connected nahi — paper pehle, API secret browser me kabhi nahi. Based on OpenTick (MIT) by @RitOnchain.

---

# 👑 One Click Gold Trader — Free MT5 Gold (XAUUSD) Expert Advisor by King Saqib

**🌐 Live demo: [king-footprint-live.vercel.app](https://king-footprint-live.vercel.app)** — live footprint V2, adjustable window, order-book spoof bar, sound alerts. No install, opens in browser.

A free, open-source MetaTrader 5 Expert Advisor for gold (XAUUSD), built around a simple idea: **catch the bounce, get in and out fast, and never trade without a stop loss.**

It combines a one-click manual trading panel with an optional AUTO mode you can backtest yourself. No martingale, no grid, no averaging down.

![Platform](https://img.shields.io/badge/MetaTrader-5-blue) ![Symbol](https://img.shields.io/badge/XAUUSD-Gold-yellow) ![License](https://img.shields.io/badge/License-MIT-green)

## ✨ Features

- **One-click BUY / SELL / CLOSE** panel with stop loss and take profit attached automatically
- **Live indication line** — BUY SIDE / SELL SIDE / WAIT from H4 bias + Bulls/Bears power
- **Williams %R (200)** shown as a simple 0–100 number (no confusing minus signs)
- **Bulls Power / Bears Power (13)** with the stronger side named for you
- **EMA 21 / 50 / 200** colored lines on the chart (orange / blue / red)
- **AUTO mode (default OFF)** for backtesting: bounce entries when WMR turns from an extreme zone and one side is clearly stronger
- **Daily loss limit**, spread guard, one-trade-only guard, cooldown between trades
- Optional trailing stop and auto-close timer
- Broker stop/freeze levels respected automatically

## 🧭 How it works

Signal, risk and execution are kept separate — no part approves its own work:

```mermaid
flowchart LR
    A[Signal: WMR 0-100 + Bulls/Bears + EMA200 side] --> B{Risk gate}
    B -->|spread ok, one trade, cooldown| C[Execution: SL/TP attached]
    B -->|daily loss limit hit| D[No trade today]
    E[V2 drawdown throttle: lot shrinks as DD grows] --> B
    F[V2 kill switch] --> B
```

- **Signal** only says BUY SIDE / SELL SIDE / WAIT. It never trades by itself in manual mode.
- **Risk gate** checks spread, one-trade-only, cooldown, daily loss limit ($ and V2 % of balance).
- **V2 (`Experts/KingOneClickTraderV2.mq5`, separate file, original untouched):** drawdown throttle — lot multiplier `m = max(0, 1 - DD/DDmax)`, default DDmax 15%; below `m < 0.2` AUTO skips; daily loss 2% of balance stops AUTO that day; kill-switch input stops AUTO completely. Panel shows DD%, multiplier and kill state. AUTO still OFF by default. Note: at 0.01 lot the broker minimum lot means the throttle mainly bites on larger lots and via the m<0.2 skip.
- **Execution** opens the market order with SL + TP in the same request.

## 📊 Backtest results (MetaQuotes-Demo, XAUUSD M15, $100, 0.01 lot)

| Period | Trades | Win % | Net profit | Worst drawdown |
| --- | --- | --- | --- | --- |
| Sep–Dec 2026 (3 months) | 1,067 | 36.5% | **+$95.75** | $65.98 |
| 1 year | 6,748 | 36.1% | **+$487.70** | 53.4% |

Honest note: the profit is real in backtests, but the drawdown is deep. That is exactly why AUTO is OFF by default and why you should demo-test first. Past backtest results do not guarantee future performance.

Best settings found so far: **M15, WMR zone 30/70, strength ratio 1.5, SL $1, TP $2, cooldown 300s, lot 0.01.**

## 📸 Screenshots

**1-year backtest:**

![1-year backtest](screenshots/backtest-1-year.png)

**3-month backtest:**

![3-month backtest](screenshots/backtest-3-months.png)

**Recommended inputs:**

![Inputs](screenshots/inputs-settings.png)

## 🚀 Install

**Install in one message** — send this to your AI assistant / developer:

```
Install https://github.com/kingsaqib25-code/-one-click-gold-trader into my MT5: Experts file to MQL5/Experts, Indicators to MQL5/Indicators, compile with F7, AUTO stays OFF, demo first.
```

Manual install:
1. Download this repo (green **Code** button → **Download ZIP**).
2. In MT5: **File → Open Data Folder → MQL5**.
3. Copy `Experts/KingOneClickTrader.mq5` into the **Experts** folder.
4. Copy `Indicators/KingEMA.mq5` and `Indicators/KingFootprint.mq5` into the **Indicators** folder.
5. Open MetaEditor (F4), open each file, press **F7** to compile. You should see 0 errors.
6. Drag **KingOneClickTrader** from the Navigator onto an XAUUSD chart, tick **Allow Algo Trading**, and turn the top **Algo Trading** button ON.

## 🧪 Backtest it yourself

1. Open **Strategy Tester** (Ctrl+R).
2. Expert: `KingOneClickTrader`, Symbol: `XAUUSD`, Period: `M15`.
3. Modelling: **Every tick**, Deposit: `100`.
4. In **Inputs**, set `InpAutoTrade = true`.
5. Press **Start** and check the **Backtest** tab: total trades, win %, net profit, and drawdown.

## ⚙️ Main inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `InpLot` | 0.01 | Lot size |
| `InpSLDollars` | 1.0 | Stop loss distance in dollars of price move |
| `InpTPRatio` | 2.0 | Take profit = SL × ratio |
| `InpAutoTrade` | false | AUTO mode on/off |
| `InpAutoWMRZone` | 30 | Buy zone WMR ≤ 30, sell zone WMR ≥ 70 |
| `InpAutoStrengthRatio` | 1.5 | Strong side must be 1.5× the weak side |
| `InpDailyLossLimit` | 5.0 | Stop trading for the day after this loss |
| `InpEMA200SideFilter` | true | Buy only above EMA200, sell only below |
| `InpDDThrottle` (V2) | true | Shrink AUTO lot as drawdown grows |
| `InpDDMaxPercent` (V2) | 15 | Drawdown % where lot multiplier reaches zero |
| `InpDailyLossPercent` (V2) | 2 | Daily loss % of balance that stops AUTO |
| `InpKillSwitch` (V2) | false | true = AUTO completely off |

## 👣 King Footprint — how to read it (do not make this mistake)

The footprint page shows **real traded buy/sell volume inside each candle** (Binance public data, no API key, no account).

![Footprint BTC 5m](screenshots/footprint-btc-5m.png)

**How to read it:**

- Left red box = SELL (bid) value at that price. Right green box = BUY (ask) value.
- Bigger number = stronger side at that price. Yellow row = POC, the price with the most trading.
- Orange MAX tag = the single biggest buy/sell block in the visible candles.
- **Verdict** (BUYING STRONG / SELLING STRONG / BOTH EQUAL — WAIT) is the live candle's aggressive buy/sell %.
- **Bulls vs Bears** is the bigger trend: candle high/low versus EMA 13.

![Buying strong but bears trend](screenshots/footprint-buying-strong.png)

⚠️ **The common mistake:** Verdict can say BUYING STRONG while Bears are 93% strong. That is not reversed data. The verdict is the current candle bouncing up; Bulls/Bears is the bigger trend still pointing down. A bounce inside a downtrend is not a reversal.

![Both agree](screenshots/footprint-bulls-strong.png)

✅ **Strong signal:** when Verdict and Bulls/Bears agree on the same side. When they disagree, wait or trade small with a stop loss.

![Selling strong, both agree](screenshots/footprint-selling-strong.png)

**Confirmed signal example:** Verdict SELLING STRONG (sell 74%), Bears strong 76%, CVD falling fast, max block is a SELL block. Everything agrees, and price moved down quickly. This is the kind of confirmation to wait for.

![Absorption buy example](screenshots/footprint-absorption-buy.png)

**Absorption example:** price fell to the low, sell blocks were huge ($2.88M max sell block), but price stopped falling and bounced. Verdict flipped to BUYING STRONG (buy 62.9%), Bulls strong 82%, and the page flagged ABSORPTION at low. Sellers sold heavily but buyers absorbed it. That bounce is the trade, with a stop loss below the low.

![Sell sound alert example](screenshots/footprint-sell-sound-95.png)

**Sound alert example:** sell 95.6%, Bears strong 95%, CVD -98.9 and falling. Past the 85% confirmation line, the page played the SELL voice alert with beeps and vibration. That is the moment to look, decide, and act fast — or skip if your stop loss is not ready.


## 📖 Live case study — 21 December 2026, 01:35–01:44 PKT (BTCUSDT 1m)

Real screenshots, real seconds. This is exactly how the tool behaved live.

### 01:35:00 — Confirmed SELL
Verdict SELLING STRONG (sell 74%), Bears strong 76%, CVD falling, max block SELL. Everything agreed, price moved down quickly.

### 01:37:45 — Absorption, bounce up
Price fell to the low, a $2.88M sell block hit, but price stopped falling. Verdict flipped BUYING STRONG (buy 62.9%), Bulls strong 82%, page flagged **ABSORPTION at low**. Sellers sold heavily, buyers absorbed it.

### 01:39:40 — SELL sound alert
Sell 95.6%, Bears strong 95%, CVD -98.9. Past the 85% confirmation line, the page played the **SELL** voice alert with beeps and vibration.

### 01:42:15 — SELL sound again
Sell 98.0%, Bears strong 85%, CVD -143.55. Same downtrend continuing. Lesson: repeated alerts in one trend are the same move, not new trades. Do not chase every alert.

### 01:43:00 — WAIT, absorption forming
New candle, verdict BOTH EQUAL — WAIT, Bears still 87%, **ABSORPTION at low** flagged. No CLOSE sound yet because the sell signal had not weakened.

![Wait absorption](screenshots/footprint-wait-absorption.png)

### 01:44:37 — CLOSE TRADE sound
Buyers took over: buy 90.0%, verdict BUYING STRONG, absorption confirmed. The sell signal flipped, so the page played **CLOSE TRADE**.

![Close trade sound](screenshots/footprint-close-trade-sound.png)

**The full sequence:** SELL alert → trend continues → absorption at the low → buyers flip the candle → CLOSE TRADE alert. That is the whole Godzilla bounce cycle, caught live with sound.

**Rules from this case:**
1. Trade only when Verdict + Bulls/Bears + CVD agree.
2. Repeated alerts in one trend = one move. First confirmation is the trade.
3. Absorption at the low + verdict flip = exit shorts, watch for bounce.
4. CLOSE TRADE sound means the signal died. Get out, do not hope.
5. Always a stop loss. Sound is a signal, not a guarantee.

![Footprint V2 adjustable](screenshots/footprint-v2-adjustable.png)

**Footprint V2 (adjustable window):** `KingFootprintLiveV2.html` in this repo. New thin order-book bar between the price strip and candles: green BUY waiting value %, orange SPOOF %, red SELL waiting value %, smoothed and updated once per second so it is readable. Every section from header to footer is drag-adjustable (height and panel widths), and your layout saves as the default view. Selected coin spot + futures price with diff in the strip.

More rules:

- XAUUSD spot price and Binance XAUUSDT price are shown side by side with the live difference. They are close but not identical. Always take entry and stop loss from your MT5 price.
- Sound alert at 85% confirmation is only a signal, not an order. Demo first.
- MT5 gold has no real exchange volume, so the MT5 footprint indicator is a tick estimate. Real volume is on the web page.

## ❓ FAQ

**Will it make money?**
No promise. Backtests above made money with a deep drawdown on the way; live markets differ, spreads widen, and a strategy that passed every past test can still lose. Demo first, small lot, always a stop loss.

**Does AUTO trade by itself?**
Only if you turn it ON. Default is OFF, and V2 adds a kill switch, daily loss stop and drawdown throttle on top.

**Real money?**
That is your decision alone. This is an educational tool, not financial advice.

## ⚠️ Risk warning

Trading gold is risky and you can lose your money. This is a free educational tool, not financial advice. Always test on a demo account first, keep lot size small, and never trade money you cannot afford to lose.

## ⭐ Support

If this helped you, please **star the repo** and share it with a trader friend. Issues and pull requests are welcome.

## 📜 License

MIT — free to use, modify, and share. Keep the license notice.


## 👣 Related project: King Trading Footprint Live

We are seriously developing a separate order-flow project: **[King Trading Footprint Live](https://github.com/kingsaqib25-code/king-trading-footprint-live)** — catch short and long term momentum in futures trading, built for Godzilla trades, live whale movement status, footprint candles, order-book spoof bar, CVD, VPVR and sound alerts.

**Live demo:** [king-footprint-live.vercel.app](https://king-footprint-live.vercel.app)

![Footprint V2](screenshots/footprint-v2-adjustable.png)
