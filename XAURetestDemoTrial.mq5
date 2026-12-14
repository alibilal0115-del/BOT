#property version "1.00"
#property description "XAU/USD rolling-range retest trial on the authorized MetaQuotes demo account only."

#include <Trade\Trade.mqh>

const int TrendFastEmaPeriod = 9;
const int TrendSlowEmaPeriod = 21;
const double TradeLots = 0.01;
const ENUM_TIMEFRAMES SignalTimeframe = PERIOD_M1;
const ENUM_TIMEFRAMES TrendTimeframe = PERIOD_M5;
const ENUM_TIMEFRAMES ContextTimeframe = PERIOD_M15;
const int EntryWindowSeconds = 12;
const bool CloseOnOppositeSignal = true;
const bool ReverseOnOppositeSignal = true;  // The new entry still requires M5 confirmation.
const int MaxHoldingMinutes = 5;
const bool ExitOnFailedBreakout = false;
const bool TightEntryCosts = false;
const bool UsePullbackEntry = false;
const bool UseGoldEmaPullbackEntry = false;
const bool UseGoldM5CompressionEntry = false;
const bool UseGoldM1RangeEntry = true;
const bool RelaxGoldM5CompressionGate = true;
const bool RelaxGoldM5CompressionSpread = true;
const bool RelaxGoldM5CompressionClearance = true;
const bool RequireGoldEmaPriorBarBreak = false;
const double GoldEmaPriorBarBreakAtr = 0;
const bool AllowMomentumBreakout = true;
const double MinimumBreakoutRangeFraction = 0.0;
const int MaxOpenPositionsPerSymbol = 10;
const bool ConfirmWithFiveCandles = false;
const bool UseRecentChartTargetRoom = false;
const bool RequireGoldSwingTargetRoom = false;
const bool EnableFeeBreakEven = false;
const bool ManagePositionsByM5Trend = false;
const bool RequireTradeSessionRunway = true;
const int TradeSessionExitBufferSeconds = 120;

enum ENUM_GOLD_ENTRY_FILTER
{
   GOLD_ENTRY_EXISTING = 0,          // Existing entry
   GOLD_ENTRY_IMPULSE = 1,           // Three-minute impulse
   GOLD_ENTRY_REVERSAL = 2,          // Two-bar short reversal
   GOLD_ENTRY_IMPULSE_REVERSAL = 3,  // Impulse and short reversal
   GOLD_ENTRY_TREND_FIVE = 4         // Two closed M5 trend bars and five-candle structure
};
const ENUM_GOLD_ENTRY_FILTER GoldEntryFilter = GOLD_ENTRY_TREND_FIVE;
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
const double StopDistance = 1.60;
const double TargetDistance = 2.40;
const double MinimumNetTargetGBP = 0.00;
const double GoldRoundTripCommissionUSD = 0.30;
const double ForexRoundTripCommissionUSD = 0.08;
const double MaxSpread = 0.50;
const bool EnableTrailingStop = true;
const double TrailStart = 1.25;
const double TrailDistance = 0.65;
const double TrailStep = 0.20;
const double MaxPlannedTradeLoss = 8.00;  // Account currency
const double MaxDailyLoss = 20.00;       // Account currency
const double MaxOneMinuteRange = 3.00;   // USD per ounce
const double MaxEntryDrift = 0.50;       // USD per ounce from the signal candle close
const bool RequireStrongerSetup = true;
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
const bool UseLossFeedback = true;
const double MaterialLoss = 0.75;       // Account currency on gold, scaled price move on forex
const double ForexDistanceScale = 0.00025;
const int LossCooldownHours = 168;
const double PostLossCloseFraction = 0.90;
const double PostLossSpread = 0.35;     // USD per ounce

const int NewsMinutesBefore = 30;
const int NewsMinutesAfter = 30;
input long AllowedDemoLogin = 0; // Set locally to the authorized demo account.
input bool PauseNewEntries = true; // Keep protective exit management active.
const string TrialPauseFile = "XAURetestDemoTrial.pause";
const string TrialStatusFile = "XAURetestDemoTrial-status.csv";
const string TrialDealsFile = "XAURetestDemoTrial-deals.csv";



const bool UseRetestConfirmation = true;
long retestConsidered=0, retestAccepted=0;
long rollingEvaluations=0, rollingSignals=0;
long ticksSeen = 0, validTicks = 0, entryRequests = 0;
int auditEntryFilterChecks = 0, auditEntryFilterRejections = 0, sessionRejected = 0;
int compressionEvaluations = 0, compressionSignals = 0;
long newsChecks = 0, newsBlocks = 0, newsErrors = 0;
int lastNewsError = 0;
datetime lastNewsCheck = 0;
string lastNewsStatus = "unchecked";
string lastStatus = "";
bool trialInitialized = false;
bool protectionIssue = false;

struct EntrySignalEvidence
{
   ulong deal;
   datetime signalBar;
   datetime priorM5Bar;
   double oldBoundary;
   double newBoundary;
   double priorM5Fast;
   double priorM5Slow;
   double priorM5Close;
   double triggerOpen;
   double triggerClose;
   double triggerHigh;
   double triggerLow;
   datetime boxClose;
   double motherHigh;
   double motherLow;
   double insideHigh;
   double insideLow;
   double previousClose;
   int rollingBars;
   double rollingTop;
   double rollingBottom;
   double rollingBenchmark;
   datetime breakoutOpenTime;
   double retestOpen;
   double retestHigh;
   double retestLow;
   double retestClose;
   double reference;
   double decisionBid;
   double decisionAsk;
};
EntrySignalEvidence setupEvidence;

struct PendingQuoteRetry
{
   datetime bar;
   long quoteMs;
   int direction;
   int managedPositions;
   double signalClose;
   double closeFraction;
   double breakout;
   double spreadLimit;
   double rangeFloor;
   EntrySignalEvidence evidence;
};
PendingQuoteRetry quoteRetry;

