//+------------------------------------------------------------------+
//| Indicators.mqh                                                   |
//| Indicator handles, IndVal, GetTrend, FindSwings, BarTouches      |
//+------------------------------------------------------------------+
#ifndef INDICATORS_MQH
#define INDICATORS_MQH

struct SIndicatorHandles
  {
   int hEMA15_M5,  hEMA21_M5,  hEMA35_M5,  hATR14_M5;
   int hEMA15_M15, hEMA21_M15, hEMA35_M15, hATR14_M15;
  };

bool InitIndicatorHandles(SIndicatorHandles &h)
  {
   h.hEMA15_M5  = iMA(_Symbol, PERIOD_M5,  15, 0, MODE_EMA, PRICE_CLOSE);
   h.hEMA21_M5  = iMA(_Symbol, PERIOD_M5,  21, 0, MODE_EMA, PRICE_CLOSE);
   h.hEMA35_M5  = iMA(_Symbol, PERIOD_M5,  35, 0, MODE_EMA, PRICE_CLOSE);
   h.hATR14_M5  = iATR(_Symbol, PERIOD_M5, 14);
   h.hEMA15_M15 = iMA(_Symbol, PERIOD_M15, 15, 0, MODE_EMA, PRICE_CLOSE);
   h.hEMA21_M15 = iMA(_Symbol, PERIOD_M15, 21, 0, MODE_EMA, PRICE_CLOSE);
   h.hEMA35_M15 = iMA(_Symbol, PERIOD_M15, 35, 0, MODE_EMA, PRICE_CLOSE);
   h.hATR14_M15 = iATR(_Symbol, PERIOD_M15, 14);
   return h.hEMA15_M5  != INVALID_HANDLE &&
          h.hEMA21_M5  != INVALID_HANDLE &&
          h.hEMA35_M5  != INVALID_HANDLE &&
          h.hATR14_M5  != INVALID_HANDLE &&
          h.hEMA15_M15 != INVALID_HANDLE &&
          h.hEMA21_M15 != INVALID_HANDLE &&
          h.hEMA35_M15 != INVALID_HANDLE &&
          h.hATR14_M15 != INVALID_HANDLE;
  }

void ReleaseIndicatorHandles(SIndicatorHandles &h)
  {
   IndicatorRelease(h.hEMA15_M5);
   IndicatorRelease(h.hEMA21_M5);
   IndicatorRelease(h.hEMA35_M5);
   IndicatorRelease(h.hATR14_M5);
   IndicatorRelease(h.hEMA15_M15);
   IndicatorRelease(h.hEMA21_M15);
   IndicatorRelease(h.hEMA35_M15);
   IndicatorRelease(h.hATR14_M15);
  }

//--- Get indicator value at closed bar index (1 = most recent closed)
double IndVal(int handle, int barIdx)
  {
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(handle, 0, 0, barIdx + 1, buf) <= 0)
      return EMPTY_VALUE;
   return buf[barIdx];
  }

//--- Trend direction: +1 uptrend, -1 downtrend, 0 neutral
//--- angle = atan((EMA35[1] - EMA35[1+L]) / ATR14[1]) * 180/pi
int GetTrend(int hEMA15, int hEMA21, int hEMA35, int hATR14,
             int L, double minAngle)
  {
   double ema15   = IndVal(hEMA15, 1);
   double ema21   = IndVal(hEMA21, 1);
   double ema35_1 = IndVal(hEMA35, 1);
   double ema35_L = IndVal(hEMA35, 1 + L);
   double atr14   = IndVal(hATR14, 1);

   if(ema15   == EMPTY_VALUE || ema21   == EMPTY_VALUE ||
      ema35_1 == EMPTY_VALUE || ema35_L == EMPTY_VALUE ||
      atr14   == EMPTY_VALUE || atr14   == 0.0)
      return 0;

   double angle = MathArctan((ema35_1 - ema35_L) / atr14) * 180.0 / M_PI;

   if(ema15 > ema35_1 && ema21 > ema35_1 && angle >=  minAngle) return  1;
   if(ema15 < ema35_1 && ema21 < ema35_1 && angle <= -minAngle) return -1;
   return 0;
  }

//--- Confirmed swings in last lookbackBars closed bars
//--- dir: +1=highs, -1=lows; output ordered most-recent first
int FindSwings(ENUM_TIMEFRAMES tf, int dir,
               double &outPrices[], int &outBars[],
               int swingBarsEachSide, int lookbackBars)
  {
   int S = swingBarsEachSide;
   int L = lookbackBars;

   double prices[];
   ArraySetAsSeries(prices, true);

   int copied = (dir == 1) ? CopyHigh(_Symbol, tf, 1, L, prices)
                           : CopyLow (_Symbol, tf, 1, L, prices);
   if(copied < L) return 0;

   ArrayResize(outPrices, 0);
   ArrayResize(outBars,   0);
   int count = 0;

   for(int idx = S; idx <= L - 1 - S; idx++)
     {
      double val = prices[idx];
      bool   ok  = true;
      for(int j = 1; j <= S && ok; j++)
        {
         if(dir ==  1 && (prices[idx - j] > val || prices[idx + j] > val)) ok = false;
         if(dir == -1 && (prices[idx - j] < val || prices[idx + j] < val)) ok = false;
        }
      if(ok)
        {
         ArrayResize(outPrices, count + 1);
         ArrayResize(outBars,   count + 1);
         outPrices[count] = val;
         outBars[count]   = idx + 1; // 1-based bar shift
         count++;
        }
     }
   return count;
  }

//--- BUY  (dir=+1): barLow  <= level+tol AND barClose > level
//--- SELL (dir=-1): barHigh >= level-tol AND barClose < level
bool BarTouches(double barLow, double barHigh, double barClose,
                double level, int dir, double tol)
  {
   if(dir ==  1) return barLow  <= level + tol && barClose >  level;
   if(dir == -1) return barHigh >= level - tol && barClose <  level;
   return false;
  }

//--- Return raw trend components for near-miss diagnostics.
//--- Outputs: ema15, ema21, ema35 (bar 1), angle (degrees, signed), atr.
//--- Returns false if any value is unavailable.
bool GetTrendVals(int hEMA15, int hEMA21, int hEMA35, int hATR14,
                  int L,
                  double &outEma15, double &outEma21, double &outEma35,
                  double &outAngle, double &outAtr)
  {
   outEma15 = IndVal(hEMA15, 1);
   outEma21 = IndVal(hEMA21, 1);
   outEma35 = IndVal(hEMA35, 1);
   double ema35_L = IndVal(hEMA35, 1 + L);
   outAtr   = IndVal(hATR14, 1);

   if(outEma15 == EMPTY_VALUE || outEma21 == EMPTY_VALUE ||
      outEma35  == EMPTY_VALUE || ema35_L  == EMPTY_VALUE ||
      outAtr    == EMPTY_VALUE || outAtr   == 0.0)
     {
      outAngle = EMPTY_VALUE;
      return false;
     }

   outAngle = MathArctan((outEma35 - ema35_L) / outAtr) * 180.0 / M_PI;
   return true;
  }

#endif // INDICATORS_MQH
