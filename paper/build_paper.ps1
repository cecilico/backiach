# Rebuilds paper.docx and paper.pdf from paper_source.txt and the files in ..\results (needs Microsoft Word on Windows).
# Usage:  powershell -ExecutionPolicy Bypass -File build_paper.ps1
# Layout follows the IJCAI formatting instructions: US letter, two 3.375 in columns, 0.25 in gap, Times.
param([string]$RepoUrl = "https://github.com/cecilico/IACH_Trabalho_2026204767")
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$res = Join-Path (Split-Path $here -Parent) 'results'
$inv = [Globalization.CultureInfo]::InvariantCulture

# If a newer results_*.zip is in Downloads, unpack it into ..\results
$zip = Get-ChildItem (Join-Path $env:USERPROFILE 'Downloads') -Filter 'results_*.zip' -ErrorAction SilentlyContinue |
       Sort-Object LastWriteTime -Descending | Select-Object -First 1
$sum = Join-Path $res 'summary.md'
if ($zip -and (-not (Test-Path -LiteralPath $sum) -or $zip.LastWriteTime -gt (Get-Item -LiteralPath $sum).LastWriteTime)) {
    New-Item -ItemType Directory -Force $res | Out-Null
    Expand-Archive -LiteralPath $zip.FullName -DestinationPath $res -Force
    "Unpacked $($zip.Name) into results"
}

