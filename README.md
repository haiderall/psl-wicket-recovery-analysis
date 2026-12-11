# 🏏 PSL Wicket Recovery and Chase Outcomes 

This project examines how teams recover after losing a wicket during Pakistan Super League run chases, and how immediate and subsequent batting performance relate to eventual chase outcomes.

Using ball-by-ball data from the 2023–2025 PSL seasons, I developed an event-level analytical framework in MySQL to identify qualifying wicket events, construct recovery windows, and engineer metrics capturing scoring performance, additional dismissals, chase pressure and available batting resources. The resulting datasets were analysed in Stata using descriptive statistics, logistic regression and visualisations.

The analysis covered 546 wicket events with complete 12-legal-ball recovery windows and 446 events with complete 24-legal-ball windows. Four immediate recovery patterns were developed by combining scoring performance relative to an expected-scoring benchmark with whether additional dismissals occurred.

---
## 🔑 Key Findings

* Wicket preservation was an important dimension of recovery:

Consolidation without additional dismissals produced a 42.0% observed win rate, only 2.7 percentage points below the highest-performing category. Maintaining scoring performance while losing additional wickets had a considerably lower observed win rate of 20.9%.

* Accounting for match circumstances changed the interpretation of these comparisons:

After controlling for starting chase pressure, wickets in hand and balls remaining, maintaining scoring while losing additional wickets showed no statistically significant difference in the odds of winning compared with consolidation without further dismissals (adjusted OR = 1.07, p = 0.875)

* Subsequent recovery was independently associated with chase outcomes:

In the sustained-recovery model, a higher recovery gap over the second 12-ball window was positively associated with winning, while additional dismissals during that period were negatively associated with winning.

---
# # ⚙️ Tools and Methods

MySQL 8.0: Data cleaning, joins, CTEs, window functions, legal-ball sequencing, metric engineering and dataset validation.

Stata: Descriptive statistics, correlation analysis, logistic regression, clustered standard errors and visualisation.

Data: Cricsheet ball-by-ball records covering PSL seasons 2023–2025, supplemented with structured match metadata.

The project's main contribution is its end-to-end sports analytics workflow: transforming raw ball-by-ball records into validated wicket-event datasets, developing context-sensitive recovery metrics, and examining how immediate and subsequent batting performance relate to match outcomes. The findings represent exploratory statistical associations rather than causal effects or a predictive model of match outcomes.

---
## 🛡️ License

This project is licensed under the [MIT License](LICENSE). You are free to use, modify, and share this project with proper attribution.

## ☕ Stay Connected

Let's stay in touch!

[![LinkedIn](https://img.shields.io/badge/LinkedIn-0077B5?style=for-the-badge&logo=linkedin&logoColor=white)](https://linkedin.com/in/haiderralii)

