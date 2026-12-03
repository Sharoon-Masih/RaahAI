# RaahAI Demo Script (2.5 minutes)

## PART 1: PROJECT OVERVIEW (30 seconds)

**[Intro - Professional tone]**

"Hi, I'm presenting RaahAI — an autonomous humanitarian case intelligence and dispatch system built for the Google Antigravity Hackathon.

**The Problem:** NGOs in Pakistan receive thousands of help requests daily through forms, WhatsApp, and emails. Manual review causes delays, missed critical cases, and inefficient resource allocation.

**The Solution:** RaahAI uses AI multi-agent orchestration to transform raw humanitarian requests into verified, prioritized, and dispatched actions.

Our system follows a simple pipeline: **Insight → Validate → Prioritize → Act → Deliver.**"

---

## PART 2: THE AI AGENT ARCHITECTURE (45 seconds)

**[Show agents in order]**

"Under the hood, RaahAI runs 5 specialized AI agents:

1. **Intake Agent** — Receives applications from forms, emails, and spreadsheets. Converts messy human input into structured data.

2. **Validation Agent** — Detects fraud, duplicate applications, and missing critical information. Flags issues without rejecting cases.

3. **Severity & Impact Agent** — Scores urgency using intelligent signals: medical emergencies get +3 points, hunger and children each +2 points. Outputs severity level: CRITICAL, HIGH, MEDIUM, or LOW.

4. **Action Generation Agent** — Creates executable action plans: Which volunteers to assign, what resources to allocate, timeline for delivery.

5. **Dispatch Agent** — The execution engine. Updates Google Sheets, assigns volunteers, generates support tickets, and sends SMS notifications.

All agents communicate via secure JSON contracts and leave audit trails for full traceability."

---

## PART 3: LIVE APP DEMO (60 seconds)

**[Open app - Login screen]**

"Let me show you the NGO dashboard powered by this pipeline."

**[Navigate to Dashboard]**

"This is our real-time operations dashboard for Saylani Welfare Trust, managing cases across Karachi, Lahore, and Islamabad.

**Top KPIs show:**
- Total assigned cases across all time
- Active cases right now (pending + processing)
- Critical cases requiring immediate attention
- Response rate and average resolution time

**Below we see:**
- Donut chart showing case status breakdown: Dispatched, Active, Pending, Rejected
- Crisis type distribution: Food assistance is most common, followed by medical emergencies
- Daily intake trend over the last 14 days — see the spike in activity
- Severity distribution across CRITICAL, HIGH, MEDIUM, and LOW

**Bottom section shows:**
- Recent critical cases table with applicant names, crisis types, severity scores, current status, and locations
- Volunteer availability — green dots mean they're available, red means busy"

**[Tap into Applications Screen]**

"Now let's browse actual cases. The applications feed shows all incoming cases with rich filtering.

Notice each case card has:
- A color-coded severity bar (red for critical, orange for high)
- Ticket ID and submission time
- Applicant name and location
- Crisis type icon (medical, food, education, cash, flood)
- Two badges: Severity and Dispatch Status

**I can search by applicant name, phone, or ticket ID.** Let me filter for critical medical cases."

**[Use filter panel]**

"The filter panel lets me drill down by:
- Case Status: PENDING, PROCESSING, DISPATCHED, FAILED
- Severity: CRITICAL, HIGH, MEDIUM, LOW
- Crisis Type: Food, Medical, Education, Emergency Cash, Flood Relief

And sort by latest, oldest, or severity. Much faster than manual review."

**[Tap a case card]**

"Clicking a case opens full details — applicant info, description, family size, income level, the agent's reasoning for severity score, assigned volunteer, and full action plan.

**[Go to Submit Screen]**

You can also submit new cases directly in the app. The form accepts applications in English, Urdu, and Roman Urdu — our system auto-detects the language and translates if needed.

---

## PART 4: CLOSING (15 seconds)

**[Return to Dashboard]**

"That's RaahAI. By automating triage and prioritization, we help NGOs help people faster. Every critical case is flagged within seconds. Every volunteer is optimally assigned. And every action is logged for accountability.

Thank you."

---

## TIMING BREAKDOWN

| Section | Time | Content |
|---------|------|---------|
| Intro | 0:00-0:30 | Problem & Solution |
| 5 Agents | 0:30-1:15 | Architecture Overview |
| Dashboard | 1:15-2:00 | KPIs, Charts, Volunteer Status |
| Applications | 2:00-2:45 | Search, Filter, Case Details |
| Closing | 2:45-3:00 | Impact Summary |

---

## DEMO CHECKLIST

- [ ] App is logged in and shows dashboard data
- [ ] Dashboard KPI boxes are visible and populated
- [ ] Charts are rendering (Donut, Bar, Line, Severity)
- [ ] Case list shows at least 5-10 sample cases
- [ ] Filter panel opens and closes smoothly
- [ ] Can tap a case and see full details
- [ ] Submit screen is accessible
- [ ] Text sizes are readable on camera
- [ ] Network connection is stable
- [ ] Dark theme looks good on camera (adjust lighting if needed)

---

## KEY TALKING POINTS

✅ Speed — Cases processed in seconds, not hours
✅ Intelligence — Multi-agent pipeline mimics expert NGO decision-making
✅ Fairness — Severity scores are transparent, rule-based
✅ Scalability — Handles thousands of requests simultaneously
✅ Multilingual — Urdu, Roman Urdu, English support built-in
✅ Accountability — Full audit trail for every decision
✅ Action-oriented — Not just recommendations; actually dispatches help

