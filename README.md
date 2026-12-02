# A Proof-of-Concept AI Study Tool for Research on Algorithmic Accommodation of Attentional Detours in Neurodivergent Learning

HCAI 2026/27 Lab Project, University of Coimbra. Author: Cecília Lima Coelho.
Repository: <https://github.com/cecilico/IACH_Trabalho_2026204767>

## What this is

**Premise.** Many neurodivergent people follow lines of reasoning that differ from neurotypical ones. A detail treated as a distraction, because it seems unrelated to the content, may be an important part of what that person needs in order to learn. In everyday study such doubts are rarely satisfied: they are left unanswered while attention is forced back, or they turn into a real distraction that changes the task.

**Hypothesis (examined by the dissertation research, not established here).** Satisfying the doubt or curiosity and leading the learner back to the original study increases what the learner gains and lowers the cognitive load required.

**This tool.** An instrument to collect practical information on that hypothesis in a reduced, synthetic laboratory setting. It guides a study text with questions (first *what is on your mind?*, then a checkpoint question), answers a detour apart from the main thread, suggests (without imposing) a return, restores the saved position and records what happens.

| Point of interest | Recorded by the tool |
|---|---|
| Is more gained from study? | Quiz before and after; ratings of benefit and information kept |
| Is less cognitive load required? | Five NASA-TLX scales; tiredness before and after |
| Is the line of reasoning kept? | Lost-thread rating; return after each detour |
| Which curiosities arise, and when? | Detour messages by step; open answers; distraction topic |
| How is it experienced? | Comfort, control and curiosity ratings; closing comparison; comments; think-aloud notes |
| For whom? | Profile answers and optional attention items |

The tool serves the dissertation *Ecossistema digital de aprendizagem adaptativa para crianças e adolescentes com TEA: recomendação de atividades orientada por desempenho, geração assistida por IA com supervisão profissional e integração da rede de apoio*. A second line found during this work, a study assisted from beginning to end, will be explored later in the dissertation.

**Evaluation.** Besides scripted experiments, the main evaluation uses 48 simulated learners: language-model agents with profiles of the dissertation's public (children and adolescents with autism, low or medium support needs), each studying the same text with the tool and with an open tutor and rating the session (simulated workload). Simulated ratings are not evidence about people. A small volunteer pilot (reading only vs the tool) is kept in the notebook as an extra; its data are not analysed. The tool asks for and records no diagnosis. Tests with people, and in particular with minors, require the appropriate consent and approval.

## Contents

| Path | Purpose |
|---|---|
| `study_agent.ipynb` | The whole system: study materials, tool, experiments, analysis and own-material study |
| `paper/paper_source.txt` | Paper text |
| `paper/build_paper.ps1` | Builds `paper.docx`, `paper.pdf` and the architecture figure (IJCAI two-column layout) |
| `results/` | Scripted experiments, software test, human check and model log of the recorded run (no participant data in the repository) |
| `docs/research_justification.docx` / `.pdf` | Why each question, measure and test exists; design changes; difficulties |
| `docs/Estado_da_Arte_corrigido.docx` / `.pdf` | Supporting document: state of the art of the dissertation context (Portuguese) |

## 1. Install and set up, step by step

The notebook has two parts: the **setup** (installs and defines everything) and **Run here** (uses the tool).
**The cells under Run here only work after the setup has run in the current session.**

**Requirements:** a Google account (for Google Colab) and a Gemini API key. Rebuilding the paper also needs Windows with Microsoft Word.

### A. Only once

