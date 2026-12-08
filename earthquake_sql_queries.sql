-- Earthquake preparedness project: SQL queries (SQLite)
-- BUS 32120 final project. Database: earthquakes.db (tables: quakes, countries, country_scores).
-- Each query has WHAT / HOW / WHY comments and a summary of its output. Run with: sqlite3 earthquakes.db < earthquake_sql_queries.sql
-- SQLite has no ROLLUP/CUBE/QUALIFY; Q13 emulates ROLLUP with UNION ALL.

.headers on
.mode column

--------------------------------------------------------------------------------
-- Q01: Which places could not be matched to a country?
-- WHAT: lists the place descriptions that have no country, with their event counts.
-- HOW: GROUP BY the place text, keep only places with 200+ events (HAVING), biggest first.
-- WHY: 24% of earthquakes have no country. This shows whether the gap is ocean ridges and remote islands (expected) or a bug in the matching code.
-- OUTPUT SUMMARY: The unmatched places are ocean ridges and remote island groups (South Sandwich Islands region 3,195
-- OUTPUT SUMMARY: events, Kermadec Islands region 1,727, Mid-Indian Ridge 686, Mid-Atlantic Ridge about 1,750 across
-- OUTPUT SUMMARY: three entries). Taiwan has 729 events and is not in the World Bank country list. Average magnitudes
-- OUTPUT SUMMARY: are only 4.7 to 5.0. Overall 17,609 of 72,956 earthquakes (24.1%) have no country, and 229 of them
-- OUTPUT SUMMARY: are M6+. Six named earthquakes whose place text has no country (the 2023 Turkiye M7.8 and M7.5, and
-- OUTPUT SUMMARY: four in the United States) were assigned by event id in Section 5.2 of the main notebook, so they
-- OUTPUT SUMMARY: are not in this list. So the matching code is behaving as designed, but countries near big offshore
-- OUTPUT SUMMARY: zones (for example New Zealand) are undercounted.
SELECT region_text,
       COUNT(*)                          AS events,
       ROUND(AVG(magnitude), 2)          AS avg_magnitude
FROM quakes
WHERE iso3 IS NULL
GROUP BY region_text
HAVING COUNT(*) >= 200
ORDER BY events DESC
LIMIT 12;

--------------------------------------------------------------------------------
-- Q02: How are earthquakes spread across magnitude and depth classes?
-- WHAT: a magnitude-by-depth table with each cell's share of all earthquakes.
-- HOW: GROUP BY both class columns; the window function SUM(COUNT(*)) OVER () divides each cell by the grand total without a second query.
-- WHY: checks the shallow-and-strong share used in the hazard index and shows how rare large earthquakes are.
-- OUTPUT SUMMARY: Shallow M4.5-4.9 events are 59.4% of all earthquakes. Adding the other shallow cells gives 78.6%
-- OUTPUT SUMMARY: shallow overall. The six M6+ cells add to 1.83%, and only 95 events (0.13%) are both shallow and M7
-- OUTPUT SUMMARY: or larger in ten years. Large earthquakes are rare, which is why the hazard index uses several
-- OUTPUT SUMMARY: measures and not one count.
SELECT magnitude_class,
       depth_class,
       COUNT(*)                                              AS events,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)    AS pct_of_all_events
FROM quakes
GROUP BY magnitude_class, depth_class
ORDER BY magnitude_class, depth_class;

--------------------------------------------------------------------------------
-- Q03: Which months had unusual spikes in earthquake counts?
-- WHAT: months whose earthquake count was more than 1.5 times the average of the previous 12 months.
-- HOW: a window function (AVG ... ROWS BETWEEN 12 PRECEDING AND 1 PRECEDING) averages only the earlier months, so the month being tested is not part of its own benchmark; a subquery in FROM lets the outer query keep only the spikes. In 2015 the benchmark uses the months available so far.
-- WHY: the hazard index counts events, and clusters of events such as aftershocks inflate counts. This query only finds the spikes. Section 10.2 of the main notebook checks whether the extra events sit near and after one large earthquake.
-- OUTPUT SUMMARY: Five months were more than 1.5 times the average of the previous 12 months: March 2021 (1,262
-- OUTPUT SUMMARY: events, 2.24x), August 2021 (1,307, 2.03x), December 2023 (1,117, 1.88x), February 2021 (849, 1.58x)
-- OUTPUT SUMMARY: and September 2015 (890, 1.58x; its benchmark uses the eight earlier months of 2015). The query
-- OUTPUT SUMMARY: finds the spikes but cannot say why they happened. Section 10.2 of the main notebook shows that in
-- OUTPUT SUMMARY: each of these months most of the extra events were within 500 km of, and after, that month's largest
-- OUTPUT SUMMARY: earthquake, which fits an aftershock sequence.
SELECT event_month, events, ROUND(previous_12m_avg, 0) AS previous_12m_avg,
       ROUND(events / previous_12m_avg, 2) AS ratio_to_avg
