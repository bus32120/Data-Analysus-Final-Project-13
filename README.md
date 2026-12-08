# Which Countries Are Most Vulnerable to Earthquakes?

BUS 32120 final project: Python and SQL analysis of earthquake hazard (USGS) and national preparedness (World Bank).

**Audience.** A development bank or agency that funds disaster preparedness and must choose which countries to support first.

**Question.** Which countries have frequent strong earthquakes and weak preparedness, what is each country's weakest area, and can hazard or income tell the bank where support is needed?

## Main findings

- **Data.** The USGS catalog has 72,956 earthquakes of magnitude 4.5+ from 2015 to 2024. We matched 55,347 (75.9%) to a country, including six named earthquakes (the 2023 Turkiye M7.8 and M7.5 and four in the United States) that USGS labels without a country and that we assign by event id; most of the rest are on ocean ridges and near remote islands. We rank the 73 countries with at least 20 matched earthquakes and a World Bank population figure; together they hold 54,880 earthquakes.
- **The shortlist.** Six countries have the largest gaps between hazard and preparedness, each with a different weakest area:

  | Country | Weakest measured pillar | Weakest indicator (latest value, year) |
  |---|---|---|
  | Papua New Guinea | Power | electricity access 43.3% (2024) |
  | Vanuatu | Power | electricity access 65.5% (2024) |
  | Solomon Islands | Capacity | GDP per capita US$1,934 (2024) |
  | Indonesia | Health | 1.4 hospital beds per 1,000 people (2023) |
  | Afghanistan | Capacity | GDP per capita US$417 (2024) |
  | Philippines | Health | 1.0 hospital beds per 1,000 people (2021) |

  A simpler screen in SQL (above-average M6+ count and below-average preparedness) keeps five of the six. Peru replaces Afghanistan, whose place depends on how hazard is defined.
- **Hazard and preparedness are almost unrelated** across countries (correlation 0.12).
- **Linear model.** Earthquake hazard explains none of the variation in preparedness (test R-squared 0.00). Adding income group raises test R-squared to 0.90 on 15 held-out countries (mean absolute error 5.2 points); the five cross-validation folds range from 0.41 to 0.90 and average 0.66. GDP is part of the preparedness score, so we also rebuilt the score without it: income group still lifts the cross-validated R-squared from 0.20 (hazard, population and region only) to 0.50, so the result is partly built in but mostly real.
- **Logistic model.** The sample is the 4,817 earthquakes with a USGS PAGER alert in the 73 countries; 242 (5.0%) were rated yellow or worse. Population raised ROC AUC (mean 0.846 to 0.878 over 20 random splits). Adding our preparedness score did not improve it: it adds +0.001 on average over those splits, and on countries the model had not seen AUC is 0.858 without it and 0.852 with it. PAGER is a USGS estimate, not observed damage, and the analysis is retrospective.
- **SQL.** Five months had more than 1.5 times the earthquakes of the previous 12-month average; in each, most of the extra earthquakes were within 500 km of and after that month's largest earthquake, consistent with aftershock sequences. The 28 countries that had an M7+ earthquake have a median preparedness of 55.8, against 61.1 for the 45 that did not, so they did not score higher on preparedness.

## Files

| File | What it is |
|---|---|
| `earthquake_preparedness_final.ipynb` | The report: introduction, data quality, features, EDA, hazard and preparedness indices, SQL findings, two regression models, the decision table, conclusion |
| `earthquake_sql_queries.ipynb` | All 13 SQL queries (SQLite), each commented with what, how and why, with output summaries |
| `earthquake_sql_queries.sql` | The same 13 queries as a plain SQL script |
| `earthquakes.db` | SQLite database created by Section 10 of the main notebook (tables `quakes`, `countries`, `country_scores`) |
| `usgs_earthquakes_raw.csv`, `world_bank_raw.json`, `usgs_download_info.json` | Saved copies of the two API downloads |
| `fetch_data.py` | Stand-alone script that repeats the API downloads |
| `requirements.txt` | Python packages |

## How to run

```
pip install -r requirements.txt
jupyter notebook
```

Open `earthquake_preparedness_final.ipynb` and choose **Run All**. It takes about 15 seconds and needs no internet connection, because it reads the saved copies of the API downloads. To download everything again from the APIs, set `REFRESH_FROM_API = True` in Section 2 (several minutes; the World Bank API is sometimes slow, so requests retry automatically).

`earthquake_sql_queries.ipynb` runs on its own against `earthquakes.db`. To use the plain script: `sqlite3 earthquakes.db < earthquake_sql_queries.sql`.

## Data sources

- Earthquakes: [USGS Earthquake Catalog API](https://earthquake.usgs.gov/fdsnws/event/1/), all events of magnitude 4.5+ from 2015-01-01 to 2024-12-31 (73,031 rows, 72,956 earthquakes after removing 75 other events), including each event's PAGER alert level. Downloaded page by page with `limit` and `offset`.
- Country indicators: [World Bank Indicators API](https://datahelpdesk.worldbank.org/knowledgebase/articles/889392-about-the-indicators-api-documentation): population, GDP per capita, hospital beds, electricity access, grid losses, sanitation, drinking water, slum share, and each country's region and income group (latest value 2015-2024).
