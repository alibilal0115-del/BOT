#property version "1.00"
#property script_show_inputs
#property description "Exports historical, timed, high-impact MetaTrader calendar events for GoldDemoEA."

input int DaysBack = 90;

void OnStart()
{
   const datetime now = TimeTradeServer();
   const string output = "GoldNews.txt";
   const string temporary = "GoldNews.exporting";
   if(now <= 0 || DaysBack < 1 || DaysBack > 365 || !TerminalInfoInteger(TERMINAL_CONNECTED))
   {
      Print("Connect MT5 to your demo server and choose 1–365 days.");
      return;
   }

   const datetime from = now - DaysBack * 86400;
   datetime highImpact[];
   // Use weekly queries to keep individual calendar requests small.
   for(datetime start = from; start < now && !IsStopped();)
   {
      const datetime end = start + 7 * 86400 < now ? start + 7 * 86400 : now;
      MqlCalendarValue releases[];
      ResetLastError();
      const int count = CalendarValueHistory(releases, start, end);
      const int error = GetLastError();
      if(count < 0 || error != 0)
      {
         Print("Calendar export stopped. Calendar error ", error);
         return;
      }
      for(int index = 0; index < count && !IsStopped(); ++index)
      {
         MqlCalendarEvent event;
         if(!CalendarEventById(releases[index].event_id, event))
         {
            Print("Calendar export stopped because an event could not be read.");
            return;
         }
         if(event.importance != CALENDAR_IMPORTANCE_HIGH ||
            event.time_mode != CALENDAR_TIMEMODE_DATETIME ||
            releases[index].time < from || releases[index].time > now)
            continue;
         const int next = ArraySize(highImpact);
         if(ArrayResize(highImpact, next + 1, 256) != next + 1)
         {
            Print("Calendar export stopped because event storage could not be allocated.");
            return;
         }
         highImpact[next] = releases[index].time;
      }
      start = end;
   }
   if(IsStopped())
      return;
   if(ArraySize(highImpact) == 0)
   {
      Print("No timed, high-impact events returned. The existing news file was retained.");
      return;
   }

   ArraySort(highImpact);
   const int file = FileOpen(temporary, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(file == INVALID_HANDLE)
   {
      Print("Could not open the export file. Error ", GetLastError());
      return;
   }
   const int format = TIME_DATE | TIME_SECONDS;
   bool written = FileWrite(file, TimeToString(from, format)) > 0 &&
                  FileWrite(file, TimeToString(now, format)) > 0;
   datetime previous = 0;
   for(int index = 0; written && index < ArraySize(highImpact) && !IsStopped(); ++index)
   {
      const datetime time = highImpact[index];
      if(time == previous)
         continue;
      written = FileWrite(file, TimeToString(time, format)) > 0;
      previous = time;
   }
   FileClose(file);

   if(!written || IsStopped() || !FileMove(temporary, FILE_COMMON, output, FILE_COMMON | FILE_REWRITE))
   {
      FileDelete(temporary, FILE_COMMON);
      Print("Calendar export was incomplete. The existing news file was retained.");
      return;
   }
   Print("Historical news saved to ", TerminalInfoString(TERMINAL_COMMONDATA_PATH), "\\Files\\", output);
}
