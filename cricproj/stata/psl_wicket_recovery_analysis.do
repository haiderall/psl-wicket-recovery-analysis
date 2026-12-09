
import delimited using "../csv/psl_wicket_patterns_546.csv", clear varnames(1)

// Inspect imported event-level dataset
count
describe

// Check event uniqueness, batting-pattern distribution and starting conditions
count
isid match_id wicket_ball player_dismissed
tab pattern_id, missing
tab pattern_id chase_win, row
summarize rrr_gap wickets_in_hand legal_balls_remaining, detail

// Examine match-level clustering and number of events contributed by each match
bysort match_id: gen events_in_match = _N
egen match_tag = tag(match_id)
bysort match_id: assert chase_win == chase_win[1]
tab chase_win if match_tag
summarize events_in_match if match_tag, detail

// Centre starting-condition variables around their sample means
quietly summarize rrr_gap
local mean_rrr = r(mean)

quietly summarize wickets_in_hand
local mean_wickets = r(mean)

quietly summarize legal_balls_remaining
local mean_balls = r(mean)

generate double rrr_gap_c = rrr_gap - `mean_rrr'
generate double wickets_c = wickets_in_hand - `mean_wickets'
generate double balls_c = legal_balls_remaining - `mean_balls'

// Examine correlations between starting conditions
summarize rrr_gap_c wickets_c balls_c
pwcorr rrr_gap_c wickets_c balls_c, sig obs


// Examine immediate recovery performance and additional dismissals
summarize immediate_recovery_gap, detail
tabulate immediate_additional_wickets, missing

// Estimate association between immediate scoring, dismissals and chase outcomes
logit chase_win c.immediate_recovery_gap##c.immediate_additional_wickets c.rrr_gap_c c.wickets_c c.balls_c, vce(cluster match_id)

estimates store tradeoff_model

// Graph 1: Adjusted win probabilities across immediate recovery and dismissal scenarios
margins, at(immediate_recovery_gap=(-10(5)10) immediate_additional_wickets=(0 1 2))

marginsplot, xdimension(immediate_recovery_gap) plotdimension(immediate_additional_wickets) ytitle("Adjusted probability of winning") xtitle("Immediate recovery gap (runs vs expected)") title("Win probability by scoring performance and dismissals") legend(order(1 "0 additional dismissals" 2 "1 additional dismissal" 3 "2 additional dismissals") title("Dismissal events"))

// Test whether scoring-dismissal relationship varies with batting resources and time remaining
logit chase_win c.immediate_recovery_gap##c.immediate_additional_wickets##c.wickets_c c.immediate_recovery_gap##c.immediate_additional_wickets##c.balls_c c.rrr_gap_c, vce(cluster match_id)
estimates store resource_time_model

// Test the interaction terms jointly and separately
test c.immediate_recovery_gap#c.immediate_additional_wickets#c.wickets_c c.immediate_recovery_gap#c.immediate_additional_wickets#c.balls_c
test c.immediate_recovery_gap#c.immediate_additional_wickets#c.wickets_c
test c.immediate_recovery_gap#c.immediate_additional_wickets#c.balls_c


// Graph 2: Compare adjusted win probabilities across four batting patterns
logit chase_win ib2.pattern_id c.rrr_gap_c c.wickets_c c.balls_c, vce(cluster match_id)

margins pattern_id
 
marginsplot, horizontal recast(scatter) ciopts(recast(rcap)) ylabel(1 "1. Scoring maintained, additional dismissals" 2 "2. Consolidation, no additional dismissals" 3 "3. Scoring maintained, no additional dismissals" 4 "4. Below expectation, additional dismissals", angle(0) labsize(small) noticks) ytitle("") xtitle("Adjusted probability of winning") xlabel(0(0.1)0.6, format(%3.1f)) title("Adjusted win probability by batting pattern") xsize(12) ysize(7)


// Import events with complete 24-ball recovery windows
import delimited using "../csv/psl_wicket_recovery_446.csv", clear varnames(1)
count
describe

// Validate event uniqueness and check for missing model variables
count
isid match_id wicket_ball player_dismissed
misstable summarize chase_win pattern_id rrr_gap wickets_in_hand legal_balls_remaining delayed_recovery_gap delayed_additional_wickets

// Model A: Estimate associations using starting conditions and immediate batting pattern
logit chase_win ib2.pattern_id c.rrr_gap c.wickets_in_hand c.legal_balls_remaining, vce(cluster match_id)
estimates store model_A

// Model B: Add scoring performance and dismissals in subsequent 12-ball window

logit chase_win ib2.pattern_id c.rrr_gap c.wickets_in_hand c.legal_balls_remaining c.delayed_recovery_gap c.delayed_additional_wickets, vce(cluster match_id)
estimates store model_B

// Joint test of subsequent recovery variables
test delayed_recovery_gap delayed_additional_wickets

// Examine distribution of subsequent recovery performance and dismissals
summarize delayed_recovery_gap, detail

tabulate delayed_additional_wickets, missing

// Graph 3: Adjusted win probabilities across subsequent recovery scenarios

estimates restore model_B

margins, at(delayed_recovery_gap=(-10(5)10) delayed_additional_wickets=(0 1 2))

marginsplot, xdimension(delayed_recovery_gap) plotdimension(delayed_additional_wickets) ytitle("Adjusted probability of winning") xtitle("Delayed recovery gap (runs vs expected)") xlabel(-10(5)10) title("Eventual win probability by subsequent recovery") legend(order(1 "0 additional dismissals" 2 "1 additional dismissal" 3 "2 additional dismissals") title("Dismissals during balls 13–24"))


// Graph 4: Distribution of subsequent recovery by immediate batting pattern
graph box delayed_recovery_gap, over(pattern_id, relabel(1 "RR Maintained + dismissals" 2 "Consolidation" 3 "RR Maintained, no dismissals" 4 "Below expectation + dismissals") label(angle(35) labsize(small))) yline(0, lpattern(dash) lcolor(gs8)) ytitle("Delayed recovery gap (runs vs expected)") title("Subsequent Recovery by Immediate Batting Pattern") note("446 wicket events with complete 24-ball windows")


// Examine scoring composition within consolidation/no-additional-dismissals pattern
import delimited using "../csv/psl_pattern2_scoring_composition_116.csv", clear varnames(1)

isid match_id wicket_ball

// Describe scoring composition and its relationship with subsequent recovery and chase outcomes
summarize immediate_runs dot_ball_pct boundary_ball_pct non_boundary_scoring_pct delayed_recovery_gap chase_win

regress delayed_recovery_gap c.dot_ball_pct c.boundary_ball_pct, vce(cluster match_id)

logit chase_win c.dot_ball_pct c.boundary_ball_pct c.rrr_gap c.wickets_in_hand c.legal_balls_remaining, vce(cluster match_id)