const bool LimitEntryHours = false;
const int EntryStartHour = 6;  // Broker server time
const int EntryEndHour = 20;
const ulong ExpertId = 12142026;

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

bool IsPractice()
{
   return !MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_OPTIMIZATION) &&
          AllowedDemoLogin > 0 && AccountInfoInteger(ACCOUNT_LOGIN) == AllowedDemoLogin &&
          AccountInfoString(ACCOUNT_SERVER) == "MetaQuotes-Demo" &&
          AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_DEMO &&
          AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING &&
          AccountInfoString(ACCOUNT_CURRENCY) == "USD" &&
          _Symbol == "XAUUSD" && _Period == PERIOD_M1 &&
          !SymbolInfoInteger(_Symbol, SYMBOL_CUSTOM) &&
          SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE) == "XAU" &&
          SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT) == "USD" &&
          SymbolInfoInteger(_Symbol, SYMBOL_CHART_MODE) == SYMBOL_CHART_MODE_BID;
}

bool CanTrade()
{
   return IsPractice() && TerminalInfoInteger(TERMINAL_CONNECTED) && !requestsPaused &&
          TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) && MQLInfoInteger(MQL_TRADE_ALLOWED) &&
          AccountInfoInteger(ACCOUNT_TRADE_EXPERT) && AccountInfoInteger(ACCOUNT_TRADE_ALLOWED);
}