FROM (
    SELECT event_month,
           COUNT(*) AS events,
           AVG(COUNT(*)) OVER (ORDER BY event_month
                               ROWS BETWEEN 12 PRECEDING AND 1 PRECEDING) AS previous_12m_avg
    FROM quakes
    GROUP BY event_month
) AS monthly
WHERE previous_12m_avg IS NOT NULL
  AND events > 1.5 * previous_12m_avg
ORDER BY events / previous_12m_avg DESC;

--------------------------------------------------------------------------------
-- Q04: How did the number of M6+ earthquakes change year to year?
-- WHAT: M6+ events per year and the change from the previous year.
-- HOW: a CTE counts events per year; LAG() looks at the previous row to compute the change.
-- WHY: shows whether the ten-year window is stable or dominated by a few unusual years.
-- OUTPUT SUMMARY: M6+ earthquakes per year range from 99 (2024) to 157 (2021), averaging about 133. The biggest swings
-- OUTPUT SUMMARY: are -48 in 2024 and +36 in 2021, with no steady upward or downward trend. A ten-year window is
-- OUTPUT SUMMARY: stable enough for a country screening, but single years vary by about 20 percent.
WITH yearly AS (
    SELECT event_year, SUM(is_strong) AS m6_plus_events
    FROM quakes
    GROUP BY event_year
)
SELECT event_year,
       m6_plus_events,
       LAG(m6_plus_events) OVER (ORDER BY event_year)                    AS previous_year,
       m6_plus_events - LAG(m6_plus_events) OVER (ORDER BY event_year)   AS change
FROM yearly
ORDER BY event_year;

--------------------------------------------------------------------------------
-- Q05: Where do the earthquakes happen, by region and income group?
-- WHAT: earthquakes and M6+ earthquakes for every region and income group.
-- HOW: LEFT JOIN quakes to countries so events with no country are kept (labelled Unmatched), then GROUP BY region and income group.
-- WHY: tells the bank which parts of the world carry the most shaking and which income groups are exposed.
-- OUTPUT SUMMARY: East Asia & Pacific dominates: upper-middle-income countries in the region have 19,038 events, high-
-- OUTPUT SUMMARY: income 10,775 and lower-middle-income 8,690. The 17,609 unmatched events form the second-largest
-- OUTPUT SUMMARY: row. Latin America & Caribbean follows with 4,511 (upper middle) and 2,836 (high income) events.
-- OUTPUT SUMMARY: Exposure is not limited to poor countries, which is why preparedness has to be measured separately.
SELECT COALESCE(c.region, 'Unmatched')        AS region,
       COALESCE(c.income_level, 'Unmatched')  AS income_group,
       COUNT(*)                               AS events,
       SUM(q.is_strong)                       AS m6_plus_events
FROM quakes AS q
LEFT JOIN countries AS c ON c.iso3 = q.iso3
GROUP BY region, income_group
HAVING events >= 500
ORDER BY events DESC;

--------------------------------------------------------------------------------
-- Q06: What are the three highest-hazard countries in each region?
-- WHAT: the top three countries by hazard score inside every region.
-- HOW: RANK() OVER (PARTITION BY region ORDER BY hazard_z DESC) ranks countries within their region; a subquery in FROM lets the outer query filter on that rank (a window result cannot be filtered with WHERE directly).
-- WHY: a bank with regional teams needs a regional shortlist, not only a world ranking.
-- OUTPUT SUMMARY: The top three by hazard are Indonesia, Papua New Guinea and Japan in East Asia & Pacific; Russia,
-- OUTPUT SUMMARY: Turkiye and Greece in Europe & Central Asia; Chile, Mexico and Peru in Latin America; and the United
-- OUTPUT SUMMARY: States and Canada in North America. Afghanistan leads its region (Middle East, North Africa,
-- OUTPUT SUMMARY: Afghanistan & Pakistan) with a modest hazard score of 0.51. Japan's preparedness is 100 and Papua
-- OUTPUT SUMMARY: New Guinea's is 17.9, so two countries ranked side by side on hazard can be very far apart on
-- OUTPUT SUMMARY: readiness.
SELECT region, country_name, rank_in_region, ROUND(hazard_z, 2) AS hazard_z,
       strong_count AS m6_plus_events, ROUND(preparedness_0_100, 1) AS preparedness
