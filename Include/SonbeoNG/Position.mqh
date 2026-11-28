//+------------------------------------------------------------------+
//| Position.mqh                                                     |
//| Position state struct, management and recovery                   |
//+------------------------------------------------------------------+
#ifndef POSITION_MQH
#define POSITION_MQH

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

struct SPositionState
  {
   ulong    ticket;
   double   entryPrice;
   double   initialSL;
   double   initialR;
   bool     beTriggered;
   bool     cooldown;
   double   touchZone;
  };

bool SymbolHasAnyPosition(CPositionInfo &posInfo)
  {
   for(int i = 0; i < PositionsTotal(); i++)
      if(posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol)
         return true;
   return false;
  }

ulong FindEATicket(CPositionInfo &posInfo, long magic)
  {
   for(int i = 0; i < PositionsTotal(); i++)
      if(posInfo.SelectByIndex(i) &&
         posInfo.Symbol() == _Symbol &&
         posInfo.Magic() == magic)
         return posInfo.Ticket();
   return 0;
  }

//--- Called on every tick before bar-close logic.
//--- Detects close, activates cooldown, applies breakeven at 0.6R.
void ManagePosition(SPositionState &s, CTrade &trade, CPositionInfo &posInfo)
  {
   if(s.ticket == 0) return;

   if(!posInfo.SelectByTicket(s.ticket))
     {
      Print("EXIT: Position ", s.ticket, " closed. Cooldown activated.");
      s.cooldown    = true;
      s.ticket      = 0;
      s.entryPrice  = 0.0;
      s.initialSL   = 0.0;
      s.initialR    = 0.0;
      s.beTriggered = false;
      return;
     }

   if(s.beTriggered || s.initialR <= 0.0) return;

   ENUM_POSITION_TYPE ptype = posInfo.PositionType();
   double curPrice = (ptype == POSITION_TYPE_BUY)
                     ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                     : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double floatR = (ptype == POSITION_TYPE_BUY)
                   ? curPrice - s.entryPrice
                   : s.entryPrice - curPrice;

   if(floatR < 0.6 * s.initialR) return;

   if(MathAbs(posInfo.StopLoss() - s.entryPrice) < _Point * 0.5)
     {
      s.beTriggered = true;
      return;
     }

   double curTP = posInfo.TakeProfit();
   if(trade.PositionModify(s.ticket, s.entryPrice, curTP))
     {
      s.beTriggered = true;
      Print("BE: ticket=", s.ticket,
            " SL->entry=", DoubleToString(s.entryPrice, _Digits),
            " floatR=", DoubleToString(floatR, _Digits),
            " R=", DoubleToString(s.initialR, _Digits));
     }
   else
      Print("ERROR: BE modify failed. ticket=", s.ticket,
            " retcode=", trade.ResultRetcode());
  }

//--- Called in OnInit to recover state if EA restarts mid-trade.
//--- Returns true if a position was found and state recovered.
bool RecoverPositionState(SPositionState &s, CPositionInfo &posInfo, long magic)
  {
   for(int i = 0; i < PositionsTotal(); i++)
     {
      if(posInfo.SelectByIndex(i) &&
         posInfo.Symbol() == _Symbol &&
         posInfo.Magic()  == magic)
        {
         s.ticket      = posInfo.Ticket();
         s.entryPrice  = posInfo.PriceOpen();
         s.initialSL   = posInfo.StopLoss();
         s.initialR    = MathAbs(s.entryPrice - s.initialSL);
         s.beTriggered = false;
         s.cooldown    = false;
         s.touchZone   = 0.0;
         Print("INIT: Recovered EA position ticket=", s.ticket,
               " entry=", DoubleToString(s.entryPrice, _Digits),
               " SL=", DoubleToString(s.initialSL, _Digits),
               " R=", DoubleToString(s.initialR, _Digits));
         return true;
        }
     }
   return false;
  }

#endif // POSITION_MQH
