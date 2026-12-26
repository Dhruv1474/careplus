"""Shared data loading, splitting and feature code.

Used by the notebooks and later by the FastAPI app, so training and
production always build features the same way.
"""
import pandas as pd
from sklearn.model_selection import GroupShuffleSplit

NUMERIC_COLS = [
    "age_num", "time_in_hospital", "num_lab_procedures", "num_procedures",
    "num_medications", "number_outpatient", "number_emergency",
    "number_inpatient", "number_diagnoses", "n_diabetes_meds", "n_dose_changes",
]
CATEGORICAL_COLS = [
    "gender", "admission_type_id", "discharge_disposition_id", "admission_source_id",
    "specialty_group", "diag_1_group", "diag_2_group", "diag_3_group",
    "max_glu_serum", "a1c_result", "med_change", "diabetes_med", "insulin",
]


def load_data(engine):
    """Visits + patient info + medication summary, one row per visit."""
    query = """
    SELECT e.*, p.gender, p.race
    FROM encounters e
    JOIN patients p ON p.patient_nbr = e.patient_nbr
    """
    df = pd.read_sql(query, engine)
    meds = pd.read_sql("SELECT encounter_id, drug_name, status FROM medications", engine)
    return add_medication_summary(df, meds)


def add_medication_summary(df, meds):
    med_summary = meds.groupby("encounter_id").agg(
        n_diabetes_meds=("drug_name", "count"),
        n_dose_changes=("status", lambda s: s.isin(["Up", "Down"]).sum()),
    ).reset_index()
    insulin = (meds[meds["drug_name"] == "insulin"][["encounter_id", "status"]]
               .rename(columns={"status": "insulin"}))

    df = df.merge(med_summary, on="encounter_id", how="left")
    df = df.merge(insulin, on="encounter_id", how="left")
    df[["n_diabetes_meds", "n_dose_changes"]] = df[["n_diabetes_meds", "n_dose_changes"]].fillna(0)
    df["insulin"] = df["insulin"].fillna("No")
    return df


def split_data(df):
    """Patient-wise split: train, test, new patients (same as notebook 06)."""
    gss = GroupShuffleSplit(n_splits=1, test_size=0.10, random_state=42)
    model_idx, new_idx = next(gss.split(df, groups=df["patient_nbr"]))
    model_df, new_patients_df = df.iloc[model_idx], df.iloc[new_idx]

    gss2 = GroupShuffleSplit(n_splits=1, test_size=0.20, random_state=42)
    train_idx, test_idx = next(gss2.split(model_df, groups=model_df["patient_nbr"]))
    return model_df.iloc[train_idx], model_df.iloc[test_idx], new_patients_df


def split_fit_val(train_df):
    """15% of train patients for validation (threshold tuning, early stopping)."""
    gss3 = GroupShuffleSplit(n_splits=1, test_size=0.15, random_state=42)
    fit_idx, val_idx = next(gss3.split(train_df, groups=train_df["patient_nbr"]))
    return train_df.iloc[fit_idx], train_df.iloc[val_idx]


def age_to_number(age_range):
    # "[70-80)" -> 75
    low, high = age_range.strip("[)").split("-")
    return (int(low) + int(high)) / 2


def diag_group(code):
    # Map an ICD-9 code to a broad disease group
    if code == "Unknown":
        return "Unknown"
    if code.startswith(("V", "E")):
        return "Other"
    value = float(code)
    if int(value) == 250:
        return "Diabetes"
    if 390 <= value <= 459 or int(value) == 785:
        return "Circulatory"
    if 460 <= value <= 519 or int(value) == 786:
        return "Respiratory"
    if 520 <= value <= 579 or int(value) == 787:
        return "Digestive"
    if 580 <= value <= 629 or int(value) == 788:
        return "Genitourinary"
    if 710 <= value <= 739:
        return "Musculoskeletal"
    if 800 <= value <= 999:
        return "Injury"
    if 140 <= value <= 239:
        return "Neoplasms"
    return "Other"


def get_top_specialties(train_df, n=10):
    return (train_df["medical_specialty"]
            .value_counts().drop("Unknown", errors="ignore")
            .head(n).index.tolist())


def make_features(data, top_specialties):
    X = pd.DataFrame(index=data.index)
    X["age_num"] = data["age"].apply(age_to_number)
    for col in NUMERIC_COLS[1:]:
        X[col] = data[col]

    X["gender"] = data["gender"]
    for col in ["admission_type_id", "discharge_disposition_id", "admission_source_id"]:
        X[col] = data[col].astype(str)
    X["specialty_group"] = data["medical_specialty"].where(
        data["medical_specialty"].isin(top_specialties), "Other")
    for i in [1, 2, 3]:
        X[f"diag_{i}_group"] = data[f"diag_{i}"].apply(diag_group)
    for col in ["max_glu_serum", "a1c_result", "med_change", "diabetes_med", "insulin"]:
        X[col] = data[col]
    return X
