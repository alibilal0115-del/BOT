#property version "1.00"
#property description "EUR/USD moving-average crossover for demo accounts and Strategy Tester."

#include <Trade\Trade.mqh>

input int    FastPeriod = 20;
input int    SlowPeriod = 50;
input double TradeLots = 0.01;
input double StopLossPips = 20.0;
input double TakeProfitPips = 40.0;
input double MaxSpreadPips = 2.0;

const ENUM_TIMEFRAMES SignalTimeframe = PERIOD_M15;
const ulong ExpertId = 12092026;
const double Pip = 0.0001;
const int EntryWindowSeconds = 120;

CTrade trade;
int fastHandle = INVALID_HANDLE;
int slowHandle = INVALID_HANDLE;
datetime lastBar = 0;
string orderBarKey;
bool submissionsPaused = false;

bool IsTester()
{
   return MQLInfoInteger(MQL_TESTER) != 0;
}

bool IsPractice()
{
   return IsTester() || AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_DEMO;
}

int OnInit()
{
   if(!IsPractice())
   {
      Print("ForexDemoEA requires a demo account or Strategy Tester.");
      return INIT_FAILED;
   }

   // Use currency metadata so broker-specific prefixes and suffixes work.
   if(SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE) != "EUR" ||
      SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT) != "USD")
   {
      Print("Choose your broker's EUR/USD symbol.");
      return INIT_FAILED;
   }

   if(FastPeriod < 2 || SlowPeriod <= FastPeriod ||
      !MathIsValidNumber(TradeLots) || TradeLots <= 0 ||
      !MathIsValidNumber(StopLossPips) || StopLossPips <= 0 ||
      !MathIsValidNumber(TakeProfitPips) || TakeProfitPips <= 0 ||
      !MathIsValidNumber(MaxSpreadPips) || MaxSpreadPips <= 0)
   {
      Print("Check the moving-average periods, lot size, stops and spread limit.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(!IsTester())
   {
      // Share the claim across EA instances in this terminal.
      orderBarKey = StringFormat("ForexDemo.%I64d.%s", AccountInfoInteger(ACCOUNT_LOGIN), _Symbol);
      if(!GlobalVariableTemp(orderBarKey) && !GlobalVariableCheck(orderBarKey))
      {
         Print("Could not initialise the order guard. Error ", GetLastError());
         return INIT_FAILED;
      }
   }

   fastHandle = iMA(_Symbol, SignalTimeframe, FastPeriod, 0, MODE_SMA, PRICE_CLOSE);
   slowHandle = iMA(_Symbol, SignalTimeframe, SlowPeriod, 0, MODE_SMA, PRICE_CLOSE);
   if(fastHandle == INVALID_HANDLE || slowHandle == INVALID_HANDLE)
   {
      Print("Could not initialise the moving averages. Error ", GetLastError());
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(ExpertId);
   trade.SetAsyncMode(false);
   trade.SetMarginMode();
   trade.SetDeviationInPoints((ulong)MathMax(1.0, MathFloor(Pip / _Point)));
   Print("ForexDemoEA ready. Waiting for a new EUR/USD M15 bar.");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(fastHandle != INVALID_HANDLE)
      IndicatorRelease(fastHandle);
   if(slowHandle != INVALID_HANDLE)
      IndicatorRelease(slowHandle);
}

int Crossover(const double oldFast, const double oldSlow, const double newFast, const double newSlow)
{
   if(oldFast <= oldSlow && newFast > newSlow)
      return 1;
   if(oldFast >= oldSlow && newFast < newSlow)
      return -1;
   return 0;
}

bool HasExposure()
{
   // PositionSelect finds a position on this symbol on both netting and hedging accounts.
   if(PositionSelect(_Symbol))
      return true;

   for(int index = OrdersTotal() - 1; index >= 0; --index)
   {
      if(OrderGetTicket(index) == 0 || OrderGetString(ORDER_SYMBOL) == _Symbol)
         return true;
   }
   return false;
}

bool ClaimBar(const datetime bar)
{
   if(IsTester())
      return true;

   double previous;
   if(!GlobalVariableGet(orderBarKey, previous) || previous >= (double)bar)
      return false;

   return GlobalVariableSetOnCondition(orderBarKey, (double)bar, previous);
}

void SubmitOrder(const int direction, const datetime bar, const MqlTick &tick)
{
   if(!IsPractice() || submissionsPaused)
      return;

   if(!MQLInfoInteger(MQL_TRADE_ALLOWED) || !AccountInfoInteger(ACCOUNT_TRADE_EXPERT) ||
      !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ||
      (!IsTester() && !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)))
   {
      Print("Signal skipped because automated trading is disabled.");
      return;
   }

   if(tick.bid <= 0 || tick.ask < tick.bid || (tick.ask - tick.bid) / Pip > MaxSpreadPips + 1e-8)
   {
      Print("Signal skipped because the quote is invalid or the spread is above the limit.");
      return;
   }

   const double minLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   const double maxLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   const double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(lotStep <= 0 || TradeLots < minLots || TradeLots > maxLots ||
      MathAbs(TradeLots / lotStep - MathRound(TradeLots / lotStep)) > 1e-8)
   {
      Print("Signal skipped because the lot size does not match the symbol's volume rules.");
      return;
   }

   const double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickSize <= 0)
   {
      Print("Signal skipped because the symbol's tick size is unavailable.");
      return;
   }

   const bool buy = direction > 0;
   const double entry = buy ? tick.ask : tick.bid;
   const double stop = NormalizeDouble(MathRound((entry - direction * StopLossPips * Pip) / tickSize) * tickSize, _Digits);
   const double target = NormalizeDouble(MathRound((entry + direction * TakeProfitPips * Pip) / tickSize) * tickSize, _Digits);
   const double exitQuote = buy ? tick.bid : tick.ask;
   const double minStop = MathMax(tickSize, SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point);
   if(stop <= 0 || target <= 0 || direction * (exitQuote - stop) + tickSize * 1e-8 < minStop ||
      direction * (target - exitQuote) + tickSize * 1e-8 < minStop)
   {
      Print("Signal skipped because the stop or target is too close to the current quote.");
      return;
   }

   if(!trade.SetTypeFillingBySymbol(_Symbol))
   {
      Print("Signal skipped because the symbol's order filling mode is unavailable.");
      return;
   }
   if(HasExposure())
   {
      Print("Signal skipped because there is already a position or order on this symbol.");
      return;
   }
   if(!ClaimBar(bar))
      return;

   const bool sent = buy
      ? trade.Buy(TradeLots, _Symbol, entry, stop, target, "ForexDemoEA")
      : trade.Sell(TradeLots, _Symbol, entry, stop, target, "ForexDemoEA");
   const uint result = trade.ResultRetcode();
   PrintFormat("%s request, sent=%d, result=%u (%s), deal=%I64u, order=%I64u",
               buy ? "Buy" : "Sell", (int)sent, result, trade.ResultRetcodeDescription(),
               trade.ResultDeal(), trade.ResultOrder());

   if(result == TRADE_RETCODE_TIMEOUT || result == TRADE_RETCODE_CONNECTION)
   {
      submissionsPaused = true;
      Print("Order status could not be confirmed. Check Trade and History before reattaching the EA.");
   }
}

