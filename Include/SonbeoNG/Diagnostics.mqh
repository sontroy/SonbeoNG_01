//+------------------------------------------------------------------+
//| Diagnostics.mqh                                                  |
//| Funnel counters and summary for entry diagnostics                |
//+------------------------------------------------------------------+
#ifndef DIAGNOSTICS_MQH
#define DIAGNOSTICS_MQH

struct SFunnelStats
  {
   // --- Bar gate ---
   long barsChecked;     // M5 closed bars that passed the bar-gate
   long noData;          // CopyTime/data failure (per tick)
   // --- Pre-trend blocks ---
   long hasEAPos;        // EA already manages a position on this symbol
   long anySymbolPos;    // Other (manual/EA) position on symbol blocked entry
   // --- Trend filter blocks ---
   long trendM5Zero;     // M5 trend = 0: EMA order or angle threshold not met
   long trendM15Zero;    // M15 trend = 0: EMA order or angle threshold not met
   long trendMismatch;   // M5 and M15 agree on magnitude but disagree on direction
   // >>> Milestone: trend valid (M5+M15 agree, before cooldown) <<<
   long trendValid;      // Both timeframe trends agree — enters cooldown check
   // --- Cooldown blocks ---
   long cooldownActive;  // Cooldown in effect: price not yet clear of touch zone
   long cooldownCleared; // Cooldown just cleared — first clean bar skipped
   // --- Signal block ---
   long noSignal;        // No EMA15 or swing touch on most-recent M5 closed bar
   // >>> Milestone: signal detected <<<
   long signalDetected;  // Signal (EMA15 touch or swing touch) confirmed
   // --- SL blocks ---
   long slFail;          // CalcSLPrice returned EMPTY_VALUE (no swing + no EMA35)
   long slWrongSide;     // SL computed but on wrong side of entry price
   // >>> Milestone: SL valid <<<
   long slValid;         // SL price computed and on correct side of entry
   // --- Lot block ---
   long lotFail;         // CalcLot: min-lot exceeds budget or other constraint
   // >>> Milestone: lot valid <<<
   long lotValid;        // Lot size computed successfully — order attempt follows
   // --- Execution ---
   long orderSent;       // trade.Buy/Sell was actually called
   long orderFail;       // ExecuteOrder returned false (config, send, retcode, or ticket failure)
   long filled;          // Order confirmed filled
  };

void FunnelSummary(const SFunnelStats &f)
  {
   Print("=== FUNNEL SUMMARY ===");
   Print("  barsChecked     : ", f.barsChecked, "  (noData ticks=", f.noData, ")");
   Print("  -- pre-trend blocks --");
   Print("     hasEAPos      : ", f.hasEAPos);
   Print("     anySymbolPos  : ", f.anySymbolPos);
   Print("  -- trend filter --");
   Print("     trendM5Zero   : ", f.trendM5Zero);
   Print("     trendM15Zero  : ", f.trendM15Zero);
   Print("     trendMismatch : ", f.trendMismatch);
   Print("  >> trendValid    : ", f.trendValid,
         "  (M5+M15 agreed; = barsChecked - pre-trend - trend blocks)");
   Print("  -- cooldown filter --");
   Print("     cooldownActive : ", f.cooldownActive);
   Print("     cooldownCleared: ", f.cooldownCleared);
   Print("  -- signal filter --");
   Print("     noSignal      : ", f.noSignal);
   Print("  >> signalDetected: ", f.signalDetected);
   Print("  -- SL filter --");
   Print("     slFail        : ", f.slFail);
   Print("     slWrongSide   : ", f.slWrongSide);
   Print("  >> slValid       : ", f.slValid);
   Print("  -- lot filter --");
   Print("     lotFail       : ", f.lotFail);
   Print("  >> lotValid      : ", f.lotValid, "  (order attempt follows)");
   Print("  -- execution --");
   Print("     orderSent     : ", f.orderSent, "  (trade.Buy/Sell called)");
   Print("     orderFail     : ", f.orderFail);
   Print("     filled        : ", f.filled);
   long unaccounted = f.barsChecked
                      - f.hasEAPos - f.anySymbolPos
                      - f.trendM5Zero - f.trendM15Zero - f.trendMismatch
                      - f.cooldownActive - f.cooldownCleared
                      - f.noSignal - f.slFail - f.slWrongSide
                      - f.lotFail - f.orderFail - f.filled;
   Print("  unaccounted     : ", unaccounted, "  (should be 0)");
   Print("=== END FUNNEL ===");
  }

#endif // DIAGNOSTICS_MQH
