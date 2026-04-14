//+------------------------------------------------------------------+
//|                                APEX LEVIATHAN v3.0 — GOD MODE    |
//|             AI Oracle (Gemini) · Stealth Exit · 2026 Ready       |
//+------------------------------------------------------------------+
#property copyright "APEX LEVIATHAN"
#property version   "3.00"
#property strict

#include <Trade/Trade.mqh>
#include <Trade/PositionInfo.mqh>
#include <Trade/SymbolInfo.mqh>

CTrade         trade;
CPositionInfo  pos;
CSymbolInfo    sym;

//=== INPUTS =======================================================
input group "════ AI ORACLE (GOOGLE GEMINI) ════"
input bool    UseAIOracle       = true;         // Consult AI before entry
input string  Google_Gemini_Key = "API KEY"; 
input string  Gemini_Model      = "gemini-1.5-flash";

input group "════ RISK & STEALTH ════"
input bool    StealthMode       = true;         // Hide SL/TP from Broker
input double  RiskPercent       = 4.0;
input double  SL_ATR_Mult       = 2.5;
input double  TP_RR             = 3.0;

input group "════ FILTERS ════"
input int     ScoreThreshold    = 4;
input int     Magic             = 200200;

//=== STATE ========================================================
int h_H4_MA, h_H1_MA, h_M30_F, h_M30_S, h_RSI, h_ATR, h_MACD;
double ext_StealthSL = 0, ext_StealthTP = 0;
datetime g_LastEntryCandle = 0;

