# scripts/gemini_check.py
import os
from dotenv import load_dotenv; load_dotenv()
import google.generativeai as genai
genai.configure(api_key=os.environ["GEMINI_API_KEY"])
names = [m.name for m in genai.list_models()
         if "generateContent" in m.supported_generation_methods]
for n in ["gemini-3.1-flash-lite", "gemini-3.8-flash", "gemini-2.5-flash-lite"]:
    print(n, "OK" if f"models/{n}" in names else "NOT AVAILABLE")