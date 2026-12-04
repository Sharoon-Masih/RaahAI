# RaahAI: Hackathon Submission Answers

Copy each answer into the matching form field. Word limits are in brackets.

---

## What problem does your project aim to solve? (152 words, limit 200)

NGOs in Pakistan get help requests from many places: forms, WhatsApp, email and walk-ins. Staff read every request by hand. This is slow, and a tired person can misjudge a case. A family with a sick child can wait in the same pile as a normal ration request.

Requests also come in Urdu, Roman Urdu and English, often mixed together. Many are missing details like a phone number or area. Some requests are repeated or fake, and that wastes limited food and money.

After approval there is another problem: finding a free volunteer nearby, telling them, and knowing whether the help was really delivered. Many NGOs do this on paper or in chat groups, so nothing is tracked.

The result is that urgent cases get help late and some cases get lost. Small NGOs cannot hire more staff, so they need a faster way to sort requests without removing the human decision.

---

## What is your solution to the problem? (201 words, limit 250)

RaahAI is an app plus a backend that takes a help request from submission to verified delivery.

1. An applicant writes their problem in their own words (Urdu, Roman Urdu or English) or fills a simple form. Reception staff can also enter walk-in cases.
2. Five AI agents work one after another. They turn the text into clean fields, check for missing or duplicate information, give an urgency score, write an action plan, and suggest a volunteer.
3. If something important is missing, the case goes back to the applicant with the reason. They fix it and resubmit under the same ticket, and the AI checks again.
4. Otherwise the case goes to Reception, who see the score, the plan and every agent's reasoning. A human approves, rejects, or assigns the volunteer.
5. The volunteer gets a push notification, starts the task, and submits a delivery note and proof.
6. Reception checks the proof and marks the case completed, or sends it back to the volunteer.

The applicant gets a notification at every important step. A dashboard shows counts, severity and the most critical cases. The AI only suggests; people take the final decisions. We use synthetic data for the demo.

---

## Is your solution unique, if so then how? (131 words, limit 200)

Not completely. Case management tools and request forms already exist. What we think is different is how many steps we connect in one system.

Most tools only collect and store requests. RaahAI also sorts them by urgency, asks the applicant for missing details automatically, suggests a volunteer, and checks delivery proof before closing a case. All of this is in one flow with three apps: applicant, reception and volunteer.

It is also built for Pakistan first. It understands Urdu and Roman Urdu, not only English.

Another point is that the AI is not a black box. Every agent saves a log with its action and reasoning, so staff can see why a case got its score.

Finally, humans stay in control. The AI never approves or rejects a case by itself.

---

## If a similar solution exists, how is yours better? (148 words, limit 200)

Spreadsheets, Google Forms and normal NGO software store requests, but a person still has to read and rank each one. RaahAI does the first sorting for them, so urgent cases come to the top.

Chat groups and WhatsApp have no ticket, no status and no history. In RaahAI every case has a ticket ID, a status timeline and notifications, so the applicant is never left guessing.

Many tools stop at approval. We also track the volunteer's delivery, ask for proof, and let Reception reopen the task if the proof is not good enough.

General AI chatbots can answer questions but cannot run this process or keep records. Our agents each do one small job, and their reasoning is logged and visible to staff.

We do not claim to replace NGO staff. We save their time on sorting and follow-up, so they can spend it on the hard decisions.

---

## What's the exact use case for AI agents in your solution? (182 words)

We have five agents. They run in order, and each one does only one job. Every agent writes a log of what it did and why.

1. **Intake Agent:** reads the messy request (Urdu, Roman Urdu or English) and turns it into fields like name, phone, location, crisis type, family size and income. It also makes an English version. It does not judge the case.
2. **Validation Agent:** checks for missing details, duplicates and suspicious signs. It flags problems with a reason. It never deletes a case.
3. **Severity and Impact Agent:** gives an urgency score and a level from LOW to CRITICAL, and says how fast help is needed (immediate, today, this week). It uses signs like a medical emergency, no income, children in the family and food shortage.
4. **Action Agent:** writes a practical plan: what help to give, what resources are needed, and instructions for the volunteer.
5. **Dispatch Agent:** suggests the best volunteer and drafts a short message. Reception confirms before anything is sent.

Our agents work on text only. We did not use image or voice models.

---

## Links

| Field | Value |
|---|---|
| GitHub link | `https://github.com/Sharoon-Masih/RaahAI` (**must be public**; merge `feat/app-frontend` into `main` first) |
| Google Drive link of video demo | TODO: add link, set sharing to "Anyone with the link can view" |
| Deployed link | TODO: add link, or write "Runs locally, setup steps in the README" if not deployed |

---

## Check before you submit

- [ ] GitHub repo is public and the latest code is on the branch judges will open (`main`).
- [ ] Video link opens in a private window without signing in.
- [ ] Deployed link works. If there is none, do not paste the old `onrender.com` link (it points to the old v1 backend).
- [ ] Score signals in the answers (medical emergency, no income, children, food shortage) match the v2 scoring in `backend/src/ai_pipeline/`.
- [ ] The demo and video use the same AI mode you claim. If recorded with `LLM_MODE=mock`, do not say the AI was live.
- [ ] Push notifications are in `mock` mode until Firebase credentials are added. Do not say a real phone push was shown unless it was.
- [ ] No passwords or `.env` files are in the repo. Demo data is synthetic.
