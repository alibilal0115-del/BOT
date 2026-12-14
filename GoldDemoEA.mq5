#property version "1.69"
#property description "One-minute XAU/USD, EUR/USD and GBP/USD scalper for MT5 demo and Strategy Tester."

#include <Trade\Trade.mqh>

input int TrendFastEmaPeriod = 9;
input int TrendSlowEmaPeriod = 21;
const double TradeLots = 0.01;
const ENUM_TIMEFRAMES SignalTimeframe = PERIOD_M1;
const ENUM_TIMEFRAMES TrendTimeframe = PERIOD_M5;
const ENUM_TIMEFRAMES ContextTimeframe = PERIOD_M15;
const int EntryWindowSeconds = 12;
input bool CloseOnOppositeSignal = true;
input bool ReverseOnOppositeSignal = true;  // The new entry still requires M5 confirmation.
input int MaxHoldingMinutes = 5;
input bool ExitOnFailedBreakout = false;
input bool TightEntryCosts = false;
input bool UsePullbackEntry = true;
input bool UseGoldEmaPullbackEntry = false;
input bool UseGoldM5CompressionEntry = false;
input bool UseGoldM1RangeEntry = false;
input bool RelaxGoldM5CompressionGate = false;
input bool RelaxGoldM5CompressionSpread = false;
input bool RelaxGoldM5CompressionClearance = false;
input bool RequireGoldEmaPriorBarBreak = false;
input double GoldEmaPriorBarBreakAtr = 0.0;
input bool AllowMomentumBreakout = false;
input double MinimumBreakoutRangeFraction = 0.0;
input int MaxOpenPositionsPerSymbol = 1;
input bool ConfirmWithFiveCandles = false;
input bool UseRecentChartTargetRoom = false;
input bool RequireGoldSwingTargetRoom = false;
input bool EnableFeeBreakEven = false;
input bool ManagePositionsByM5Trend = false;
input bool RequireTradeSessionRunway = false;
input int TradeSessionExitBufferSeconds = 120;

enum ENUM_GOLD_ENTRY_FILTER
{
   GOLD_ENTRY_EXISTING = 0,          // Existing entry
   GOLD_ENTRY_IMPULSE = 1,           // Three-minute impulse
   GOLD_ENTRY_REVERSAL = 2,          // Two-bar short reversal
   GOLD_ENTRY_IMPULSE_REVERSAL = 3,  // Impulse and short reversal
   GOLD_ENTRY_TREND_FIVE = 4         // Two closed M5 trend bars and five-candle structure
};
input ENUM_GOLD_ENTRY_FILTER GoldEntryFilter = GOLD_ENTRY_EXISTING;
const double GoldImpulseFloorUSD = 2.0; // USD per ounce
const double GoldReversalQuoteScale = 2000.0;
const int GoldPullbackFastEma = 21;
const int GoldPullbackSlowEma = 100;
const int GoldPullbackAtrPeriod = 14;
const int GoldPullbackSlopeBars = 5;
const double GoldPullbackTouchAtr = 0.20;
const double GoldPullbackSlopeAtr = 0.10;
const double GoldCompressionMaxRangeFraction = 0.50;

// Price distances use gold quote units. Each unit maps to 2.5 pips on EUR/USD and GBP/USD.
input double StopDistance = 1.60;
input double TargetDistance = 2.40;
input double MinimumNetTargetGBP = 0.00;
input double GoldRoundTripCommissionUSD = 0.30;
input double ForexRoundTripCommissionUSD = 0.08;
input double MaxSpread = 0.50;
input bool EnableTrailingStop = true;
input double TrailStart = 1.25;
input double TrailDistance = 0.65;
input double TrailStep = 0.20;
input double MaxPlannedTradeLoss = 8.00;  // Account currency
input double MaxDailyLoss = 20.00;       // Account currency
input double MaxOneMinuteRange = 3.00;   // USD per ounce
input double MaxEntryDrift = 0.50;       // USD per ounce from the signal candle close
input bool RequireStrongerSetup = true;
const double StrongCloseFraction = 0.80;
const double StrongTrendGap = 0.60;     // USD per ounce
const double GoldCompressionTrendGap = 0.20;
const int RangeLookbackBars = 5;
const double StopToMeanRange = 1.20;
const double BreakoutHoldFraction = 0.10;
const double GoldCompressionClearanceSpreadFraction = 0.75;
const int PullbackDeadlineBars = 2;
const double MinimumPullbackStopFraction = 0.50;
const double TargetToMeanRangeM5 = 1.25;
const int TargetRoomLookbackM15 = 4;
const int GoldSwingLookbackM15 = 8;
const double BreakEvenTargetProgress = 0.50;
const int TrendExtensionMinutes = 5;
const int MaxConversionQuoteAgeSeconds = 180;
const double MaxScalpStop = 3.10;
const double MaxSpreadFraction = 0.25;
const double GoldCompressionSpreadFraction = 0.2875;
const double TightMaxSpread = 0.35;
const double TightMaxScalpStop = 2.20;
const double FailedBreakoutMinLoss = 0.10;
const double ContextOpposingGap = 0.60;
input bool UseLossFeedback = true;
const double MaterialLoss = 0.75;       // Account currency on gold, scaled price move on forex
const double ForexDistanceScale = 0.00025;
const int LossCooldownHours = 168;
const double PostLossCloseFraction = 0.90;
const double PostLossSpread = 0.35;     // USD per ounce

input int NewsMinutesBefore = 30;
input int NewsMinutesAfter = 30;
input bool PauseNewEntries = false;
input bool TesterWithoutNews = false;
input string TesterNewsFile = "GoldNews.txt";

input bool LimitEntryHours = false;
input int EntryStartHour = 6;  // Broker server time
input int EntryEndHour = 20;
input ulong ExpertId = 12092027;

CTrade trade;
int fastHandle = INVALID_HANDLE;
int slowHandle = INVALID_HANDLE;
int contextFastHandle = INVALID_HANDLE;
int contextSlowHandle = INVALID_HANDLE;
int goldPullbackFastHandle = INVALID_HANDLE;
int goldPullbackSlowHandle = INVALID_HANDLE;
int goldPullbackAtrHandle = INVALID_HANDLE;
datetime lastBar = 0;
datetime lastTrailRequest = 0;
datetime lastScalpClose = 0;
datetime lastRiskCheck = 0;
datetime lastRiskClose = 0;
datetime riskHaltDay = 0;
string signalKey;
string riskKey;
bool requestsPaused = false;
double distanceScale = 1.0;
double roundTripCommissionUSD = 0.0;
double contractUnits = 0.0;
string gbpUsdSymbol;
datetime historicalNews[];
datetime newsCoverageStart = 0;
datetime newsCoverageEnd = 0;
int pendingPullbackSide = 0;
datetime pendingPullbackBar = 0;
double pendingBreakout = 0.0;
datetime trendCheckedBar = 0;
int lastClosedTrend = 0;

struct PositionOutcome
{
   ulong id;
   int side;
   double opened;
   double closed;
   double pnl;
   datetime exitTime;
   bool mixed;
};

bool IsTester()
{
   return MQLInfoInteger(MQL_TESTER) != 0;
}

bool IsPractice()
{
   return IsTester() || AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_DEMO;
}

bool CanTrade()
{
   return IsPractice() && !requestsPaused && MQLInfoInteger(MQL_TRADE_ALLOWED) &&
          AccountInfoInteger(ACCOUNT_TRADE_EXPERT) && AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) &&
          (IsTester() || TerminalInfoInteger(TERMINAL_TRADE_ALLOWED));
}

bool Positive(const double value)
{
   return MathIsValidNumber(value) && value > 0.0;
}

string FindGbpUsd()
{
   if(SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE) == "GBP")
      return _Symbol;
   if(SymbolSelect("GBPUSD", true))
      return "GBPUSD";
   const int count = SymbolsTotal(false);
   for(int index = 0; index < count; ++index)
   {
      const string symbol = SymbolName(index, false);
      if(SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE) == "GBP" &&
         SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT) == "USD" && SymbolSelect(symbol, true))
         return symbol;
   }
   return "";
}

double GbpUsdAsk(const MqlTick &entryTick)
{
   MqlTick conversion;
   if(gbpUsdSymbol == _Symbol)
      return entryTick.ask;
   if(!SymbolInfoTick(gbpUsdSymbol, conversion) || !Positive(conversion.ask) ||
      conversion.time <= 0 || entryTick.time - conversion.time > MaxConversionQuoteAgeSeconds ||
      conversion.time - entryTick.time > 1)
      return 0.0;
   return conversion.ask;
}

double MarketDistance(const double distance)
{
   return distance * distanceScale;
}

datetime ParseNewsTimestamp(const string line)
{
   if(StringLen(line) != 19)
      return 0;
   const datetime timestamp = StringToTime(line);
   return TimeToString(timestamp, TIME_DATE | TIME_SECONDS) == line ? timestamp : 0;
}