FROM (
    SELECT c.region, c.country_name, s.hazard_z, s.strong_count, s.preparedness_0_100,
           RANK() OVER (PARTITION BY c.region ORDER BY s.hazard_z DESC) AS rank_in_region
    FROM country_scores AS s
    JOIN countries AS c ON c.iso3 = s.iso3
) AS ranked
WHERE rank_in_region <= 3
ORDER BY region, rank_in_region;

--------------------------------------------------------------------------------
-- Q07: Which countries have above-average M6+ activity and below-average preparedness?
-- WHAT: countries that have more M6+ earthquakes than the average country and a preparedness score below the average country.
-- HOW: two scalar subqueries compute the averages once; the outer query joins scores to country names and filters with them.
-- WHY: a simple, explainable screen on raw counts that does not depend on the z-score index; it should overlap with the priority list.
-- OUTPUT SUMMARY: Six countries have above-average M6+ counts and below-average preparedness: Indonesia (117 M6+
-- OUTPUT SUMMARY: events), Papua New Guinea (100), Vanuatu (71), the Philippines (67), the Solomon Islands (35) and
-- OUTPUT SUMMARY: Peru (19). Five of the six are in the index-based top six priority countries (Section 12 of the main
-- OUTPUT SUMMARY: notebook). Afghanistan is missing because its 13 M6+ events are below the average country, and Peru
-- OUTPUT SUMMARY: appears instead.
SELECT c.country_name, c.income_level,
       s.strong_count AS m6_plus_events,
       ROUND(s.preparedness_0_100, 1) AS preparedness,
       s.weakest_pillar
FROM country_scores AS s
JOIN countries AS c ON c.iso3 = s.iso3
WHERE s.strong_count > (SELECT AVG(strong_count) FROM country_scores)
  AND s.preparedness_0_100 < (SELECT AVG(preparedness_0_100) FROM country_scores)
ORDER BY s.strong_count DESC;

--------------------------------------------------------------------------------
-- Q08: What is the largest earthquake in each top-priority country?
-- WHAT: the strongest earthquake (date, magnitude, depth, place) for each country in the Highest priority tier.
-- HOW: ROW_NUMBER() OVER (PARTITION BY country ORDER BY magnitude DESC) numbers each country's earthquakes; a CTE keeps number 1 and joins to the priority list.
-- WHY: puts a concrete event next to every country on the priority list, which is useful for the presentation.
-- OUTPUT SUMMARY: The largest earthquake in each of the nine Highest-priority countries ranges from Chile M8.3
-- OUTPUT SUMMARY: (Illapel, 2015) and Fiji M8.2 (2018) down to Vanuatu M7.3 (2021). Several of these were deep: Fiji
-- OUTPUT SUMMARY: 600 km, Vanuatu 527 km, Afghanistan 231 km and Peru 123 km. Deep earthquakes shake the surface less,
-- OUTPUT SUMMARY: so counting them as hazard probably overstates risk for those countries.
WITH ranked_events AS (
    SELECT iso3, event_time, magnitude, depth_km, place,
           ROW_NUMBER() OVER (PARTITION BY iso3 ORDER BY magnitude DESC, event_time) AS rn
    FROM quakes
    WHERE iso3 IS NOT NULL
)
SELECT c.country_name, substr(e.event_time, 1, 10) AS date, e.magnitude, e.depth_km, e.place
FROM ranked_events AS e
JOIN country_scores AS s ON s.iso3 = e.iso3
JOIN countries      AS c ON c.iso3 = e.iso3
WHERE e.rn = 1
  AND s.priority_tier = 'Highest'
ORDER BY e.magnitude DESC;

