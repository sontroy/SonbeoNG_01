//+------------------------------------------------------------------+
//| SonbeoNG_01.mq5                                                  |
//| EA: EMA Trend 2 Time Frame v1                                    |
//| Symbol: XAUUSDm                                                  |
//+------------------------------------------------------------------+
#property copyright "Slack Dev Duo"
#property version   "1.02"

#include "Include/SonbeoNG/Indicators.mqh"
#include "Include/SonbeoNG/Signal.mqh"
#include "Include/SonbeoNG/Risk.mqh"
#include "Include/SonbeoNG/Position.mqh"
#include "Include/SonbeoNG/Execution.mqh"
#include "Include/SonbeoNG/Diagnostics.mqh"

//--- Inputs
input int    InpMagicNumber       = 20240001; // Magic number
input double InpRiskPct           = 5.0;      // Risk per trade (% balance)
input int    InpSwingBarsEachSide = 2;        // Swing confirmation bars each side
input int    InpLookbackBars      = 30;       // Swing lookback (closed bars)
input double InpTouchTolerance    = 0.0;      // Touch tolerance (0 = 1 tick)
input double InpSLBuffer          = 0.20;     // SL buffer beyond swing (price)
input double InpExitZone          = 0.10;     // Zone clearance after exit (price)
input int    InpAngleLookbackM5   = 12;       // EMA35 angle lookback M5 (bars)
input int    InpAngleLookbackM15  = 4;        // EMA35 angle lookback M15 (bars)
input double InpMinAngle          = 40.0;     // Min EMA35 angle for trend (degrees)
input int    InpDiagInterval      = 50;       // Funnel summary every N bars (0=off)

//--- Objects
CTrade           g_trade;
CPositionInfo    g_posInfo;

//--- Indicator handles (all timeframes)
SIndicatorHandles g_handles;

//--- Persistent state
SPositionState g_pos;
datetime       g_lastBarTime = 0;

//--- Diagnostics funnel (zero-initialized at global scope)
SFunnelStats   g_funnel;

