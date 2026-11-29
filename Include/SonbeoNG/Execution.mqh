//+------------------------------------------------------------------+
//| Execution.mqh                                                    |
//| Order sending, fill confirmation, TP adjust, post-fill risk log  |
//+------------------------------------------------------------------+
#ifndef EXECUTION_MQH
#define EXECUTION_MQH

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include "Position.mqh"

//--- Send market order, confirm fill, adjust TP to actual fill price,
//--- log post-fill risk, and update position state on success.
//--- Returns true only when a confirmed deal is captured in pos.
bool ExecuteOrder(int dir, double lot, double estLoss,
                  double slPrice, double tpPrice,
                  string sigSrc, string slSrc, double touchLevel,
                  CTrade &trade, CPositionInfo &posInfo,
                  SPositionState &pos, long magic, double riskPct,
                  bool &wasSent)
  {
   wasSent = false;

   // --- Filling mode: resolve per-symbol, skip if none supported
   long fillFlags = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if(fillFlags == 0)
     {
      Print("SKIP: No valid filling mode for symbol. SYMBOL_FILLING_MODE=0.",
            " symbol=", _Symbol, " signal=", sigSrc);
      return false;
     }
   if(!trade.SetTypeFillingBySymbol(_Symbol))
     {
      Print("SKIP: SetTypeFillingBySymbol failed, no valid filling mode selected.",
            " symbol=", _Symbol, " signal=", sigSrc);
      return false;
     }

   ENUM_ORDER_TYPE_FILLING resolvedFill = ((fillFlags & SYMBOL_FILLING_FOK) != 0) ? ORDER_FILLING_FOK :
                                          ((fillFlags & SYMBOL_FILLING_IOC) != 0) ? ORDER_FILLING_IOC :
                                          ORDER_FILLING_RETURN;
   Print("FILLING: mode=", EnumToString(resolvedFill), " symbol=", _Symbol);

   Print("ORDER SEND: ", (dir==1?"BUY":"SELL"),
         " lot=", DoubleToString(lot, 2),
         " sl=", DoubleToString(slPrice, _Digits), "(", slSrc, ")",
         " tp=", DoubleToString(tpPrice, _Digits),
         " estLoss=", DoubleToString(estLoss, 2));

   // --- Send market order
   wasSent = true;
   bool sent = (dir == 1)
               ? trade.Buy (lot, _Symbol, 0, slPrice, tpPrice, sigSrc)
               : trade.Sell(lot, _Symbol, 0, slPrice, tpPrice, sigSrc);

   if(!sent)
     {
      Print("ERROR: Order failed.",
            " op=", (dir==1?"Buy":"Sell"),
            " retcode=", trade.ResultRetcode(),
            " desc=", trade.ResultComment());
      return false;
     }

   uint  rc     = trade.ResultRetcode();
   ulong dealId = trade.ResultDeal();

   if(rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL)
     {
      Print("PENDING/NO_FILL: Order sent, no deal confirmed.",
            " retcode=", rc,
            " comment=", trade.ResultComment(),
            " order=", trade.ResultOrder(),
            " deal=", dealId);
      return false;
     }

   if(dealId == 0)
     {
      Print("PENDING/NO_FILL: retcode=", rc, " but dealId=0.",
            " order=", trade.ResultOrder(),
            " comment=", trade.ResultComment());
      return false;
     }

   double filledPx  = trade.ResultPrice();
   double filledLot = trade.ResultVolume();
   ulong  ticket    = FindEATicket(posInfo, magic);
   if(ticket == 0)
     {
      ticket = trade.ResultOrder();
      Print("WARN: FindEATicket=0, using order ticket=", ticket);
     }

   if(ticket == 0)
     {
      Print("ERROR: Cannot confirm position after fill.",
            " deal=", dealId, " retcode=", rc);
      return false;
     }

   // Recalculate TP from actual fill price (R = fill -> initial SL)
   double actualR  = MathAbs(filledPx - slPrice);
   double actualTP = (dir == 1) ? filledPx + actualR : filledPx - actualR;

   if(MathAbs(actualTP - tpPrice) > _Point * 0.5)
     {
      if(!trade.PositionModify(ticket, slPrice, actualTP))
         Print("WARN: TP adjust after fill failed.",
               " retcode=", trade.ResultRetcode());
     }

   // Post-fill risk check using actual filled lot and fill price
   double tickSz        = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal       = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double actualSlTicks = actualR / tickSz;
   double actualLoss    = filledLot * actualSlTicks * tickVal;
   double budget        = AccountInfoDouble(ACCOUNT_BALANCE) * riskPct / 100.0;
   if(actualLoss > budget)
      Print("RISK LOG: Actual SL loss exceeds budget.",
            " actualLoss=", DoubleToString(actualLoss, 2),
            " budget=", DoubleToString(budget, 2),
            " filledPx=", DoubleToString(filledPx, _Digits),
            " slPrice=", DoubleToString(slPrice, _Digits),
            " filledLot=", DoubleToString(filledLot, 2),
            " requestedLot=", DoubleToString(lot, 2));

   Print("FILLED: ticket=", ticket,
         " deal=", dealId,
         " price=", DoubleToString(filledPx, _Digits),
         " sl=", DoubleToString(slPrice, _Digits),
         " tp=", DoubleToString(actualTP, _Digits),
         " filledLot=", DoubleToString(filledLot, 2),
         " R=", DoubleToString(actualR, _Digits),
         " signal=", sigSrc);

   // Store position state only after confirmed deal
   pos.ticket      = ticket;
   pos.entryPrice  = filledPx;
   pos.initialSL   = slPrice;
   pos.initialR    = actualR;
   pos.beTriggered = false;
   pos.touchZone   = touchLevel;
   pos.cooldown    = false;

   return true;
  }

#endif // EXECUTION_MQH
