-- CarePulse analytics views
-- A view is a saved query with a name. It stores no data, it runs on the tables each time.
-- Used by the Streamlit dashboard, the FastAPI /stats endpoint and Power BI.

-- View 1: readmission rate by age group
CREATE OR REPLACE VIEW v_readmission_by_age AS
SELECT
    age,
    COUNT(*)                       AS total_visits,
    SUM(target)                    AS readmitted_30d,
    ROUND(100.0 * AVG(target), 1)  AS readmission_rate_pct
FROM encounters
GROUP BY age
ORDER BY age;

-- View 2: effect of the HbA1c test result
CREATE OR REPLACE VIEW v_readmission_by_a1c AS
SELECT
    a1c_result,
    COUNT(*)                       AS total_visits,
    ROUND(100.0 * AVG(target), 1)  AS readmission_rate_pct
FROM encounters
GROUP BY a1c_result
ORDER BY readmission_rate_pct DESC;

-- View 3: readmission rate by where the patient went after discharge
CREATE OR REPLACE VIEW v_readmission_by_discharge AS
SELECT
    d.id                             AS discharge_id,
    d.description,
    COUNT(*)                         AS total_visits,
    ROUND(100.0 * AVG(e.target), 1)  AS readmission_rate_pct
FROM encounters e
JOIN discharge_dispositions d ON e.discharge_disposition_id = d.id
GROUP BY d.id, d.description
HAVING COUNT(*) >= 100
ORDER BY readmission_rate_pct DESC;

-- View 4: effect of insulin changes
-- LEFT JOIN + COALESCE because visits without insulin have no row in medications
CREATE OR REPLACE VIEW v_insulin_effect AS
SELECT
    COALESCE(m.status, 'No')         AS insulin_status,
    COUNT(*)                         AS total_visits,
    ROUND(100.0 * AVG(e.target), 1)  AS readmission_rate_pct
FROM encounters e
LEFT JOIN medications m
       ON m.encounter_id = e.encounter_id
      AND m.drug_name = 'insulin'
GROUP BY COALESCE(m.status, 'No')
ORDER BY readmission_rate_pct DESC;

-- View 5: patients with 3 or more visits
CREATE OR REPLACE VIEW v_frequent_patients AS
SELECT
    patient_nbr,
    COUNT(*)     AS visits,
    SUM(target)  AS readmissions_30d
FROM encounters
GROUP BY patient_nbr
HAVING COUNT(*) >= 3
ORDER BY visits DESC;

-- View 6: visit number of each visit per patient (1st, 2nd, 3rd ...)
CREATE OR REPLACE VIEW v_patient_visit_order AS
SELECT
    encounter_id,
    patient_nbr,
    ROW_NUMBER() OVER (PARTITION BY patient_nbr ORDER BY encounter_id) AS visit_number,
    target
FROM encounters;

-- View 7: readmitted vs not readmitted, how did they differ
CREATE OR REPLACE VIEW v_stay_vs_readmission AS
SELECT
    CASE WHEN target = 1 THEN 'Readmitted within 30 days'
         ELSE 'Not readmitted within 30 days'
    END                                AS patient_group,
    COUNT(*)                           AS total_visits,
    ROUND(AVG(time_in_hospital), 2)    AS avg_days_in_hospital,
    ROUND(AVG(num_medications), 1)     AS avg_medications,
    ROUND(AVG(number_inpatient), 2)    AS avg_past_inpatient_visits
FROM encounters
GROUP BY patient_group;

-- View 8: summary numbers for dashboard KPI cards (1 row)
CREATE OR REPLACE VIEW v_overall_kpis AS
SELECT
    (SELECT COUNT(*) FROM patients)    AS total_patients,
    COUNT(*)                           AS total_visits,
    SUM(target)                        AS readmitted_30d,
    ROUND(100.0 * AVG(target), 1)      AS readmission_rate_pct,
    ROUND(AVG(time_in_hospital), 1)    AS avg_days_in_hospital
FROM encounters;
