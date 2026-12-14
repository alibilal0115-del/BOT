//+------------------------------------------------------------------+
//|                                                   BreakoutEA.mq5  |
//|   Previous-day high/low breakout EA with proper risk management.  |
//|   - Fixed-% risk position sizing (not fixed lots)                 |
//|   - ATR-based stop loss and take profit                          |
//|   - Trailing stop, trading-hours filter, one position per symbol |
//|   MIT License. Educational reference — no profit guarantee.       |
//+------------------------------------------------------------------+
#property copyright "trading systems dev"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>
CTrade trade;

//--- Inputs
input double InpRiskPercent   = 1.0;    // Risk per trade (% of balance)
input int    InpATRPeriod     = 14;     // ATR period
input double InpSLatr         = 1.5;    // Stop loss (x ATR)
input double InpTPatr         = 3.0;    // Take profit (x ATR)
input bool   InpUseTrailing   = true;   // Enable trailing stop
input double InpTrailATR      = 1.0;    // Trailing distance (x ATR)
input int    InpStartHour     = 8;      // Session start hour (server time)
input int    InpEndHour       = 20;     // Session end hour (server time)
input long   InpMagic         = 990101; // Magic number
input int    InpSlippage      = 20;     // Max slippage (points)

//--- Handles
int atrHandle;

//+------------------------------------------------------------------+
int OnInit()
  {
   atrHandle = iATR(_Symbol, _Period, InpATRPeriod);
   if(atrHandle == INVALID_HANDLE)
     {
      Print("Failed to create ATR handle");
      return(INIT_FAILED);
     }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason) { IndicatorRelease(atrHandle); }

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double GetATR()
  {
   double buf[];
   if(CopyBuffer(atrHandle, 0, 0, 1, buf) != 1) return(0.0);
   return(buf[0]);
  }

bool InSession()
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   return(t.hour >= InpStartHour && t.hour < InpEndHour);
  }

bool HasOpenPosition()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
         return(true);
     }
   return(false);
  }

// Position size from %-risk and stop distance. Returns normalized lots.
double LotsForRisk(double stopDistPrice)
  {
   if(stopDistPrice <= 0) return(0.0);
   double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = balance * InpRiskPercent / 100.0;

   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickValue <= 0 || tickSize <= 0) return(0.0);

   double lossPerLot = (stopDistPrice / tickSize) * tickValue;
   if(lossPerLot <= 0) return(0.0);

   double lots = riskMoney / lossPerLot;

   // clamp to symbol constraints
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   lots = MathFloor(lots / step) * step;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   return(lots);
  }

// Previous day high/low
void PrevDayRange(double &pHigh, double &pLow)
  {
   pHigh = iHigh(_Symbol, PERIOD_D1, 1);
   pLow  = iLow(_Symbol, PERIOD_D1, 1);
  }

//+------------------------------------------------------------------+
//| New-bar gate                                                     |
//+------------------------------------------------------------------+
bool IsNewBar()
  {
   static datetime last = 0;
   datetime cur = iTime(_Symbol, _Period, 0);
   if(cur != last) { last = cur; return(true); }
   return(false);
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   if(InpUseTrailing) ManageTrailing();

   if(!IsNewBar()) return;         // act once per bar
   if(!InSession()) return;
   if(HasOpenPosition()) return;

   double atr = GetATR();
   if(atr <= 0) return;

   double pHigh, pLow;
   PrevDayRange(pHigh, pLow);
   if(pHigh <= 0 || pLow <= 0) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double close1 = iClose(_Symbol, _Period, 1);

   // Long breakout above previous-day high
   if(close1 > pHigh)
     {
      double sl = ask - InpSLatr * atr;
      double tp = ask + InpTPatr * atr;
      double lots = LotsForRisk(ask - sl);
      if(lots > 0) trade.Buy(lots, _Symbol, ask, sl, tp, "PDH breakout");
     }
   // Short breakout below previous-day low
   else if(close1 < pLow)
     {
      double sl = bid + InpSLatr * atr;
      double tp = bid - InpTPatr * atr;
      double lots = LotsForRisk(sl - bid);
      if(lots > 0) trade.Sell(lots, _Symbol, bid, sl, tp, "PDL breakout");
     }
  }

//+------------------------------------------------------------------+
//| Trailing stop                                                    |
//+------------------------------------------------------------------+
void ManageTrailing()
  {
   double atr = GetATR();
   if(atr <= 0) return;
   double trail = InpTrailATR * atr;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long   type  = PositionGetInteger(POSITION_TYPE);
      double open  = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

      if(type == POSITION_TYPE_BUY)
        {
         double newSL = bid - trail;
         if(newSL > open && (curSL == 0 || newSL > curSL))
            trade.PositionModify(ticket, NormalizeDouble(newSL, _Digits), curTP);
        }
      else if(type == POSITION_TYPE_SELL)
        {
         double newSL = ask + trail;
         if(newSL < open && (curSL == 0 || newSL < curSL))
            trade.PositionModify(ticket, NormalizeDouble(newSL, _Digits), curTP);
        }
     }
  }
//+------------------------------------------------------------------+