bool ReadTesterNews()
{
   const int file = FileOpen(TesterNewsFile, FILE_READ | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(file == INVALID_HANDLE)
   {
      Print("Copy a dated news schedule to the terminal's Common Files folder, or explicitly enable TesterWithoutNews for a baseline.");
      return false;
   }

   // Header lines declare coverage. Every remaining line is a high-impact event in broker time.
   newsCoverageStart = ParseNewsTimestamp(FileReadString(file));
   newsCoverageEnd = ParseNewsTimestamp(FileReadString(file));
   bool valid = newsCoverageStart > 0 && newsCoverageEnd > newsCoverageStart;
   while(valid && !FileIsEnding(file))
   {
      string line = FileReadString(file);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(StringLen(line) == 0)
         continue;
      const datetime eventTime = ParseNewsTimestamp(line);
      const int index = ArraySize(historicalNews);
      if(eventTime < newsCoverageStart || eventTime > newsCoverageEnd ||
         ArrayResize(historicalNews, index + 1, 256) != index + 1)
         valid = false;
      else
         historicalNews[index] = eventTime;
   }
   FileClose(file);
   if(!valid)
      Print("News schedule requires two valid coverage timestamps followed by event timestamps within that period.");
   else
      ArraySort(historicalNews);
   return valid;
}

int OnInit()
{
   if(!IsPractice())
   {
      Print("GoldDemoEA requires a demo account or Strategy Tester.");
      return INIT_FAILED;
   }

   string name = _Symbol;
   StringToUpper(name);
   const string base = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE);
   const bool gold = base == "XAU" || StringFind(name, "XAUUSD") >= 0 || StringFind(name, "GOLD") >= 0;
   const bool forex = base == "EUR" || base == "GBP";
   if(SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT) != "USD" || (!gold && !forex))
   {
      Print("Choose your broker's XAU/USD, EUR/USD or GBP/USD symbol.");
      return INIT_FAILED;
   }
   const bool goldRangeEntry = UseGoldM5CompressionEntry || UseGoldM1RangeEntry;
   if(!gold && (GoldEntryFilter != GOLD_ENTRY_EXISTING || RequireGoldSwingTargetRoom ||
                UseGoldEmaPullbackEntry || goldRangeEntry))
   {
      Print("The gold entry filters require XAU/USD.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(UseGoldEmaPullbackEntry && (GoldEntryFilter != GOLD_ENTRY_TREND_FIVE || UsePullbackEntry))
   {
      Print("The gold EMA entry uses the five-candle trend filter and replaces the legacy breakout pullback.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(goldRangeEntry &&
      (GoldEntryFilter != GOLD_ENTRY_TREND_FIVE || UsePullbackEntry || UseGoldEmaPullbackEntry ||
       (UseGoldM5CompressionEntry && UseGoldM1RangeEntry)))
   {
      Print("Select one gold range trigger with the five-candle trend preset and pullback entries off.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if((RelaxGoldM5CompressionGate || RelaxGoldM5CompressionSpread || RelaxGoldM5CompressionClearance) &&
      !goldRangeEntry)
   {
      Print("The range-entry trend, spread and clearance options require a gold range trigger.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(RequireGoldEmaPriorBarBreak && !UseGoldEmaPullbackEntry)
   {
      Print("Prior-bar confirmation requires the gold EMA pullback entry.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(!MathIsValidNumber(GoldEmaPriorBarBreakAtr) || GoldEmaPriorBarBreakAtr < 0.0)
   {
      Print("The gold prior-bar break distance must be a nonnegative ATR multiple.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(RequireGoldSwingTargetRoom && SymbolInfoInteger(_Symbol, SYMBOL_CHART_MODE) != SYMBOL_CHART_MODE_BID)
   {
      Print("The gold swing filter requires a bid-based chart.");
      return INIT_PARAMETERS_INCORRECT;
   }
   distanceScale = gold ? 1.0 : ForexDistanceScale;
   roundTripCommissionUSD = gold ? GoldRoundTripCommissionUSD : ForexRoundTripCommissionUSD;
   contractUnits = TradeLots * SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);

   if(TrendFastEmaPeriod < 2 || TrendSlowEmaPeriod <= TrendFastEmaPeriod ||
      MaxHoldingMinutes < 1 || MaxHoldingMinutes > 30 ||
      MaxOpenPositionsPerSymbol < 1 || MaxOpenPositionsPerSymbol > 2 ||
      TradeSessionExitBufferSeconds < 0 || TradeSessionExitBufferSeconds > 3600 ||
      !MathIsValidNumber(MinimumBreakoutRangeFraction) || MinimumBreakoutRangeFraction < 0 ||
      !Positive(StopDistance) || StopDistance > MaxScalpStop || !Positive(TargetDistance) ||
      !MathIsValidNumber(MinimumNetTargetGBP) || MinimumNetTargetGBP < 0 || !Positive(contractUnits) ||
      !MathIsValidNumber(roundTripCommissionUSD) || roundTripCommissionUSD < 0 ||
      !Positive(MaxSpread) || ExpertId == 0 || !Positive(MaxPlannedTradeLoss) ||
      !Positive(MaxDailyLoss) || MaxPlannedTradeLoss > MaxDailyLoss ||
      !Positive(MaxOneMinuteRange) || !Positive(MaxEntryDrift) ||
      NewsMinutesBefore < 1 || NewsMinutesBefore > 1440 ||
      NewsMinutesAfter < 1 || NewsMinutesAfter > 1440 ||
      (EnableTrailingStop && (!Positive(TrailStart) || !Positive(TrailDistance) || !Positive(TrailStep))) ||
      (LimitEntryHours && (EntryStartHour < 0 || EntryStartHour > 23 || EntryEndHour < 0 ||
                           EntryEndHour > 23 || EntryStartHour == EntryEndHour)))
   {
      Print("Check the EMA periods, holding time, price distances, loss limits and entry hours.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(MinimumNetTargetGBP > 0)
   {
      gbpUsdSymbol = FindGbpUsd();
      if(gbpUsdSymbol == "")
      {
         Print("Select your broker's GBP/USD symbol for the sterling take-profit calculation.");
         return INIT_FAILED;
      }
   }

   if(!IsTester())
   {
      signalKey = StringFormat("GoldDemo.%I64d.%s", AccountInfoInteger(ACCOUNT_LOGIN), _Symbol);
      riskKey = StringFormat("GoldRisk.%I64d.%I64u.%s", AccountInfoInteger(ACCOUNT_LOGIN), ExpertId, _Symbol);
      if(StringLen(riskKey) > 63)
         return INIT_FAILED;
      if(!GlobalVariableTemp(signalKey) && !GlobalVariableCheck(signalKey))
      {
         Print("Could not initialise the signal guard. Error ", GetLastError());
         return INIT_FAILED;
      }
   }
   else if(TesterWithoutNews)
      Print("Baseline backtest: economic news filter explicitly disabled in Strategy Tester.");
   else if(!ReadTesterNews())
      return INIT_PARAMETERS_INCORRECT;

   fastHandle = iMA(_Symbol, TrendTimeframe, TrendFastEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   slowHandle = iMA(_Symbol, TrendTimeframe, TrendSlowEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   contextFastHandle = iMA(_Symbol, ContextTimeframe, TrendFastEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   contextSlowHandle = iMA(_Symbol, ContextTimeframe, TrendSlowEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(fastHandle == INVALID_HANDLE || slowHandle == INVALID_HANDLE ||
      contextFastHandle == INVALID_HANDLE || contextSlowHandle == INVALID_HANDLE)
   {
      Print("Could not initialise the moving averages. Error ", GetLastError());
      return INIT_FAILED;
   }
   if(UseGoldEmaPullbackEntry)
   {
      goldPullbackFastHandle = iMA(_Symbol, SignalTimeframe, GoldPullbackFastEma, 0, MODE_EMA, PRICE_CLOSE);
      goldPullbackSlowHandle = iMA(_Symbol, SignalTimeframe, GoldPullbackSlowEma, 0, MODE_EMA, PRICE_CLOSE);
      goldPullbackAtrHandle = iATR(_Symbol, SignalTimeframe, GoldPullbackAtrPeriod);
      if(goldPullbackFastHandle == INVALID_HANDLE || goldPullbackSlowHandle == INVALID_HANDLE ||
         goldPullbackAtrHandle == INVALID_HANDLE)
      {
         Print("Could not initialise the gold EMA pullback indicators. Error ", GetLastError());
         return INIT_FAILED;
      }
   }

   trade.SetExpertMagicNumber(ExpertId);
   trade.SetAsyncMode(false);
   trade.SetMarginMode();
   trade.SetDeviationInPoints((ulong)MathMax(1.0, MathRound(MarketDistance(0.10) / _Point)));
   PrintFormat("GoldDemoEA ready on %s. Signal=%s, lots=%.2f, pullback=%s, momentum=%s, breakout fraction=%.2f, stop base=%.*f, news=%d/%d minutes, positions=%d, trading=%s.",
               _Symbol, EnumToString(SignalTimeframe), TradeLots, UsePullbackEntry ? "on" : "off",
               AllowMomentumBreakout ? "on" : "off", MinimumBreakoutRangeFraction, _Digits, MarketDistance(StopDistance),
               NewsMinutesBefore, NewsMinutesAfter, MultiPositionMode() ? MaxOpenPositionsPerSymbol : 1,
               CanTrade() ? "on" : "off");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(fastHandle != INVALID_HANDLE)
      IndicatorRelease(fastHandle);
   if(slowHandle != INVALID_HANDLE)
      IndicatorRelease(slowHandle);
   if(contextFastHandle != INVALID_HANDLE)
      IndicatorRelease(contextFastHandle);
   if(contextSlowHandle != INVALID_HANDLE)
      IndicatorRelease(contextSlowHandle);
   if(goldPullbackFastHandle != INVALID_HANDLE)
      IndicatorRelease(goldPullbackFastHandle);
   if(goldPullbackSlowHandle != INVALID_HANDLE)
      IndicatorRelease(goldPullbackSlowHandle);
   if(goldPullbackAtrHandle != INVALID_HANDLE)
      IndicatorRelease(goldPullbackAtrHandle);
}

// Entry geometry adapted from Stanley Daniels' MIT-licensed MT5 EMA Pullback EA.
int GoldEmaPullbackSignal(const datetime bar, const MqlRates &previous, const MqlRates &trigger, double &reference)
{
   const double range = trigger.high - trigger.low;
   const double body = trigger.close - trigger.open;
   if(range <= 0 || MathAbs(body) < range * 0.55)
      return 0;

   const int minute = PeriodSeconds(SignalTimeframe);
   double fast[1], slow[6], atr[1];
   if(CopyBuffer(goldPullbackFastHandle, 0, 1, 1, fast) != 1 ||
      CopyBuffer(goldPullbackSlowHandle, 0, 1, GoldPullbackSlopeBars + 1, slow) != GoldPullbackSlopeBars + 1 ||
      CopyBuffer(goldPullbackAtrHandle, 0, 1, 1, atr) != 1 ||
      iTime(_Symbol, SignalTimeframe, GoldPullbackSlopeBars + 1) != bar - (GoldPullbackSlopeBars + 1) * minute ||
      iTime(_Symbol, SignalTimeframe, 0) != bar)
      return 0;

   const double slowNow = slow[GoldPullbackSlopeBars];
   if(fast[0] == EMPTY_VALUE || slow[0] == EMPTY_VALUE || slowNow == EMPTY_VALUE || atr[0] == EMPTY_VALUE ||
      !Positive(fast[0]) || !Positive(slow[0]) || !Positive(slowNow) || !Positive(atr[0]))
      return 0;

   const int direction = body > 0 ? 1 : -1;
   const double wick = direction > 0 ? trigger.low : trigger.high;
   if(direction * (fast[0] - slowNow) <= 0 ||
      direction * (slowNow - slow[0]) < GoldPullbackSlopeAtr * atr[0] ||
      direction * (wick - fast[0]) > GoldPullbackTouchAtr * atr[0] ||
      direction * (wick - slowNow) <= 0 || direction * (trigger.close - fast[0]) <= 0)
      return 0;

   const double priorExtreme = direction > 0 ? previous.high : previous.low;
   const double clearance = direction * (trigger.close - priorExtreme);
   if(RequireGoldEmaPriorBarBreak &&
      (clearance <= 0.0 || clearance + 1e-8 < GoldEmaPriorBarBreakAtr * atr[0]))
      return 0;

   reference = fast[0];
   return direction;
}

int GoldM5CompressionSignal(const datetime bar, const MqlRates &previous, const MqlRates &trigger,
                            double &reference)
{
   const int minute = PeriodSeconds(SignalTimeframe);
   const int fiveMinutes = PeriodSeconds(TrendTimeframe);
   const datetime boxClose = bar - bar % fiveMinutes;
   const int elapsedBars = (int)((bar - boxClose) / minute);
   if(elapsedBars < 1 || elapsedBars > 4)
      return 0;

   MqlRates box[2];
   if(CopyRates(_Symbol, TrendTimeframe, 1, 2, box) != 2 ||
      box[0].time != boxClose - 2 * fiveMinutes || box[1].time != boxClose - fiveMinutes ||
      iTime(_Symbol, TrendTimeframe, 0) != boxClose)
      return 0;
   const double top = box[0].high;
   const double bottom = box[0].low;
   const double insideRange = box[1].high - box[1].low;
   if(box[1].high >= top || box[1].low <= bottom || insideRange <= 0 ||
      insideRange > GoldCompressionMaxRangeFraction * (top - bottom))
      return 0;

   const double body = trigger.close - trigger.open;
   const double range = trigger.high - trigger.low;
   if(range <= 0 || MathAbs(body) < range * 0.55 || previous.close < bottom || previous.close > top ||
      trigger.open < bottom || trigger.open > top)
      return 0;

   const int direction = body > 0 ? 1 : -1;
   const double edge = direction > 0 ? top : bottom;
   if(direction * (trigger.close - edge) <= 0)
      return 0;

   // Earlier post-compression closes must still be in the mother candle's range.
   // Shift 3 excludes the trigger and the preceding close already checked above.
   MqlRates earlier[2];
   const int earlierCount = elapsedBars - 2;
   if(earlierCount > 0)
   {
      if(CopyRates(_Symbol, SignalTimeframe, 3, earlierCount, earlier) != earlierCount)
         return 0;
      for(int index = 0; index < earlierCount; ++index)
      {
         if(earlier[index].time != boxClose + index * minute ||
            earlier[index].close < bottom || earlier[index].close > top)
            return 0;
      }
   }
   if(iTime(_Symbol, SignalTimeframe, 0) != bar)
      return 0;

   reference = edge;
   return direction;
}

int GoldM1RangeSignal(const datetime bar, const MqlRates &trigger, double &reference)
{
   const int minute = PeriodSeconds(SignalTimeframe);
   const int trendSeconds = PeriodSeconds(TrendTimeframe);
   MqlRates setup[5];
   if(CopyRates(_Symbol, SignalTimeframe, 2, ArraySize(setup), setup) != ArraySize(setup) ||
      trigger.time != bar - minute || iTime(_Symbol, SignalTimeframe, 0) != bar)
      return 0;
   double top = setup[0].high;
   double bottom = setup[0].low;
   for(int index = 0; index < ArraySize(setup); ++index)
   {
      if(setup[index].time != bar - (ArraySize(setup) + 1 - index) * minute)
         return 0;
      top = MathMax(top, setup[index].high);
      bottom = MathMin(bottom, setup[index].low);
   }

   const double body = trigger.close - trigger.open;
   const double triggerRange = trigger.high - trigger.low;
   if(top <= bottom || triggerRange <= 0 || MathAbs(body) < 0.55 * triggerRange ||
      trigger.open < bottom || trigger.open > top)
      return 0;

   const int direction = body > 0 ? 1 : -1;
   const double edge = direction > 0 ? top : bottom;
   if(direction * (trigger.close - edge) <= 0)
      return 0;

   // When the trigger ends an M5 candle, exclude that candle from the width benchmark.
   const int trendShift = bar % trendSeconds == 0 ? 2 : 1;
   const double typicalRange = ClosedTrueRange(TrendTimeframe, bar, false, trendShift);
   if(typicalRange <= 0 || top - bottom > typicalRange + 1e-8 ||
      iTime(_Symbol, SignalTimeframe, 0) != bar)
      return 0;

   reference = edge;
   return direction;
}

int CandleSignal(const MqlRates &first, const MqlRates &middle, const MqlRates &trigger,
                 double &breakout, bool &momentumOnly)
{
   momentumOnly = false;
   const double range = trigger.high - trigger.low;
   const double body = trigger.close - trigger.open;
   if(range <= 0 || MathAbs(body) < range * 0.55)
      return 0;

   // A pullback makes a lower low in a long setup or a higher high in a short setup.
   // Require a strong close through both earlier candles before signalling.
   if(body > 0 && middle.low < first.low && middle.high <= first.high &&
      trigger.low >= middle.low && trigger.close > first.high)
   {
      breakout = first.high;
      return 1;
   }
   if(body < 0 && middle.high > first.high && middle.low >= first.low &&
      trigger.high <= middle.high && trigger.close < first.low)
   {
      breakout = first.low;
      return -1;
   }
   if(!AllowMomentumBreakout)
      return 0;

   const int direction = body > 0 ? 1 : -1;
   breakout = direction > 0 ? MathMax(first.high, middle.high) : MathMin(first.low, middle.low);
   // A continuous breakout can qualify for entry, with the original opposite-signal exit rules.
   momentumOnly = direction * (trigger.open - breakout) <= 1e-8 &&
                  direction * (trigger.close - breakout) > 0;
   return momentumOnly ? direction : 0;
}

bool ClaimSignal(const datetime bar)
{
   if(IsTester())
      return true;
   double previous;
   return GlobalVariableGet(signalKey, previous) && previous < (double)bar &&
          GlobalVariableSetOnCondition(signalKey, (double)bar, previous);
}

// A zero ticket means this EA has no position it can manage. If the symbol is occupied, entry is blocked.
ulong ManagedPosition(bool &occupied)
{
   occupied = false;
   ulong managed = 0;
   for(int index = PositionsTotal() - 1; index >= 0; --index)
   {
      const ulong ticket = PositionGetTicket(index);
      if(ticket == 0)
      {
         occupied = true;
         return 0;
      }
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if(occupied)
         return 0;
      occupied = true;
      if((ulong)PositionGetInteger(POSITION_MAGIC) == ExpertId)
         managed = ticket;
   }
   return managed;
}

bool PositionIsOurs(const ulong ticket)
{
   if(!PositionSelectByTicket(ticket) || (ulong)PositionGetInteger(POSITION_MAGIC) != ExpertId)
      return false;
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      return true;

   // On netting accounts, manual trades or another EA can merge into the same position.
   const ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   if(id == 0 || !HistorySelectByPosition(id))
      return false;
   bool found = false;
   for(int index = 0; index < HistoryDealsTotal(); ++index)
   {
      const ulong deal = HistoryDealGetTicket(index);
      if(deal == 0)
         return false;
      const long type = HistoryDealGetInteger(deal, DEAL_TYPE);
      if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL)
         continue;
      if((ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != ExpertId)
         return false;
      found = true;
   }
   return found;
}

bool MultiPositionMode()
{
   return MaxOpenPositionsPerSymbol > 1 && !ManagePositionsByM5Trend &&
          AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
}

void HedgedPositions(ulong &tickets[], bool &blocked)
{
   blocked = false;
   for(int index = PositionsTotal() - 1; index >= 0; --index)
   {
      const ulong ticket = PositionGetTicket(index);
      if(ticket == 0)
      {
         blocked = true;
         continue;
      }
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != ExpertId)
      {
         blocked = true;
         continue;
      }
      const int count = ArraySize(tickets);
      if(ArrayResize(tickets, count + 1) != count + 1)
         blocked = true;
      else
         tickets[count] = ticket;
   }
}

void ManagedTickets(ulong &tickets[])
{
   bool blocked;
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
   {
      HedgedPositions(tickets, blocked);
      return;
   }
   const ulong ticket = ManagedPosition(blocked);
   if(ticket != 0 && ArrayResize(tickets, 1) == 1)
      tickets[0] = ticket;
}

bool IndependentEntryFits(const int direction, double &reservedLoss)
{
   ulong tickets[];
   bool blocked;
   HedgedPositions(tickets, blocked);
   if(blocked || ArraySize(tickets) >= MaxOpenPositionsPerSymbol)
      return false;

   reservedLoss = 0.0;
   const bool buy = direction > 0;
   for(int index = 0; index < ArraySize(tickets); ++index)
   {
      if(!PositionIsOurs(tickets[index]) ||
         (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) != buy)
         return false;
      const double stop = PositionGetDouble(POSITION_SL);
      double result;
      if(!Positive(stop) ||
         !OrderCalcProfit(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol,
                          PositionGetDouble(POSITION_VOLUME), PositionGetDouble(POSITION_PRICE_OPEN), stop, result) ||
         !MathIsValidNumber(result))
         return false;
      reservedLoss += MathMax(0.0, -result);
   }
   return true;
}

bool HasSymbolOrder()
{
   for(int index = OrdersTotal() - 1; index >= 0; --index)
   {
      if(OrderGetTicket(index) == 0 || OrderGetString(ORDER_SYMBOL) == _Symbol)
         return true;
   }
   return false;
}

bool EntryHourAllowed(const datetime time)
{
   if(!LimitEntryHours)
      return true;
   MqlDateTime server;
   if(!TimeToStruct(time, server))
      return false;
   if(EntryStartHour < EntryEndHour)
      return server.hour >= EntryStartHour && server.hour < EntryEndHour;
   return server.hour >= EntryStartHour || server.hour < EntryEndHour;
}

bool ValidQuote(const MqlTick &tick)
{
   return Positive(tick.bid) && Positive(tick.ask) && tick.ask >= tick.bid;
}

double PriceOnTickGrid(const double price, const double tickSize, const bool roundUp)
{
   const double steps = price / tickSize;
   return NormalizeDouble((roundUp ? MathCeil(steps - 1e-8) : MathFloor(steps + 1e-8)) * tickSize, _Digits);
}

bool ConfirmTrade(const string action, const bool sent)
{
   const uint result = trade.ResultRetcode();
   PrintFormat("%s: sent=%d, result=%u (%s), deal=%I64u, order=%I64u", action,
               (int)sent, result, trade.ResultRetcodeDescription(), trade.ResultDeal(), trade.ResultOrder());
   if(result == TRADE_RETCODE_TIMEOUT || result == TRADE_RETCODE_CONNECTION)
   {
      requestsPaused = true;
      Print("Trade status uncertain. Review Trade and History before reattaching GoldDemoEA.");
   }
   return sent && result == TRADE_RETCODE_DONE;
}

bool ContextAllowsEntry(const int direction)
{
   const datetime bar = iTime(_Symbol, ContextTimeframe, 0);
   double fast[1], slow[1];
   if(bar <= 0 || iTime(_Symbol, ContextTimeframe, 1) != bar - PeriodSeconds(ContextTimeframe) ||
      CopyBuffer(contextFastHandle, 0, 1, 1, fast) != 1 ||
      CopyBuffer(contextSlowHandle, 0, 1, 1, slow) != 1 ||
      fast[0] == EMPTY_VALUE || slow[0] == EMPTY_VALUE || !Positive(fast[0]) || !Positive(slow[0]))
      return false;

   const double close = iClose(_Symbol, ContextTimeframe, 1);
   const bool opposing = direction * (fast[0] - slow[0]) < -MarketDistance(ContextOpposingGap) &&
                         direction * (close - fast[0]) < 0;
   return Positive(close) && iTime(_Symbol, ContextTimeframe, 0) == bar && !opposing;
}

double ClosedTrueRange(const ENUM_TIMEFRAMES timeframe, const datetime tickTime, const bool peak = false,
                       const int shift = 1)
{
   const int count = RangeLookbackBars + 1;
   MqlRates candles[];
   const int seconds = PeriodSeconds(timeframe);
   const datetime expectedClose = tickTime - tickTime % seconds - shift * seconds;
   if(CopyRates(_Symbol, timeframe, shift, count, candles) != count ||
      candles[count - 1].time != expectedClose)
      return 0.0;

   double total = 0.0;
   double largest = 0.0;
   for(int index = 1; index < count; ++index)
   {
      if(candles[index].time - candles[index - 1].time != seconds)
         return 0.0;
      const double previousClose = candles[index - 1].close;
      const double range = MathMax(candles[index].high - candles[index].low,
                                   MathMax(MathAbs(candles[index].high - previousClose),
                                           MathAbs(candles[index].low - previousClose)));
      total += range;
      largest = MathMax(largest, range);
   }
   return peak ? largest : total / RangeLookbackBars;
}

bool TargetHasRoom(const int direction, const datetime tickTime, const double quote, const double target)
{
   MqlRates candles[];
   const int period = PeriodSeconds(ContextTimeframe);
   const datetime bar = tickTime - tickTime % period;
   if(CopyRates(_Symbol, ContextTimeframe, 1, TargetRoomLookbackM15, candles) != TargetRoomLookbackM15)
      return false;

   for(int index = 0; index < TargetRoomLookbackM15; ++index)
   {
      if(candles[index].time != bar - period * (TargetRoomLookbackM15 - index))
         return false;
      const double level = direction > 0 ? candles[index].high : candles[index].low;
      if(direction * (level - quote) > 0 && direction * (target - level) >= 0)
         return false;
   }
   return true;
}

bool GoldSwingAllowsTarget(const int direction, const MqlTick &tick, const double target)
{
   const int period = PeriodSeconds(ContextTimeframe);
   const datetime bar = tick.time - tick.time % period;
   MqlRates candles[];
   if(CopyRates(_Symbol, ContextTimeframe, 1, GoldSwingLookbackM15, candles) != GoldSwingLookbackM15 ||
      candles[GoldSwingLookbackM15 - 1].time != bar - period ||
      iTime(_Symbol, ContextTimeframe, 0) != bar)
      return false;

   const bool buy = direction > 0;
   const double exitQuote = buy ? tick.bid : tick.ask;
   const datetime earliest = bar - GoldSwingLookbackM15 * period;
   for(int index = 1; index < GoldSwingLookbackM15 - 1; ++index)
   {
      if(candles[index - 1].time < earliest ||
         candles[index].time - candles[index - 1].time != period ||
         candles[index + 1].time - candles[index].time != period)
         continue;

      const double level = buy ? candles[index].high : candles[index].low;
      const double left = buy ? candles[index - 1].high : candles[index - 1].low;
      const double right = buy ? candles[index + 1].high : candles[index + 1].low;
      if(direction * (level - left) <= 0 || direction * (level - right) <= 0)
         continue;

      // XAU/USD chart prices are bid. A sell's take-profit is triggered by ask.
      const double exitLevel = buy ? level : level + (tick.ask - tick.bid);
      if(direction * (exitLevel - exitQuote) > 1e-8 && direction * (target - exitLevel) >= -1e-8)
         return false;
   }
   return true;
}

bool ReadClosedTrend(const datetime trendBar, double &priorFast, double &latestFast, double &latestSlow,
                     double &latestClose)
{
   const int period = PeriodSeconds(TrendTimeframe);
   double fast[2], slow[1];
   if(trendBar <= 0 || iTime(_Symbol, TrendTimeframe, 1) != trendBar - period ||
      iTime(_Symbol, TrendTimeframe, 2) != trendBar - 2 * period ||
      CopyBuffer(fastHandle, 0, 1, 2, fast) != 2 || CopyBuffer(slowHandle, 0, 1, 1, slow) != 1 ||
      fast[0] == EMPTY_VALUE || fast[1] == EMPTY_VALUE || slow[0] == EMPTY_VALUE ||
      !Positive(fast[0]) || !Positive(fast[1]) || !Positive(slow[0]))
      return false;

   latestClose = iClose(_Symbol, TrendTimeframe, 1);
   if(!Positive(latestClose) || iTime(_Symbol, TrendTimeframe, 0) != trendBar)
      return false;
   priorFast = fast[0];
   latestFast = fast[1];
   latestSlow = slow[0];
   return true;
}

int CurrentClosedTrend()
{
   const datetime trendBar = iTime(_Symbol, TrendTimeframe, 0);
   if(trendBar > 0 && trendBar == trendCheckedBar)
      return lastClosedTrend;

   double priorFast, latestFast, latestSlow, close;
   if(!ReadClosedTrend(trendBar, priorFast, latestFast, latestSlow, close))
      return 0;
   const double gap = MarketDistance(StrongTrendGap);
   lastClosedTrend = 0;
   if(latestFast - latestSlow >= gap && close > latestFast && latestFast > priorFast)
      lastClosedTrend = 1;
   else if(latestSlow - latestFast >= gap && close < latestFast && latestFast < priorFast)
      lastClosedTrend = -1;
   trendCheckedBar = trendBar;
   return lastClosedTrend;
}

bool DirectionAllowed(const int direction, const double closeFraction)
{
   const datetime trendBar = iTime(_Symbol, TrendTimeframe, 0);
   double priorFast, latestFast, latestSlow, close;
   MqlRates recent[2];
   if(!ReadClosedTrend(trendBar, priorFast, latestFast, latestSlow, close) ||
      CopyRates(_Symbol, SignalTimeframe, 0, 2, recent) != 2)
      return false;

   const double emaGap = direction * (latestFast - latestSlow);
   const double requiredTrendGap = RelaxGoldM5CompressionGate ? GoldCompressionTrendGap : StrongTrendGap;
   if(RequireStrongerSetup && (closeFraction + 1e-8 < StrongCloseFraction ||
                               emaGap + 1e-8 < MarketDistance(requiredTrendGap)))
      return false;

   return direction * (close - latestFast) > 0 && direction * (latestFast - priorFast) > 0 &&
          emaGap > 0 &&
          recent[0].high - recent[0].low <= MarketDistance(MaxOneMinuteRange) &&
          recent[1].high - recent[1].low <= MarketDistance(MaxOneMinuteRange) &&
          ContextAllowsEntry(direction);
}

bool NewsAllowsEntry(const datetime now)
{
   const datetime from = now - NewsMinutesAfter * 60;
   const datetime through = now + NewsMinutesBefore * 60 + 15;
   if(IsTester())
   {
      if(TesterWithoutNews)
         return true;
      if(from < newsCoverageStart || through > newsCoverageEnd)
      {
         Print("Entry skipped because the historical news file does not cover this window.");
         return false;
      }
      int left = 0, right = ArraySize(historicalNews);
      while(left < right)
      {
         const int middle = left + (right - left) / 2;
         if(historicalNews[middle] < from)
            left = middle + 1;
         else
            right = middle;
      }
      return left == ArraySize(historicalNews) || historicalNews[left] > through;
   }

   // An unfiltered calendar request covers all countries and currencies.
   MqlCalendarValue releases[];
   ResetLastError();
   const int count = CalendarValueHistory(releases, from, through + 1);
   const int error = GetLastError();
   if(count < 0 || error != 0)
   {
      Print("Entry skipped because the MetaTrader calendar is unavailable. Error ", error);
      return false;
   }

   for(int index = 0; index < count; ++index)
   {
      MqlCalendarEvent event;
      if(!CalendarEventById(releases[index].event_id, event))
      {
         Print("Entry skipped because a calendar event could not be checked.");
         return false;
      }
      if(event.importance == CALENDAR_IMPORTANCE_HIGH &&
         event.time_mode == CALENDAR_TIMEMODE_DATETIME)
      {
         Print("Entry skipped near high-impact news: ", event.name);
         return false;
      }
   }
   return true;
}

datetime BrokerDay(const datetime now)
{
   MqlDateTime day;
   if(!TimeToStruct(now, day))
      return 0;
   day.hour = 0;
   day.min = 0;
   day.sec = 0;
   return StructToTime(day);
}

bool TradingHalted(const datetime day)
{
   if(riskHaltDay == day)
      return true;
   double saved;
   return !IsTester() && GlobalVariableGet(riskKey, saved) && saved == (double)day;
}

double NetDealResult(const ulong ticket)
{
   return HistoryDealGetDouble(ticket, DEAL_PROFIT) + HistoryDealGetDouble(ticket, DEAL_SWAP) +
          HistoryDealGetDouble(ticket, DEAL_COMMISSION) + HistoryDealGetDouble(ticket, DEAL_FEE);
}

bool RealisedToday(const datetime day, const datetime now, double &result)
{
   result = 0.0;
   if(day <= 0 || !HistorySelect(day, now))
      return false;

   const int deals = HistoryDealsTotal();
   for(int index = 0; index < deals; ++index)
   {
      const ulong ticket = HistoryDealGetTicket(index);
      if(ticket == 0)
         return false;
      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol ||
         (ulong)HistoryDealGetInteger(ticket, DEAL_MAGIC) != ExpertId)
         continue;
      result += NetDealResult(ticket);
   }
   return MathIsValidNumber(result);
}

bool NeedsStrongerReentry(const double latestNet, const long secondsSinceExit, const double materialLoss)
{
   return latestNet <= -materialLoss + 1e-8 &&
          secondsSinceExit >= 0 && secondsSinceExit < LossCooldownHours * 3600;
}

bool LossFeedbackAllowsEntry(const int direction, const MqlTick &tick, const double closeFraction)
{
   if(!UseLossFeedback || (closeFraction + 1e-8 >= PostLossCloseFraction &&
                           tick.ask - tick.bid <= MarketDistance(PostLossSpread) + 1e-8))
      return true;

   const datetime now = tick.time;
   const datetime from = now - LossCooldownHours * 3600;
   // Include opening deals for positions closed near the start of the lookback.
   if(!HistorySelect(from - 86400, now))
   {
      Print("Entry skipped because recent trade outcomes could not be checked.");
      return false;
   }

   PositionOutcome outcomes[];
   const int deals = HistoryDealsTotal();
   for(int dealIndex = 0; dealIndex < deals; ++dealIndex)
   {
      const ulong deal = HistoryDealGetTicket(dealIndex);
      if(deal == 0)
         return false;
      if(HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol)
         continue;

      const long type = HistoryDealGetInteger(deal, DEAL_TYPE);
      const ulong id = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      if((type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL) || id == 0)
         continue;

      int index = ArraySize(outcomes) - 1;
      while(index >= 0 && outcomes[index].id != id)
         --index;
      if(index < 0)
      {
         index = ArraySize(outcomes);
         if(ArrayResize(outcomes, index + 1, 32) != index + 1)
            return false;
         ZeroMemory(outcomes[index]);
         outcomes[index].id = id;
      }

      const long entry = HistoryDealGetInteger(deal, DEAL_ENTRY);
      const int side = type == DEAL_TYPE_BUY ? 1 : -1;
      const double volume = HistoryDealGetDouble(deal, DEAL_VOLUME);
      const datetime time = (datetime)HistoryDealGetInteger(deal, DEAL_TIME);
      if((ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != ExpertId ||
         (entry != DEAL_ENTRY_IN && entry != DEAL_ENTRY_OUT) || !Positive(volume) || time <= 0 || time > now)
      {
         outcomes[index].mixed = true;
         continue;
      }

      if(entry == DEAL_ENTRY_IN)
      {
         if(outcomes[index].side != 0 && outcomes[index].side != side)
            outcomes[index].mixed = true;
         outcomes[index].side = side;
         outcomes[index].opened += volume;
      }
      else
      {
         outcomes[index].closed += volume;
         if(time > outcomes[index].exitTime)
            outcomes[index].exitTime = time;
      }
      outcomes[index].pnl += NetDealResult(deal);
   }

   double latestNet = 0.0;
   datetime latestExit = 0;
   for(int index = 0; index < ArraySize(outcomes); ++index)
   {
      if(outcomes[index].mixed || outcomes[index].side != direction || outcomes[index].exitTime < from ||
         outcomes[index].opened <= 0 || !MathIsValidNumber(outcomes[index].pnl) ||
         MathAbs(outcomes[index].opened - outcomes[index].closed) > 1e-8)
         continue;
      if(outcomes[index].exitTime >= latestExit)
      {
         latestExit = outcomes[index].exitTime;
         latestNet = outcomes[index].pnl;
      }
   }
   if(latestNet >= 0)
      return true;

   double materialLoss = MaterialLoss;
   if(distanceScale != 1.0)
   {
      double estimated;
      if(!OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, TradeLots, tick.ask,
                          tick.ask - MarketDistance(MaterialLoss), estimated) || !Positive(-estimated))
         return false;
      materialLoss = -estimated;
   }
   if(!NeedsStrongerReentry(latestNet, now - latestExit, materialLoss))
      return true;

   PrintFormat("Entry skipped after %.2f %s on the last %s. A stronger close and tighter spread are required.",
               latestNet, AccountInfoString(ACCOUNT_CURRENCY), direction > 0 ? "buy" : "sell");
   return false;
}

void HaltForDay(const datetime day)
{
   if(TradingHalted(day))
      return;
   riskHaltDay = day;
   if(!IsTester())
   {
      if(GlobalVariableSet(riskKey, (double)day) == 0)
         Print("Daily loss halt could not be persisted. Error ", GetLastError());
      else
         GlobalVariablesFlush();
   }
   Print("Daily loss limit reached. New entries are paused until the next broker day.");
}

bool EnforceDailyLoss(const datetime now, const ulong &tickets[])
{
   if(now == lastRiskCheck)
      return false;
   lastRiskCheck = now;

   if(ArraySize(tickets) == 0)
      return false;
   const datetime day = BrokerDay(now);
   if(day <= 0)
      return false;

   double floating = 0.0;
   bool hasManagedPosition = false;
   for(int index = 0; index < ArraySize(tickets); ++index)
   {
      if(PositionIsOurs(tickets[index]))
      {
         hasManagedPosition = true;
         floating += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      }
   }
   if(!hasManagedPosition)
      return false;
   double realised;
   if(!TradingHalted(day) && RealisedToday(day, now, realised) && realised + floating <= -MaxDailyLoss)
      HaltForDay(day);
   if(!TradingHalted(day))
      return false;

   if(now - lastRiskClose >= 3 && trade.SetTypeFillingBySymbol(_Symbol))
   {
      lastRiskClose = now;
      for(int index = 0; index < ArraySize(tickets) && CanTrade(); ++index)
      {
         const ulong ticket = tickets[index];
         if(PositionIsOurs(ticket))
            ConfirmTrade("Close at daily loss limit", trade.PositionClose(ticket));
      }
   }
   return true;
}

bool ProtectedAdd(const ulong ticket, const int direction)
{
   if(!ManagePositionsByM5Trend || ticket == 0 || CurrentClosedTrend() != direction ||
      AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING ||
      !PositionIsOurs(ticket) || MathAbs(PositionGetDouble(POSITION_VOLUME) - TradeLots) > 1e-8)
      return false;

   const int side = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
   const double stop = PositionGetDouble(POSITION_SL);
   const double open = PositionGetDouble(POSITION_PRICE_OPEN);
   const double target = PositionGetDouble(POSITION_TP);
   if(side != direction || !Positive(stop) || !Positive(open) || !Positive(target) ||
      direction * (stop - open) + 1e-8 < roundTripCommissionUSD / contractUnits)
      return false;

   // PositionIsOurs selected this net position's deals. Count entries even after a partial exit.
   double openedVolume = 0.0;
   for(int index = 0; index < HistoryDealsTotal(); ++index)
   {
      const ulong deal = HistoryDealGetTicket(index);
      if(deal == 0)
         return false;
      const long type = HistoryDealGetInteger(deal, DEAL_TYPE);
      if((type == DEAL_TYPE_BUY || type == DEAL_TYPE_SELL) &&
         HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_IN)
         openedVolume += HistoryDealGetDouble(deal, DEAL_VOLUME);
   }
   return MathAbs(openedVolume - TradeLots) <= 1e-8;
}

bool GoldPriorM5TrendAllows(const int direction, const datetime bar)
{
   // DirectionAllowed checks the latest completed M5 bar and fast EMA slope.
   // The preceding completed bar must also have been aligned.
   const int trendSeconds = PeriodSeconds(TrendTimeframe);
   const datetime trendBar = bar - bar % trendSeconds;
   double priorFast[1], priorSlow[1];
   if(iTime(_Symbol, TrendTimeframe, 1) != trendBar - trendSeconds ||
      iTime(_Symbol, TrendTimeframe, 2) != trendBar - 2 * trendSeconds ||
      CopyBuffer(fastHandle, 0, 2, 1, priorFast) != 1 || CopyBuffer(slowHandle, 0, 2, 1, priorSlow) != 1 ||
      priorFast[0] == EMPTY_VALUE || priorSlow[0] == EMPTY_VALUE ||
      !Positive(priorFast[0]) || !Positive(priorSlow[0]))
      return false;
   const double priorClose = iClose(_Symbol, TrendTimeframe, 2);
   return iTime(_Symbol, TrendTimeframe, 0) == trendBar && Positive(priorClose) &&
          direction * (priorFast[0] - priorSlow[0]) > 0 && direction * (priorClose - priorFast[0]) > 0;
}

bool GoldTrendFiveAllows(const int direction, const datetime bar)
{
   MqlRates candles[5];
   const int minute = PeriodSeconds(SignalTimeframe);
   if(CopyRates(_Symbol, SignalTimeframe, 1, 5, candles) != 5 ||
      iTime(_Symbol, SignalTimeframe, 0) != bar)
      return false;
   for(int index = 0; index < 5; ++index)
   {
      if(candles[index].time != bar - (5 - index) * minute)
         return false;
   }

   // The newest pair of setup bars must hold a higher floor for buys or a lower ceiling for sells.
   const bool buy = direction > 0;
   const double oldSupport = buy ? MathMin(candles[0].low, candles[1].low)
                                 : MathMax(candles[0].high, candles[1].high);
   const double newSupport = buy ? MathMin(candles[2].low, candles[3].low)
                                 : MathMax(candles[2].high, candles[3].high);
   if(direction * (newSupport - oldSupport) <= 0)
      return false;
   if(!UseGoldEmaPullbackEntry)
   {
      double breakout = buy ? candles[0].high : candles[0].low;
      for(int index = 1; index < 4; ++index)
         breakout = buy ? MathMax(breakout, candles[index].high) : MathMin(breakout, candles[index].low);
      if(direction * (candles[4].close - breakout) <= 0)
         return false;
   }

   return GoldPriorM5TrendAllows(direction, bar);
}

bool GoldEntryFilterAllows(const int direction, const datetime bar)
{
   if(UseGoldM5CompressionEntry || UseGoldM1RangeEntry)
      return GoldPriorM5TrendAllows(direction, bar);
   if(GoldEntryFilter == GOLD_ENTRY_EXISTING)
      return true;
   if(GoldEntryFilter == GOLD_ENTRY_TREND_FIVE)
      return GoldTrendFiveAllows(direction, bar);

   const bool requireImpulse = GoldEntryFilter != GOLD_ENTRY_REVERSAL;
   const bool requireReversal = GoldEntryFilter != GOLD_ENTRY_IMPULSE;
   const int count = requireReversal ? 17 : 4;
   const int minute = PeriodSeconds(SignalTimeframe);
   MqlRates closed[17];
   if(CopyRates(_Symbol, SignalTimeframe, 1, count, closed) != count || iTime(_Symbol, SignalTimeframe, 0) != bar)
      return false;

   // CopyRates places the oldest completed bar first, including across market gaps.
   for(int index = 0; index < count; ++index)
   {
      if(closed[index].time != bar - (count - index) * minute || !Positive(closed[index].close))
         return false;
   }

   const int latest = count - 1;
   if(requireImpulse && direction * (closed[latest].close - closed[latest - 3].close) <= GoldImpulseFloorUSD + 1e-8)
      return false;
   if(!requireReversal)
      return true;

   // Check the last two completed minutes. Three- and five-minute moves
   // must agree with the order, while the preceding ten minutes opposed it.
   for(int offset = 0; offset < 2; ++offset)
   {
      const int index = latest - offset;
      const long current = (long)MathRound(closed[index].close * GoldReversalQuoteScale);
      const long threeAgo = (long)MathRound(closed[index - 3].close * GoldReversalQuoteScale);
      const long fiveAgo = (long)MathRound(closed[index - 5].close * GoldReversalQuoteScale);
      const long fifteenAgo = (long)MathRound(closed[index - 15].close * GoldReversalQuoteScale);
      if(direction * (current - threeAgo) <= 0 || direction * (current - fiveAgo) <= 0 ||
         direction * (fifteenAgo - fiveAgo) <= 0)
         return false;
   }
   return true;
}

bool TradeSessionAllowsEntry(const datetime now)
{
   if(!RequireTradeSessionRunway)
      return true;

   MqlDateTime serverClock;
   if(now <= 0 || !TimeToStruct(now, serverClock))
      return false;

   const int daySeconds = 24 * 60 * 60;
   const int elapsed = serverClock.hour * 3600 + serverClock.min * 60 + serverClock.sec;
   const int holdingMinutes = MaxHoldingMinutes + (ManagePositionsByM5Trend ? TrendExtensionMinutes : 0);
   const int minimumRunway = holdingMinutes * 60 + TradeSessionExitBufferSeconds;
   // A session started on the previous broker day may still be active at midnight.
   for(int dayOffset = 0; dayOffset <= 1; ++dayOffset)
   {
      const ENUM_DAY_OF_WEEK weekday = (ENUM_DAY_OF_WEEK)((serverClock.day_of_week + 7 - dayOffset) % 7);
      const int sessionClock = elapsed + dayOffset * daySeconds;
      for(uint index = 0; ; ++index)
      {
         datetime from, to;
         if(!SymbolInfoSessionTrade(_Symbol, weekday, index, from, to))
            break;

         const long start = (long)from;
         long end = (long)to;
         if(start < 0 || start >= daySeconds || end < 0 || end > 2 * daySeconds || end == start)
            continue;
         if(end < start)
            end += daySeconds;
         if(sessionClock >= start && end - sessionClock >= minimumRunway)
            return true;
      }
   }
   return false;
}

void OpenPosition(const int direction, const datetime bar, const double signalClose, const double closeFraction,
                  const double breakout, const double pullbackWick = 0.0)
{
   MqlTick tick;
   if(PauseNewEntries || !CanTrade() || !SymbolInfoTick(_Symbol, tick) || !ValidQuote(tick))
      return;

   const bool independent = MultiPositionMode();
   bool occupied = false;
   const ulong existing = independent ? 0 : ManagedPosition(occupied);
   const bool adding = occupied && ProtectedAdd(existing, direction);
   double reservedLoss = 0.0;
   if((independent && !IndependentEntryFits(direction, reservedLoss)) ||
      (occupied && !adding) || HasSymbolOrder())
      return;

   const datetime day = BrokerDay(tick.time);
   double realised;
   if(day <= 0 || TradingHalted(day) || !RealisedToday(day, tick.time, realised))
      return;
   if(realised <= -MaxDailyLoss)
   {
      HaltForDay(day);
      return;
   }
   if(!DirectionAllowed(direction, closeFraction))
   {
      Print("Entry skipped because the candle, trend or volatility did not meet the setup rules.");
      return;
   }
   const double meanM1 = ClosedTrueRange(SignalTimeframe, tick.time);
   const double volatilityStop = MathMax(MarketDistance(StopDistance), meanM1 * StopToMeanRange);
   const double maxStop = MarketDistance(TightEntryCosts ? TightMaxScalpStop : MaxScalpStop);
   if(meanM1 <= 0 || volatilityStop > maxStop + 1e-8)
   {
      Print("Entry skipped because the recent price range is too wide for the scalp stop.");
      return;
   }
   if(!NewsAllowsEntry(tick.time))
      return;

   // The calendar query may take time. Use new prices within its checked window.
   const datetime checkedAt = tick.time;
   if(!CanTrade() || !SymbolInfoTick(_Symbol, tick) || !ValidQuote(tick) ||
      tick.time < checkedAt || tick.time - bar >= EntryWindowSeconds || BrokerDay(tick.time) != day)
      return;
   if(!TradeSessionAllowsEntry(tick.time))
   {
      Print("Entry skipped because the broker's trading session does not cover the planned hold and exit buffer.");
      return;
   }
   const double configuredSpread = MarketDistance(TightEntryCosts ? MathMin(MaxSpread, TightMaxSpread) : MaxSpread);
   const double spreadFraction = RelaxGoldM5CompressionSpread ? GoldCompressionSpreadFraction : MaxSpreadFraction;
   const double spreadLimit = MathMin(configuredSpread, volatilityStop * spreadFraction);
   const double spread = tick.ask - tick.bid;
   if(!EntryHourAllowed(tick.time) || spread > spreadLimit + 1e-8 ||
      MathAbs(tick.bid - signalClose) > MarketDistance(MaxEntryDrift) + 1e-8)
   {
      Print("Entry skipped due to spread, entry hours or price moving away from the signal.");
      return;
   }
   const double clearanceSpreadFraction = RelaxGoldM5CompressionClearance ?
                                          GoldCompressionClearanceSpreadFraction : 1.0;
   const double holdDistance = MathMax(spread * clearanceSpreadFraction, meanM1 * BreakoutHoldFraction);
   if(direction * (tick.bid - breakout) + 1e-8 < holdDistance)
   {
      Print("Entry skipped because the quote did not hold beyond the candle breakout.");
      return;
   }

   const double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(lotStep <= 0 || TradeLots < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN) ||
      TradeLots > SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX) ||
      MathAbs(TradeLots / lotStep - MathRound(TradeLots / lotStep)) > 1e-8)
   {
      Print("Entry skipped because the lot size does not match the broker's symbol specifications.");
      return;
   }

   const double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickSize <= 0 || !trade.SetTypeFillingBySymbol(_Symbol))
      return;

   const bool buy = direction > 0;
   const double entry = buy ? tick.ask : tick.bid;
   const double exitQuote = buy ? tick.bid : tick.ask;
   double stopDistance = volatilityStop;
   if(pullbackWick > 0.0)
   {
      const double wickBuffer = MathMax(tickSize, holdDistance);
      const double distanceToWick = direction * (entry - pullbackWick) + wickBuffer;
      const double stopFloor = MathMax(MarketDistance(StopDistance) * MinimumPullbackStopFraction,
                                      spread / MaxSpreadFraction);
      stopDistance = MathMax(distanceToWick, stopFloor);
      if(stopDistance > volatilityStop + 1e-8)
      {
         Print("Entry skipped because the pullback wick requires too wide a stop.");
         return;
      }
   }
   double targetDistance = TargetDistance * stopDistance / StopDistance;
   if(MinimumNetTargetGBP > 0)
   {
      const double conversionAsk = GbpUsdAsk(tick);
      if(!Positive(conversionAsk))
      {
         Print("Entry skipped because the GBP/USD conversion quote is unavailable or stale.");
         return;
      }
      const double minimumDistance = (MinimumNetTargetGBP * conversionAsk + roundTripCommissionUSD) / contractUnits;
      targetDistance = MathMax(targetDistance, minimumDistance);
   }
   double stop = PriceOnTickGrid(entry - direction * stopDistance, tickSize, !buy);
   double target = PriceOnTickGrid(entry + direction * targetDistance, tickSize, buy);
   const double meanM5 = ClosedTrueRange(TrendTimeframe, tick.time);
   double targetRoom = meanM5 * TargetToMeanRangeM5;
   if(UseRecentChartTargetRoom)
      targetRoom = MathMax(targetRoom, ClosedTrueRange(TrendTimeframe, tick.time, true));
   if(meanM5 <= 0 || direction * (target - exitQuote) > targetRoom + 1e-8 ||
      (UseRecentChartTargetRoom && !TargetHasRoom(direction, tick.time, exitQuote, target)))
   {
      Print("Entry skipped because the target is too far for the recent five-minute candle range.");
      return;
   }
   const double minDistance = MathMax(tickSize, SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point);
   if(stop <= 0 || target <= 0 || direction * (exitQuote - stop) + 1e-8 < minDistance ||
      direction * (target - exitQuote) + 1e-8 < minDistance)
   {
      Print("Entry skipped because the broker's minimum stop distance is not met.");
      return;
   }

   double stopProfit;
   if(!OrderCalcProfit(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, TradeLots, entry, stop, stopProfit) ||
      !MathIsValidNumber(stopProfit) || stopProfit >= 0 || -stopProfit > MaxPlannedTradeLoss ||
      realised + stopProfit - reservedLoss <= -MaxDailyLoss)
   {
      Print("Entry skipped because estimated stop loss exceeds the available risk budget.");
      return;
   }
   if(!LossFeedbackAllowsEntry(direction, tick, closeFraction))
      return;

   if(!GoldEntryFilterAllows(direction, bar))
   {
      Print("Entry skipped because the selected gold confirmation did not pass.");
      return;
   }
   const ulong current = independent ? 0 : ManagedPosition(occupied);
   if(HasSymbolOrder() || (!adding && occupied) ||
      (independent && (!IndependentEntryFits(direction, reservedLoss) ||
                       !RealisedToday(day, tick.time, realised) ||
                       realised + stopProfit - reservedLoss <= -MaxDailyLoss)))
      return;
   if(adding)
   {
      if(current != existing || !ProtectedAdd(current, direction))
         return;
      const double average = (PositionGetDouble(POSITION_PRICE_OPEN) + entry) * 0.5;
      const double protectedPrice = average + direction * (roundTripCommissionUSD / contractUnits + tickSize);
      const double floor = PriceOnTickGrid(protectedPrice, tickSize, buy);
      const double currentStop = PositionGetDouble(POSITION_SL);
      stop = buy ? MathMax(currentStop, floor) : MathMin(currentStop, floor);
      target = PositionGetDouble(POSITION_TP);
      if(direction * (exitQuote - stop) + 1e-8 < minDistance ||
         direction * (target - exitQuote) <= spread + minDistance)
         return;
   }
   if(RequireGoldSwingTargetRoom && !GoldSwingAllowsTarget(direction, tick, target))
   {
      Print("Entry skipped because the target is blocked by a confirmed M15 swing or the chart history is unavailable.");
      return;
   }

   const bool sent = buy
      ? trade.Buy(TradeLots, _Symbol, entry, stop, target, "GoldDemoEA")
      : trade.Sell(TradeLots, _Symbol, entry, stop, target, "GoldDemoEA");
   ConfirmTrade((adding ? "Add to " : "") + (buy ? "Buy " : "Sell ") + _Symbol, sent);
}

void StartEntry(const int direction, const datetime bar, const double signalClose, const double closeFraction,
                const double breakout, const bool momentumOnly = false)
{
   if(MinimumBreakoutRangeFraction > 0)
   {
      // Shift 2 uses the closed candles before the breakout candle.
      const double priorRange = ClosedTrueRange(SignalTimeframe, bar, false, 2);
      if(priorRange <= 0)
      {
         Print("Entry skipped because the candles before the breakout are unavailable.");
         return;
      }
      const double displacement = direction * (signalClose - breakout);
      if(displacement + 1e-8 < MinimumBreakoutRangeFraction * priorRange)
      {
         PrintFormat("Entry skipped on %s: breakout displacement %.*f is below %.*f.",
                     _Symbol, _Digits, displacement, _Digits, MinimumBreakoutRangeFraction * priorRange);
         return;
      }
   }
   if(!UsePullbackEntry)
   {
      string setup = momentumOnly ? "Momentum breakout" : "Three-candle breakout";
      if(UseGoldM5CompressionEntry)
         setup = "M5 compression breakout";
      else if(UseGoldM1RangeEntry)
         setup = "M1 rolling range breakout";
      else if(UseGoldEmaPullbackEntry)
         setup = "EMA pullback";
      PrintFormat("%s %s on %s at %s.", setup,
                  direction > 0 ? "buy" : "sell", _Symbol, TimeToString(bar, TIME_DATE | TIME_MINUTES));
      OpenPosition(direction, bar, signalClose, closeFraction, breakout);
      return;
   }
   if(pendingPullbackSide != direction)
   {
      pendingPullbackSide = direction;
      pendingPullbackBar = bar;
      pendingBreakout = breakout;
   }
}

bool CloseHedgedOpposite(const int direction)
{
   ulong tickets[];
   bool blocked;
   HedgedPositions(tickets, blocked);
   if(blocked || ArraySize(tickets) == 0 || !trade.SetTypeFillingBySymbol(_Symbol))
      return false;
   const bool currentBuy = direction < 0;
   for(int index = 0; index < ArraySize(tickets); ++index)
   {
      if(!PositionIsOurs(tickets[index]) ||
         (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) != currentBuy)
         return false;
   }
   for(int index = 0; index < ArraySize(tickets); ++index)
   {
      const ulong ticket = tickets[index];
      if(!CanTrade() || !PositionIsOurs(ticket) || !ConfirmTrade("Close on opposite signal", trade.PositionClose(ticket)))
         return false;
   }
   return true;
}

void HandleSignal(const int direction, const datetime bar, const double signalClose, const double closeFraction,
                  const double breakout, const bool bodyCrossedBreakout, const bool momentumOnly)
{
   if(!CanTrade() || !ClaimSignal(bar) || HasSymbolOrder())
      return;

   if(MultiPositionMode())
   {
      double reservedLoss;
      const bool canOpen = IndependentEntryFits(direction, reservedLoss);
      const bool reverse = !canOpen && !momentumOnly && CloseOnOppositeSignal &&
                           CloseHedgedOpposite(direction) && ReverseOnOppositeSignal;
      if(bodyCrossedBreakout && (canOpen || reverse))
         StartEntry(direction, bar, signalClose, closeFraction, breakout, momentumOnly);
      return;
   }

   bool occupied;
   const ulong ticket = ManagedPosition(occupied);
   if(!occupied)
   {
      if(bodyCrossedBreakout)
         StartEntry(direction, bar, signalClose, closeFraction, breakout, momentumOnly);
      return;
   }

   if(momentumOnly || ticket == 0 || !PositionIsOurs(ticket))
      return;

   const int positionDirection = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
   if(ManagePositionsByM5Trend)
   {
      if(positionDirection == direction && bodyCrossedBreakout && ProtectedAdd(ticket, direction))
         StartEntry(direction, bar, signalClose, closeFraction, breakout);
      return;
   }
   if(!CloseOnOppositeSignal || positionDirection == direction || !trade.SetTypeFillingBySymbol(_Symbol))
      return;

   const bool sent = trade.PositionClose(ticket);
   if(ConfirmTrade("Close on opposite signal", sent) && ReverseOnOppositeSignal && bodyCrossedBreakout)
      StartEntry(direction, bar, signalClose, closeFraction, breakout);
}

bool FiveCandlesSupport(const int direction, const datetime bar)
{
   MqlRates candles[];
   const int period = PeriodSeconds(SignalTimeframe);
   if(CopyRates(_Symbol, SignalTimeframe, 1, RangeLookbackBars, candles) != RangeLookbackBars)
      return false;

   double highest = candles[0].high;
   double lowest = candles[0].low;
   for(int index = 0; index < RangeLookbackBars; ++index)
   {
      if(candles[index].time != bar - period * (RangeLookbackBars - index))
         return false;
      highest = MathMax(highest, candles[index].high);
      lowest = MathMin(lowest, candles[index].low);
   }
   const double close = candles[RangeLookbackBars - 1].close;
   return direction * (close - candles[0].close) > 0 &&
          direction * (close - (highest + lowest) * 0.5) > 0;
}

bool TryPullback(const datetime bar, const MqlRates &candle)
{
   const int direction = pendingPullbackSide;
   if(direction == 0)
      return false;
   const int period = PeriodSeconds(SignalTimeframe);
   if(bar - pendingPullbackBar > period * PullbackDeadlineBars ||
      direction * (candle.close - pendingBreakout) <= 0)
   {
      pendingPullbackSide = 0;
      return false;
   }

   const double mean = ClosedTrueRange(SignalTimeframe, bar);
   const double wick = direction > 0 ? candle.low : candle.high;
   const double range = candle.high - candle.low;
   if(mean <= 0 || range <= 0 || direction * (wick - pendingBreakout) > mean * BreakoutHoldFraction ||
      direction * (candle.close - candle.open) <= 0)
      return false;

   const double closeFraction = direction * (candle.close - wick) / range;
   if(RequireStrongerSetup && closeFraction + 1e-8 < StrongCloseFraction)
      return false;

   pendingPullbackSide = 0;
   if((!ConfirmWithFiveCandles || FiveCandlesSupport(direction, bar)) && ClaimSignal(bar))
      OpenPosition(direction, bar, candle.close, closeFraction, pendingBreakout, wick);
   return true;
}

bool BreakoutFailed(const datetime opened, const MqlTick &tick)
{
   const bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
   const int direction = buy ? 1 : -1;
   const double exitQuote = buy ? tick.bid : tick.ask;
   const double open = PositionGetDouble(POSITION_PRICE_OPEN);
   if(!Positive(open) || direction * (exitQuote - open) > -MarketDistance(FailedBreakoutMinLoss) + 1e-8)
      return false;

   const int period = PeriodSeconds(SignalTimeframe);
   const datetime bar = iTime(_Symbol, SignalTimeframe, 0);
   const datetime closed = iTime(_Symbol, SignalTimeframe, 1);
   const int entryShift = iBarShift(_Symbol, SignalTimeframe, opened, false);
   if(entryShift < 1 || closed != bar - period)
      return false;

   const datetime entryBar = iTime(_Symbol, SignalTimeframe, entryShift);
   if(opened < entryBar || opened - entryBar >= period ||
      iTime(_Symbol, SignalTimeframe, entryShift + 3) != entryBar - 3 * period)
      return false;

   const double boundary = buy ? iHigh(_Symbol, SignalTimeframe, entryShift + 3) :
                                 iLow(_Symbol, SignalTimeframe, entryShift + 3);
   const double close = iClose(_Symbol, SignalTimeframe, 1);
   return Positive(boundary) && Positive(close) && direction * (close - boundary) < 0;
}

bool EnforceScalpExit(const MqlTick &tick, const ulong ticket, const bool mayClose)
{
   if(!PositionSelectByTicket(ticket))
      return false;

   const datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
   if(opened <= 0)
      return false;
   const int direction = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
   if(ManagePositionsByM5Trend && CloseOnOppositeSignal && CurrentClosedTrend() == -direction)
   {
      if(!mayClose || !PositionIsOurs(ticket) || !trade.SetTypeFillingBySymbol(_Symbol))
         return true;
      lastScalpClose = tick.time;
      const bool closed = ConfirmTrade("Close on confirmed M5 reversal", trade.PositionClose(ticket));
      if(closed && !ReverseOnOppositeSignal)
      {
         const datetime bar = iTime(_Symbol, SignalTimeframe, 0);
         if(bar > 0)
         {
            lastBar = bar;
            ClaimSignal(bar);
         }
      }
      return !closed || !ReverseOnOppositeSignal;
   }
   const int holdMinutes = MaxHoldingMinutes + (ManagePositionsByM5Trend ? TrendExtensionMinutes : 0);
   const bool timedOut = tick.time - opened >= holdMinutes * 60;
   if(!timedOut && (!ExitOnFailedBreakout || !BreakoutFailed(opened, tick)))
      return false;
   if(!PositionIsOurs(ticket))
      return false;

   // Consume this bar to prevent an immediate re-entry after an early exit.
   const datetime bar = iTime(_Symbol, SignalTimeframe, 0);
   if(bar > 0)
   {
      lastBar = bar;
      ClaimSignal(bar);
   }
   if(mayClose && trade.SetTypeFillingBySymbol(_Symbol))
   {
      lastScalpClose = tick.time;
      const string reason = timedOut ? "Close at scalp holding limit" : "Close after failed breakout";
      ConfirmTrade(reason, trade.PositionClose(ticket));
   }
   return true;
}

void FollowTrailingStop(const MqlTick &tick, const ulong ticket)
{
   const bool useBreakEven = EnableFeeBreakEven || ManagePositionsByM5Trend;
   if(!EnableTrailingStop && !useBreakEven)
      return;

   if(!PositionSelectByTicket(ticket))
      return;

   const bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
   const int direction = buy ? 1 : -1;
   const double price = buy ? tick.bid : tick.ask;
   const double open = PositionGetDouble(POSITION_PRICE_OPEN);
   const double target = PositionGetDouble(POSITION_TP);
   const double move = direction * (price - open);
   const bool trailReady = EnableTrailingStop && move + 1e-8 >= MarketDistance(TrailStart);
   const bool breakEvenReady = useBreakEven && target > 0 && direction * (target - open) > 0 &&
                              move >= direction * (target - open) * BreakEvenTargetProgress;
   if(!trailReady && !breakEvenReady)
      return;

   const double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickSize <= 0)
      return;

   const double stopLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   const double freezeLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   const double minimumDistance = MathMax(stopLevel, freezeLevel) + tickSize;
   double proposed = 0.0;
   if(trailReady)
   {
      const double distance = MathMax(MarketDistance(TrailDistance), minimumDistance);
      proposed = PriceOnTickGrid(price - direction * distance, tickSize, !buy);
   }
   if(breakEvenReady)
   {
      const double costDistance = roundTripCommissionUSD / contractUnits + tickSize;
      const double floor = PriceOnTickGrid(open + direction * costDistance, tickSize, buy);
      if(direction * (price - floor) + 1e-8 >= minimumDistance &&
         (proposed <= 0 || direction * (floor - proposed) > 0))
         proposed = floor;
   }
   if(!PositionIsOurs(ticket))
      return;
   const double current = PositionGetDouble(POSITION_SL);
   if(proposed <= 0 || (current != 0 && direction * (proposed - current) + 1e-8 < MarketDistance(TrailStep)))
      return;

   lastTrailRequest = tick.time;
   const bool sent = trade.PositionModify(ticket, proposed, target);
   ConfirmTrade("Update trailing stop", sent);
}

void ProcessClosedBar(const MqlTick &tick)
{
   const datetime bar = iTime(_Symbol, SignalTimeframe, 0);
   if(bar <= 0 || bar == lastBar || tick.time < bar)
      return;

   const int period = PeriodSeconds(SignalTimeframe);
   if(lastBar == 0 || tick.time - bar >= EntryWindowSeconds)
   {
      lastBar = bar;
      return;
   }

   // Shift 1 excludes the open candle. CopyRates puts the oldest closed candle first.
   MqlRates bars[3];
   if(CopyRates(_Symbol, SignalTimeframe, 1, 3, bars) != 3 ||
      iTime(_Symbol, SignalTimeframe, 0) != bar)
      return;

   lastBar = bar;
   if(bars[0].time != bar - 3 * period || bars[1].time != bar - 2 * period ||
      bars[2].time != bar - period)
      return;

   if(UsePullbackEntry && TryPullback(bar, bars[2]))
      return;

   double breakout = 0.0;
   bool momentumOnly;
   const int direction = CandleSignal(bars[0], bars[1], bars[2], breakout, momentumOnly);
   if(UseGoldEmaPullbackEntry || UseGoldM5CompressionEntry || UseGoldM1RangeEntry)
   {
      double reference = 0.0;
      int alternateDirection;
      if(UseGoldM5CompressionEntry)
         alternateDirection = GoldM5CompressionSignal(bar, bars[1], bars[2], reference);
      else if(UseGoldM1RangeEntry)
         alternateDirection = GoldM1RangeSignal(bar, bars[2], reference);
      else
         alternateDirection = GoldEmaPullbackSignal(bar, bars[1], bars[2], reference);
      if(alternateDirection != 0)
      {
         const double wick = alternateDirection > 0 ? bars[2].low : bars[2].high;
         const double closeFraction = alternateDirection * (bars[2].close - wick) / (bars[2].high - bars[2].low);
         // Only the existing non-momentum candle signal can close an opposite position.
         const bool entryOnly = direction != alternateDirection || momentumOnly;
         HandleSignal(alternateDirection, bar, bars[2].close, closeFraction, reference, true, entryOnly);
      }
      else if(direction != 0 && !momentumOnly)
         HandleSignal(direction, bar, bars[2].close, 0.0, breakout, false, false);
      return;
   }
   if(direction != 0)
   {
      const double distanceFromWick = direction > 0 ? bars[2].close - bars[2].low : bars[2].high - bars[2].close;
      const double closeFraction = distanceFromWick / (bars[2].high - bars[2].low);
      const bool bodyCrossedBreakout = direction * (bars[2].open - breakout) <= 1e-8;
      HandleSignal(direction, bar, bars[2].close, closeFraction, breakout, bodyCrossedBreakout, momentumOnly);
   }
}

void OnTick()
{
   MqlTick tick;
   if(!CanTrade() || !SymbolInfoTick(_Symbol, tick) || !ValidQuote(tick))
      return;

   ulong tickets[];
   ManagedTickets(tickets);
   if(EnforceDailyLoss(tick.time, tickets))
      return;

   bool closing = false;
   const bool mayClose = tick.time - lastScalpClose >= 3;
   for(int index = 0; index < ArraySize(tickets) && CanTrade(); ++index)
      closing = EnforceScalpExit(tick, tickets[index], mayClose) || closing;
   if(closing)
      return;

   // Trail first so a reversal cannot apply this tick's old quote to a freshly opened position.
   if(tick.time - lastTrailRequest >= 3)
   {
      for(int index = 0; index < ArraySize(tickets) && CanTrade(); ++index)
         FollowTrailingStop(tick, tickets[index]);
   }
   if(CanTrade())
      ProcessClosedBar(tick);
}