--------------------------------------------------------------------------------
-- Q09: How do hazard and preparedness differ by income group?
-- WHAT: for each income group, the number of countries, average hazard, average preparedness, and how many are in the high-hazard, low-preparedness quadrant.
-- HOW: JOIN scores to countries, GROUP BY income group, and use CASE WHEN inside SUM to count the quadrant.
-- WHY: shows whether the problem is concentrated in poorer countries, which affects how the bank targets funding.
-- OUTPUT SUMMARY: Average preparedness rises steadily with income: 18.3 (low), 44.0 (lower middle), 60.2 (upper
-- OUTPUT SUMMARY: middle) and 75.0 (high). The high-hazard, low-preparedness quadrant holds 1, 8, 8 and 0 countries
-- OUTPUT SUMMARY: respectively, matching the quadrant counts in Section 8.3 of the main notebook. Low-income countries
-- OUTPUT SUMMARY: have below-average hazard on average (-0.86), so extreme poverty and high earthquake exposure
-- OUTPUT SUMMARY: overlap less than one might expect; the bank's biggest at-risk group is the middle-income countries.
SELECT c.income_level,
       COUNT(*)                                         AS countries,
       ROUND(AVG(s.hazard_z), 2)                        AS avg_hazard_z,
       ROUND(AVG(s.preparedness_0_100), 1)              AS avg_preparedness,
       SUM(CASE WHEN s.quadrant = 'High hazard, low preparedness' THEN 1 ELSE 0 END) AS high_hazard_low_prep
FROM country_scores AS s
JOIN countries AS c ON c.iso3 = s.iso3
GROUP BY c.income_level
ORDER BY avg_preparedness;

--------------------------------------------------------------------------------
-- Q10: Which countries have more M6+ earthquakes than their own region's average?
-- WHAT: countries whose M6+ count is above the average of the countries in the same region.
-- HOW: a correlated subquery; the inner query re-computes the average for each outer row because it refers to the outer row's region.
-- WHY: a country can look hazardous globally yet be ordinary for its region (or the reverse). This is a fairer comparison.
-- OUTPUT SUMMARY: 23 countries exceed their own region's average M6+ count. The regional bar differs enormously: 35.1
-- OUTPUT SUMMARY: M6+ events per country in East Asia & Pacific (eight countries above it), but only 4.9 in Europe &
-- OUTPUT SUMMARY: Central Asia, where Russia (37), Greece (11), Turkiye (10) and Tajikistan (5) clear it. Comparing
-- OUTPUT SUMMARY: within a region gives a fairer view than one world-wide average.
SELECT c.region, c.country_name, s.strong_count AS m6_plus_events,
       (SELECT ROUND(AVG(s2.strong_count), 1)
        FROM country_scores AS s2
        JOIN countries AS c2 ON c2.iso3 = s2.iso3
        WHERE c2.region = c.region)                     AS region_avg
FROM country_scores AS s
JOIN countries AS c ON c.iso3 = s.iso3
WHERE s.strong_count > (SELECT AVG(s2.strong_count)
                        FROM country_scores AS s2
                        JOIN countries AS c2 ON c2.iso3 = s2.iso3
                        WHERE c2.region = c.region)
ORDER BY c.region, s.strong_count DESC;

--------------------------------------------------------------------------------
-- Q11: Are countries that had an M7+ earthquake better prepared than countries that did not?
-- WHAT: splits the 73 ranked countries into those with at least one M7+ earthquake and those without, and compares their preparedness (count, median, mean, lowest, highest).
-- HOW: a correlated EXISTS subquery inside CASE labels each country. SQLite has no MEDIAN function, so window functions (ROW_NUMBER and COUNT over each group) find the middle row or rows. GROUP BY then summarises each group.
-- WHY: large earthquakes are the ones that cause disasters. If countries that had them scored higher on preparedness, that would be consistent with hazard prompting preparation. Comparing the two groups with each other, not against an average that includes them, makes the comparison fair.
-- OUTPUT SUMMARY: The 28 countries that had an M7+ earthquake have a median preparedness of 55.8 (mean 56.8); the 45
-- OUTPUT SUMMARY: that did not have a median of 61.1 (mean 57.2). The medians differ by about 5 points but the means
-- OUTPUT SUMMARY: by only 0.4, so countries with an M7+ earthquake did not score higher on preparedness in this
-- OUTPUT SUMMARY: sample, but the data do not show that they scored clearly lower. Both groups span almost the whole
-- OUTPUT SUMMARY: scale (17.9 to 100, and 0.0 to 80.6). This is a comparison across countries at one point in time, so
-- OUTPUT SUMMARY: it cannot show whether an earthquake changed a country's preparedness.
WITH labelled AS (
    SELECT s.iso3,
           s.preparedness_0_100 AS preparedness,
           CASE WHEN EXISTS (SELECT 1 FROM quakes AS q
                             WHERE q.iso3 = s.iso3 AND q.magnitude >= 7)
                THEN 'had an M7+ earthquake' ELSE 'no M7+ earthquake' END AS m7_group
    FROM country_scores AS s
),
ranked AS (
    SELECT m7_group, preparedness,
           ROW_NUMBER() OVER (PARTITION BY m7_group ORDER BY preparedness) AS position,
           COUNT(*)     OVER (PARTITION BY m7_group)                       AS group_size
    FROM labelled
)
SELECT m7_group,
       COUNT(*)                                                      AS countries,
       ROUND(AVG(CASE WHEN position IN ((group_size + 1) / 2, (group_size + 2) / 2)
                      THEN preparedness END), 1)                     AS median_preparedness,
       ROUND(AVG(preparedness), 1)                                   AS mean_preparedness,
       ROUND(MIN(preparedness), 1)                                   AS lowest,
       ROUND(MAX(preparedness), 1)                                   AS highest