//+------------------------------------------------------------------+
int OnInit()
  {
   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(10);

   if(!InitIndicatorHandles(g_handles))
     {
      Print("ERROR: Indicator handle creation failed");
      return INIT_FAILED;
     }

   g_pos.ticket      = 0;
   g_pos.entryPrice  = 0.0;
   g_pos.initialSL   = 0.0;
   g_pos.initialR    = 0.0;
   g_pos.beTriggered = false;
   g_pos.cooldown    = false;
   g_pos.touchZone   = 0.0;

   RecoverPositionState(g_pos, g_posInfo, (long)InpMagicNumber);

   Print("EA EMA Trend 2TF v1 started. Symbol=", _Symbol, " Magic=", InpMagicNumber);
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   FunnelSummary(g_funnel);
   ReleaseIndicatorHandles(g_handles);
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   // --- Manage open position on every tick (BE, close detection)
   ManagePosition(g_pos, g_trade, g_posInfo);

   // --- Gate: only process on new M5 closed bar
   datetime barTimes[];
   ArraySetAsSeries(barTimes, true);
   if(CopyTime(_Symbol, PERIOD_M5, 0, 2, barTimes) < 2)
     {
      g_funnel.noData++;
      return;
     }
   if(barTimes[1] == g_lastBarTime) return; // same bar, nothing to do
   g_lastBarTime = barTimes[1];

   // --- Periodic funnel summary: print BEFORE counting this bar so all prior bars
   //     are fully accounted and unaccounted should be 0.
   if(InpDiagInterval > 0 && g_funnel.barsChecked > 0 && g_funnel.barsChecked % InpDiagInterval == 0)
      FunnelSummary(g_funnel);

   g_funnel.barsChecked++;

   // EA already has a position → skip signal logic
   if(g_pos.ticket != 0)
     {
      g_funnel.hasEAPos++;
      return;
     }

   // Block entry if any position on symbol (manual or other EA)
   if(SymbolHasAnyPosition(g_posInfo))
     {
      g_funnel.anySymbolPos++;
      return;
     }

   // --- Trend filter: compute both timeframes first, then classify in priority order
   int trendM5  = GetTrend(g_handles.hEMA15_M5,  g_handles.hEMA21_M5,
                            g_handles.hEMA35_M5,  g_handles.hATR14_M5,
                            InpAngleLookbackM5,  InpMinAngle);
   int trendM15 = GetTrend(g_handles.hEMA15_M15, g_handles.hEMA21_M15,
                            g_handles.hEMA35_M15, g_handles.hATR14_M15,
                            InpAngleLookbackM15, InpMinAngle);

   if(trendM5 == 0)
     {
      g_funnel.trendM5Zero++;
      double e15, e21, e35, ang, atr;
      if(GetTrendVals(g_handles.hEMA15_M5, g_handles.hEMA21_M5,
                      g_handles.hEMA35_M5, g_handles.hATR14_M5,
                      InpAngleLookbackM5, e15, e21, e35, ang, atr))
         Print("SKIP: TrendM5=0  angle=", DoubleToString(ang, 1),
               " minAngle=", DoubleToString(InpMinAngle, 1),
               " ema15=", DoubleToString(e15, _Digits),
               " ema21=", DoubleToString(e21, _Digits),
               " ema35=", DoubleToString(e35, _Digits));
      else
         Print("SKIP: TrendM5=0 (data unavailable)");
      return;
     }

   if(trendM15 == 0)
     {
      g_funnel.trendM15Zero++;
      double e15, e21, e35, ang, atr;
      if(GetTrendVals(g_handles.hEMA15_M15, g_handles.hEMA21_M15,
                      g_handles.hEMA35_M15, g_handles.hATR14_M15,
                      InpAngleLookbackM15, e15, e21, e35, ang, atr))
         Print("SKIP: TrendM15=0 angle=", DoubleToString(ang, 1),
               " minAngle=", DoubleToString(InpMinAngle, 1),
               " ema15=", DoubleToString(e15, _Digits),
               " ema21=", DoubleToString(e21, _Digits),
               " ema35=", DoubleToString(e35, _Digits));
      else
         Print("SKIP: TrendM15=0 (data unavailable)");
      return;
     }

   // --- Trend filter: direction must agree
   if(trendM5 != trendM15)
     {
      g_funnel.trendMismatch++;
      Print("SKIP: Trend mismatch trendM5=", trendM5, " trendM15=", trendM15);
      return;
     }
   int dir = trendM5; // +1=BUY, -1=SELL
   g_funnel.trendValid++;

   // --- Cooldown: price must have cleared last touch zone by InpExitZone
   if(g_pos.cooldown)
     {
      double ref = SymbolInfoDouble(_Symbol, (dir == 1) ? SYMBOL_BID : SYMBOL_ASK);
      if(MathAbs(ref - g_pos.touchZone) < InpExitZone)
        {
         g_funnel.cooldownActive++;
         return;
        }
      g_pos.cooldown = false;
      Print("COOLDOWN: cleared, touchZone=", DoubleToString(g_pos.touchZone, _Digits),
            " ref=", DoubleToString(ref, _Digits));
      g_funnel.cooldownCleared++;
      return; // skip this bar; first new touch only on subsequent bar
     }

   // --- Signal detection: EMA15 M5 touch or Swing M5 touch
   string sigSrc;
   double touchLevel;
   if(!DetectSignal(g_handles.hEMA15_M5, dir,
                    InpSwingBarsEachSide, InpLookbackBars, InpTouchTolerance,
                    sigSrc, touchLevel))
     {
      g_funnel.noSignal++;
      return;
     }

   Print("SIGNAL: ", (dir==1?"BUY":"SELL"),
         " src=", sigSrc,
         " level=", DoubleToString(touchLevel, _Digits));
   g_funnel.signalDetected++;

   // --- SL calculation
   double entryApprox = SymbolInfoDouble(_Symbol, (dir == 1) ? SYMBOL_ASK : SYMBOL_BID);
   string slSrc;
   double slPrice = CalcSLPrice(dir, entryApprox, g_handles.hEMA35_M15,
                                 InpSwingBarsEachSide, InpLookbackBars, InpSLBuffer, slSrc);

   if(slPrice == EMPTY_VALUE)
     {
      g_funnel.slFail++;
      Print("SKIP: SL not available. slSrc=", slSrc);
      return;
     }

   if(dir ==  1 && slPrice >= entryApprox)
     {
      g_funnel.slWrongSide++;
      Print("SKIP: BUY SL not below entry.",
            " SL=", DoubleToString(slPrice, _Digits),
            " entry~=", DoubleToString(entryApprox, _Digits),
            " slSrc=", slSrc);
      return;
     }
   if(dir == -1 && slPrice <= entryApprox)
     {
      g_funnel.slWrongSide++;
      Print("SKIP: SELL SL not above entry.",
            " SL=", DoubleToString(slPrice, _Digits),
            " entry~=", DoubleToString(entryApprox, _Digits),
            " slSrc=", slSrc);
      return;
     }
   g_funnel.slValid++;

   double slDist  = MathAbs(entryApprox - slPrice);
   double tpPrice = (dir == 1) ? entryApprox + slDist : entryApprox - slDist;

   // --- Lot sizing (5% balance rule)
   double lot, estLoss;
   if(!CalcLot(slDist, InpRiskPct, lot, estLoss))
     {
      g_funnel.lotFail++;
      return;
     }
   g_funnel.lotValid++;

   // --- Execute order: fill, confirm, adjust TP, risk log, update state
   bool wasSent = false;
   bool ok = ExecuteOrder(dir, lot, estLoss, slPrice, tpPrice,
                          sigSrc, slSrc, touchLevel,
                          g_trade, g_posInfo, g_pos,
                          (long)InpMagicNumber, InpRiskPct,
                          wasSent);
   if(wasSent) g_funnel.orderSent++;
   if(ok)
      g_funnel.filled++;
   else
      g_funnel.orderFail++;
  }
//+------------------------------------------------------------------+