//+------------------------------------------------------------------+
int OnInit()
{
   if(!sym.Name(_Symbol)) return INIT_FAILED;
   trade.SetExpertMagicNumber(Magic);
   trade.SetTypeFilling(ORDER_FILLING_RETURN);

   h_H4_MA = iMA(_Symbol, PERIOD_H4, 200, 0, MODE_SMA, PRICE_CLOSE);
   h_H1_MA = iMA(_Symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
   h_M30_F = iMA(_Symbol, PERIOD_M30, 21, 0, MODE_EMA, PRICE_CLOSE);
   h_M30_S = iMA(_Symbol, PERIOD_M30, 50, 0, MODE_EMA, PRICE_CLOSE);
   h_RSI   = iRSI(_Symbol, PERIOD_M30, 14, PRICE_CLOSE);
   h_ATR   = iATR(_Symbol, PERIOD_M30, 14);
   h_MACD  = iMACD(_Symbol, PERIOD_M30, 12, 26, 9, PRICE_CLOSE);

   return (h_MACD == INVALID_HANDLE) ? INIT_FAILED : INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnTick()
{
   sym.RefreshRates();
   
   // 1. STEALTH MONITOR (Broker is blind to these levels)
   if(StealthMode) RunStealthLogic();

   // 2. INDICATORS
   double h4, h1, mF, mS, rsi, atr, mH, mHp;
   if(!ReadIndicators(h4, h1, mF, mS, rsi, atr, mH, mHp)) return;

   // 3. SCORING
   int bull = 0, bear = 0;
   double bid = sym.Bid(), ask = sym.Ask();

   if(bid > h4) bull++; else bear++;
   if(bid > h1) bull++; else bear++;
   if(mF > mS)  bull++; else bear++;
   if(rsi >= 45 && rsi <= 70) bull++;
   if(rsi >= 30 && rsi <= 55) bear++;
   if(mH > mHp) bull++; else bear++;

   // 4. THE AI CHEAT CODE
   bool signalReady = (bull >= ScoreThreshold || bear >= ScoreThreshold);
   if(signalReady && UseAIOracle)
   {
      string side = (bull >= ScoreThreshold) ? "BUY" : "SELL";
      string aiResponse = GetAIContext(side, rsi, mH);
      if(aiResponse == "CANCEL") { 
         Print("🤖 AI OVERRIDE: Neutralized a weak signal."); 
         return; 
      }
   }

   // 5. EXECUTION
   datetime candleOpen = iTime(_Symbol, PERIOD_M30, 0);
   if(candleOpen <= g_LastEntryCandle || CountOwn() >= 1) return;

   if(bull >= ScoreThreshold)
   {
      double sl = ask - (atr * SL_ATR_Mult);
      double tp = ask + (atr * SL_ATR_Mult * TP_RR);
      if(StealthMode) { ext_StealthSL = sl; ext_StealthTP = tp; sl = 0; tp = 0; }
      if(trade.Buy(CalcLot(atr), _Symbol, ask, sl, tp)) { g_LastEntryCandle = candleOpen; }
   }
   else if(bear >= ScoreThreshold)
   {
      double sl = bid + (atr * SL_ATR_Mult);
      double tp = bid - (atr * SL_ATR_Mult * TP_RR);
      if(StealthMode) { ext_StealthSL = sl; ext_StealthTP = tp; sl = 0; tp = 0; }
      if(trade.Sell(CalcLot(atr), _Symbol, bid, sl, tp)) { g_LastEntryCandle = candleOpen; }
   }
}

//+------------------------------------------------------------------+
//| GOOGLE GEMINI AI BRIDGE                                          |
//+------------------------------------------------------------------+
string GetAIContext(string side, double rsi, double macd)
{
   string url = "https://generativelanguage.googleapis.com/v1beta/models/" + Gemini_Model + ":generateContent?key=" + Google_Gemini_Key;
   string headers = "Content-Type: application/json\r\n";
   char post[], result[];
   string response;

   string prompt = "Trader, I am looking at a " + side + " on EURUSD. RSI is " + (string)rsi + " and MACD is " + (string)macd + ". Reply ONLY with 'PROCEED' or 'CANCEL'.";
   string body = "{\"contents\":[{\"parts\":[{\"text\":\"" + prompt + "\"}]}]}";
   
   StringToCharArray(body, post);
   int res = WebRequest("POST", url, headers, 3000, post, result, headers);
   
   if(res == 200) {
      response = CharArrayToString(result);
      if(StringFind(response, "CANCEL") >= 0) return "CANCEL";
      return "PROCEED";
   }
   return "PROCEED"; // Default to proceed if API fails
}

//+------------------------------------------------------------------+
void RunStealthLogic()
{
   if(PositionSelectByMagic(_Symbol, Magic))
   {
      double bid = sym.Bid(), ask = sym.Ask();
      long type = PositionGetInteger(POSITION_TYPE);
      bool exit = false;

      if(type == POSITION_TYPE_BUY) {
         if(ext_StealthSL > 0 && bid <= ext_StealthSL) exit = true;
         if(ext_StealthTP > 0 && bid >= ext_StealthTP) exit = true;
      } else {
         if(ext_StealthSL > 0 && ask >= ext_StealthSL) exit = true;
         if(ext_StealthTP > 0 && ask <= ext_StealthTP) exit = true;
      }

      if(exit) trade.PositionClose(PositionGetInteger(POSITION_TICKET));
   }
}

bool ReadIndicators(double &h4, double &h1, double &mF, double &mS, double &rsi, double &atr, double &mH, double &mHp)
{
   double b1[1], b2[1], b3[1], b4[1], b5[1], b6[1], mMain[2], mSig[2];
   if(CopyBuffer(h_H4_MA,0,0,1,b1)<1 || CopyBuffer(h_H1_MA,0,0,1,b2)<1) return false;
   if(CopyBuffer(h_M30_F,0,0,1,b3)<1 || CopyBuffer(h_M30_S,0,0,1,b4)<1) return false;
   if(CopyBuffer(h_RSI,0,0,1,b5)<1 || CopyBuffer(h_ATR,0,0,1,b6)<1) return false;
   if(CopyBuffer(h_MACD,0,0,2,mMain)<2 || CopyBuffer(h_MACD,1,0,2,mSig)<2) return false;
   h4=b1[0]; h1=b2[0]; mF=b3[0]; mS=b4[0]; rsi=b5[0]; atr=b6[0];
   mH=mMain[0]-mSig[0]; mHp=mMain[1]-mSig[1];
   return true;
}

double CalcLot(double atr) {
   double risk = AccountInfoDouble(ACCOUNT_BALANCE) * (RiskPercent/100.0);
   double tick = sym.TickValue();
   if(tick <= 0) return 0.01;
   double lot = risk / ((atr * SL_ATR_Mult) / sym.TickSize() * tick);
   return NormalizeDouble(MathMax(sym.LotsMin(), lot), 2);
}

int CountOwn() {
   int c=0; for(int i=0; i<PositionsTotal(); i++) 
      if(pos.SelectByIndex(i) && pos.Magic()==Magic && pos.Symbol()==_Symbol) c++;
   return c;
}

// HELPER: MT5 doesn't have a global PositionSelectByMagic
bool PositionSelectByMagic(string symbol, int magic) {
   for(int i=0; i<PositionsTotal(); i++)
      if(pos.SelectByIndex(i) && pos.Magic()==magic && pos.Symbol()==symbol) return true;
   return false;
} 