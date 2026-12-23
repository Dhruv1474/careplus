-- CarePulse database schema
-- Run order matters: lookups -> patients -> encounters -> medications

-- 0. Start fresh: drop old tables if they exist
DROP TABLE IF EXISTS medications, encounters, patients,
    admission_types, discharge_dispositions, admission_sources CASCADE;

-- 1. Lookup tables: code -> meaning (from IDS_mapping.csv)
CREATE TABLE admission_types (
    id          INT PRIMARY KEY,
    description TEXT
);

CREATE TABLE discharge_dispositions (
    id          INT PRIMARY KEY,
    description TEXT
);

CREATE TABLE admission_sources (
    id          INT PRIMARY KEY,
    description TEXT
);

-- 2. One row per patient
CREATE TABLE patients (
    patient_nbr BIGINT PRIMARY KEY,
    race        TEXT,
    gender      TEXT
);

-- 3. One row per hospital visit
CREATE TABLE encounters (
    encounter_id             BIGINT PRIMARY KEY,
    patient_nbr              BIGINT REFERENCES patients(patient_nbr),
    age                      TEXT,
    admission_type_id        INT REFERENCES admission_types(id),
    discharge_disposition_id INT REFERENCES discharge_dispositions(id),
    admission_source_id      INT REFERENCES admission_sources(id),
    time_in_hospital         INT,
    medical_specialty        TEXT,
    num_lab_procedures       INT,
    num_procedures           INT,
    num_medications          INT,
    number_outpatient        INT,
    number_emergency         INT,
    number_inpatient         INT,
    diag_1                   TEXT,
    diag_2                   TEXT,
    diag_3                   TEXT,
    number_diagnoses         INT,
    max_glu_serum            TEXT,
    a1c_result               TEXT,
    med_change               TEXT,
    diabetes_med             TEXT,
    readmitted               TEXT,
    target                   INT
);

-- 4. Only drugs that were actually given (status is not 'No')
CREATE TABLE medications (
    encounter_id BIGINT REFERENCES encounters(encounter_id),
    drug_name    TEXT,
    status       TEXT,
    PRIMARY KEY (encounter_id, drug_name)
);