function Read-Jsonl($path) {
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    @(Get-Content -LiteralPath $path -Encoding UTF8 | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
}
function Fmt($x, $f = '0.00') { ([double]$x).ToString($f, $inv) }
function Num($s) { [double]::Parse([string]$s, $inv) }
function Mean($v) { ($v | Measure-Object -Average).Average }
function Sd($v) {
    $v = @($v); if ($v.Count -lt 2) { return $null }
    $m = Mean $v; $s = 0.0; foreach ($x in $v) { $s += [math]::Pow($x - $m, 2) }
    [math]::Sqrt($s / ($v.Count - 1))
}
function MeanSd($v, $f = '0.0') { $s = Sd $v; if ($null -eq $s) { Fmt (Mean $v) $f } else { "$(Fmt (Mean $v) $f) ($(Fmt $s $f))" } }

$blocks = @{}
$abstract = @()
$discussion = @()

# ---- state restoration ----
$rt = Join-Path $res 'restoration_test.json'
$r = $null; if (Test-Path -LiteralPath $rt) { $r = Get-Content -LiteralPath $rt -Raw | ConvertFrom-Json }
if ($r -and $r.checks -and $r.total -ge 36) {   # results of earlier notebook versions have no "checks" and are not reported
    $names = @($r.checks.PSObject.Properties)
    $good = @($names | Where-Object { $_.Value }).Count
    $blocks.RESTORATION = @("In the recorded run, $($r.passed) of $($r.total) restoration cases and $good of $($names.Count) further checks passed.")
} else {
    $blocks.RESTORATION = @('No recorded run of this version was available when it was compiled, so no result is claimed. [[TODO: run the first notebook cells in Google Colab, download the results and rebuild the paper]]')
}

# ---- scripted experiment ----
$router = Read-Jsonl (Join-Path $res 'scripted\router.jsonl')
$resp = Read-Jsonl (Join-Path $res 'scripted\responses.jsonl')
if ($router.Count -gt 0 -and $resp.Count -gt 0) {
    $n = $router.Count
    $correct = @($router | Where-Object { $_.gold -eq $_.pred }).Count
    $labels = 'on_topic', 'tangent', 'followup', 'resume'
    $pe = 0.0; $maj = 0
    foreach ($l in $labels) {
        $g = @($router | Where-Object { $_.gold -eq $l }).Count
        $p = @($router | Where-Object { $_.pred -eq $l }).Count
        $pe += ($g / $n) * ($p / $n); if ($g -gt $maj) { $maj = $g }
    }
    $po = $correct / $n
    $kappa = ($po - $pe) / (1 - $pe)
    $hasFig = Test-Path -LiteralPath (Join-Path $res 'fig_scripted.png')
    $figRef = if ($hasFig) { ' and Figure {fig:scripted}' } else { '' }
    $b = @("The router was correct on $correct of $n messages (accuracy $(Fmt $po); most-frequent-label baseline $(Fmt ($maj / $n)); Cohen's kappa $(Fmt $kappa)). Table {tab:router} gives the confusion counts, and Table {tab:replies}$figRef the behaviour of replies to detours.")
    if ($n -lt 32) { $b += "This run was incomplete: only $n of 32 messages were routed." }
    $b += ''
    $b += '[table] Table {tab:router}: Router confusion counts (rows: gold label; columns: predicted).'
    $b += '| Gold | on_topic | tangent | followup | resume |'
    foreach ($g in $labels) {
        $row = "| $g "
        foreach ($p in $labels) { $row += "| $(@($router | Where-Object { $_.gold -eq $g -and $_.pred -eq $p }).Count) " }
        $b += $row + '|'
    }
    $b += ''
    $b += '[table] Table {tab:replies}: Replies to detour messages (LLM judge). Words: mean (SD).'
    $b += '| Condition | Answered | Invites return | Words |'
    $stat = @{}
    foreach ($c in 'A', 'B') {
        $x = @($resp | Where-Object { $_.condition -eq $c })
        $stat[$c] = @{ n = $x.Count; ans = @($x | Where-Object { $_.answered }).Count; inv = @($x | Where-Object { $_.invites }).Count }
        $b += "| $c | $($stat[$c].ans)/$($x.Count) | $($stat[$c].inv)/$($x.Count) | $(MeanSd @($x | ForEach-Object { [double]$_.words })) |"
    }
    $mis = @($resp | Where-Object { $_.condition -eq 'B' -and $_.routed_as -ne 'tangent' }).Count
    $b += ''
    $b += "In condition B, $mis of $($stat.B.n) end-to-end detour messages were not routed as a new detour."
    $switches = Read-Jsonl (Join-Path $res 'model_changes.jsonl')
    if (@($router | Where-Object { -not $_.model }).Count -and $switches.Count) {
        $used = @($switches | ForEach-Object { $_.from; $_.to } | Select-Object -Unique)
        $b += "The scripted result files of this run do not record the model of each row; the switch log lists $($used -join ', ') as models in use during the tests."
    }
    if (Test-Path -LiteralPath (Join-Path $res 'fig_scripted.png')) {
        $b += ''; $b += '[figure] fig_scripted.png | Figure {fig:scripted}: Proportion of detour replies judged as answering and as inviting a return.'
    }
    $errs = @($router | Where-Object { $_.gold -ne $_.pred })
    if ($errs.Count) {
        $b += ''; $b += 'Misclassified messages (translated labels, original Portuguese text):'
        foreach ($e in $errs) { $b += "- gold *$($e.gold)*, predicted *$($e.pred)*: $($e.message)" }
    }
    $blocks.SCRIPTED = $b
    $abstract += "Router accuracy was $(Fmt $po) (baseline $(Fmt ($maj / $n)))."
    $discussion += "**Routing.** The router made $($errs.Count) errors in $n messages. An error matters because a detour treated as on-topic receives no saved position, while a legitimate question treated as a detour pauses the learner unnecessarily. The scripted messages are short and were written by the author, so performance on spontaneous messages may be lower."
    $discussion += ''
    $discussion += "**Reply behaviour.** The baseline answered $($stat.A.ans)/$($stat.A.n) detours and invited a return in $($stat.A.inv); the proposed tutor answered $($stat.B.ans)/$($stat.B.n) and invited a return in $($stat.B.inv). The second comparison checks that the manipulation took effect. The first indicates, within the limits of an unvalidated judge, whether adding the return behaviour changed how often the curiosity itself was addressed."
} else {
    $blocks.SCRIPTED = @('The scripted experiment had not been run when this version was compiled. No results are claimed.')
}

# ---- recovery experiment ----
$rec = Read-Jsonl (Join-Path $res 'scripted\recovery.jsonl')
if ($rec.Count -gt 0) {
    $b = @('Table {tab:recovery} gives counts over scenarios for each condition and number of detours.')
    if ($rec.Count -lt 32) { $b += "This run was incomplete: $($rec.Count) of 32 runs finished." }
    $b += ''
    $b += '[table] Table {tab:recovery}: Recovery after detours. Q: recalls question; P: recalls progress; I: invents progress; kchar: mean thousands of characters sent in the whole run.'
    $b += '| Cond. | Detours | Q | P | I | kchar |'
    $sumP = @{}
    foreach ($c in 'A', 'C', 'Cfull', 'B') {
        foreach ($d in @($rec | ForEach-Object { [int]$_.depth } | Sort-Object -Unique)) {
            $x = @($rec | Where-Object { $_.condition -eq $c -and [int]$_.depth -eq $d })
            if (-not $x.Count) { continue }
            $q = @($x | Where-Object { $_.recalls_question }).Count
            $p = @($x | Where-Object { $_.recalls_progress }).Count
            $inventedN = @($x | Where-Object { $_.invents_progress }).Count
            $k = (Mean @($x | ForEach-Object { [double]$_.total_input_chars })) / 1000
            $b += "| $c | $d | $q/$($x.Count) | $p/$($x.Count) | $inventedN/$($x.Count) | $(Fmt $k '0.0') |"
        }
        $y = @($rec | Where-Object { $_.condition -eq $c })
        $sumP[$c] = "$(@($y | Where-Object { $_.recalls_progress }).Count)/$($y.Count)"
    }
    $missed = @($rec | Where-Object { $_.condition -eq 'B' -and @($_.labels)[-1] -ne 'resume' }).Count
    $nB = @($rec | Where-Object { $_.condition -eq 'B' }).Count
    $b += ''
    $b += "In condition B the final request was not routed as a request to resume in $missed of $nB runs."
    if (Test-Path -LiteralPath (Join-Path $res 'fig_recovery.png')) {
        $b += ''; $b += '[figure] fig_recovery.png | Figure {fig:recovery}: Proportion of runs recalling the learner''s progress, by number of detours.'
    }
    $blocks.RECOVERY = $b
    $abstract += "After detours, earlier progress was recalled in $($sumP.B) scripted runs with the stack, against $($sumP.C) and $($sumP.Cfull) with prompting alone (short and full history)."
    if ($discussion.Count) { $discussion += '' }
    $deep = [int](($rec | ForEach-Object { [int]$_.depth } | Measure-Object -Maximum).Maximum)
    $at = @{}
    foreach ($c in 'A', 'C', 'Cfull', 'B') {
        $x = @($rec | Where-Object { $_.condition -eq $c -and [int]$_.depth -eq $deep })
        $at[$c] = @{ n = $x.Count; q = @($x | Where-Object { $_.recalls_question }).Count; i = @($x | Where-Object { $_.invents_progress }).Count
                     chars = [int](Mean @($x | ForEach-Object { [double]$_.final_input_chars })); calls = [int](Mean @($x | ForEach-Object { [double]$_.calls })) }
    }
    $discussion += "**What the stack adds.** Progress was recalled in $($sumP.B) runs in B, $($sumP.C) in C, $($sumP.Cfull) in Cfull and $($sumP.A) in A. In B the recap is written by the program, so recall follows once the router recognises the request to return, which it did in $($nB - $missed) of $nB runs; this checks the mechanism more than it discovers anything. With $deep detours, the pending question was recalled in $($at.B.q)/$($at.B.n) runs in B, $($at.C.q)/$($at.C.n) in C and $($at.Cfull.q)/$($at.Cfull.n) in Cfull, and the judge found invented progress in $($at.B.i), $($at.C.i) and $($at.Cfull.i) runs respectively, so sending the whole history did not by itself solve the return. At that point B sent $($at.B.chars) characters on the return turn against $($at.Cfull.chars) for Cfull, but used more calls over the run ($($at.B.calls) against $($at.Cfull.calls)). These counts come from few scripted scenarios, one run each."
} else {
    $blocks.RECOVERY = @('The recovery experiment had not been run when this version was compiled. No results are claimed.')
}

# ---- agreement ----
$agPath = Join-Path $res 'agreement.csv'
if (Test-Path -LiteralPath $agPath) {
    $b = @('Table {tab:agreement} compares human ratings with the judge.', '', '[table] Table {tab:agreement}: Agreement on yes/no ratings.', '| Pair | Decisions | Agreement | Kappa |')
    foreach ($a in @(Import-Csv -LiteralPath $agPath -Encoding UTF8)) {
        $kv = if ($a.kappa) { Fmt (Num $a.kappa) } else { 'undefined' }
        $b += "| $($a.pair) | $($a.decisions) | $(Fmt (Num $a.agreement)) | $kv |"
    }
    $b += ''
    $b += 'Kappa is undefined or unstable when nearly all ratings fall in one category; raw agreement should be read together with it.'
    $annot = @(Get-ChildItem -LiteralPath $res -Filter 'annotations_*.jsonl')
    $yesH = 0; $yesJ = 0; $nd = 0
    foreach ($file in $annot) {
        foreach ($row in (Read-Jsonl $file.FullName)) {
            foreach ($key in $row.human.PSObject.Properties.Name) { $nd++; if ($row.human.$key) { $yesH++ }; if ($row.judge.$key) { $yesJ++ } }
        }
    }
    if ($nd) {
        $who = if ($annot.Count -eq 1) { 'one annotator' } else { "$($annot.Count) annotators" }
        $b += "Ratings came from ${who}: of $nd decisions, the human answered yes in $yesH and the judge in $yesJ. The judgement of invented progress was not part of this check, so those counts rest on the judge alone."
    }
    $blocks.AGREEMENT = $b
} else {
    $blocks.AGREEMENT = @('No human ratings had been collected when this version was compiled, so the automatic judgements are unvalidated.')
}

# ---- simulated learners ----
$simS = Read-Jsonl (Join-Path $res 'simulation\sessions.jsonl')
$simM = Read-Jsonl (Join-Path $res 'simulation\messages.jsonl')
if ($simS.Count -gt 0) {
    $last = [ordered]@{}; foreach ($s in $simS) { $last["$($s.persona)|$($s.condition)"] = $s }   # a redone session replaces the earlier one
    $simS = @($last.Values)
    $kept = @{}; foreach ($m in $simM) { $k = "$($m.persona)|$($m.condition)"; if ($last.Contains($k)) { $kept["$k|$($m.step)|$($m.index)"] = $m } }
    $simM = @($kept.Values)
    $tlxKeys = 'tlx_mental', 'tlx_physical', 'tlx_temporal', 'tlx_effort', 'tlx_frustration'
    foreach ($s in $simS) { $s | Add-Member -NotePropertyName tlx_raw -NotePropertyValue (Mean @($tlxKeys | ForEach-Object { [double]$s.$_ })) -Force }
    $learners = @($simS | ForEach-Object { $_.persona } | Sort-Object -Unique).Count
    $conds = @(@('B', 'A', 'C') | Where-Object { $c = $_; @($simS | Where-Object { $_.condition -eq $c }).Count })
    $cname = @{ A = 'A (open tutor)'; B = 'B (tool)'; C = 'C (prompt only)' }
    $calls = [int](($simS | ForEach-Object { [double]$_.calls } | Measure-Object -Sum).Sum)
    $learnerModel = @($simS | ForEach-Object { $_.sim_model } | Sort-Object -Unique) -join ', '
    $tutorModel = @($simS | ForEach-Object { $_.model } | Sort-Object -Unique) -join ', '
    $sameModel = if ($learnerModel -eq $tutorModel) { ', the same model as the tutor' } else { "; the tutor was $tutorModel" }
    $b = @("$learners simulated learners completed $($simS.Count) sessions in conditions $(if ($conds.Count -gt 1) { ($conds[0..($conds.Count - 2)] -join ', ') + ' and ' + $conds[-1] } else { $conds[0] }). The learners were played by $learnerModel$sameModel; the study made $calls model calls.", '')

    # routing of the messages written by simulated learners (condition B only has a router)
    $rB = @($simM | Where-Object { $_.condition -eq 'B' })
    $acc = $null
    if ($rB.Count) {
        $labels = 'on_topic', 'tangent', 'followup', 'resume'
        $n = $rB.Count; $ok = @($rB | Where-Object { $_.gold -eq $_.label }).Count
        $pe = 0.0; $maj = 0
        foreach ($l in $labels) {
            $g = @($rB | Where-Object { $_.gold -eq $l }).Count; $p = @($rB | Where-Object { $_.label -eq $l }).Count
            $pe += ($g / $n) * ($p / $n); if ($g -gt $maj) { $maj = $g }
        }
        $acc = $ok / $n; $kap = if ($pe -lt 1) { ($acc - $pe) / (1 - $pe) } else { 0 }
        $bySupport = foreach ($lv in 'low', 'medium') {
            $x = @($rB | Where-Object { $_.support -eq $lv }); if ($x.Count) { "$lv $(Fmt (@($x | Where-Object { $_.gold -eq $_.label }).Count / $x.Count))" } }
        $b += "**Routing.** On the $n messages written by simulated learners in condition B, the router gave the intended label to $ok (accuracy $(Fmt $acc); most-frequent-label baseline $(Fmt ($maj / $n)); Cohen's kappa $(Fmt $kap)); accuracy by support need: $($bySupport -join ', '). Table {tab:simrouter} gives the counts."
        $b += ''
        $b += '[table] Table {tab:simrouter}: Router on simulated messages (rows: intended label; columns: predicted).'
        $b += '| Intended | on_topic | tangent | followup | resume |'
        foreach ($g in $labels) {
            $row = "| $g "
            foreach ($p in $labels) { $row += "| $(@($rB | Where-Object { $_.gold -eq $g -and $_.label -eq $p }).Count) " }
            $b += $row + '|'
        }
        $b += ''
    }

    # detours and returns
    $tot = @{}
    foreach ($c in $conds) {
        $x = @($simS | Where-Object { $_.condition -eq $c })
        $t = @{}; foreach ($k in 'detours', 'answered', 'invites', 'returns', 'recalls_question', 'recalls_progress', 'progress_cases', 'invents_progress') {
            $t[$k] = [int](($x | ForEach-Object { [double]$_.$k } | Measure-Object -Sum).Sum) }
        $tot[$c] = $t
    }
    $b += '[table 28,18,18,18,18] Table {tab:simreturn}: Detours and returns with simulated learners (LLM judge). Ans.: detour answered; Inv.: return invited; Q: pending question recalled on return; P: earlier answer recalled (returns with one).'
    $b += '| Condition | Ans. | Inv. | Q | P |'
    foreach ($c in $conds) { $t = $tot[$c]; $b += "| $($cname[$c]) | $($t.answered)/$($t.detours) | $($t.invites)/$($t.detours) | $($t.recalls_question)/$($t.returns) | $($t.recalls_progress)/$($t.progress_cases) |" }
    $b += ''
    $b += "The judge found invented progress in $(($conds | ForEach-Object { "$($tot[$_].invents_progress)/$($tot[$_].returns) returns in $_" }) -join ', ')."
    $b += ''

    # simulated workload and experience
    $measures = @(@('tlx_raw', 'Raw TLX, five scales (0-100)'), @('tlx_mental', 'TLX mental demand'), @('tlx_effort', 'TLX effort'),
                  @('tlx_frustration', 'TLX frustration'), @('likert_curiosity', 'Curiosity welcomed (1-5)'), @('likert_lost', 'Lost the thread (1-5)'),
                  @('likert_control', 'In control (1-5)'), @('likert_guided', 'Comfortably accompanied (1-5)'), @('tutor_words', 'Tutor words to read'))
    $b += "[table $(if ($conds.Count -eq 3) { '34,22,22,22' } else { '46,27,27' })] Table {tab:simload}: Simulated workload and experience ratings, and words the learner had to read, by condition: mean (SD)."
    $b += '| Measure | ' + (($conds | ForEach-Object { $cname[$_] }) -join ' | ') + ' |'
    foreach ($m in $measures) {
        $k = $m[0]
        $b += "| $($m[1]) | " + (($conds | ForEach-Object { $c = $_; MeanSd @($simS | Where-Object { $_.condition -eq $c } | ForEach-Object { [double]$_.$k }) }) -join ' | ') + ' |'
    }
    $b += ''
    $pairedText = ''
    if ($conds -contains 'A' -and $conds -contains 'B') {
        $d = @(); $byP = @{}
        foreach ($s in $simS) { if (-not $byP.ContainsKey($s.persona)) { $byP[$s.persona] = @{} }; $byP[$s.persona][[string]$s.condition] = $s }
        foreach ($p in $byP.Keys) { if ($byP[$p].ContainsKey('A') -and $byP[$p].ContainsKey('B')) { $d += [double]$byP[$p].B.tlx_raw - [double]$byP[$p].A.tlx_raw } }
        if ($d.Count) {
            $rng = New-Object System.Random 7; $boots = New-Object 'System.Collections.Generic.List[double]'
            for ($r = 0; $r -lt 2000; $r++) { $sum = 0.0; for ($j = 0; $j -lt $d.Count; $j++) { $sum += $d[$rng.Next($d.Count)] }; $boots.Add($sum / $d.Count) }
            $boots.Sort(); $lo = $boots[49]; $hi = $boots[1949]
            $lower = @($d | Where-Object { $_ -lt 0 }).Count; $higher = @($d | Where-Object { $_ -gt 0 }).Count
            $md = Mean $d
            $dir = if ($md -lt 0) { "$(Fmt (-$md) '0.0') points lower" } elseif ($md -gt 0) { "$(Fmt $md '0.0') points higher" } else { 'the same' }
            $pairedText = "raw simulated TLX was on average $dir with the tool than with the open tutor (B minus A, 95% bootstrap interval $(Fmt $lo '0.0') to $(Fmt $hi '0.0')); it was lower with the tool for $lower of $($d.Count) learners and higher for $higher"
            $b += "**Paired comparison.** For the same learner and text, $pairedText. The notebook also reports a Wilcoxon signed-rank test."
            $b += ''
            $b += '[table 34,33,33] Table {tab:simsupport}: Raw simulated TLX by support need: mean (SD).'
            $b += '| Support need | B (tool) | A (open tutor) |'
            foreach ($lv in 'low', 'medium') {
                $b += "| $lv | $(MeanSd @($simS | Where-Object { $_.condition -eq 'B' -and $_.support -eq $lv } | ForEach-Object { [double]$_.tlx_raw })) | $(MeanSd @($simS | Where-Object { $_.condition -eq 'A' -and $_.support -eq $lv } | ForEach-Object { [double]$_.tlx_raw })) |"
            }
            $b += ''
        }
    }
    if (Test-Path -LiteralPath (Join-Path $res 'fig_simulation.png')) {
        $b += '[figure] fig_simulation.png | Figure {fig:simulation}: Simulated learners. Left: raw simulated TLX by support need and condition. Right: detours answered, returns invited, and question and progress recalled on return.'
        $b += ''
    }
    $why = @($simS | Where-Object { $_.why } | Sort-Object persona, condition | Select-Object -First 2)
    if ($why.Count) { $b += 'Each rating came with a one-sentence reason written in the role of the learner (for example, ' + (($why | ForEach-Object { "$($_.persona), condition $($_.condition): ""$($_.why)""" }) -join '; ') + ').' }
    $blocks.SIMULATION = $b

    $mB = Mean @($simS | Where-Object { $_.condition -eq 'B' } | ForEach-Object { [double]$_.tlx_raw })
    $abstract = @()
    $s1 = "With $learners simulated learners, the tool answered $($tot.B.answered)/$($tot.B.detours) detours and recalled the pending question in $($tot.B.recalls_question)/$($tot.B.returns) returns"
    if ($tot.ContainsKey('A')) {
        $mA = Mean @($simS | Where-Object { $_.condition -eq 'A' } | ForEach-Object { [double]$_.tlx_raw })
        $s1 += " (open tutor: $($tot.A.answered)/$($tot.A.detours) and $($tot.A.recalls_question)/$($tot.A.returns)); mean simulated workload was $(Fmt $mB '0.0') against $(Fmt $mA '0.0')"
    }
    $abstract += "$s1."
    if ($discussion.Count) { $discussion += '' }
    $routeText = if ($null -ne $acc) { "Routing of messages written by simulated learners reached an accuracy of $(Fmt $acc), which shows how the router copes with messages less tidy than the author's, including those written in the role of learners with medium support needs. " } else { '' }
    $loadText = if ($pairedText) { "For the same learner, $pairedText. " } else { '' }
    $discussion += "**Simulated learners.** The simulated study adds volume and the dissertation's public to what the scripted tests showed. $routeText" +
        "Condition A is the baseline of the proposal: an agent that answers whatever it is asked. Differences in Table {tab:simreturn} show what the saved frame adds when the learner asks to return; in B the recap is program code, so recalling the pending question follows from routing. $loadText" +
        "These ratings were written by a language model asked to answer as the learner after reading the transcript. They show how a model judges each kind of session for a described profile, not how a child or adolescent with autism would feel, and language models can misportray and flatten identity groups [Wang *et al.*, 2025]. They serve to compare designs and prepare the tests with people, not to support the hypothesis."
} else {
    $blocks.SIMULATION = @('The simulated study had not been run when this version was compiled, so no result is claimed. [[TODO: run run_simulation(48) in Google Colab, download the results and rebuild the paper]]')
    $abstract += 'The study with simulated learners is still to be run.'
    if ($discussion.Count) { $discussion += '' }
    $discussion += '**Pending.** Without the simulated study, the behaviour of the tool with the dissertation''s public has not been assessed.'
}
$blocks.ABSTRACT_RESULTS = @($abstract -join ' ')
$blocks.DISCUSSION = $discussion

# ---- assemble the text ----
$url = if ($RepoUrl) { $RepoUrl } else { '[[TODO: GitHub repository URL]]' }
$lines = New-Object System.Collections.ArrayList
foreach ($line in (Get-Content -LiteralPath (Join-Path $here 'paper_source.txt') -Encoding UTF8)) {
    if ($line -match '^\{\{(\w+)\}\}$') { foreach ($x in $blocks[$Matches[1]]) { [void]$lines.Add($x) } }
    else { [void]$lines.Add($line.Replace('{{REPO_URL}}', $url).Replace('{{ABSTRACT_RESULTS}}', [string]$blocks.ABSTRACT_RESULTS[0])) }
}
# tables and figures are numbered in the order of their captions
$numbers = @{}; $count = @{ tab = 0; fig = 0 }
foreach ($line in $lines) {
    if ([string]$line -match '^\[table[^\]]*\] Table \{(tab):(\w+)\}' -or [string]$line -match '^\[figure\] \S+ \| Figure \{(fig):(\w+)\}') {
        $count[$Matches[1]]++; $numbers["{$($Matches[1]):$($Matches[2])}"] = [string]$count[$Matches[1]]
    }
}
for ($j = 0; $j -lt $lines.Count; $j++) {
    $lines[$j] = [regex]::Replace([string]$lines[$j], '\{(tab|fig):\w+\}', { param($m) if ($numbers.ContainsKey($m.Value)) { $numbers[$m.Value] } else { throw "Unknown reference $($m.Value)" } })
}
$words = (([string]($lines[($lines.IndexOf('## Abstract') + 1)])) -split '\s+' | Where-Object { $_ }).Count
"Abstract: $words words (IJCAI limit 200)"

# ---- DOCX (WordprocessingML written directly; Word is only used to export the PDF) ----
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem, System.Drawing
function Esc($s) { [System.Security.SecurityElement]::Escape([string]$s) }

function Run($text, $size, $bold, $italic, $font, $mark) {
    $rp = "<w:rFonts w:ascii=`"$font`" w:hAnsi=`"$font`" w:cs=`"$font`"/>"
    if ($bold) { $rp += '<w:b/>' }
    if ($italic) { $rp += '<w:i/>' }
    $half = [int]($size * 2)
    $rp += "<w:sz w:val=`"$half`"/><w:szCs w:val=`"$half`"/>"
    if ($mark) { $rp += '<w:highlight w:val="yellow"/>' }
    $content = (Esc $text) -replace "`t", '</w:t><w:tab/><w:t xml:space="preserve">'
    "<w:r><w:rPr>$rp</w:rPr><w:t xml:space=`"preserve`">$content</w:t></w:r>"
}

# align: left | center | both ; indents and spacing in points
function Par {
    param($text, [double]$size = 10, [switch]$bold, $align = 'left', [double]$first = 0, [double]$left = 0, [double]$before = 0, [double]$after = 0,
          $style = '', $font = 'Times New Roman', [switch]$plain, [switch]$keep, [double]$right = 0, [switch]$exact)
    $pp = ''
    if ($style) { $pp += "<w:pStyle w:val=`"$style`"/>" }
    if ($keep) { $pp += '<w:keepNext/>' }
    $spacing = if ($exact) { 'w:line="220" w:lineRule="exact"' } else { 'w:line="240" w:lineRule="auto"' }   # IJCAI body: 10 on 11 pt
    $pp += "<w:spacing w:before=`"$([int]($before * 20))`" w:after=`"$([int]($after * 20))`" $spacing/>"
    $ind = "<w:ind w:left=`"$([int]($left * 20))`" w:right=`"$([int]($right * 20))`""
    if ($first -ge 0) { $ind += " w:firstLine=`"$([int]($first * 20))`"/>" } else { $ind += " w:hanging=`"$([int](-$first * 20))`"/>" }
    $pp += "$ind<w:jc w:val=`"$align`"/>"
    $runs = ''
    if ($plain) { $runs = Run $text $size $bold $false $font $false }
    else {
        foreach ($part in [regex]::Split([string]$text, '(\[\[.+?\]\]|\*\*.+?\*\*|\*[^*]+?\*)')) {
            if (-not $part) { continue }
            if ($part -match '^\[\[(.+)\]\]$') { $runs += Run "[$($Matches[1])]" $size $bold $false $font $true }
            elseif ($part -match '^\*\*(.+)\*\*$') { $runs += Run $Matches[1] $size $true $false $font $false }
            elseif ($part -match '^\*([^*]+)\*$') { $runs += Run $Matches[1] $size $bold $true $font $false }
            else { $runs += Run $part $size $bold $false $font $false }
        }
    }
    "<w:p><w:pPr>$pp</w:pPr>$runs</w:p>"
}

$colWidth = 4863   # twips: (12240 - 2*1077 - 360) / 2, as in the IJCAI-27 template
function Table($data, [int[]]$percent) {
    $cols = $data[0].Count
    $widths = @(for ($c = 0; $c -lt $cols; $c++) { if ($percent.Count -eq $cols) { [int]($colWidth * $percent[$c] / 100) } else { [int]($colWidth / $cols) } })
    $x = "<w:tbl><w:tblPr><w:tblW w:w=`"5000`" w:type=`"pct`"/><w:tblLayout w:type=`"fixed`"/><w:tblCellMar><w:left w:w=`"60`" w:type=`"dxa`"/><w:right w:w=`"60`" w:type=`"dxa`"/></w:tblCellMar></w:tblPr><w:tblGrid>"
    foreach ($w in $widths) { $x += "<w:gridCol w:w=`"$w`"/>" }
    $x += '</w:tblGrid>'
    $line = 'w:val="single" w:sz="6" w:space="0" w:color="000000"'
    for ($r = 0; $r -lt $data.Count; $r++) {
        $x += '<w:tr><w:trPr><w:cantSplit/></w:trPr>'
        for ($c = 0; $c -lt $cols; $c++) {
            $borders = ''
            if ($r -eq 0) { $borders = "<w:top $line/><w:bottom $line/>" }
            elseif ($r -eq $data.Count - 1) { $borders = "<w:bottom $line/>" }
            $x += "<w:tc><w:tcPr><w:tcW w:w=`"$($widths[$c])`" w:type=`"dxa`"/><w:tcBorders>$borders</w:tcBorders></w:tcPr>"
            $x += Par ([string]$data[$r][$c]) -size 8.5 -bold:($r -eq 0) -plain -keep
            $x += '</w:tc>'
        }
        $x += '</w:tr>'
    }
    "$x</w:tbl>"
}

$images = New-Object System.Collections.ArrayList
function Picture($file) {
    $img = [System.Drawing.Image]::FromFile($file); $ratio = $img.Height / $img.Width; $img.Dispose()
    $k = $images.Add($file) + 1
    $cx = 238 * 12700; $cy = [int]($cx * $ratio)
    "<w:p><w:pPr><w:keepNext/><w:spacing w:before=`"120`"/><w:jc w:val=`"center`"/></w:pPr><w:r><w:drawing><wp:inline><wp:extent cx=`"$cx`" cy=`"$cy`"/><wp:docPr id=`"$k`" name=`"Figure $k`"/>" +
    "<a:graphic><a:graphicData uri=`"http://schemas.openxmlformats.org/drawingml/2006/picture`"><pic:pic><pic:nvPicPr><pic:cNvPr id=`"$k`" name=`"fig$k.png`"/><pic:cNvPicPr/></pic:nvPicPr>" +
    "<pic:blipFill><a:blip r:embed=`"rIdImg$k`"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x=`"0`" y=`"0`"/><a:ext cx=`"$cx`" cy=`"$cy`"/></a:xfrm>" +
    "<a:prstGeom prst=`"rect`"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>"
}

# ---- Figure 1: how one learner message is handled (drawn here, so the paper rebuilds from sources) ----
function New-ArchitectureFigure($path) {
    $bmp = New-Object System.Drawing.Bitmap(1400, 1120)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'; $g.Clear([System.Drawing.Color]::White)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::Black, 3)
    $arrow = New-Object System.Drawing.Pen([System.Drawing.Color]::Black, 3)
    $arrow.CustomEndCap = New-Object System.Drawing.Drawing2D.AdjustableArrowCap(5, 6, $true)
    $plain = New-Object System.Drawing.Font('Times New Roman', 42, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $strong = New-Object System.Drawing.Font('Times New Roman', 44, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $italic = New-Object System.Drawing.Font('Times New Roman', 40, [System.Drawing.FontStyle]::Italic, [System.Drawing.GraphicsUnit]::Pixel)
    $black = [System.Drawing.Brushes]::Black
    $center = New-Object System.Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
    function Text($s, $font, $x, $y, $w, $h) { $g.DrawString($s, $font, $black, (New-Object System.Drawing.RectangleF($x, $y, $w, $h)), $center) }
    function Box($x, $y, $w, $h, $title, $text) {
        $g.DrawRectangle($pen, $x, $y, $w, $h)
        if ($text) { Text $title $strong $x ($y + 8) $w 105; Text $text $plain ($x + 8) ($y + 110) ($w - 16) ($h - 118) }
        else { Text $title $strong $x $y $w $h }
    }
    Box 140 10 1120 150 'Study step' 'text, then open question, then checkpoint question'
    $g.DrawLine($arrow, 700, 160, 700, 205)
    Box 400 208 600 80 'Learner message' ''
    $g.DrawLine($arrow, 700, 288, 700, 333)
    Box 400 336 600 80 'Router (LLM)' ''
    $g.DrawLine($pen, 700, 416, 700, 455); $g.DrawLine($pen, 225, 455, 1175, 455)
    foreach ($x in 225, 700, 1175) { $g.DrawLine($arrow, $x, 455, $x, 548) }
    Text 'on topic' $italic 20 465 190 60
    Text 'detour' $italic 495 465 190 60
    Text 'resume' $italic 970 465 190 60
    Box 20 550 410 440 'Main thread' 'step, history and progress; tutor reply (LLM)'
    Box 495 550 410 440 'Focus stack' 'push step, question and progress; reply in isolated context; suggest return'
    Box 970 550 410 440 'Restore' 'pop the stack; recap written by the program: step, question, learner''s words'
    $g.DrawLine($pen, 1175, 990, 1175, 1045); $g.DrawLine($pen, 1175, 1045, 225, 1045); $g.DrawLine($arrow, 225, 1045, 225, 993)
    Text 'back to the saved step' $italic 400 1052 600 60
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
New-ArchitectureFigure (Join-Path $here 'fig_architecture.png')

$page = '<w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1077" w:right="1077" w:bottom="1797" w:left="1077" w:header="720" w:footer="720" w:gutter="0"/>'
$body = New-Object System.Text.StringBuilder
$i = 0; $afterHeading = $true; $inAbstract = $false
while ($i -lt $lines.Count) {
    $l = [string]$lines[$i]
    $x = ''
    if (-not $l.Trim()) { }
    elseif ($l -match '^# (.+)') { $x = Par $Matches[1] -size 14 -bold -align center -before 45 -after 14 -style Title }   # first page: 1.375 in
    elseif ($l -match '^@author (.+)') { $x = Par $Matches[1] -size 12 -bold -align center -before 6 -after 1 }
    elseif ($l -match '^@center (.+)') { $x = Par $Matches[1] -size 12 -align center }
    elseif ($l -match '^@small (.+)') { $x = Par $Matches[1] -size 10 -align center -before 3 -after 6 }
    elseif ($l -eq '@columns') { $x = "<w:p><w:pPr><w:spacing w:after=`"160`"/><w:sectPr>$page<w:cols w:space=`"360`"/></w:sectPr></w:pPr></w:p>" }
    elseif ($l -match '^### (.+)') { $x = Par ($Matches[1] -replace '^([\d.]+) ', "`$1`t") -size 11 -bold -left 22.5 -first -22.5 -before 8 -after 3 -style Heading2; $afterHeading = $true }
    elseif ($l -eq '## Abstract') { $x = Par 'Abstract' -size 12 -bold -align center -after 4 -style Heading1; $inAbstract = $true }
    elseif ($l -match '^## (\d+) (.+)') { $x = Par "$($Matches[1])`t$($Matches[2])" -size 12 -bold -left 18 -first -18 -before 10 -after 4 -style Heading1; $afterHeading = $true }
    elseif ($l -match '^## (.+)') { $x = Par $Matches[1] -size 12 -bold -before 10 -after 4 -style Heading1; $afterHeading = $true }
    elseif ($l -eq '[code]') {
        $i++
        while ($i -lt $lines.Count -and [string]$lines[$i] -ne '[/code]') { $x += Par ([string]$lines[$i]) -size 7.5 -font 'Courier New' -plain -keep; $i++ }
        $afterHeading = $true
    }
    elseif ($l -match '^\[table(?: ([\d,]+))?\] (.+)') {
        $percent = if ($Matches[1]) { [int[]]($Matches[1].Split(',')) } else { @() }
        $caption = $Matches[2]; $data = New-Object System.Collections.ArrayList; $i++
        while ($i -lt $lines.Count -and ([string]$lines[$i]).StartsWith('|')) {
            [string[]]$cells = ([string]$lines[$i]).Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() }
            [void]$data.Add($cells); $i++
        }
        $i--
        $x = (Par '' -size 4 -keep) + (Table $data $percent) + (Par $caption -size 9 -align center -before 4 -after 9)
        $afterHeading = $true
    }
    elseif ($l -match '^\[figure\] (\S+) \| (.+)') {
        $name = $Matches[1]; $caption = $Matches[2]
        $file = Join-Path $here $name; if (-not (Test-Path -LiteralPath $file)) { $file = Join-Path $res $name }
        $x = (Picture $file) + (Par $caption -size 9 -align center -before 4 -after 9)
        $afterHeading = $true
    }
    elseif ($l -match '^\[ref\] (.+)') { $x = Par $Matches[1] -size 10 -align both -left 13.7 -first -13.7 -after 4 -exact }
    elseif ($l -match '^- (.+)') { $x = Par ([string][char]0x2022 + ' ' + $Matches[1]) -size 10 -align both -left 12 -first -8 -after 1 -exact; $afterHeading = $false }
    elseif ($inAbstract) { $x = Par $l -size 10 -align both -left 18 -right 18 -exact; $inAbstract = $false }
    else {
        $indent = if ($afterHeading) { 0 } else { 10 }
        $x = Par $l -size 10 -align both -first $indent -exact; $afterHeading = $false
    }
    [void]$body.Append($x); $i++
}

$ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"'
$head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
$document = "$head<w:document $ns><w:body>$($body.ToString())<w:sectPr><w:type w:val=`"continuous`"/>$page<w:cols w:num=`"2`" w:space=`"360`"/></w:sectPr></w:body></w:document>"
$styleList = foreach ($s in @(@('Title', 'Title', ''), @('Heading1', 'heading 1', '<w:keepNext/><w:outlineLvl w:val="0"/>'), @('Heading2', 'heading 2', '<w:keepNext/><w:outlineLvl w:val="1"/>'))) {
    "<w:style w:type=`"paragraph`" w:styleId=`"$($s[0])`"><w:name w:val=`"$($s[1])`"/><w:pPr>$($s[2])</w:pPr></w:style>"
}
$styles = "$head<w:styles $ns><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii=`"Times New Roman`" w:hAnsi=`"Times New Roman`"/><w:sz w:val=`"20`"/><w:lang w:val=`"en-GB`"/></w:rPr></w:rPrDefault></w:docDefaults><w:style w:type=`"paragraph`" w:default=`"1`" w:styleId=`"Normal`"><w:name w:val=`"Normal`"/></w:style>$($styleList -join '')</w:styles>"
$settings = "$head<w:settings $ns><w:autoHyphenation/></w:settings>"
$types = "$head<Types xmlns=`"http://schemas.openxmlformats.org/package/2006/content-types`"><Default Extension=`"rels`" ContentType=`"application/vnd.openxmlformats-package.relationships+xml`"/><Default Extension=`"xml`" ContentType=`"application/xml`"/><Default Extension=`"png`" ContentType=`"image/png`"/><Override PartName=`"/word/document.xml`" ContentType=`"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml`"/><Override PartName=`"/word/styles.xml`" ContentType=`"application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml`"/><Override PartName=`"/word/settings.xml`" ContentType=`"application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml`"/></Types>"
$rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
$rootRels = "$head<Relationships xmlns=`"http://schemas.openxmlformats.org/package/2006/relationships`"><Relationship Id=`"rId1`" Type=`"$rel/officeDocument`" Target=`"word/document.xml`"/></Relationships>"
$docRels = "$head<Relationships xmlns=`"http://schemas.openxmlformats.org/package/2006/relationships`"><Relationship Id=`"rIdStyles`" Type=`"$rel/styles`" Target=`"styles.xml`"/><Relationship Id=`"rIdSettings`" Type=`"$rel/settings`" Target=`"settings.xml`"/>"
for ($k = 1; $k -le $images.Count; $k++) { $docRels += "<Relationship Id=`"rIdImg$k`" Type=`"$rel/image`" Target=`"media/fig$k.png`"/>" }
$docRels += '</Relationships>'