1. Open [Google Colab](https://colab.research.google.com), choose **File > Upload notebook** and pick `study_agent.ipynb`.
2. Get a Gemini API key at <https://aistudio.google.com/apikey>. In Colab, click the key icon on the left, add a secret named `GEMINI_API_KEY`, paste the key and switch on notebook access. Without the secret, the notebook asks for the key in a hidden box. Never write the key in a cell.
   **Several keys (recommended for the simulation, also free ones):** add them as secrets `GEMINI_API_KEY_2`, `GEMINI_API_KEY_3`, ... up to `_9`, each with notebook access. The setup adds them automatically: when one reaches its quota the run moves to the next, and in the simulation one worker per key runs at the same time.

### B. Every time you open or restart the session: run the setup

3. Scroll to the heading **Run here** and click **inside** the first cell below it (`add_keys()`), without pressing its play button.
4. In the menu choose **Runtime > Run before** (Portuguese interface: *Ambiente de execução > Executar anteriores*; shortcut `Ctrl+F8`). This runs every setup cell in order. Alternatively, press play on each cell from top to bottom.
5. While it runs:
   - allow **Google Drive** in the pop-up (results are saved in `MyDrive/hcai_results`; if you decline, or set `SAVE_TO_DRIVE = False`, they stay in the session and must be downloaded);
   - if asked for the **key**, paste it in the box and press Enter;
   - if the installation shows a **Restart session** button, click it and repeat step 4.
6. Check that it finished well:

| Setup cell | What it does | What you should see |
|---|---|---|
| 1 | Installs the packages | No error (dependency warnings are normal) |
| 2 | Configuration, API key, Drive | Key box (if there is no secret), Drive pop-up, `Results are saved in Google Drive` |
| 3 | Connects to Gemini | `Connected: ...` |
| 4 | Health check (`check_gemini`) and extra keys | `✅ O Gemini está a funcionar`, `Chaves da API disponíveis nesta execução: N` |
| 5 onwards | Study texts, tool, experiments, analysis, own-material study | `State restoration test: {'passed': 36, 'total': 36, ...}` with five `checks` equal to `True` |

If a cell fails, the run stops there: fix the problem (see Troubleshooting) and repeat step 4.

### C. Use the tool

7. Under **Run here**, press play on **one cell at a time** and fill in the form that appears below it. Never use *Run all*: while a cell is running, form buttons do not respond.
8. At the end, run `report()` to download the results.

The first model in `MODELS` that answers in under 20 seconds is used. Use the same one with every volunteer: to fix it, leave only that name in `MODELS` and repeat the setup.

Packages (installed by the first setup cell): `google-genai>=2.12.1,<3`, `ipywidgets`, `pandas`, `matplotlib`, `tabulate`, `pypdf`, `requests`, `beautifulsoup4`.


## 2. Input data

All data used by the experiments is inside the notebook; nothing has to be downloaded.

- **Study texts** (Portuguese): bee communication and animal sonar (participants), vaccines and the greenhouse effect (scripted experiments). Three steps each.
- **Quizzes:** four items with four options plus "I do not know" for each participant text.
- **Scripted messages:** 32 labelled student messages. **Recovery scenarios:** four.
- **Simulated learners** are generated in the notebook (`sim_personas`): 24 balanced combinations of age, support need, propensity to digress and text, each with two interests.
- **Volunteer data** (extra) is created by `run_participant()` and stored in `participants_v3`. Data from earlier versions is not mixed into the analysis.

## 3. Run the experiments

| Step | Command | What it does |
|---|---|---|
| 1 | `add_keys()` | Optional: type more API keys in a hidden box (keys saved as secrets were already added by the setup) |
| 2 | `run_simulation(48)` | 48 simulated learners, each with the tool (B) and the open tutor (A): about 3,300 model calls. Each finished session is saved at once; if it stops, run it again and it continues |
| 3 | `run_experiments()` | Scripted experiment (about 90 model calls) and recovery experiment (about 220). If it stops, run it again: it continues |
| 4 | `annotate("a1")`, `annotate("a2")` | Human check of the automatic judge, blind to the condition. Run after step 3 is complete |
| 5 | `report()` | All results, figures and download |
| extra | `test_run()`, `run_participant()`, `notes()` | Volunteer pilot: rehearsal, one volunteer, think-aloud notes |
| if the model fails | `check_gemini()` | Switches model and API key without restarting (see below) |
| any | `status()` | What has been collected and what is missing |

### Simulated learners

Each simulated learner has an age (11 or 15), a support need (low or medium), a propensity to digress and two interests. What it does on each step (react, try an answer, digress, follow up, ask to return or answer directly) is drawn beforehand, so the tool and the open tutor receive the same plan and each message has a known intended label. The language model only writes the words. A judge rates the replies to detours and to requests to return; after each session the learner model, not told the condition, fills the five NASA-TLX scales and four agreement items (simulated workload). `SIM_MODEL` sets a different model for the learner; `SIM_CONDITIONS` adds `C`. With free keys the run may take several sessions or days; finished sessions are never repeated.

### Volunteer pilot (extra; about 40 minutes)

Consent; about 15 minutes exploring a topic of their choice (synthetic distraction, recorded); learner profile; then, for each of two parts: interest and tiredness, quiz, about 6 minutes of study, the same quiz, ratings (five NASA-TLX scales, six statements, tiredness, comment) and the answers. One part is **Model 1** (reading only, no AI) and the other **Model 2** (the tool); order and texts follow the participant number. A four-question comparison closes the session. Volunteers are encouraged to give in to any divergent thought.

### Conditions in the scripted experiments

`B` is the tool; `A` an open tutor; `C` has only prompt instructions and an eight-message window; `Cfull` is `C` with the whole history.

## 4. Results, tables and figures

`report()` writes the following to the results folder and downloads `results_HHMM.zip`:

| File | Content |
|---|---|
| `summary.md` | Everything, organised by evaluation method |
| `simulation_sessions.csv` | One row per simulated session: profile, judged detours and returns, simulated workload |
| `user_sessions.csv`, `comparison.csv`, `exploratory_attention.csv` | Volunteer data in tables (extra) |
| `recovery_summary.csv`, `agreement.csv` | Recovery counts; human-judge agreement |
| `fig_simulation.png`, `fig_scripted.png`, `fig_recovery.png`, `fig_users.png` | Figures |
| `meta.json`, `restoration_test.json` | Model, date and software test |
| `simulation/`, `scripted/`, `participants_v3/` | Raw records |

## 5. Rebuild the paper (Windows with Microsoft Word)

1. Put the downloaded `results_*.zip` in the Windows `Downloads` folder (the newest one is unpacked into `results/`).
2. Close any open copy of `paper.docx`.
3. From the `paper` folder, run:

```powershell
powershell -ExecutionPolicy Bypass -File build_paper.ps1
```

Tables, figures and numbers in the Results section come from the results files (`results/simulation/` for the simulated learners). Sections without data state that the experiment was not run. Highlighted `[TODO]` items must be written by hand in `paper_source.txt`. The repository address is the default of the `-RepoUrl` parameter.

## Studying your own material (by-product, not part of the evaluation)

After the setup (steps 1 to 6 above), run `study_my_material()`:

1. Type a **study code** of your own (no real name). Use the same one to keep your history.
2. **Ver o meu histórico** shows your earlier studies, ratings, comments and conversations. **Quero estudar** starts a new one.
3. Answer the learner profile.
4. Give a web address, a Google Drive sharing link ("anyone with the link"), or the path of a PDF in the mounted Drive (for example `MyDrive/folder/file.pdf`; a button lists the PDFs found).
5. Choose the depth (up to 3, 4 or 5 steps) and your prior knowledge. Your earlier ratings and comments (last five studies of your code) are shown; if you keep the box ticked, the assistant reads them before preparing the steps and while tutoring.
6. Study as in Model 2, take the generated quiz, ask final doubts, rate the experience (0 to 10) and comment.

`report_avulsos()` reports these studies only (`estudos_avulsos.md` and `.csv` in `hcai_results_avulsos`) and downloads `avulsos_*.zip`. Only the first 30,000 characters of the material are used. Scanned PDFs and pages that need a login or JavaScript cannot be read. The generated summaries, questions and quizzes are not validated. The study code is not a password: anyone who runs the notebook on the same Drive can type it.

## Troubleshooting

| Problem | What to do |
|---|---|
| `NameError` / "is not defined" | The setup did not run in this session: do step 4 |
| The session disconnected or was restarted | Repeat part B; what was saved in Drive is still there |
| `503` / `504` / `429` errors, or the tool stops answering, even in the middle of a test | Run `check_gemini()` (see below) |
| `429` / quota during `run_simulation()` | Add more keys as secrets (`GEMINI_API_KEY_2`...) or with `add_keys()`, then run the cell again; free keys also reset daily |
| Colab disconnected during `run_simulation()` | Repeat part B and run `run_simulation(48)` again: finished sessions are kept in Drive |
| Repeated `504 DEADLINE_EXCEEDED` during `run_experiments()` | Single ones are retried automatically. If they persist, stop the cell, run `check_gemini(switch=True)`, then `run_experiments()` again: it continues. Each result row records its model; to keep a single model, delete the `scripted` results folder first (this erases those results) |
| Buttons do not respond | A cell is still running: wait for it or stop it, then run one cell at a time |
| `Google Drive is NOT connected` | Allow **all** permissions in the Google window and repeat part B, or mount the Drive with the folder icon on the left first. Otherwise run `report()` before closing |
| Package conflict warning during installation | Restart the session and run the cells again |
| An experiment stopped halfway | Run it again; finished items are skipped |

## If Gemini stops working in the middle of a test

Do not restart the session and do not run `run_participant()` again.

1. If the form still shows *A pensar…*, wait for the error message (it can take a few minutes) or press the stop button of the running cell.
2. Run the cell `check_gemini()` (under the connection cell, and repeated under **Run here**). It tests the model in use; if it fails, it tries the other models, reads the API key again and, if nothing answers, asks for another key (Enter gives up).
3. Go back to the form and send the message again. The text, the detour stack and the saved answers are kept.

`check_gemini(new_key=True)` changes the key even if the current one works, and `check_gemini(switch=True)` changes the model even if its short test passes. Every message records the model that answered; switches are saved in `model_changes.jsonl` (never the key) and listed in `summary.md`. If the Colab session itself disconnected, this does not recover it.

## Privacy and limits

- Messages, rules derived from the questionnaire and, if accepted, earlier comments are sent to the Gemini API, whose free tier may use them to improve products. Do not enter personal data or use private documents.
- Raw participant data is excluded from the repository by `.gitignore`.
- Language model outputs vary between runs and model versions; `meta.json` records the model, API route and date.

## Language

The code, this README, the paper and the justification document are in English. Consent, questionnaires, study texts, quizzes, interface, tutor instructions and replies, scripted messages and the notebook run instructions are in Portuguese, because the tests are carried out with participants who speak that language.
