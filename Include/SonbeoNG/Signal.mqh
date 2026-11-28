//+------------------------------------------------------------------+
//| Signal.mqh                                                       |
//| EMA15 M5 touch and Swing M5 touch detection                      |
//+------------------------------------------------------------------+
#ifndef SIGNAL_MQH
#define SIGNAL_MQH

#include "Indicators.mqh"

//--- Detect entry signal on the most recent closed M5 bar.
//--- dir: +1=BUY, -1=SELL (trend direction, already confirmed by caller).
//--- Returns true when a touch is found; sets sigSrc and touchLevel.
bool DetectSignal(int hEMA15_M5, int dir,
                  int swingBarsEachSide, int lookbackBars, double touchTol,
                  string &sigSrc, double &touchLevel)
  {
   double closeArr[], highArr[], lowArr[];
   ArraySetAsSeries(closeArr, true);
   ArraySetAsSeries(highArr,  true);
   ArraySetAsSeries(lowArr,   true);
   if(CopyClose(_Symbol, PERIOD_M5, 0, 2, closeArr) < 2) return false;
   if(CopyHigh (_Symbol, PERIOD_M5, 0, 2, highArr)  < 2) return false;
   if(CopyLow  (_Symbol, PERIOD_M5, 0, 2, lowArr)   < 2) return false;
   double barClose = closeArr[1];
   double barHigh  = highArr[1];
   double barLow   = lowArr[1];

   double ema15M5 = IndVal(hEMA15_M5, 1);
   if(ema15M5 == EMPTY_VALUE) return false;

   double tol = (touchTol == 0.0)
                ? SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE)
                : touchTol;

   bool touchEMA = BarTouches(barLow, barHigh, barClose, ema15M5, dir, tol);

   // BUY: look for swing lows (-dir=-1); SELL: swing highs (-dir=+1)
   double swPrices[]; int swBars[];
   int    nSwings    = FindSwings(PERIOD_M5, -dir, swPrices, swBars,
                                  swingBarsEachSide, lookbackBars);
   bool   touchSwing = false;
   double swingLevel = 0.0;
   for(int i = 0; i < nSwings; i++)
     {
      if(BarTouches(barLow, barHigh, barClose, swPrices[i], dir, tol))
        {
         touchSwing = true;
         swingLevel = swPrices[i];
         break; // most recent confirmed swing that is touched
        }
     }

   if(!touchEMA && !touchSwing) return false;

   if(touchEMA && touchSwing) { sigSrc = "EMA+SWING"; touchLevel = ema15M5;  }
   else if(touchEMA)          { sigSrc = "EMA";       touchLevel = ema15M5;  }
   else                       { sigSrc = "SWING";     touchLevel = swingLevel; }

   return true;
  }

#endif // SIGNAL_MQH