FROM ranked
GROUP BY m7_group
ORDER BY m7_group;

--------------------------------------------------------------------------------
-- Q12: Are high-impact earthquakes more common in less prepared countries?
-- WHAT: the share of earthquakes with a yellow, orange or red USGS PAGER alert (estimated damage) in each preparedness quartile.
-- HOW: NTILE(4) splits countries into preparedness quartiles in a CTE; join earthquakes to that, keep earthquakes that have an alert, GROUP BY quartile.
-- WHY: a first look at the question the logistic model answers properly, using a measure (PAGER) that is not part of our index.
-- OUTPUT SUMMARY: The share of earthquakes with a yellow, orange or red PAGER alert is 4.69% in the least-prepared
-- OUTPUT SUMMARY: quartile, then 5.08%, 5.46% and 4.96% in the most-prepared quartile. There is no pattern. This is a
-- OUTPUT SUMMARY: first sign that our preparedness index does not by itself explain which earthquakes USGS rates
-- OUTPUT SUMMARY: yellow or worse. The logistic model in the main notebook tests this while controlling for magnitude,
-- OUTPUT SUMMARY: depth and population.
WITH country_quartile AS (
    SELECT iso3, NTILE(4) OVER (ORDER BY preparedness_0_100) AS prep_quartile   -- 1 = least prepared
    FROM country_scores
)
SELECT cq.prep_quartile,
       COUNT(*)                                                              AS events_with_alert,
       SUM(CASE WHEN q.alert_level <> 'green' THEN 1 ELSE 0 END)             AS yellow_or_worse,
       ROUND(100.0 * SUM(CASE WHEN q.alert_level <> 'green' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_yellow_or_worse,
       ROUND(AVG(q.magnitude), 2)                                            AS avg_magnitude
FROM quakes AS q
JOIN country_quartile AS cq ON cq.iso3 = q.iso3
WHERE q.alert_level IS NOT NULL
GROUP BY cq.prep_quartile
ORDER BY cq.prep_quartile;

--------------------------------------------------------------------------------
-- Q13: Subtotals by region and income group (a ROLLUP written for SQLite)
-- WHAT: M6+ earthquakes by region and income group, plus a subtotal row for each region and a grand total.
-- HOW: SQLite has no ROLLUP, so three GROUP BY queries are stacked with UNION ALL: detail rows, region subtotals, and the grand total. This produces the same rows ROLLUP(region, income) would.
-- WHY: the class covered ROLLUP for Snowflake; this shows the idea works in SQLite too and gives report-style subtotals.
-- OUTPUT SUMMARY: Region subtotals give East Asia & Pacific 704 M6+ events, Latin America & Caribbean 205, North
-- OUTPUT SUMMARY: America 78, Europe & Central Asia 71, Middle East/N. Africa/Afghanistan/Pakistan 30, South Asia 13
-- OUTPUT SUMMARY: and Sub-Saharan Africa 3. The grand total is 1,104 M6+ events matched to a country. Together with
-- OUTPUT SUMMARY: the 229 unmatched events this equals the 1,333 M6+ events in the data.
SELECT region, income_group, m6_plus_events FROM (
    SELECT c.region AS region, c.income_level AS income_group, SUM(q.is_strong) AS m6_plus_events, 1 AS sort_order
    FROM quakes AS q JOIN countries AS c ON c.iso3 = q.iso3
    GROUP BY c.region, c.income_level
    UNION ALL
    SELECT c.region, 'ALL income groups', SUM(q.is_strong), 2
    FROM quakes AS q JOIN countries AS c ON c.iso3 = q.iso3
    GROUP BY c.region
    UNION ALL
    SELECT 'ALL regions', 'ALL income groups', SUM(q.is_strong), 3
    FROM quakes AS q JOIN countries AS c ON c.iso3 = q.iso3
)
ORDER BY CASE WHEN region = 'ALL regions' THEN 1 ELSE 0 END, region, sort_order, income_group;
