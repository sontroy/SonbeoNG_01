//+------------------------------------------------------------------+
//| Risk.mqh                                                         |
//| SL price selection and lot sizing                                |
//+------------------------------------------------------------------+
#ifndef RISK_MQH
#define RISK_MQH

#include "Indicators.mqh"

//--- SL price: swing M15 (priority) or EMA35 M15 (fallback).
//--- BUY:  swing LOW  below entry − slBuffer
//--- SELL: swing HIGH above entry + slBuffer
//--- Returns EMPTY_VALUE if neither is available.
double CalcSLPrice(int dir, double entryPx, int hEMA35_M15,
                   int swingBarsEachSide, int lookbackBars, double slBuffer,
                   string &srcOut)
  {
   double swPrices[]; int swBars[];
   int n = FindSwings(PERIOD_M15, -dir, swPrices, swBars,
                      swingBarsEachSide, lookbackBars);

   for(int i = 0; i < n; i++)
     {
      if(dir ==  1 && swPrices[i] < entryPx)
        {
         srcOut = "SWING_M15";
         return swPrices[i] - slBuffer;
        }
      if(dir == -1 && swPrices[i] > entryPx)
        {
         srcOut = "SWING_M15";
         return swPrices[i] + slBuffer;
        }
     }

   double ema35 = IndVal(hEMA35_M15, 1);
   if(ema35 == EMPTY_VALUE) return EMPTY_VALUE;

   srcOut = "EMA35_M15";
   return (dir == 1) ? ema35 - slBuffer : ema35 + slBuffer;
  }

//--- Lot sizing from SL distance and risk % of balance.
//--- Returns false if lot cannot be computed within budget constraints;
//--- sets outLot and outEstLoss on success.
bool CalcLot(double slDist, double riskPct, double &outLot, double &outEstLoss)
  {
   double tickSz  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);

   if(tickSz == 0.0 || tickVal == 0.0 || lotStep == 0.0)
     {
      Print("SKIP: Symbol info invalid for lot calc");
      return false;
     }

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double budget  = balance * riskPct / 100.0;
   double slTicks = slDist / tickSz;
   double lotRaw  = budget / (slTicks * tickVal);
   double lot     = NormalizeDouble(MathFloor(lotRaw / lotStep) * lotStep, 2);

   if(lot < minLot)
     {
      double minRisk = minLot * slTicks * tickVal;
      Print("SKIP: Min lot exceeds budget.",
            " minLot=", minLot,
            " minRisk=", DoubleToString(minRisk, 2),
            " budget=", DoubleToString(budget, 2));
      return false;
     }
   if(lot > maxLot) lot = maxLot;

   double estLoss = lot * slTicks * tickVal;
   if(estLoss > budget)
     {
      Print("SKIP: estLoss > budget.",
            " estLoss=", DoubleToString(estLoss, 2),
            " budget=", DoubleToString(budget, 2));
      return false;
     }

   outLot     = lot;
   outEstLoss = estLoss;
   return true;
  }

#endif // RISK_MQH
