//+------------------------------------------------------------------+
//| SonbeoNG_01.mq5                                                  |
//| Slack Dev Duo - sample EA, no trading orders                     |
//+------------------------------------------------------------------+
#property copyright "Slack Dev Duo"
#property version   "1.00"
#property strict

void OnTick()
  {
   static bool firstTick = true;
   if(firstTick)
     {
      Print("SLACK_DEV_DUO_FIRST_TICK");
      firstTick = false;
     }
  }
//+------------------------------------------------------------------+