bool NewEntriesPaused()
{
   return PauseNewEntries || protectionIssue || FileIsExist(TrialPauseFile) ||
          SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL;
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

int InitStrategy()
{
   if(!IsPractice())
   {
      Print("XAURetestDemoTrial requires the authorized MetaQuotes-Demo USD hedging account and XAUUSD M1.");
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
      MaxOpenPositionsPerSymbol < 1 || MaxOpenPositionsPerSymbol > 10 ||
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

   signalKey = StringFormat("XauRetest.Signal.%I64d.%I64u", AllowedDemoLogin, ExpertId);
   riskKey = StringFormat("XauRetest.Risk.%I64d.%I64u", AllowedDemoLogin, ExpertId);
   if(!GlobalVariableTemp(signalKey) && !GlobalVariableCheck(signalKey))
   {
      Print("XAURetestDemoTrial could not initialise its signal guard. Error ", GetLastError());
      return INIT_FAILED;
   }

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
   PrintFormat("XAURetestDemoTrial configured on %s. Signal=%s, lots=%.2f, pullback=%s, momentum=%s, breakout fraction=%.2f, stop base=%.*f, news=%d/%d minutes, positions=%d, trading=%s.",
               _Symbol, EnumToString(SignalTimeframe), TradeLots, UsePullbackEntry ? "on" : "off",
               AllowMomentumBreakout ? "on" : "off", MinimumBreakoutRangeFraction, _Digits, MarketDistance(StopDistance),
               NewsMinutesBefore, NewsMinutesAfter, MultiPositionMode() ? MaxOpenPositionsPerSymbol : 1,
               CanTrade() ? "on" : "off");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(trialInitialized)
      WriteTrialStatus("detached");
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
   ++compressionEvaluations;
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

   ++compressionSignals;
   setupEvidence.triggerOpen = trigger.open;
   setupEvidence.triggerClose = trigger.close;
   setupEvidence.triggerHigh = trigger.high;
   setupEvidence.triggerLow = trigger.low;
   setupEvidence.boxClose = boxClose;
   setupEvidence.motherHigh = top;
   setupEvidence.motherLow = bottom;
   setupEvidence.insideHigh = box[1].high;
   setupEvidence.insideLow = box[1].low;
   setupEvidence.previousClose = previous.close;
   reference = edge;
   return direction;
}

int DetectGoldM1RangeSignal(const datetime bar, const MqlRates &trigger, double &reference,
                            const int triggerShift, const int rangeBars)
{
   const int minute = PeriodSeconds(SignalTimeframe);
   const int trendSeconds = PeriodSeconds(TrendTimeframe);
   MqlRates setup[];
   if(CopyRates(_Symbol, SignalTimeframe, triggerShift + 1, rangeBars, setup) != rangeBars ||
      trigger.time != bar - triggerShift * minute || iTime(_Symbol, SignalTimeframe, 0) != bar)
      return 0;
   double top = setup[0].high;
   double bottom = setup[0].low;
   for(int index = 0; index < rangeBars; ++index)
   {
      if(setup[index].time != bar - (rangeBars + triggerShift - index) * minute)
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
   const datetime breakoutClose = trigger.time + minute;
   const datetime currentTrendOpen = bar - bar % trendSeconds;
   const datetime originalTrendOpen = breakoutClose - breakoutClose % trendSeconds;
   const int originalShift = breakoutClose % trendSeconds == 0 ? 2 : 1;
   const int trendShift = originalShift + (int)((currentTrendOpen - originalTrendOpen) / trendSeconds);
   const double typicalRange = ClosedTrueRange(TrendTimeframe, bar, false, trendShift);
   if(typicalRange <= 0 || top - bottom > typicalRange + 1e-8 ||
      iTime(_Symbol, SignalTimeframe, 0) != bar)
      return 0;

   setupEvidence.triggerOpen=trigger.open;
   setupEvidence.triggerClose=trigger.close;
   setupEvidence.triggerHigh=trigger.high;
   setupEvidence.triggerLow=trigger.low;
   setupEvidence.rollingBars=rangeBars;
   setupEvidence.rollingTop=top;
   setupEvidence.rollingBottom=bottom;
   setupEvidence.rollingBenchmark=typicalRange;
   setupEvidence.breakoutOpenTime=trigger.time;
   reference = edge;
   return direction;
}

int GoldM1RangeSignal(const datetime bar, const MqlRates &trigger, double &reference, const int triggerShift)
{
   ++rollingEvaluations;
   int direction = DetectGoldM1RangeSignal(bar,trigger,reference,triggerShift,5);
   if(direction == 0)
      direction = DetectGoldM1RangeSignal(bar,trigger,reference,triggerShift,3);
   if(direction != 0)
   {
      ++rollingSignals;
      PrintFormat("XAU_M1_RANGE|%s|%d|%d|%.5f|%.5f|%.5f",
                  TimeToString(bar,TIME_DATE|TIME_SECONDS),direction,setupEvidence.rollingBars,
                  setupEvidence.rollingTop-setupEvidence.rollingBottom,setupEvidence.rollingBenchmark,reference);
   }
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
   return PositionSelectByTicket(ticket) && PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == ExpertId;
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
         continue;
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
   reservedLoss = 0.0;
   int symbolsOpen = 0;
   for(int index = PositionsTotal() - 1; index >= 0; --index)
   {
      if(PositionGetTicket(index) == 0)
         return false;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      ++symbolsOpen;
      const bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      const bool ours = (ulong)PositionGetInteger(POSITION_MAGIC) == ExpertId;
      if(ours && buy != (direction > 0))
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
   return symbolsOpen < MaxOpenPositionsPerSymbol;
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

bool NewsAllowsEntry(const datetime now, const bool entryCheck = true)
{
   const datetime from = now - NewsMinutesAfter * 60;
   const datetime through = now + NewsMinutesBefore * 60 + 15;
   ++newsChecks;
   lastNewsCheck = now;
   lastNewsError = 0;

   // An unfiltered calendar request covers all countries and currencies.
   MqlCalendarValue releases[];
   ResetLastError();
   const int count = CalendarValueHistory(releases, from, through + 1);
   const int error = GetLastError();
   if(count < 0 || error != 0)
   {
      ++newsErrors;
      lastNewsError = error;
      lastNewsStatus = "unavailable";
      if(entryCheck)
         Print("Entry skipped because the MetaTrader calendar is unavailable. Error ", error);
      return false;
   }

   for(int index = 0; index < count; ++index)
   {
      MqlCalendarEvent event;
      if(!CalendarEventById(releases[index].event_id, event))
      {
         ++newsErrors;
         lastNewsError = GetLastError();
         lastNewsStatus = "incomplete";
         if(entryCheck)
            Print("Entry skipped because a calendar event could not be checked.");
         return false;
      }
      if(event.importance == CALENDAR_IMPORTANCE_HIGH &&
         event.time_mode == CALENDAR_TIMEMODE_DATETIME)
      {
         ++newsBlocks;
         lastNewsStatus = "high_impact_window";
         if(entryCheck)
            Print("Entry skipped near high-impact news: ", event.name);
         return false;
      }
   }
   lastNewsStatus = "clear";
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
   return GlobalVariableGet(riskKey, saved) && saved == (double)day;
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
   if(GlobalVariableSet(riskKey, (double)day) == 0)
      Print("Daily loss halt could not be persisted. Error ", GetLastError());
   else
      GlobalVariablesFlush();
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
   if(iTime(_Symbol, TrendTimeframe, 0) != trendBar || !Positive(priorClose) ||
      direction * (priorFast[0] - priorSlow[0]) <= 0 || direction * (priorClose - priorFast[0]) <= 0)
      return false;
   setupEvidence.signalBar = bar;
   setupEvidence.priorM5Bar = trendBar - 2 * trendSeconds;
   setupEvidence.priorM5Fast = priorFast[0];
   setupEvidence.priorM5Slow = priorSlow[0];
   setupEvidence.priorM5Close = priorClose;
   return true;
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

   setupEvidence.oldBoundary = oldSupport;
   setupEvidence.newBoundary = newSupport;
   setupEvidence.triggerOpen = candles[4].open;
   setupEvidence.triggerClose = candles[4].close;
   setupEvidence.triggerHigh = candles[4].high;
   setupEvidence.triggerLow = candles[4].low;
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

void AuditDirectionInputs(const int direction, const datetime bar, const double closeFraction)
{
   const datetime trendBar = iTime(_Symbol, TrendTimeframe, 0);
   double priorFast = 0, fast = 0, slow = 0, close = 0;
   MqlRates recent[2];
   const bool trendReady = ReadClosedTrend(trendBar, priorFast, fast, slow, close);
   const bool candlesReady = CopyRates(_Symbol, SignalTimeframe, 0, 2, recent) == 2;
   const double closedRange = candlesReady ? recent[0].high - recent[0].low : -1;
   const double openRange = candlesReady ? recent[1].high - recent[1].low : -1;
   const bool context = ContextAllowsEntry(direction);
   const double candleFloor = StrongCloseFraction;
   const double rangeCap = MarketDistance(MaxOneMinuteRange);
   const double gapFloor = MarketDistance(RelaxGoldM5CompressionGate ? GoldCompressionTrendGap : StrongTrendGap);
   PrintFormat("XAU_GATE|%s|%d|%.10f|%.10f|%.10f|%.10f|%.10f|%.10f|%d|%d|%d|%.10f|%.10f|%.10f|%d",
               TimeToString(bar,TIME_DATE|TIME_SECONDS),direction,closeFraction,
               direction*(fast-slow),direction*(close-fast),direction*(fast-priorFast),
               closedRange,openRange,(int)trendReady,(int)candlesReady,(int)context,
               candleFloor,gapFloor,rangeCap,(int)DirectionAllowed(direction,closeFraction));
}

double BreakoutQuoteHold(const double spread, const double rangeFloor)
{
   const double spreadFraction = RelaxGoldM5CompressionClearance ?
                                 GoldCompressionClearanceSpreadFraction : 1.0;
   return MathMax(spread * spreadFraction, rangeFloor);
}

bool EntryQuoteCostsAllow(const MqlTick &tick, const double signalClose, const double spreadLimit)
{
   return EntryHourAllowed(tick.time) && tick.ask - tick.bid <= spreadLimit + 1e-8 &&
          MathAbs(tick.bid - signalClose) <= MarketDistance(MaxEntryDrift) + 1e-8;
}

bool QuoteWithinDecisionBar(const MqlTick &tick, const datetime bar)
{
   const datetime server = TimeTradeServer();
   return bar > 0 && tick.time >= bar && tick.time - bar < EntryWindowSeconds &&
          server >= bar && server - bar < EntryWindowSeconds &&
          iTime(_Symbol, SignalTimeframe, 0) == bar;
}

void CancelQuoteRetry(const string reason)
{
   if(quoteRetry.bar <= 0)
      return;
   PrintFormat("XAU_QUOTE_RETRY|%s|%s|%d|%s",
               reason == "expired" ? "expired" : "cancelled",
               TimeToString(quoteRetry.bar,TIME_DATE|TIME_SECONDS),quoteRetry.direction,reason);
   quoteRetry.bar = 0;
}

bool MaintainQuoteRetry()
{
   if(quoteRetry.bar <= 0)
      return false;
   const datetime server = TimeTradeServer();
   if((server > 0 && server - quoteRetry.bar >= EntryWindowSeconds) ||
      iTime(_Symbol, SignalTimeframe, 0) != quoteRetry.bar)
   {
      CancelQuoteRetry("expired");
      return false;
   }
   double latestClaim = 0.0;
   if(NewEntriesPaused() || !CanTrade() ||
      !GlobalVariableGet(signalKey,latestClaim) || latestClaim != (double)quoteRetry.bar)
   {
      CancelQuoteRetry("permissions, pause or claim");
      return false;
   }
   if(TradingHalted(BrokerDay(server)))
   {
      CancelQuoteRetry("daily loss halt");
      return false;
   }
   return true;
}

void ArmQuoteRetry(const int direction, const datetime bar, const double signalClose,
                   const double closeFraction, const double breakout, const double spreadLimit,
                   const double rangeFloor, const MqlTick &tick)
{
   double latestClaim = 0.0;
   if(!UseGoldM1RangeEntry || !UseRetestConfirmation || tick.time_msc <= 0 ||
      setupEvidence.signalBar != bar || setupEvidence.retestClose != signalClose ||
      direction * (signalClose - breakout) <= 0 ||
      !GlobalVariableGet(signalKey,latestClaim) || latestClaim != (double)bar ||
      !QuoteWithinDecisionBar(tick,bar))
      return;

   ulong tickets[];
   ManagedTickets(tickets);
   quoteRetry.bar = bar;
   quoteRetry.quoteMs = tick.time_msc;
   quoteRetry.direction = direction;
   quoteRetry.managedPositions = ArraySize(tickets);
   quoteRetry.signalClose = signalClose;
   quoteRetry.closeFraction = closeFraction;
   quoteRetry.breakout = breakout;
   quoteRetry.spreadLimit = spreadLimit;
   quoteRetry.rangeFloor = rangeFloor;
   quoteRetry.evidence = setupEvidence;
   PrintFormat("XAU_QUOTE_RETRY|armed|%s|%d|%I64d|%.5f|%.5f|%.5f|%.5f",
               TimeToString(bar,TIME_DATE|TIME_SECONDS),direction,tick.time_msc,tick.bid,tick.ask,
               direction*(tick.bid-breakout),BreakoutQuoteHold(tick.ask-tick.bid,rangeFloor));
}

void OpenPosition(const int direction, const datetime bar, const double signalClose, const double closeFraction,
                  const double breakout, const double pullbackWick = 0.0, const int retryManagedPositions = -1)
{
   MqlTick tick;
   if(NewEntriesPaused() || !CanTrade() || !SymbolInfoTick(_Symbol, tick) || !ValidQuote(tick))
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
   if(UseGoldM5CompressionEntry || UseGoldM1RangeEntry)
      AuditDirectionInputs(direction, bar, closeFraction);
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
      tick.time < checkedAt || !QuoteWithinDecisionBar(tick,bar) || BrokerDay(tick.time) != day)
      return;
   if(!TradeSessionAllowsEntry(tick.time))
   {
      ++sessionRejected;
      Print("Entry skipped because the broker's trading session does not cover the planned hold and exit buffer.");
      return;
   }
   const double configuredSpread = MarketDistance(TightEntryCosts ? MathMin(MaxSpread, TightMaxSpread) : MaxSpread);
   const double spreadFraction = RelaxGoldM5CompressionSpread ? GoldCompressionSpreadFraction : MaxSpreadFraction;
   const double spreadLimit = MathMin(configuredSpread, volatilityStop * spreadFraction);
   const double spread = tick.ask - tick.bid;
   const double rangeFloor = meanM1 * BreakoutHoldFraction;
   const double holdDistance = BreakoutQuoteHold(spread,rangeFloor);
   if(UseGoldM5CompressionEntry || UseGoldM1RangeEntry)
      PrintFormat("XAU_HOLD|%s|%d|%.10f|%.10f|%.10f|%.10f|%.10f|%.10f|%.10f|%.10f|%.10f|%d",
                  TimeToString(bar,TIME_DATE|TIME_SECONDS),direction,tick.bid,tick.ask,signalClose,
                  volatilityStop,spreadLimit,meanM1,direction*(tick.bid-breakout),
                  MathMax(spread,meanM1*BreakoutHoldFraction),holdDistance,(int)EntryHourAllowed(tick.time));
   if(!EntryQuoteCostsAllow(tick,signalClose,spreadLimit))
   {
      Print("Entry skipped due to spread, entry hours or price moving away from the signal.");
      return;
   }
   const bool clearsBreakout = direction * (tick.bid - breakout) + 1e-8 >= holdDistance;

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

   ++auditEntryFilterChecks;
   if(!GoldEntryFilterAllows(direction, bar))
   {
      ++auditEntryFilterRejections;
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

   if(NewEntriesPaused() || !CanTrade() || !QuoteWithinDecisionBar(tick,bar) ||
      !IndependentEntryFits(direction, reservedLoss) || HasSymbolOrder() ||
      realised + stopProfit - reservedLoss <= -MaxDailyLoss)
   {
      Print("Entry skipped at the final account, position or risk check.");
      return;
   }

   const bool fromQuoteRetry = retryManagedPositions >= 0;
   if(fromQuoteRetry)
   {
      ulong tickets[];
      ManagedTickets(tickets);
      if(ArraySize(tickets) < retryManagedPositions)
      {
         Print("XAU_QUOTE_RETRY|cancelled|owned position exited during entry checks");
         return;
      }
   }

   if(!clearsBreakout)
   {
      if(!DirectionAllowed(direction,closeFraction))
      {
         Print("Entry skipped because the candle, trend or volatility changed during entry checks.");
         return;
      }
      Print("Entry skipped because the quote did not hold beyond the candle breakout.");
      ArmQuoteRetry(direction,bar,signalClose,closeFraction,breakout,spreadLimit,rangeFloor,tick);
      return;
   }

   if(fromQuoteRetry)
   {
      if(!DirectionAllowed(direction,closeFraction))
      {
         Print("XAU_QUOTE_RETRY|cancelled|candle, M5 trend or volatility changed during checks");
         return;
      }
      MqlTick latest;
      if(!CanTrade() || NewEntriesPaused() ||
         !SymbolInfoTick(_Symbol,latest) || !ValidQuote(latest) || latest.time_msc < tick.time_msc ||
         !QuoteWithinDecisionBar(latest,bar) || !EntryQuoteCostsAllow(latest,signalClose,spreadLimit))
      {
         Print("XAU_QUOTE_RETRY|cancelled|quote changed outside entry limits");
         return;
      }
      if(direction * (latest.bid-breakout) + 1e-8 < BreakoutQuoteHold(latest.ask-latest.bid,rangeFloor))
      {
         ArmQuoteRetry(direction,bar,signalClose,closeFraction,breakout,spreadLimit,rangeFloor,latest);
         return;
      }
      if(latest.bid != tick.bid || latest.ask != tick.ask)
      {
         Print("XAU_QUOTE_RETRY|cancelled|quote changed after bracket checks");
         return;
      }
   }

   ++entryRequests;
   const bool sent = buy
      ? trade.Buy(TradeLots, _Symbol, entry, stop, target, "XAURetestDemoTrial")
      : trade.Sell(TradeLots, _Symbol, entry, stop, target, "XAURetestDemoTrial");
   if(ConfirmTrade((buy ? "Buy " : "Sell ") + _Symbol, sent))
   {
      PrintFormat("XAU_DEMO_ENTRY|%I64u|%s|%d|%.2f|%.2f|%.2f|%.2f|%.5f|%.5f|%.5f|%.5f|%.5f",
                  trade.ResultDeal(), TimeToString(bar,TIME_DATE|TIME_SECONDS), direction,
                  entry,trade.ResultPrice(),stop,target,breakout,spread,setupEvidence.retestHigh,
                  setupEvidence.retestLow,setupEvidence.retestClose);
   }
}

bool TryQuoteRetry()
{
   if(!MaintainQuoteRetry())
      return false;

   ulong tickets[];
   ManagedTickets(tickets);
   if(ArraySize(tickets) < quoteRetry.managedPositions || HasSymbolOrder())
   {
      CancelQuoteRetry("position exited or conflicting order");
      return false;
   }

   MqlTick current;
   if(!SymbolInfoTick(_Symbol,current) || !ValidQuote(current) || current.time_msc <= quoteRetry.quoteMs)
      return false;
   if(!QuoteWithinDecisionBar(current,quoteRetry.bar))
   {
      CancelQuoteRetry("expired");
      return false;
   }
   if(!EntryQuoteCostsAllow(current,quoteRetry.signalClose,quoteRetry.spreadLimit) ||
      quoteRetry.direction * (current.bid-quoteRetry.breakout) + 1e-8 <
      BreakoutQuoteHold(current.ask-current.bid,quoteRetry.rangeFloor))
      return false;

   const PendingQuoteRetry candidate = quoteRetry;
   quoteRetry.bar = 0;
   setupEvidence = candidate.evidence;
   PrintFormat("XAU_QUOTE_RETRY|attempt|%s|%d|%I64d|%.5f|%.5f",
               TimeToString(candidate.bar,TIME_DATE|TIME_SECONDS),candidate.direction,current.time_msc,
               current.bid,current.ask);
   const long before = entryRequests;
   OpenPosition(candidate.direction,candidate.bar,candidate.signalClose,candidate.closeFraction,
                candidate.breakout,0.0,candidate.managedPositions);
   if(entryRequests == before && quoteRetry.bar == 0)
      PrintFormat("XAU_QUOTE_RETRY|finished_without_order|%s|%d",
                  TimeToString(candidate.bar,TIME_DATE|TIME_SECONDS),candidate.direction);
   return true;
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

bool HasOnlyOppositeOwnedPositions(const ulong &tickets[], const int direction)
{
   if(ArraySize(tickets) == 0)
      return false;
   const bool currentBuy = direction < 0;
   for(int index = 0; index < ArraySize(tickets); ++index)
   {
      if(!PositionIsOurs(tickets[index]) ||
         (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) != currentBuy)
         return false;
   }
   return true;
}

bool CloseHedgedOpposite(const int direction)
{
   ulong tickets[];
   bool blocked;
   HedgedPositions(tickets, blocked);
   if(blocked || ArraySize(tickets) == 0 || !trade.SetTypeFillingBySymbol(_Symbol) ||
      !HasOnlyOppositeOwnedPositions(tickets,direction))
      return false;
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
   if(!CloseOnOppositeSignal || positionDirection == direction || !CanTrade() ||
      !PositionIsOurs(ticket) || !trade.SetTypeFillingBySymbol(_Symbol))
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
      if(!mayClose || !CanTrade() || !PositionIsOurs(ticket) || !trade.SetTypeFillingBySymbol(_Symbol))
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
   if(mayClose && CanTrade() && PositionIsOurs(ticket) && trade.SetTypeFillingBySymbol(_Symbol))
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

   if(!CanTrade() || !PositionIsOurs(ticket))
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
      const int triggerIndex = UseRetestConfirmation ? 1 : 2;
      if(UseGoldM5CompressionEntry)
         alternateDirection = GoldM5CompressionSignal(bar, bars[1], bars[2], reference);
      else if(UseGoldM1RangeEntry)
         alternateDirection = GoldM1RangeSignal(bar, bars[triggerIndex], reference, 3 - triggerIndex);
      else
         alternateDirection = GoldEmaPullbackSignal(bar, bars[1], bars[2], reference);
      if(alternateDirection != 0 && UseRetestConfirmation)
      {
         ++retestConsidered;
         const double edgeWick = alternateDirection > 0 ? bars[2].low : bars[2].high;
         const bool touched = alternateDirection * (edgeWick - reference) <= 1e-8;
         const bool reclaimed = alternateDirection * (bars[2].close - reference) > 0;
         PrintFormat("XAU_RETEST|%s|%d|%.10f|%.10f|%.10f|%.10f|%d|%d",
                     TimeToString(bar,TIME_DATE|TIME_SECONDS),alternateDirection,reference,
                     bars[2].low,bars[2].high,bars[2].close,(int)touched,(int)reclaimed);
         if(reclaimed)
         {
            ++retestAccepted;
            setupEvidence.retestOpen=bars[2].open;
            setupEvidence.retestHigh=bars[2].high;
            setupEvidence.retestLow=bars[2].low;
            setupEvidence.retestClose=bars[2].close;
         }
         else
            alternateDirection = 0;
      }
      if(alternateDirection != 0)
      {
         const bool fallbackEntry = UseGoldM1RangeEntry && setupEvidence.rollingBars == 3;
         if(fallbackEntry && direction != 0 && !momentumOnly && CloseOnOppositeSignal)
         {
            ulong tickets[];
            bool blocked;
            HedgedPositions(tickets,blocked);
            if(!blocked && HasOnlyOppositeOwnedPositions(tickets,direction))
            {
               HandleSignal(direction,bar,bars[2].close,0.0,breakout,false,false);
               return;
            }
         }
         const MqlRates breakoutBar = bars[triggerIndex];
         const double wick = alternateDirection > 0 ? breakoutBar.low : breakoutBar.high;
         const double closeFraction = alternateDirection * (breakoutBar.close - wick) /
                                      (breakoutBar.high - breakoutBar.low);
         // Only the existing non-momentum candle signal can close an opposite position.
         const bool entryOnly = fallbackEntry || direction != alternateDirection || momentumOnly;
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

void TradingTick()
{
   MaintainQuoteRetry();

   MqlTick tick;
   if(!CanTrade() || !SymbolInfoTick(_Symbol, tick) || !ValidQuote(tick))
      return;

   ulong tickets[];
   ManagedTickets(tickets);
   if(EnforceDailyLoss(tick.time, tickets))
   {
      CancelQuoteRetry("daily loss halt");
      return;
   }

   bool closing = false;
   const bool mayClose = tick.time - lastScalpClose >= 3;
   for(int index = 0; index < ArraySize(tickets) && CanTrade(); ++index)
      closing = EnforceScalpExit(tick, tickets[index], mayClose) || closing;
   if(closing)
   {
      CancelQuoteRetry("scalp exit");
      return;
   }

   // Trail first so a reversal cannot apply this tick's old quote to a freshly opened position.
   if(tick.time - lastTrailRequest >= 3)
   {
      for(int index = 0; index < ArraySize(tickets) && CanTrade(); ++index)
         FollowTrailingStop(tick, tickets[index]);
   }
   if(CanTrade() && !TryQuoteRetry())
      ProcessClosedBar(tick);
}


datetime auditPeakDay = 0;
double auditPeak = 0.0, auditSampledDrawdown = 0.0;

bool PositionOpenedByTrial(const ulong position)
{
   if(position == 0 || !HistorySelectByPosition(position))
      return false;
   for(int i = 0; i < HistoryDealsTotal(); ++i)
   {
      const ulong deal = HistoryDealGetTicket(i);
      if(deal != 0 && HistoryDealGetString(deal,DEAL_SYMBOL) == _Symbol &&
         HistoryDealGetInteger(deal,DEAL_ENTRY) == DEAL_ENTRY_IN &&
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC) == ExpertId)
         return true;
   }
   return false;
}

bool TrialToday(const datetime now, double &gross, double &net, uint &entries, uint &exits)
{
   gross = net = 0.0;
   entries = exits = 0;
   const datetime day = BrokerDay(now);
   if(day <= 0 || !HistorySelect(day,now))
      return false;
   const int count = HistoryDealsTotal();
   ulong tickets[];
   if(ArrayResize(tickets,count) != count)
      return false;
   for(int i = 0; i < count; ++i)
      tickets[i] = HistoryDealGetTicket(i);

   for(int i = 0; i < count; ++i)
   {
      const ulong deal = tickets[i];
      if(deal == 0 || !HistoryDealSelect(deal))
         return false;
      const long side = HistoryDealGetInteger(deal,DEAL_TYPE);
      if(HistoryDealGetString(deal,DEAL_SYMBOL) != _Symbol ||
         (side != DEAL_TYPE_BUY && side != DEAL_TYPE_SELL))
         continue;
      const long entry = HistoryDealGetInteger(deal,DEAL_ENTRY);
      const bool ours = (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC) == ExpertId;
      if(!ours &&
         (entry == DEAL_ENTRY_IN ||
          !PositionOpenedByTrial((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID))))
         continue;
      if(!ours && !HistoryDealSelect(deal))
         return false;
      gross += HistoryDealGetDouble(deal,DEAL_PROFIT) + HistoryDealGetDouble(deal,DEAL_SWAP);
      net += NetDealResult(deal);
      if(entry == DEAL_ENTRY_IN)
         ++entries;
      else if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY || entry == DEAL_ENTRY_INOUT)
         ++exits;
   }
   return MathIsValidNumber(gross) && MathIsValidNumber(net);
}

string TrialState(const bool quoteReady)
{
   if(!IsPractice())
      return "account_guard";
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))
      return "disconnected";
   if(requestsPaused)
      return "request_uncertain";
   if(!CanTrade())
      return "permissions_disabled";
   if(protectionIssue)
      return "protection_pause";
   if(PauseNewEntries)
      return "input_paused";
   if(FileIsExist(TrialPauseFile))
      return "file_paused";
   if(SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL)
      return "symbol_entry_disabled";
   if(!quoteReady)
      return "stale_or_missing_quote";
   if(lastNewsStatus == "unchecked")
      return "calendar_pending";
   if(lastNewsStatus == "unavailable" || lastNewsStatus == "incomplete")
      return "calendar_unavailable";
   if(lastNewsStatus == "high_impact_window")
      return "news_paused";
   if(TradingHalted(BrokerDay(TimeTradeServer())))
      return "daily_loss_halt";
   return "armed";
}

void WriteTrialStatus(const string forcedState = "")
{
   const bool authorized = IsPractice();
   const datetime now = authorized ? TimeTradeServer() : 0;
   MqlTick quote;
   ZeroMemory(quote);
   const bool haveQuote = authorized && SymbolInfoTick(_Symbol,quote) && ValidQuote(quote);
   const long quoteAge = haveQuote && now > 0 ? now - quote.time : -1;
   const bool quoteReady = haveQuote && quoteAge >= 0 && quoteAge <= 30;
   const string state = forcedState == "" ? TrialState(quoteReady) : forcedState;

   uint own = 0, symbolTotal = 0, foreign = 0, entries = 0, exits = 0;
   double floating = 0.0, gross = 0.0, net = 0.0;
   bool historyReady = false;
   if(authorized)
   {
      for(int i = 0; i < PositionsTotal(); ++i)
      {
         if(PositionGetTicket(i) == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol)
            continue;
         ++symbolTotal;
         if((ulong)PositionGetInteger(POSITION_MAGIC) == ExpertId)
         {
            ++own;
            floating += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         }
         else
            ++foreign;
      }
      historyReady = TrialToday(now,gross,net,entries,exits);
      if(historyReady)
      {
         const datetime day = BrokerDay(now);
         const double equity = net + floating;
         if(auditPeakDay != day)
         {
            auditPeakDay = day;
            auditPeak = MathMax(0.0,equity);
            auditSampledDrawdown = 0.0;
         }
         auditPeak = MathMax(auditPeak,equity);
         auditSampledDrawdown = MathMax(auditSampledDrawdown,auditPeak - equity);
      }
   }

   if(state != lastStatus)
   {
      PrintFormat("XAU_DEMO_STATUS|%s|connected=%d|terminal_algo=%d|ea_algo=%d|account_trade=%d|account_expert=%d|ticks=%I64d|own=%u|other_xau=%u",
                  state,(int)TerminalInfoInteger(TERMINAL_CONNECTED),(int)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED),
                  (int)MQLInfoInteger(MQL_TRADE_ALLOWED),(int)AccountInfoInteger(ACCOUNT_TRADE_ALLOWED),
                  (int)AccountInfoInteger(ACCOUNT_TRADE_EXPERT),ticksSeen,own,foreign);
      lastStatus = state;
   }

   const string temp = TrialStatusFile + "." + IntegerToString(ChartID()) + ".tmp";
   const int file = FileOpen(temp,FILE_WRITE|FILE_ANSI|FILE_CSV,',',CP_UTF8);
   if(file == INVALID_HANDLE)
      return;
   FileWrite(file,"captured_utc","broker_time","entry_cutoff_utc","state","authorized_demo_hedging_usd",
             "connected","terminal_algo","ea_algo","account_trade","account_expert","quote_msc","quote_age_seconds",
             "bid","ask","spread_usd_per_oz","ticks_seen","valid_ticks","own_xau_positions","other_xau_positions",
             "all_xau_positions","max_xau_positions","rolling_evaluations","rolling_signals","retest_considered",
             "retest_accepted","confirmation_checks","confirmation_rejects","session_rejects","entry_requests",
             "last_calendar_check_broker","last_calendar_state","calendar_checks","calendar_blocks","calendar_errors",
             "last_calendar_error","history_ok","entries_today","exit_deals_today","gross_realised_today_usd",
             "actual_net_realised_today_usd","floating_usd","sampled_own_equity_drawdown_usd");
   FileWrite(file,TimeToString(TimeGMT(),TIME_DATE|TIME_SECONDS),
             now > 0 ? TimeToString(now,TIME_DATE|TIME_SECONDS) : "","",
             state,(int)authorized,(int)TerminalInfoInteger(TERMINAL_CONNECTED),(int)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED),
             (int)MQLInfoInteger(MQL_TRADE_ALLOWED),(int)AccountInfoInteger(ACCOUNT_TRADE_ALLOWED),
             (int)AccountInfoInteger(ACCOUNT_TRADE_EXPERT),quote.time_msc,quoteAge,
             DoubleToString(quote.bid,_Digits),DoubleToString(quote.ask,_Digits),DoubleToString(quote.ask-quote.bid,_Digits),
             ticksSeen,validTicks,own,foreign,symbolTotal,MaxOpenPositionsPerSymbol,rollingEvaluations,rollingSignals,
             retestConsidered,retestAccepted,auditEntryFilterChecks,auditEntryFilterRejections,sessionRejected,entryRequests,
             lastNewsCheck > 0 ? TimeToString(lastNewsCheck,TIME_DATE|TIME_SECONDS) : "",lastNewsStatus,
             newsChecks,newsBlocks,newsErrors,lastNewsError,(int)historyReady,entries,exits,
             historyReady ? DoubleToString(gross,2) : "",historyReady ? DoubleToString(net,2) : "",
             authorized ? DoubleToString(floating,2) : "",historyReady ? DoubleToString(auditSampledDrawdown,2) : "");
   FileClose(file);
   if(!FileMove(temp,0,TrialStatusFile,FILE_REWRITE))
      FileDelete(temp);
}

bool HandleMissingProtection(const datetime now)
{
   ulong tickets[];
   ManagedTickets(tickets);
   bool found = false;
   for(int i = 0; i < ArraySize(tickets); ++i)
   {
      const ulong ticket = tickets[i];
      if(!PositionIsOurs(ticket) ||
         (Positive(PositionGetDouble(POSITION_SL)) && Positive(PositionGetDouble(POSITION_TP))))
         continue;
      found = true;
      if(!protectionIssue)
         Print("XAURetestDemoTrial entry paused because an owned position lacks its protective bracket.");
      protectionIssue = true;
      if(CanTrade() && now-lastRiskClose >= 3 && trade.SetTypeFillingBySymbol(_Symbol))
      {
         lastRiskClose = now;
         ConfirmTrade("Close trial position with missing protection",trade.PositionClose(ticket));
      }
   }
   return found;
}

int OnInit()
{
   const int result = InitStrategy();
   if(result != INIT_SUCCEEDED)
      return result;
   if(!EventSetTimer(5))
   {
      Print("XAURetestDemoTrial could not start the audit timer. Error ",GetLastError());
      return INIT_FAILED;
   }
   trialInitialized = true;
   WriteTrialStatus();
   return INIT_SUCCEEDED;
}

void OnTimer()
{
   MaintainQuoteRetry();
   if(IsPractice() && TerminalInfoInteger(TERMINAL_CONNECTED))
   {
      const datetime now = TimeTradeServer();
      if(now > 0 && now-lastNewsCheck >= 60)
         NewsAllowsEntry(now,false);
   }
   WriteTrialStatus();
}

void OnTick()
{
   if(!IsPractice())
   {
      CancelQuoteRetry("account guard");
      return;
   }
   ++ticksSeen;
   MqlTick tick;
   if(SymbolInfoTick(_Symbol,tick) && ValidQuote(tick))
   {
      ++validTicks;
      if(CanTrade() && HandleMissingProtection(tick.time))
      {
         CancelQuoteRetry("protection");
         return;
      }
   }
   TradingTick();
}

void OnTradeTransaction(const MqlTradeTransaction &transaction, const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   const ulong deal = transaction.deal;
   if(!IsPractice() || transaction.type != TRADE_TRANSACTION_DEAL_ADD ||
      deal == 0 || !HistoryDealSelect(deal) || HistoryDealGetString(deal,DEAL_SYMBOL) != _Symbol)
      return;
   const long side = HistoryDealGetInteger(deal,DEAL_TYPE);
   if(side != DEAL_TYPE_BUY && side != DEAL_TYPE_SELL)
      return;
   const long entry = HistoryDealGetInteger(deal,DEAL_ENTRY);
   const ulong position = (ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
   if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC) != ExpertId &&
      (entry == DEAL_ENTRY_IN || !PositionOpenedByTrial(position) || !HistoryDealSelect(deal)))
      return;
   const long reason = HistoryDealGetInteger(deal,DEAL_REASON);
   if(entry != DEAL_ENTRY_IN && (reason == DEAL_REASON_SL || reason == DEAL_REASON_TP) &&
      quoteRetry.bar > 0 && HistoryDealGetInteger(deal,DEAL_TIME) >= quoteRetry.bar)
      CancelQuoteRetry("broker stop or target exit");

   const int file = FileOpen(TrialDealsFile,FILE_READ|FILE_WRITE|FILE_SHARE_READ|FILE_ANSI|FILE_CSV,',',CP_UTF8);
   if(file != INVALID_HANDLE)
   {
      if(FileSize(file) == 0)
         FileWrite(file,"deal","position","broker_time_msc","side","entry","reason","volume","price","sl","tp",
                   "profit_usd","swap_usd","commission_usd","fee_usd","actual_net_usd");
      FileSeek(file,0,SEEK_END);
      FileWrite(file,deal,position,HistoryDealGetInteger(deal,DEAL_TIME_MSC),side==DEAL_TYPE_BUY?"buy":"sell",
                EnumToString((ENUM_DEAL_ENTRY)entry),EnumToString((ENUM_DEAL_REASON)HistoryDealGetInteger(deal,DEAL_REASON)),
                HistoryDealGetDouble(deal,DEAL_VOLUME),HistoryDealGetDouble(deal,DEAL_PRICE),
                HistoryDealGetDouble(deal,DEAL_SL),HistoryDealGetDouble(deal,DEAL_TP),
                HistoryDealGetDouble(deal,DEAL_PROFIT),HistoryDealGetDouble(deal,DEAL_SWAP),
                HistoryDealGetDouble(deal,DEAL_COMMISSION),HistoryDealGetDouble(deal,DEAL_FEE),NetDealResult(deal));
      FileClose(file);
   }
   PrintFormat("XAU_DEMO_DEAL|%I64u|%I64u|%s|%s|%.2f|%.2f",deal,position,
               EnumToString((ENUM_DEAL_ENTRY)entry),
               EnumToString((ENUM_DEAL_REASON)HistoryDealGetInteger(deal,DEAL_REASON)),
               HistoryDealGetDouble(deal,DEAL_VOLUME),NetDealResult(deal));
}