void OnTick()
{
   if(!IsPractice() || submissionsPaused)
      return;

   const datetime bar = iTime(_Symbol, SignalTimeframe, 0);
   if(bar <= 0 || bar == lastBar)
      return;
   if(lastBar == 0)
   {
      lastBar = bar;
      return;
   }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick) || tick.time < bar)
      return;
   // Avoid acting on an old crossover after a market break or reconnect.
   if(tick.time - bar >= EntryWindowSeconds ||
      iTime(_Symbol, SignalTimeframe, 1) != bar - PeriodSeconds(SignalTimeframe))
   {
      lastBar = bar;
      return;
   }

   double fast[2], slow[2];
   // CopyBuffer puts the older closed bar first when copying shifts 1 and 2.
   if(CopyBuffer(fastHandle, 0, 1, 2, fast) != 2 ||
      CopyBuffer(slowHandle, 0, 1, 2, slow) != 2 ||
      fast[0] == EMPTY_VALUE || fast[1] == EMPTY_VALUE ||
      slow[0] == EMPTY_VALUE || slow[1] == EMPTY_VALUE)
      return;

   if(iTime(_Symbol, SignalTimeframe, 0) != bar)
      return;

   lastBar = bar;
   const int direction = Crossover(fast[0], slow[0], fast[1], slow[1]);
   if(direction != 0)
      SubmitOrder(direction, bar, tick);
}