$docx = Join-Path $here 'paper.docx'; $pdf = Join-Path $here 'paper.pdf'
$stream = [System.IO.File]::Open($docx, 'Create')
$archive = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
function Add-Entry($name, [byte[]]$bytes) { $s = $archive.CreateEntry($name).Open(); $s.Write($bytes, 0, $bytes.Length); $s.Dispose() }
$utf8 = New-Object System.Text.UTF8Encoding($false)
Add-Entry '[Content_Types].xml' $utf8.GetBytes($types)
Add-Entry '_rels/.rels' $utf8.GetBytes($rootRels)
Add-Entry 'word/document.xml' $utf8.GetBytes($document)
Add-Entry 'word/styles.xml' $utf8.GetBytes($styles)
Add-Entry 'word/settings.xml' $utf8.GetBytes($settings)
Add-Entry 'word/_rels/document.xml.rels' $utf8.GetBytes($docRels)
for ($k = 1; $k -le $images.Count; $k++) { Add-Entry "word/media/fig$k.png" ([System.IO.File]::ReadAllBytes($images[$k - 1])) }
$archive.Dispose(); $stream.Dispose()
"Written: $docx"
$todo = @($lines | Where-Object { $_ -match '\[\[TODO' }).Count
if ($todo) { "WARNING: $todo highlighted TODO item(s) remain in the paper." }

$word = New-Object -ComObject Word.Application
$word.Visible = $false; $word.DisplayAlerts = 0
try {
    $doc = $word.Documents.Open([string]$docx, $false, $true)
    $doc.ExportAsFixedFormat([string]$pdf, 17)
    "Written: $pdf"
    "Pages (limit 15, excluding references): $($doc.ComputeStatistics(2))"
    $doc.Close($false)
} finally {
    $word.Quit()
}
